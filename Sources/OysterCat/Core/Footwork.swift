import Foundation

// Keep load-bearing paws in world coordinates. Free the pair that needs to
// move most and use a shorter, lower step when the cat is merely settling.
final class Footwork {
    private struct Foot {
        var home = V.zero
        var from = V.zero
        var to = V.zero
        var clock: Double = 0
        var duration: Double = 0
        var height: Double = 0
        var planted = false
        var stepping = false
    }

    private var legs = [Foot](repeating: Foot(), count: 4)
    private var strain = [Double](repeating: 0, count: 4)
    private var preferred = [V](repeating: .zero, count: 4)

    func reset() {
        for i in 0..<legs.count {
            legs[i] = Foot()
        }
    }

    func alignStride(fast: Bool, old: Posture) -> Double {
        var best = Double.infinity
        var phase = 0.0
        // Match support contacts, not the previous wall-clock time. A walk can
        // turn into a run with either of the front paws leading.
        for sample in 0..<24 {
            let t = Double(sample) / 24.0
            var score = 0.0
            for j in 0..<4 {
                var curl = 0.0
                let d = Moves.step(fast, t, j, fast ? 100 : 40, &curl) - old.foot(j)
                score += d.z * d.z + 2 * d.y * d.y
            }
            if score < best {
                phase = t
                best = score
            }
        }
        return phase
    }

    func plant(
        _ p: inout Posture,
        path: Pursuit,
        dt: Double,
        swat: Int,
        stationary: Bool,
        lifted: Bool,
        carry: Double
    ) {
        let forward = Pursuit.forward(path.yaw + p.yaw)
        let side = Pursuit.right(path.yaw + p.yaw)
        let origin = path.center + p.offset
        var active = 0
        let pace = path.travel.length + 20 * abs(path.turnRate)
        let duration = Ease.bound(0.17 - pace * 0.0002, 0.09, 0.17)
        let quiet = path.speed < 14 && abs(path.turnRate) < 0.6

        for i in 0..<4 {
            var foot = p.foot(i)
            preferred[i] = origin + side * foot.x + forward * foot.z
            let reaching = i < 2 && (carry > 0.02 || swat == 3 || swat == i + 1)
            var leg = legs[i]
            if lifted || foot.y > 0.9 || reaching {
                leg.planted = false
                leg.stepping = false
                leg.home = preferred[i]
                leg.height = 0
                strain[i] = -1
            } else if leg.stepping {
                leg.clock += dt
                let u = Ease.limit(leg.clock / leg.duration)
                leg.to = V.mix(leg.to, preferred[i] + path.travel * (duration * 0.53), Ease.ramp(u, 0.73, 0.33))
                leg.home = V.mix(leg.from, leg.to, Ease.smooth(u))
                foot.y += leg.height * sin(u * Double.pi)
                p.put(i, foot)
                leg.stepping = u < 1
                leg.planted = !leg.stepping
                if leg.stepping { active += 1 }
                strain[i] = -1
            } else {
                if !leg.planted {
                    leg.home = preferred[i]
                    leg.planted = true
                }
                strain[i] = (leg.home - preferred[i]).length
            }
            legs[i] = leg
        }

        for _ in 0..<4 {
            var index = -1
            var worst = 0.0
            for j in 0..<4 {
                if strain[j] > worst {
                    index = j
                    worst = strain[j]
                }
            }
            if index < 0 { break }
            strain[index] = -1
            let large = worst > 17
            if large || (active < 2 && !legs[index ^ 1].stepping && worst > (quiet && stationary ? 2.2 : 9)) {
                var f = legs[index]
                f.stepping = true
                f.clock = 0
                f.duration = duration * (large ? 0.75 : 1)
                f.from = f.home
                f.to = preferred[index]
                f.height = Ease.bound(3 + worst * 0.35, 4, 9)
                legs[index] = f
                active += 1
            }
        }

        for i in 0..<4 {
            var delta = legs[i].home - preferred[i]
            let size = delta.length
            if size > 16 { delta = delta * (16 / size) }
            var foot = p.foot(i)
            foot.x += delta.dot(side)
            foot.z += delta.dot(forward)
            p.put(i, foot)
        }
    }
}

// A stroke must reverse direction, cover ground and stay within a corridor.
// Count full strokes rather than events so sensitivity is independent of FPS.
final class ShakeDetector {
    private var start = V.zero
    private var last = V.zero
    private var axis = V.zero
    private var since: Double = 0
    private var changed: Double = 0
    private var total: Double = 0
    private var previousLength: Double = 0
    private var blocked: Double = 0
    private var hard: Int = 0

    private(set) var count: Int = 0
    private(set) var middle: V = .zero
    private(set) var width: Double = 0

    func clear(_ v: V, _ t: Double, lockout: Double = 0) {
        start = v
        last = v
        middle = v
        axis = .zero
        count = 0
        hard = 0
        previousLength = 0
        total = 0
        since = t
        changed = t
        blocked = t + lockout
    }

    func push(_ v: V, _ t: Double) -> Int {
        if t < blocked {
            start = v
            last = v
            since = t
            changed = t
            return 0
        }
        if t - changed > 0.35 {
            clear(v, t)
            return 0
        }
        let delta = v - last
        if delta.squared < 12 { return 0 }
        changed = t
        let stroke = last - start
        if axis.squared < 0.5 { axis = delta.unit(.X) }
        let len = stroke.length
        if delta.dot(axis) < -1.5 && len >= 7 {
            let duration = max(0.01, t - since)
            let speed = len / duration
            let aligned = delta.unit(axis).dot(stroke.unit(axis)) < -0.72
            if !aligned || duration > 0.36 || speed < 40 || len > 320 {
                clear(last, t)
            } else {
                if count >= 2 && previousLength > 0 && (len > previousLength * 1.55 || len < previousLength * 0.33) {
                    count = 0
                    hard = 0
                    total = 0
                }
                middle = (last + start) * 0.5
                width = len
                count += 1
                total += duration
                hard = (len >= 55 && speed > 1100) ? hard + 1 : 0
                previousLength = len
                start = last
                since = t
            }
            axis = delta.unit(.X)
            last = v
            if hard >= 4 { return 2 }
            if count >= 3 && total >= 0.45 && speed <= 1100 && len <= 200 { return 1 }
            return 0
        }
        if stroke.length > 7 && abs(stroke.dot(axis)) / stroke.length < 0.69 {
            clear(v, t)
        }
        last = v
        return 0
    }
}
