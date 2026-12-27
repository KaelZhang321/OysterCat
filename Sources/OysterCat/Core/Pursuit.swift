import Foundation

// Filtering and steering happen on the ground plane, in model-space units.
// In the short direction of the plane a step projects to a much smaller
// screen distance. Use projected speed for decisions, actual stride for feet.
final class Pursuit {
    static let radius: Double = 41.8
    var restRadius: Double = Pursuit.radius
    var center = V.zero
    var cursor = V.zero
    var velocity = V.zero
    var travel = V.zero
    var yaw: Double = 0
    var turnRate: Double = 0
    var speed: Double = 0
    var screenSpeed: Double = 0
    var curb: Double = 0
    var pivoting = false

    private var target: Double = 0
    private var rotationGoal: Double = 0
    private var turnSpeed: Double = 0
    private var reverse: Double = 0
    private var swerve: Double = 0
    private var spinSign: Double = 0
    private var previous = V.zero
    private var lag = V.zero
    private var drag = V.zero
    private var chaseVel = V.zero
    private var inertia = V.zero
    private var spring: Double = 0
    private var torque: Double = 0
    private var brakeDip: Double = 0
    private var prevTravelSpeed: Double = 0
    private var recent = [V](repeating: .zero, count: 24)
    private var times = [Double](repeating: 0, count: 24)
    private var count: Int = 0
    private var index: Int = 0
    private var backing = false

    @inline(__always) private static func sign(_ x: Double) -> Double {
        return x > 0 ? 1 : (x < 0 ? -1 : 0)
    }

    static func forward(_ angle: Double) -> V { V(sin(angle), 0, cos(angle)) }
    static func right(_ angle: Double) -> V { V(cos(angle), 0, -sin(angle)) }
    static func visible(_ v: V) -> Double {
        sqrt(v.x * v.x + v.z * v.z * Axes.below * Axes.below)
    }

    // A quiet pointer can still be an entire screen ahead of us. Check the
    // ground-plane range (including depth) and the kitten's actual last step.
    // A near hover may deliberately hold the kitten off the pursuit radius.
    func settled(_ watching: Bool) -> Bool {
        let range = restRadius + 2
        return !pivoting && speed < 9 && travel.squared < 36 && abs(turnRate) < 0.25 &&
            (watching || (cursor - center).squared <= range * range)
    }

    func reset(_ point: V) {
        index = 0
        count = 0
        yaw = -Double.pi / 4
        target = -Double.pi / 4
        restRadius = Pursuit.radius
        center = point - Pursuit.forward(yaw) * Pursuit.radius
        cursor = point
        previous = point
        turnRate = 0; speed = 0; screenSpeed = 0; curb = 0
        reverse = 0; swerve = 0; spinSign = 0; spring = 0
        torque = 0; brakeDip = 0; prevTravelSpeed = 0
        velocity = .zero; travel = .zero; lag = .zero
        drag = .zero; inertia = .zero; chaseVel = .zero
        pivoting = false
        backing = false
    }

    func pivot(to: Double, rate: Double) {
        pivoting = true
        rotationGoal = to
        turnSpeed = rate
    }

    func restDirection(left: Double, right: Double, top: Double, bottom: Double) -> Double {
        let curGoal = cursor - Pursuit.forward(yaw) * Pursuit.radius
        let curMargin = min(curGoal.x - left, right - curGoal.x)
        let curVertical = min((curGoal.z - top) * Axes.below - 62, (bottom - curGoal.z) * Axes.below)
        // Keep a good three-quarter view. A cat settling with its back to us
        // takes a few more steps around the pointer before sitting down.
        if curMargin >= 20 && curVertical >= 0 && cos(yaw) >= 0.47 {
            return yaw
        }
        let prefer = yaw >= 0 ? 0.88 : -0.88
        var best = yaw
        var score = Double.infinity
        for i in -20...20 {
            let a = Double.pi * Double(i) * 0.05
            let goal = cursor - Pursuit.forward(a) * Pursuit.radius
            let margin = min(goal.x - left, right - goal.x)
            let vertical = min((goal.z - top) * Axes.below - 62, (bottom - goal.z) * Axes.below)
            let backPenalty = 5 * max(0, 0.47 - cos(a))
            var cost = abs(Ease.delta(a - yaw)) + 1.2 * abs(Ease.delta(a - prefer)) + backPenalty
            cost += 0.06 * max(0, 20 - margin) + (vertical < 0 ? 50 : 0)
            if cost < score {
                score = cost
                best = a
            }
        }
        return best
    }

    func observe(_ pointer: V, time: Double) {
        // Include stationary samples. Otherwise the first movement after a
        // pause looks like zero velocity for a whole frame.
        if count == 0 || time > times[index] {
            index = (index + 1) % recent.count
            times[index] = time
            recent[index] = pointer
            count = min(count + 1, recent.count)
        }
        cursor = pointer
        velocity = .zero
        if count > 1 {
            var a = index
            let start = time - 0.05
            var n = 1
            while n < count && times[a] > start {
                a = (a + recent.count - 1) % recent.count
                n += 1
            }
            var anchor = recent[a]
            if times[a] < start && a != index {
                let b = (a + 1) % recent.count
                let period = times[b] - times[a]
                anchor = period > 0.12 ? recent[b] : V.mix(anchor, recent[b], (start - times[a]) / max(0.001, period))
            }
            velocity = (cursor - anchor) * 20
        }
        screenSpeed = Pursuit.visible(velocity)
    }

    var chaseVelocity: V { chaseVel }

    func landAt(_ position: V, facing: Double, carryVel: V) {
        center = position
        yaw = facing
        target = facing
        turnRate = 0
        chaseVel = carryVel
        speed = carryVel.length
        let normal = Pursuit.forward(yaw)
        curb = speed * sqrt(normal.x * normal.x + 0.72 * 0.72 * normal.z * normal.z)
        pivoting = false
        backing = false
    }

    func follow(_ goal: V, lead: V, dt: Double, freeze: Bool, brake: Bool, fastReturn: Bool, maxSpeed: Double = 380.0) {
        let origin = center
        if !freeze {
            let steps = max(1, Int(ceil(dt / 0.006)))
            let h = dt / Double(steps)
            for n in 1...steps {
                let point = V.mix(previous, goal, Double(n) / Double(steps))
                var ray = point - center
                var distance = ray.length
                let pace = Pursuit.visible(lead)
                if reverse > 7 && pace > 110 && !brake && !pivoting { backing = true }
                if pace < 70 || brake || ray.dot(lead) > 0.3 * Pursuit.radius * lead.length { backing = false }
                var anticipation = lead * (0.045 + 0.060 * Ease.ramp(pace, 150, 420))
                if anticipation.squared > Pursuit.radius * Pursuit.radius * 2.56 {
                    anticipation = anticipation.unit(.Z) * (1.6 * Pursuit.radius)
                }
                let aim = ray + anticipation
                if pivoting {
                    let gap = Ease.delta(rotationGoal - target)
                    target += Ease.bound(gap, -turnSpeed * h, turnSpeed * h)
                } else if backing {
                    target = atan2(lead.x, lead.z)
                } else if !brake && aim.length > Pursuit.radius * (0.45 - 0.25 * Ease.ramp(pace, 150, 420)) {
                    target = atan2(aim.x, aim.z)
                }

                // Damped heading with a stable choice of side through a U-turn.
                let sprint = Ease.ramp(pace, 280, 850)
                var angle = Ease.delta(target - yaw)
                if abs(angle) > 2.6 && spinSign == 0 { spinSign = sin(yaw) > 0 ? -1 : 1 }
                if abs(angle) > 2.4 && spinSign != 0 && Pursuit.sign(angle) != spinSign {
                    angle += Ease.tau * spinSign
                } else {
                    spinSign = abs(angle) > 0.6 ? Pursuit.sign(angle) : 0
                }
                let kTurn = Ease.mix(441, 540, sprint)
                let dTurn = Ease.mix(42, 46, sprint)
                let maxTurn = Ease.mix(17, 22, sprint)
                turnRate = Ease.bound(turnRate + h * (kTurn * angle - dTurn * turnRate), -maxTurn, maxTurn)
                yaw = Ease.delta(yaw + h * turnRate)
                let rad = restRadius
                let front = Pursuit.forward(yaw)
                if pivoting {
                    let stepVec = ray - front * rad
                    center += stepVec * min(1, 700 * h / max(0.0001, stepVec.length))
                    chaseVel = .zero
                    continue
                }

                // Multi-tier autonomous physical locomotion tuned for a natural, readable desktop pet:
                //   - Walk / return to bed & furniture: calm unhurried 4-beat stroll (~115..140)
                //   - Trot: light springy trot (~200..225)
                //   - Run / chase / zoomies: smooth bounding gallop (~320..440) without teleport-blur speeds
                if distance > rad {
                    let outside = distance - rad
                    let speedCap = max(60.0, maxSpeed)
                    let far = Ease.ramp(outside, 94, 290)
                    let brisk = Ease.ramp(pace, 185, 475) * Ease.ramp(outside, 22, 95)
                    let runBlend = fastReturn ? 1 : max(far, brisk)
                    let alongRay = Ease.bound(lead.dot(ray) / distance, 0, speedCap)
                    let walkCap = min(min(170.0, speedCap), alongRay + outside * 6.5)
                    let runCap = min(speedCap, Ease.mix(220.0, speedCap, Ease.ramp(outside, 90, 420)))
                    var desiredSpeed = Ease.mix(walkCap, runCap, runBlend)
                    if runBlend > 0.12 { desiredSpeed = min(speedCap, desiredSpeed + pace * 0.10 * runBlend) }
                    desiredSpeed = min(speedCap, desiredSpeed)
                    let desiredVel = ray * (desiredSpeed / max(0.0001, distance))
                    let accelRate = fastReturn ? 16.0 : Ease.mix(9.0, 13.5, runBlend)
                    chaseVel = V.mix(chaseVel, desiredVel, Ease.follow(accelRate, h))
                    let closing = chaseVel.dot(ray) / distance
                    let limit = outside * 11.5 + alongRay
                    if closing > limit { chaseVel -= ray * ((closing - limit) / distance) }
                    center += chaseVel * h
                    ray = point - center
                    distance = ray.length
                } else {
                    chaseVel = V.mix(chaseVel, .zero, Ease.follow(26, h))
                    center += chaseVel * (h * Ease.ramp(pace, 20, 110))
                    ray = point - center
                    distance = ray.length
                }

                // When the cursor reverses over a shoulder, step sideways and
                // turn. Pushing the whole body backwards looks like skating.
                let alignment = distance < 0.45 * rad ? 1 : Ease.ramp(ray.dot(front) / max(0.001, distance), -0.1, 0.7)
                let error = ray - front * rad
                let along = lead.dot(front)
                let walkBack = Ease.ramp(pace, 4, 13) * Ease.ramp(pace, 125, 95)
                if error.squared > 0.000001 && distance <= rad + 12 {
                    let rest = 210 * alignment * (1 - 0.90 * Ease.ramp(pace, 260, 700)) * (backing ? 0.15 : 1) * Ease.ramp(distance, rad + 12, rad)
                    let limit = rest * h / max(0.0001, Pursuit.visible(error))
                    let weight = 1 - 0.85 * walkBack * Ease.ramp(-along, 4, 25)
                    center += error * (weight * min(Ease.follow(1 / 0.06, h), limit))
                }
                if along < -4 && distance <= rad + 14 {
                    reverse = min(60, reverse - along * h * Pursuit.visible(front))
                    let right = Pursuit.right(yaw)
                    let side = lead.dot(right)
                    if reverse < 10 && abs(side) > 0.3 * lead.length {
                        swerve = Pursuit.sign(side)
                    } else if swerve == 0 {
                        swerve = front.x > 0 ? 1 : -1
                    }
                    center += right * (swerve * h * min(430, -5.5 * along * walkBack))
                } else {
                    reverse = max(0, reverse - h * (40 + max(0, along)))
                    if reverse == 0 { swerve = 0 }
                }
            }
        } else {
            turnRate *= exp(-dt * 20)
            chaseVel = .zero
        }
        if pivoting && abs(Ease.delta(yaw - rotationGoal)) < 0.03 {
            pivoting = false
            target = yaw
        }
        previous = goal
        travel = (center - origin) / max(0.001, dt)
        let tangent = Pursuit.right(yaw)
        let normal = Pursuit.forward(yaw)
        let v = travel.dot(normal)
        let sideway = 0.45 * travel.dot(tangent)
        speed = Ease.mix(speed, sqrt(v * v + sideway * sideway), Ease.follow(1 / 0.045, dt))
        curb = speed * sqrt(normal.x * normal.x + 0.72 * 0.72 * normal.z * normal.z)
    }

    func sway(_ pose: inout Posture, dt: Double, influence: Double) {
        // Secondary motion rides on acceleration, head-first turn wave, brake dip,
        // and the tail dragging as a counterbalance rudder behind the shoulders.
        let n = max(2, Int(ceil(dt / 0.010)))
        let h = dt / Double(n)
        for _ in 0..<n {
            lag = V.mix(lag, travel, Ease.follow(1 / 0.03, h))
            inertia += ((lag - drag) * 300 - inertia * 17) * h
            drag += inertia * h
            torque += ((turnRate * 0.075 - spring) * 210 - torque * 18) * h
            spring += torque * h
        }
        let curSpd = travel.length
        let decel = (prevTravelSpeed - curSpd) / max(0.01, dt)
        prevTravelSpeed = curSpd
        let wantBrake = (decel > 260 && curSpd > 85) ? Ease.ramp(decel, 260, 900) * Ease.ramp(curSpd, 85, 340) : 0
        brakeDip = Ease.mix(brakeDip, wantBrake, Ease.follow(wantBrake > brakeDip ? 14 : 6.5, dt))

        let recoil = drag - lag
        let lean = Ease.bound(recoil.dot(Pursuit.forward(yaw)) * 0.02, -6, 6) * influence
        let bank = Ease.bound(recoil.dot(Pursuit.right(yaw)) * 0.016, -4, 4) * influence
        // Wave-turn propagation: head leads into the turn, chest follows, hips trail, tail counterbalances.
        let headingGap = Ease.delta(target - yaw)
        let turnLead = Ease.bound(headingGap * 0.48 + turnRate * 0.040, -0.58, 0.58) * influence * Ease.ramp(abs(turnRate) + abs(headingGap) * 2, 0.25, 1.8)
        pose.hips += V(0.3 * bank - 1.2 * turnLead, -1.8 * brakeDip * influence, 0.4 * lean)
        pose.chest += V(0.6 * bank + 1.8 * turnLead, -0.15 * abs(lean) - 3.8 * brakeDip * influence, 0.8 * lean)
        pose.head += V(1.1 * bank + 3.6 * turnLead, -0.3 * abs(lean) - 1.5 * brakeDip * influence, 1.35 * lean + 2.0 * brakeDip * influence)
        pose.hipTilt += 0.09 * turnLead
        pose.chestTilt -= 0.13 * turnLead
        pose.look += V(turnLead, 0.022 * lean + 0.06 * brakeDip * influence, -0.02 * bank - 0.14 * turnLead)
        pose.earL += 0.02 * max(0, -lean) + 0.22 * brakeDip * influence
        pose.earR += 0.02 * max(0, -lean) + 0.22 * brakeDip * influence
        if brakeDip > 0.02 && influence > 0.5 {
            let brace = 4.2 * brakeDip * influence
            pose.fl.z += brace
            pose.fr.z += brace
        }
        let w = Ease.bound(spring, -0.75, 0.75) * influence
        pose.tailSide -= 0.95 * w
        pose.hook -= 1.75 * w
        pose.bend += Ease.bound(0.05 * lean, -0.3, 0.3)
    }
}
