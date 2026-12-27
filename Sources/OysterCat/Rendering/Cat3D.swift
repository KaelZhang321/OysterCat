import Foundation
import CoreGraphics

// Joint targets, inverse kinematics and a continuous, rotating 3D silhouette.
// All dimensions are in model units. Projected joints carry depth as well as xy.
final class Cat {
    // Part IDs (match Cat.cs 1:1)
    static let trunkPart = 1
    static let skullPart = 2
    static let earPart = 3
    static let legPart = 4
    static let tipPart = 8
    static let yarnPart = 14
    static let tailPart = 16
    static let segments = 26

    // Coat IDs (match Fur.cs 1:1)
    static let siamese = 6
    static let cow = 7
    static let ragdoll = 8
    static let blue = 9
    static let golden = 10
    static let silver = 11
    static let cyberEgyptian = 12

    // Model-space canvas dimensions (match Surface.cs 1:1)
    static let modelWidth = 210
    static let modelHeight = 198
    static let x0 = 105
    static let y0 = 139

    // Skeletal state (Cat.cs)
    var paws = [V](repeating: .zero, count: 4)
    var knees = [V](repeating: .zero, count: 4)
    var tail = [V](repeating: .zero, count: segments + 1)
    var mounts = [V](repeating: .zero, count: 4)
    var pawCenters = [V](repeating: .zero, count: 4)
    var pawAxes = [Axes](repeating: Axes(), count: 4)

    var center = V.zero
    var hips = V.zero
    var chest = V.zero
    var head = V.zero
    var spine = V.zero
    var forward = V.zero
    var across = V.zero
    var back = V.zero
    var yarnPos = V.zero

    var length: Double = 1
    var stand: Double = 0
    var squish: Double = 1
    var wide: Double = 1
    var headSize: Double = 1
    var beat: Double = 0
    var yarnRadius: Double = 0

    var body = Axes()
    var face = Axes()
    var p = Posture()
    var coat: Int = 0
    var customSkin: CustomSkinSpec? = nil

    // Fur palette & per-frame invariants (Fur.cs)
    var fur: UInt32 = 0
    var stripe: UInt32 = 0
    var seam: UInt32 = 0
    var iris: UInt32 = 0
    var lid: UInt32 = 0
    var border: UInt32 = 0
    var pupil: UInt32 = 0
    var muzzle: UInt32 = 0
    var peach: UInt32 = 0
    var apricot: UInt32 = 0
    var shadeLo: UInt32 = 0
    var shadeHi: UInt32 = 0
    var earAccent: UInt32 = 0
    var pawAccent: UInt32 = 0
    var activePattern: String = ""
    var isCyberCoat: Bool = false

    var leftEye = V.zero
    var rightEye = V.zero
    var brow = V.zero
    var bodyFwd = V.zero
    var bodyAcr = V.zero

    var eyeSize: Double = 0
    var invLen: Double = 1
    var invHead: Double = 1
    var velvetHiK: Double = 0
    var velvetLoK: Double = 0

    var eyeOpen: Double = 0
    var eyeRSq: Double = 0
    var invEyeR: Double = 1
    var pupilRSq: Double = 0
    var uNarrowSq: Double = 1
    var glintSq: Double = 0
    var glint2Sq: Double = 0
    var irisX: Double = 0
    var irisY: Double = 0

    var yarnCa: Double = 1
    var yarnSa: Double = 0
    var invYarnR: Double = 1

    var tailBase = [UInt32](repeating: 0, count: segments + 1)
    var legSole = [Double](repeating: 0, count: 4)

    // Volumetric rasterizer buffers (Surface.cs)
    let w: Int
    let h: Int
    let samples: Int
    let radius: Int
    let softD: Int
    let depth: UnsafeMutablePointer<Float>
    let parts: UnsafeMutablePointer<UInt8>
    let pixels: UnsafeMutablePointer<UInt32>
    let integral: UnsafeMutablePointer<Int32>
    let rim: [Int]

    var xMin: Int = 0
    var xMax: Int = 0
    var yMin: Int = 0
    var yMax: Int = 0
    var dirtyX0: Int = 0
    var dirtyX1: Int = -1
    var dirtyY0: Int = 0
    var dirtyY1: Int = -1

    var grip: V { (paws[0] + paws[1]) * 0.5 }

    init(density: Int) {
        let s = max(1, density)
        self.samples = s
        let w = Self.modelWidth * s
        let h = Self.modelHeight * s
        self.w = w
        self.h = h
        let count = w * h

        self.depth = UnsafeMutablePointer<Float>.allocate(capacity: count)
        self.depth.initialize(repeating: 0, count: count)

        self.parts = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
        self.parts.initialize(repeating: 0, count: count)

        self.pixels = UnsafeMutablePointer<UInt32>.allocate(capacity: count)
        self.pixels.initialize(repeating: 0, count: count)

        self.integral = UnsafeMutablePointer<Int32>.allocate(capacity: count)
        self.integral.initialize(repeating: 0, count: count)

        let rad = Int((3.15 * Double(s)).rounded(.toNearestOrEven))
        self.radius = rad
        self.softD = Int((2.05 * Double(s)).rounded(.toNearestOrEven))

        var rimArr = [Int](repeating: 0, count: rad + 1)
        for i in 0...rad {
            rimArr[i] = Int(sqrt(Double(rad * rad - i * i)).rounded(.toNearestOrEven))
        }
        self.rim = rimArr

        self.dirtyX0 = 0
        self.dirtyX1 = -1
        self.dirtyY0 = 0
        self.dirtyY1 = -1
    }

    deinit {
        depth.deallocate()
        parts.deallocate()
        pixels.deallocate()
        integral.deallocate()
    }

    @inline(__always)
    func place(_ q: V) -> V {
        return center + body.project(q.x * wide, (q.y - p.pivot) * squish, q.z * wide)
    }

    func solve() {
        squish = Ease.bound(p.scale, 0.68, 1.32)
        wide = 1.0 / sqrt(squish)
        body = Axes.camera.turn(p.yaw, p.pitch, p.roll)
        center = Axes.camera.transform(p.offset + V.Y * p.pivot)
        hips = place(p.hips)
        chest = place(p.chest)

        let rolled = Ease.ramp(abs(p.roll), 0.45, 1.45)
        let floorMin = 8.0 + 5.4 * rolled
        let lift = max(0.0, floorMin + p.offset.y - min(hips.dot(Axes.camera.up), chest.dot(Axes.camera.up)))
        center += Axes.camera.up * lift
        hips += Axes.camera.up * lift
        chest += Axes.camera.up * lift

        let d = p.chest - p.hips
        length = max(1.0, d.length)
        forward = d.unit(V.Z)
        stand = Ease.ramp(forward.y, 0.08, 0.84)
        let flat = V(d.x, 0, max(d.z, 10.0 + 5.0 * stand)).unit(V.Z)
        across = V.Y.cross(flat)
        back = forward.cross(across).unit(V.Y)

        // Keep the upturned belly softly rounded instead of curving downward into a dent.
        let arch = Ease.mix(Ease.bound(1.2 + 0.13 * (29.0 - length), -0.8, 3.2), -2.6, rolled)
        spine = V.mix(p.hips, p.chest, 0.5) + back * arch
        face = body.turn(p.look.x, p.look.y, p.look.z)
        headSize = 1.066 + 0.012 * p.spark

        // Leave a little neck above the shoulders, including at the top
        // of a stride. The floor guard below takes care of tucked poses.
        head = place(p.headCenter)

        // The chin can brush the floor, but should never fold through it.
        let y = head.dot(Axes.camera.up) - p.offset.y
        let radii = Posture.skullRadii
        let right = face.side.dot(Axes.camera.up) * radii.x
        let nose = face.nose.dot(Axes.camera.up) * radii.z
        let browY = face.up.dot(Axes.camera.up) * radii.y
        let bottom = sqrt(right * right + nose * nose + browY * browY) * headSize
        if y < bottom {
            let rise = Axes.camera.up * (bottom - y)
            head += rise
            // During a roll the entire tucked pose goes over the crown.
            // Moving only the skull would push it through the folded paws.
            let carry = rise * p.tuck
            center += carry
            hips += carry
            chest += carry
        }
        for i in 0..<4 {
            solveLeg(i, flat)
        }
        solveTail(flat)
    }

    func solveLeg(_ i: Int, _ flat: V) {
        let front = i < 2
        let sign: Double = (i % 2 == 0) ? 1.0 : -1.0
        let twist = front ? p.chestTilt : p.hipTilt
        let width = sign * (front ? 8.6 : 9.2 + 2.0 * stand)
        let drop = front ? 5.0 + stand : 5.0 - 4.0 * stand
        let joint = (front ? p.chest : p.hips)
            + flat * (front ? 1.0 + 9.5 * stand : 2.5 * stand)
            + across * (width * cos(twist) + drop * sin(twist))
            + V.Y * (width * sin(twist) - drop * cos(twist))

        var target = p.foot(i) + V.Y * Posture.ankleHeight
        // A pitched landing or a sideways recovery can carry one ankle
        // below the ground. Bring it up before solving the knee.
        let tilted = p.pitch != 0 || p.roll != 0 || p.tuck > 0
        if tilted {
            let low = Posture.ankleHeight - place(target).dot(Axes.camera.up)
            if low > 0 {
                let rise = body.inverse(Axes.camera.up) * low
                target += V(rise.x / wide, rise.y / squish, rise.z / wide)
            }
        }

        let ray = target - joint
        let axis = ray.unit(V.Y * -1.0)
        let reach = ray.length
        let bone: Double = front ? 10.5 : 11.5

        // Keep the elbow on its anatomical side as the wrist changes direction.
        let horizontal = axis.dot(across)
        let bend = (flat * (front ? -1.0 : 1.0)
            + across * (sign * 0.29)
            + V.Y * ((front ? -1.0 : 1.0) * 0.75 * horizontal * horizontal))
            .reject(axis)
            .unit(across * sign)

        let ext = Ease.bound(reach / (bone * 1.97), 1.0, 1.8)
        let rad = bone * ext
        let flex = sqrt(max(0.01, rad * rad - 0.25 * reach * reach))

        mounts[i] = place(joint)
        var elbow = (joint + target) * 0.5 + bend * flex

        let wrist: Double = (i == 0) ? p.wristL : ((i == 1) ? p.wristR : 0.0)
        if wrist > 0 {
            // The elbow swings first and stays below the rounded wrist.
            let hinge = V.mix(joint, target, 0.54) + across * (sign * 5.0) - V.Y * 5.0 + flat * 2.0
            elbow = V.mix(elbow, hinge, wrist)
        }
        if front && sign * p.groom > 0 {
            // Turn the elbow out below the cheek. The inside bend used for a
            // walking leg would cut diagonally through the head on the wipe.
            let up = Ease.ramp(target.y, 43.0, 57.0)
            let outside = V.mix(joint, target, 0.52)
                + across * (sign * (5.0 + 4.0 * up))
                + flat * (5.8 + 3.9 * up)
                - V.Y * 9.7
            elbow = V.mix(elbow, outside, sign * p.groom)
        }
        if p.tuck > 0 {
            // Fold alongside the ribs. Opposing running bends would cross
            // the forelegs and hind legs when the body curls into a ball.
            let folded = V.mix(joint, target, 0.48)
                + across * (sign * (front ? 6.0 : 4.8))
                + flat * (front ? -3.0 : 0.8)
            elbow = V.mix(elbow, folded, p.tuck)
        }

        knees[i] = place(elbow)
        paws[i] = place(target)
        solvePaw(i)

        if tilted {
            let up = pawAxes[i].inverse(Axes.camera.up)
            let r = Posture.pawRadii
            let sole = V(up.x * r.x, up.y * r.y, up.z * r.z).length
            let lift = sole - 0.35 - pawCenters[i].dot(Axes.camera.up)
            if lift > 0 {
                paws[i] += Axes.camera.up * lift
                pawCenters[i] += Axes.camera.up * lift
            }
        }
    }

    func solveTail(_ flat: V) {
        // Parallel-transport a small local frame along the tail. This lets the
        // tip curl independently while the root is carried along by the hips.
        let heading = p.tailSide
        let rise = p.tailRise
        let course = across * sin(heading) - flat * cos(heading)
        var right = across * cos(heading) + flat * sin(heading)
        var aim = course * cos(rise) + V.Y * sin(rise)
        var up = V.Y * cos(rise) - course * sin(rise)

        let root = p.hips - flat * (3.0 + 7.0 * stand) - forward * (9.0 + stand) + back * (3.0 * (1.0 - stand))
        var point = place(root)
        let floorY = 4.55 + p.offset.y
        let altitude = point.dot(Axes.camera.up)
        let floorWeight = p.ground * (1.0 - p.tuck)
        point += Axes.camera.up * (floorWeight * max(0.0, floorY - altitude))
        tail[0] = point

        let segCount = Double(Self.segments)
        let step = 52.0 / segCount
        var flatMotion = body.transform(aim).reject(Axes.camera.up).unit(body.nose * -1.0)

        for j in 1...Self.segments {
            let u = (Double(j) - 0.5) / segCount
            let upRate = p.bend / segCount
            let turn = (p.hook + 3.5 * p.ripple * cos(p.wave - u * 3.6) + p.tiltTip * u * u * 3.0) / segCount
            var next = (aim + up * upRate + right * turn).unit(aim)
            var move = body.transform(V.mix(aim, next, 1.55).unit(aim))
            let v = move.dot(Axes.camera.up)
            let height = point.dot(Axes.camera.up)
            let minY = p.offset.y + 4.55 - 2.75 * pow(u, 0.9)

            if p.ground > 0 && height + v * step < minY {
                // Glide along the floor without shortening or kinking the tail.
                let dy = Ease.bound((minY - height) / step, -1.0, 1.0)
                var plane = move.reject(Axes.camera.up).unit(flatMotion)
                if plane.dot(flatMotion) < 0 { plane = flatMotion }
                move = V.mix(move, plane * sqrt(max(0.0, 1.0 - dy * dy)) + Axes.camera.up * dy, p.ground)
                next = body.inverse(move).unit(aim)
            }
            flatMotion = move.reject(Axes.camera.up).unit(flatMotion)

            // Wind the tail around the belly. Blend the continuous *paths*,
            // not the two very different angles at which they meet the
            // ground. A vertical tangent has no unique horizontal heading.
            point += move * step
            tail[j] = point
            if p.tuck > 0 {
                let arc = Double(j) / segCount
                let a = -2.01
                let end = a - 2.09 * arc
                let folded = tail[0] + body.transform(
                    flat * (sin(end) - sin(a)) + V.Y * (cos(end) - cos(a))
                ) * (52.0 / 2.09)
                var trail = tail[0] - body.transform(flat) * (arc * 49.0)
                let floorGap = minY - trail.dot(Axes.camera.up)
                trail += Axes.camera.up * (floorGap * Ease.ramp(arc, 0.0, 0.84))
                let uFold = Ease.limit(p.tuck + 0.14 * arc * sin(p.tuck * Double.pi))
                let outwards = V.mix(point, trail, Ease.ramp(uFold, 0.0, 0.57))
                var q = V.mix(outwards, folded, Ease.ramp(uFold, 0.39, 1.0))
                q += Axes.camera.up * max(0.0, minY - q.dot(Axes.camera.up))
                tail[j] = q
            }
            right = right.reject(next).unit(right)
            up = right.cross(next).unit(up)
            aim = next
        }
    }

    func drawSpine() {
        let width = Ease.bound(pow(29.0 / length, 0.25), 0.93, 1.13)
        let rolled = Ease.ramp(abs(p.roll), 0.45, 1.45)
        let ha = (14.75 + 4.2 * stand) * width
        let waist = (14.55 + 4.55 * stand + 2.0 * rolled) * width
        let shoulder = (14.65 + 1.75 * stand) * width
        let ctrl = place(spine * 2.0 - (p.hips + p.chest) * 0.5)

        for i in 0...14 {
            let t = Double(i) / 14.0
            let r = Ease.mix(Ease.mix(ha, waist, t), Ease.mix(waist, shoulder, t), t)
            round(V.quad(hips, ctrl, chest, t), r, Self.trunkPart)
        }
        let neck = V.mix(chest, head, 0.42) + body.transform(forward) * 3.0
        for i in 1..<9 {
            let t = Double(i) / 9.0
            round(V.quad(chest, neck, head, t), Ease.mix(shoulder, 11.0 + 1.6 * stand, sqrt(t)), Self.trunkPart)
        }
    }

    func drawLeg(_ i: Int) {
        let front = i < 2
        let anchor = front ? chest : hips
        let a = V.mix(mounts[i], anchor, 0.28)
        let b = paws[i]
        let midAB = V.mix(a, b, 0.5)
        let hinge = midAB + (knees[i] - midAB) * 1.62
        let thigh = front ? 11.5 + 0.7 * stand : 12.8 + 1.5 * stand
        let elbowR = front ? 7.55 : 8.55 + 1.0 * stand
        let steps = max(10, Int((b - a).length * 0.55))

        for j in 0...steps {
            let t = Double(j) / Double(steps)
            let r = Ease.mix(Ease.mix(thigh, elbowR, t), Ease.mix(elbowR, 5.1, t), t)
            // Fuse the shoulder/hip root socket directly into Trunk for organic plush continuity
            round(V.quad(a, hinge, b, t), r, t <= 0.16 ? Self.trunkPart : Self.legPart + i)
        }
        let rTip = Posture.pawRadii
        oval(pawCenters[i], pawAxes[i], rTip.x, rTip.y, rTip.z, Self.tipPart + i)
    }

    func solvePaw(_ i: Int) {
        let front = i < 2
        let b = paws[i]
        let path = (b - knees[i]).unit(body.nose)
        let ahead = body.transform(across.cross(V.Y))
        var dir = V.mix(ahead, (path + ahead * (front ? 0.92 : 0.0)).unit(ahead), Ease.ramp(p.foot(i).y, 4.0, 16.0) * 0.85)
        dir = V.mix(dir, body.up * -1.0 - body.nose * 0.25, p.curl(i) * 0.82).unit(ahead)

        // Camera y points down, reversing handedness. Preserve a consistent
        // local wrist frame as the toes rotate up past vertical.
        var x = dir.cross(body.up).unit(body.side)
        let wrist: Double = (i == 0) ? p.wristL : ((i == 1) ? p.wristR : 0.0)
        if wrist > 0 {
            let raised = body.project(i == 0 ? 0.32 : -0.32, 1.0, 0.08).unit(body.up)
            dir = V.mix(dir, raised, wrist).unit(raised)
            x = V.mix(x, body.side, wrist).reject(dir).unit(body.side)
        }
        let y = x.cross(dir).unit(body.up)
        let pawCenter = b + dir * (1.8 + 1.7 * wrist) - body.up * 0.2 + body.nose * (2.1 * wrist)
        let pawFrame = Axes(x, y, dir)
        pawCenters[i] = pawCenter
        pawAxes[i] = pawFrame
        legSole[i] = -pawFrame.up.z
    }

    func drawEars(_ sign: Int) {
        let s = Double(sign)
        let fold = (sign == 1) ? p.earL : p.earR
        let outwards = (sign == 1) ? p.spreadL : p.spreadR
        let size = headSize * 0.965
        for n in 0...20 {
            let u = Double(n) / 20.0
            let height = 19.65 - 27.8 * u
            let hinge = max(height, 0.0)
            let fan = 1.0 - pow(1.0 - u, 1.72)
            let rad = size * (1.16 + 8.6 * pow(fan, 0.86))
            let x = 12.25 - fan * 1.1 + hinge * sin(outwards)
            let y = 12.8 + height + hinge * (cos(outwards) * cos(fold) - 1.0)
            let z = -1.5 - hinge * sin(fold)
            let origin = head + face.project(x * s, y, z) * size
            oval(origin, face.turn(0.0, -fold, -outwards * s), rad, 1.4 + fan * 2.2, 1.45 + 8.55 * fan, Self.earPart)
        }
    }

    func build() {
        let segCount = Double(Self.segments)
        for i in 0...Self.segments {
            round(tail[i], 4.55 - 2.72 * pow(Double(i) / segCount, 0.9), Self.tailPart + i)
        }
        drawSpine()
        for leg in 0..<4 {
            drawLeg(leg)
        }

        let sit = Ease.ramp(p.hips.y, 18.0, 14.0) * Ease.ramp(abs(p.roll), 0.6, 0.15)
        if sit > 0 {
            // The haunches spread under the cat's weight. Join the planted
            // paws with a low belly, keeping each leg free as soon as it lifts.
            for i in 0..<4 {
                let press = sit * Ease.ramp(p.foot(i).y, 14.0, 1.0)
                if press < 0.04 { continue }
                if i + 1 < 4 {
                    for j in (i + 1)..<4 {
                        if p.foot(j).y > 4.0 { continue }
                        for k in 1...5 {
                            round(V.mix(paws[i], paws[j], Double(k) / 6.0) - V.Z * 9.0, 6.9 * press, Self.trunkPart)
                        }
                    }
                }
                if i < 2 && stand > 0.05 {
                    for k in 1...6 {
                        round(V.mix(paws[i], chest, Double(k) / 7.0) - V.Z * 8.0, press * stand * (7.0 + 0.79 * Double(k)), Self.trunkPart)
                    }
                }
            }
        }

        let skull = Posture.skullRadii * headSize
        oval(head, face, skull.x, skull.y, skull.z, Self.skullPart)
        drawEars(-1)
        drawEars(1)

        yarnRadius = 0
        if p.stretch > 0.06 {
            yarnRadius = 10.2 * Ease.ramp(p.stretch, 0.06, 0.42)
            yarnPos = place(V(0, yarnRadius + 0.2, 43.2))
            let floorLift = yarnRadius - yarnPos.dot(Axes.camera.up) + p.offset.y
            if floorLift > 0 {
                yarnPos += Axes.camera.up * floorLift
            }
            invYarnR = 1.0 / max(1.0, yarnRadius)
            ball(yarnPos, Float(yarnRadius), Self.yarnPart)
        }
    }

    // Draws into a pre-transformed top-left-origin CGContext (matches C# Cat.Draw(g, id, pose, clock)).
    func draw(_ g: CGContext, _ id: Int, _ pose: Posture, _ clock: Double) {
        p = pose
        coat = id
        beat = clock
        clear()
        solve()
        palette()
        build()
        shadow(g)
        paint(g)
        accents(g)
    }

    // Convenience overload translating/scaling the CGContext before drawing (for StudioWindow stage).
    func draw(context g: CGContext, drawX: Float, drawY: Float, unit: Float, coat id: Int, posture pose: Posture, time clock: Double) {
        g.saveGState()
        g.translateBy(x: CGFloat(drawX), y: CGFloat(drawY))
        g.scaleBy(x: CGFloat(unit), y: CGFloat(unit))
        draw(g, id, pose, clock)
        g.restoreGState()
    }

    // Project both ellipsoids onto a separating axis using the solved wrist
    // orientation, so a hidden paw cannot pass the test just by being occluded.
    private static func extent(_ radii: V, _ axis: V) -> Double {
        return V(radii.x * axis.x, radii.y * axis.y, radii.z * axis.z).length
    }

    func pawsClear(_ pose: Posture, checkChest: Bool) -> Bool {
        p = pose
        solve()
        let skull = Posture.skullRadii * headSize
        for i in 0..<2 {
            let d = face.inverse(pawCenters[i] - head)
            let n = V(
                d.x / (skull.x * skull.x),
                d.y / (skull.y * skull.y),
                d.z / (skull.z * skull.z)
            ).unit(V.Z)
            let pad = Self.extent(Posture.pawRadii, pawAxes[i].inverse(face.transform(n)))
            if d.dot(n) < Self.extent(skull, n) + pad { return false }
            if !checkChest { continue }
            let delta = pawCenters[i] - chest
            let shoulder = (14.65 + 1.75 * stand) * Ease.bound(pow(29.0 / length, 0.25), 0.93, 1.13)
            if delta.length < shoulder + Self.extent(Posture.pawRadii, pawAxes[i].inverse(delta.unit(V.Z))) {
                return false
            }
        }
        return true
    }
}
