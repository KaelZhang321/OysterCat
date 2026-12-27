import Foundation

// Model space: x points to the cat's left, y up, z towards the nose.
// After projection z is depth, increasing towards the viewer.
struct V: Equatable {
    var x: Double
    var y: Double
    var z: Double

    init(_ x: Double = 0, _ y: Double = 0, _ z: Double = 0) {
        self.x = x; self.y = y; self.z = z
    }

    static let zero = V(0, 0, 0)
    static let X = V(1, 0, 0)
    static let Y = V(0, 1, 0)
    static let Z = V(0, 0, 1)

    static func + (a: V, b: V) -> V { V(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: V, b: V) -> V { V(a.x - b.x, a.y - b.y, a.z - b.z) }
    static prefix func - (a: V) -> V { V(-a.x, -a.y, -a.z) }
    static func * (a: V, t: Double) -> V { V(a.x * t, a.y * t, a.z * t) }
    static func * (t: Double, a: V) -> V { V(a.x * t, a.y * t, a.z * t) }
    static func / (a: V, t: Double) -> V { a * (1.0 / t) }
    static func += (a: inout V, b: V) { a = a + b }
    static func -= (a: inout V, b: V) { a = a - b }

    var squared: Double { x * x + y * y + z * z }
    var length: Double { sqrt(squared) }

    func unit(_ fallback: V) -> V {
        let d = length
        return d < 1e-7 ? fallback : self / d
    }

    func dot(_ other: V) -> Double { x * other.x + y * other.y + z * other.z }
    func cross(_ b: V) -> V { V(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    func reject(_ normal: V) -> V { self - normal * dot(normal) }

    static func mix(_ a: V, _ b: V, _ t: Double) -> V { a + (b - a) * t }
    static func quad(_ a: V, _ b: V, _ c: V, _ t: Double) -> V { mix(mix(a, b, t), mix(b, c, t), t) }
}

// Three axes sent through one orthographic camera. Camera-space y grows down.
struct Axes {
    var side: V
    var up: V
    var nose: V

    static let below: Double = 0.374606593415912
    static let across: Double = 0.927183854566787
    static let camera = Axes(V.X, V(0, -across, below), V(0, below, across))

    init(_ x: V = V.X, _ y: V = V.Y, _ z: V = V.Z) {
        self.side = x; self.up = y; self.nose = z
    }

    func transform(_ p: V) -> V { side * p.x + up * p.y + nose * p.z }
    func project(_ x: Double, _ y: Double, _ z: Double) -> V { side * x + up * y + nose * z }
    func inverse(_ p: V) -> V { V(p.dot(side), p.dot(up), p.dot(nose)) }

    func turn(_ yaw: Double, _ nod: Double, _ tilt: Double) -> Axes {
        let dir = side * sin(yaw) + nose * cos(yaw)
        let ac = side * cos(yaw) - nose * sin(yaw)
        let normal = up * cos(nod) + dir * sin(nod)
        return Axes(
            ac * cos(tilt) + normal * sin(tilt),
            normal * cos(tilt) - ac * sin(tilt),
            dir * cos(nod) - up * sin(nod)
        )
    }
}

enum Ease {
    static let tau: Double = Double.pi * 2.0

    @inline(__always) static func bound(_ x: Double, _ lo: Double, _ hi: Double) -> Double {
        return max(lo, min(x, hi))
    }
    @inline(__always) static func limit(_ x: Double) -> Double {
        return x < 0 ? 0 : (x > 1 ? 1 : x)
    }
    @inline(__always) static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double {
        return a + (b - a) * t
    }
    @inline(__always) static func smooth(_ t: Double) -> Double {
        let s = limit(t)
        return s * s * (3.0 - 2.0 * s)
    }
    @inline(__always) static func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double {
        return smooth((t - a) / (b - a))
    }
    @inline(__always) static func window(_ t: Double, _ start: Double, _ hi: Double, _ endHi: Double, _ end: Double) -> Double {
        return ramp(t, start, hi) * ramp(t, end, endHi)
    }
    @inline(__always) static func fraction(_ t: Double) -> Double {
        return t - floor(t)
    }
    @inline(__always) static func delta(_ t: Double) -> Double {
        return remainder(t, tau)
    }
    @inline(__always) static func follow(_ rate: Double, _ dt: Double) -> Double {
        return 1.0 - exp(-rate * dt)
    }
    @inline(__always) static func osc(_ turns: Double) -> Double {
        return sin(turns * tau)
    }
    @inline(__always) static func pulse(_ t: Double, _ middle: Double, _ radius: Double) -> Double {
        return smooth(1.0 - abs(t - middle) / radius)
    }
}

// A target pose, independent of the drawing scale and of the desktop window.
struct Posture {
    static let skullRadii = V(20.8, 16.0, 17.2)
    static let pawRadii = V(5.2, 4.5, 7.0) * 1.055
    static let ankleHeight: Double = 4.6

    var headCenter: V { V.mix(chest, head, 0.93) }

    var offset = V.zero
    var hips = V.zero
    var chest = V.zero
    var head = V.zero

    var yaw: Double = 0
    var pitch: Double = 0
    var roll: Double = 0
    var pivot: Double = 0
    var scale: Double = 0
    var hipTilt: Double = 0
    var chestTilt: Double = 0

    var look = V.zero // turn, nod, tilt
    var fl = V.zero
    var fr = V.zero
    var bl = V.zero
    var br = V.zero

    var curlFL: Double = 0
    var curlFR: Double = 0
    var curlBL: Double = 0
    var curlBR: Double = 0

    var wristL: Double = 0
    var wristR: Double = 0
    var groom: Double = 0

    var earL: Double = 0
    var earR: Double = 0
    var spreadL: Double = 0
    var spreadR: Double = 0

    var tailRise: Double = 0
    var tailSide: Double = 0
    var bend: Double = 0
    var hook: Double = 0
    var ripple: Double = 0
    var wave: Double = 0
    var ground: Double = 0
    var tuck: Double = 0

    var open: Double = 0
    var gazeX: Double = 0
    var gazeY: Double = 0
    var happy: Double = 0
    var dizzy: Double = 0
    var mouth: Double = 0

    var snooze: Double = 0
    var hearts: Double = 0
    var stars: Double = 0
    var slapL: Double = 0
    var slapR: Double = 0
    var call: Double = 0
    var spinner: Double = 0
    var phase: Double = 0

    var smile: Double = 0
    var blush: Double = 0
    var spark: Double = 0
    var stretch: Double = 0
    var tiltTip: Double = 0
    var pupil: Double = 0

    func foot(_ i: Int) -> V {
        switch i {
        case 0: return fl
        case 1: return fr
        case 2: return bl
        default: return br
        }
    }

    func curl(_ i: Int) -> Double {
        switch i {
        case 0: return curlFL
        case 1: return curlFR
        case 2: return curlBL
        default: return curlBR
        }
    }

    mutating func put(_ i: Int, _ point: V) {
        switch i {
        case 0: fl = point
        case 1: fr = point
        case 2: bl = point
        default: br = point
        }
    }

    mutating func ears(_ fold: Double, _ splay: Double) {
        earL = fold; earR = fold; spreadL = splay; spreadR = splay
    }

    mutating func tail(_ rise: Double, _ angle: Double, _ curl: Double, _ arc: Double) {
        tailRise = rise; tailSide = angle; bend = curl; hook = arc
    }

    static func stand() -> Posture {
        var p = Posture()
        p.hips = V(0, 28, -16.5)
        p.chest = V(0, 29.5, 14)
        p.head = V(0, 53, 23)
        p.fl = V(10, 0, 17)
        p.fr = V(-10, 0, 17)
        p.bl = V(10, 0, -17)
        p.br = V(-10, 0, -17)
        p.open = 1
        p.scale = 1
        p.ground = 1
        p.tailRise = 0.873
        p.bend = 0.83
        return p
    }

    private static func across(_ a: V) -> V { V(-a.x, a.y, a.z) }

    func mirror() -> Posture {
        var p = self
        p.offset = Posture.across(offset)
        p.hips = Posture.across(hips)
        p.chest = Posture.across(chest)
        p.head = Posture.across(head)
        p.yaw = -yaw
        p.roll = -roll
        p.hipTilt = -hipTilt
        p.chestTilt = -chestTilt
        p.look = V(-look.x, look.y, -look.z)
        p.fl = Posture.across(fr)
        p.fr = Posture.across(fl)
        p.bl = Posture.across(br)
        p.br = Posture.across(bl)
        p.curlFL = curlFR; p.curlFR = curlFL
        p.curlBL = curlBR; p.curlBR = curlBL
        p.wristL = wristR; p.wristR = wristL
        p.groom = -groom
        p.earL = earR; p.earR = earL
        p.spreadL = spreadR; p.spreadR = spreadL
        p.tailSide = -tailSide; p.hook = -hook; p.ripple = -ripple; p.tiltTip = -tiltTip
        p.gazeX = -gazeX
        p.slapL = slapR; p.slapR = slapL
        return p
    }

    static func mix(_ aIn: Posture, _ bIn: Posture, _ t: Double, _ tailIn: Double = -1) -> Posture {
        let tail = tailIn < 0 ? t : tailIn
        if t >= 1 && tail >= 1 { return bIn }
        if t <= 0 && tail <= 0 { return aIn }
        var a = aIn
        var b = bIn
        b.yaw = a.yaw + Ease.delta(b.yaw - a.yaw)
        b.pitch = a.pitch + Ease.delta(b.pitch - a.pitch)
        b.roll = a.roll + Ease.delta(b.roll - a.roll)
        a.offset = V.mix(a.offset, b.offset, t)
        a.hips = V.mix(a.hips, b.hips, t)
        a.chest = V.mix(a.chest, b.chest, t)
        a.head = V.mix(a.head, b.head, t)
        a.look = V.mix(a.look, b.look, t)
        a.fl = V.mix(a.fl, b.fl, t)
        a.fr = V.mix(a.fr, b.fr, t)
        a.bl = V.mix(a.bl, b.bl, t)
        a.br = V.mix(a.br, b.br, t)
        a.yaw = Ease.mix(a.yaw, b.yaw, t)
        a.pitch = Ease.mix(a.pitch, b.pitch, t)
        a.roll = Ease.mix(a.roll, b.roll, t)
        a.pivot = Ease.mix(a.pivot, b.pivot, t)
        a.scale = Ease.mix(a.scale, b.scale, t)
        a.hipTilt = Ease.mix(a.hipTilt, b.hipTilt, t)
        a.chestTilt = Ease.mix(a.chestTilt, b.chestTilt, t)
        a.curlFL = Ease.mix(a.curlFL, b.curlFL, t)
        a.curlFR = Ease.mix(a.curlFR, b.curlFR, t)
        a.curlBL = Ease.mix(a.curlBL, b.curlBL, t)
        a.curlBR = Ease.mix(a.curlBR, b.curlBR, t)
        a.earL = Ease.mix(a.earL, b.earL, t)
        a.earR = Ease.mix(a.earR, b.earR, t)
        a.spreadL = Ease.mix(a.spreadL, b.spreadL, t)
        a.spreadR = Ease.mix(a.spreadR, b.spreadR, t)
        a.tailRise = Ease.mix(a.tailRise, b.tailRise, tail)
        a.tailSide = Ease.mix(a.tailSide, b.tailSide, tail)
        a.bend = Ease.mix(a.bend, b.bend, tail)
        a.hook = Ease.mix(a.hook, b.hook, tail)
        a.ripple = Ease.mix(a.ripple, b.ripple, tail)
        a.wave = Ease.mix(a.wave, b.wave, tail)
        a.ground = Ease.mix(a.ground, b.ground, tail)
        a.tuck = Ease.mix(a.tuck, b.tuck, tail)
        a.open = Ease.mix(a.open, b.open, t)
        a.gazeX = Ease.mix(a.gazeX, b.gazeX, t)
        a.gazeY = Ease.mix(a.gazeY, b.gazeY, t)
        a.happy = Ease.mix(a.happy, b.happy, t)
        a.dizzy = Ease.mix(a.dizzy, b.dizzy, t)
        a.mouth = Ease.mix(a.mouth, b.mouth, t)
        a.snooze = Ease.mix(a.snooze, b.snooze, t)
        a.hearts = Ease.mix(a.hearts, b.hearts, t)
        a.stars = Ease.mix(a.stars, b.stars, t)
        a.slapL = Ease.mix(a.slapL, b.slapL, t)
        a.slapR = Ease.mix(a.slapR, b.slapR, t)
        a.wristL = Ease.mix(a.wristL, b.wristL, t)
        a.wristR = Ease.mix(a.wristR, b.wristR, t)
        a.groom = Ease.mix(a.groom, b.groom, t)
        a.call = Ease.mix(a.call, b.call, t)
        a.spinner = Ease.mix(a.spinner, b.spinner, t)
        a.phase = Ease.mix(a.phase, b.phase, t)
        a.smile = Ease.mix(a.smile, b.smile, t)
        a.blush = Ease.mix(a.blush, b.blush, t)
        a.spark = Ease.mix(a.spark, b.spark, t)
        a.stretch = Ease.mix(a.stretch, b.stretch, t)
        a.tiltTip = Ease.mix(a.tiltTip, b.tiltTip, t)
        a.pupil = Ease.mix(a.pupil, b.pupil, t)
        return a
    }
}
