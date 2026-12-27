import Foundation

// Procedural gait cycles. Each foot has a stance interval at constant ground
// speed followed by a smooth swing, so stride follows distance, not a timer.
enum Moves {
    @inline(__always) static func C(_ cycles: Double) -> Double { cos(Ease.tau * cycles) }
    @inline(__always) static func S(_ cycles: Double) -> Double { sin(Ease.tau * cycles) }
    @inline(__always) static func fade(_ t: Double, _ a: Double, _ b: Double) -> Double { Ease.ramp(t, a, b) }
    @inline(__always) static func bump(_ t: Double, _ c: Double, _ h: Double) -> Double { Ease.pulse(t, c, h) }
    @inline(__always) static func lift(_ t: Double) -> Double { sin(Double.pi * Ease.limit(t)) }
    @inline(__always) static func hold(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { Ease.window(t, a, b, c, d) }
    @inline(__always) static func L(_ a: Double, _ b: Double, _ w: Double) -> Double { Ease.mix(a, b, w) }

    static func idle(_ time: Double) -> Posture {
        let t = Ease.fraction(time * 0.25)
        let wave = S(t)
        let breath = 0.5 - 0.5 * C(t * 2)
        var p = Posture.stand()
        p.hips.x = 0.85 * wave
        p.chest.x = 0.85 * wave
        p.hips.y += 0.65 * breath
        p.chest.y += 1.15 * breath
        p.scale = 1 + 0.016 * breath
        let glance = hold(t, 0.38, 0.58, 0.64, 0.84)
        p.head = V(1.1 * wave, 53.75 - 0.82 * C(2 * t - 0.09), 23.2 + 0.35 * breath)
        p.look = V(0.13 * glance, 0.025 * S(t * 2 - 0.15), 0.095 * glance)
        p.open = 1 - hold(t, 0.265, 0.293, 0.311, 0.35)
        p.earL = 0.20 * bump(t, 0.596, 0.052) - 0.08 * bump(t, 0.648, 0.043) + 0.04 * breath
        p.spreadL = 1.7 * p.earL
        p.earR = 0.18 * bump(t, 0.66, 0.05) + 0.04 * breath
        p.spreadR = 1.45 * p.earR
        p.tail(0.90, 0.28 * wave, 0.96 - 0.16 * C(t * 2 + 0.07), 0.58 * S(t - 0.14))
        p.ripple = 0.08
        p.wave = Ease.tau * t
        p.tiltTip = 0.22 * S(t - 0.22)
        return p
    }

    static func sit(_ time: Double, _ busy: Bool) -> Posture {
        let t = Ease.fraction(time / (busy ? 3.2 : 4))
        let w = S(t)
        let breath = 0.5 - 0.5 * C(2 * t)
        var p = Posture.stand()
        p.hips = V(0, 14, -6)
        p.chest = V(0, 33.1 + breath * 1.05, 3.5)
        p.scale = 1 + 0.014 * breath
        p.head = V(0.6 * w, 63.2 - 0.75 * C(2 * t - 0.09), 12.2)
        // Look up from the pointer after sitting down. One ear tips first,
        // then the chin catches up, followed by a slow return to attention.
        let listen = hold(t, 0.08, 0.205, 0.28, 0.43)
        p.look = V(
            busy ? 0.42 : 0.36 + 0.055 * w + 0.105 * listen,
            -0.04 + 0.023 * breath - 0.075 * listen,
            busy ? 0.17 * w : 0.075 + 0.042 * w + 0.14 * listen
        )
        p.head.x += 1.65 * listen
        p.gazeX = 0.17 * bump(t, 0.15, 0.11) - 0.23 * bump(t, 0.34, 0.10)
        p.earL += 0.17 * bump(t, 0.10, 0.052)
        p.earR -= 0.08 * bump(t, 0.175, 0.075)
        p.spreadL = 0.17 * bump(t, 0.116, 0.075)
        p.smile = 0.23 * listen
        p.fl = V(7.5, 0, 18)
        p.fr = V(-7.5, 0, 18)
        p.bl = V(16, 0, 8)
        p.br = V(-16, 0, 8)
        p.tail(0.03, 2.35 + 0.09 * w, 0.25 * bump(t, 0.55, 0.135), -2.1 + 0.34 * S(t - 0.10))
        p.tiltTip = 0.28 * S(t - 0.25)
        p.open = 1 - hold(t, 0.366, 0.393, 0.412, 0.46)
        if busy {
            p.ears(0.11 * w, 0.12 * w)
            p.spinner = 1
        }
        return p
    }

    static func sleep(_ time: Double) -> Posture {
        var p = Posture.stand()
        let t = Ease.fraction(time / 3.6)
        let breath = 0.5 - 0.5 * C(t)
        p.hips = V(6, 12 + 1.25 * breath, -15)
        p.chest = V(-2, 12 + 1.55 * breath, 5)
        // Rest the chin on the folded forepaws, above the floor guard.
        p.head = V(4, 23.45 - 0.38 * C(t - 0.10), 24.5)
        p.look = V(0.91, 0.17 + 0.03 * breath, 0.244)
        p.fl = V(13, 0, 9)
        p.fr = V(-4, 0, 12)
        p.bl = V(17, 0, 1)
        p.br = V(-9, 0, -10)
        p.curlFL = 0.68
        p.curlFR = 0.68
        p.curlBL = 0.6
        p.curlBR = 0.6
        p.scale = 1 + 0.038 * breath
        p.tail(-0.174, 1.47, 0, 2.44 + 0.12 * breath)
        // Subtle dream ear twitch once per sleep breath cycle.
        let dream = 0.24 * bump(t, 0.72, 0.042) - 0.09 * bump(t, 0.77, 0.035)
        p.tiltTip = 0.34 * bump(t, 0.78, 0.08) - 0.21 * bump(t, 0.91, 0.08)
        p.fl.y += 1.65 * bump(t, 0.685, 0.048)
        p.fl.z += 2.2 * bump(t, 0.681, 0.06)
        p.ears(0.14, 0.07)
        p.earL += dream
        p.spreadL = 0.1 + dream * 0.8
        p.open = 0
        p.snooze = 1
        return p
    }

    static func settle(_ t: Double) -> Posture {
        // Hips touch down first. Advance the forefeet before lowering the
        // shoulders, turn inwards, then fold the paws under the cheek.
        var p = Posture.mix(idle(0), sit(0, false), fade(t, 0.005, 0.26), fade(t, 0.055, 0.302))
        if t < 0.28 {
            p.look.z += 0.03 * lift(t / 0.28)
            p.look.y += 0.095 * fade(t, 0.02, 0.25)
            let by = 6.8 * lift(t / 0.255)
            p.bl.y = by
            p.br.y = by
            return p
        }
        let lower = fade(t, 0.373, 0.567)
        let tuck = fade(t, 0.59, 0.79)
        let chin = fade(t, 0.764, 0.92)
        var crouch = sit(0, false)
        crouch.hips = V(0, 11, -11.55)
        crouch.chest = V(0, 12, 6)
        crouch.head = V(0, 32, 16)
        crouch.look = V(0.14, 0.10, 0.15)
        crouch.fl = V(8, 0, 24)
        crouch.fr = V(-8, 0, 24)
        crouch.bl = V(14, 0, -5)
        crouch.br = V(-14, 0, -5)
        let bed = sleep(0)
        p = Posture.mix(p, crouch, lower)
        p.hips.z = L(-6, -15, fade(t, 0.35, 0.8))
        p.fl.y = 2.4 * bump(t, 0.43, 0.05)
        p.fr.y = 2.4 * bump(t, 0.506, 0.055)
        p.head.y = 62.5 - 1.1 * fade(t, 0.28, 0.365) - 29.4 * fade(t, 0.36, 0.61)
        p.head.z = 12 + 4 * fade(t, 0.38, 0.6)
        p.look.y = 0.05 + 0.05 * lower
        p.earL = 0.14 * lower
        p.earR = 0.14 * lower
        p = Posture.mix(p, bed, tuck)
        p.hips.y += 1 * bump(t, 0.78, 0.115)
        p.chest.y += 1 * bump(t, 0.78, 0.115)
        p.hips.x = 6 * fade(t, 0.61, 0.81)
        p.head.x = 5 * tuck - chin
        p.head.y = L(62.5 - 1.1 * fade(t, 0.28, 0.365) - 29.4 * fade(t, 0.36, 0.61) - 7 * fade(t, 0.58, 0.8), bed.head.y, chin)
        // Keep the chin above the paw until the wrist has folded in.
        p.head.y += 1.85 * bump(t, 0.79, 0.105) + 0.87 * bump(t, 0.892, 0.051)
        p.head.z = L(12 + 4 * fade(t, 0.38, 0.6) + 5 * fade(t, 0.58, 0.815), bed.head.z, chin)
        p.look = V(
            0.47 - 0.33 * fade(t, 0.38, 0.594) + 0.77 * fade(t, 0.605, 0.913),
            0.05 + 0.05 * lower - 0.07 * tuck + 0.14 * chin,
            0.15 - 0.06 * tuck + 0.15 * chin
        )
        p.fl = V.mix(V(7.5, p.fl.y, 18 + lower * 6), V(13, 0, 19), tuck)
        p.fl.z -= 10 * fade(t, 0.77, 0.905)
        p.fr = V.mix(V(-7.5, p.fr.y, 18 + lower * 6), bed.fr, fade(t, 0.59, 0.81))
        p.tail(-0.174 * fade(t, 0.63, 0.82), 2.35 - 0.88 * fade(t, 0.415, 0.82), 0, -2.1 + 4.54 * fade(t, 0.40, 0.946))
        p.open = Ease.limit(1 - 0.3 * bump(t, 0.365, 0.045) - 0.26 * fade(t, 0.43, 0.6) - 0.72 * fade(t, 0.58, 0.815))
        p.snooze = 0
        p.scale = 1 - 0.055 * bump(t, 0.892, 0.05)
        return p
    }

    static func stride(_ run: Bool, _ phase: Double, _ distance: Double) -> Posture {
        return locomotion(run ? 1 : 0, phase, distance)
    }

    // Continuous 1D feline locomotion blendspace (gallop: 0=walk, 0.45=brisk trot/canter, 1=full gallop).
    // Drives all 4 feet and spine from one unified phase so speeding up or slowing down
    // never suffers frozen-snapshot crossfades or leg-phase tangling.
    static func locomotion(_ gallop: Double, _ phase: Double, _ distance: Double) -> Posture {
        let g = Ease.smooth(Ease.limit(gallop))
        let t = Ease.fraction(phase)
        var w = Posture.stand()
        if g < 0.999 {
            let back = S(t - 0.06)
            let lead = -C(t - 0.06)
            w.hips = V(1.9 * back, 27.4 + 1.55 * C(t * 2 + 0.38), -16.5)
            w.chest = V(1.65 * lead, 29.1 + 1.5 * C(t * 2 - 0.12), 14)
            w.head = V(-1.1 * C(t - 0.12), 52.1 + 1.35 * C(t * 2 - 0.28), 24.6 + 0.9 * C(t * 2 - 0.3))
            w.scale = 1 + 0.018 * C(t * 2 - 0.15)
            w.hipTilt = 0.13 * back
            w.chestTilt = 0.105 * lead
            w.look = V(0, 0.052 + 0.048 * C(t * 2 - 0.22), 0.048 * C(t - 0.08))
            w.tail(0.86 + 0.09 * C(t * 2 + 0.2), 0.24 * S(t - 0.20), 1.06 + 0.18 * C(t * 2 - 0.05), -0.56 * S(t + 0.07))
            w.ripple = 0.14
            w.wave = -Ease.tau * t
            w.tiltTip = 0.24 * S(t - 0.15)
            let earBob = 0.055 * C(t * 2 - 0.38)
            w.earL += earBob
            w.earR += earBob
        }
        var r = Posture.stand()
        if g > 0.001 {
            let arch = C(t - 0.36)
            let bob = 2.3 * C(2 * t + 0.26)
            r.hips = V(0, 28 + 4.8 * C(t + 0.14) + bob, -16 - 5.2 * arch)
            r.chest = V(0, 29 + 4.3 * C(t - 0.3) + bob, 14 + 5.6 * arch)
            r.head = V(0, 49.2 + 2.9 * arch + bob * 0.85, 27.2 + 5.4 * arch)
            r.scale = 1 + 0.048 * C(t - 0.30)
            r.look.y = 0.122 + 0.125 * C(t + 0.04)
            r.tail(0.30 + 0.17 * C(t - 0.18), 0.115 * S(t), 0.18 + 0.37 * C(t - 0.42), 0.28 * S(t - 0.16))
            r.ripple = 0.16
            r.wave = -Ease.tau * t
            r.tiltTip = 0.32 * S(t - 0.25)
            let earLag = 0.15 + 0.14 * C(t - 0.08)
            r.earL = earLag
            r.earR = earLag + 0.03 * S(t)
            let sp = 0.11 + 0.08 * S(t - 0.06)
            r.spreadL = sp
            r.spreadR = sp
        }
        var p = g <= 0.001 ? w : (g >= 0.999 ? r : Posture.mix(w, r, g))
        for i in 0..<4 {
            var curl = 0.0
            let stepPos = stepBlend(g, t, i, distance, &curl)
            p.put(i, stepPos)
            switch i {
            case 0: p.curlFL = curl
            case 1: p.curlFR = curl
            case 2: p.curlBL = curl
            default: p.curlBR = curl
            }
        }
        return p
    }

    private static let trot: [Double] = [0.25, 0.75, 0, 0.5]
    private static let gallopOffsets: [Double] = [0.51, 0.43, 0, 0.07]

    static func step(_ run: Bool, _ t: Double, _ leg: Int, _ distance: Double, _ curl: inout Double) -> V {
        return stepBlend(run ? 1 : 0, t, leg, distance, &curl)
    }

    static func stepBlend(_ g: Double, _ t: Double, _ leg: Int, _ distance: Double, _ curl: inout Double) -> V {
        let front = leg < 2
        let offset = L(trot[leg], gallopOffsets[leg], g)
        let phase = Ease.fraction(t - offset)
        let duty = L(0.62, 0.27, g)
        let swing = Ease.limit((phase - duty) / (1 - duty))
        let center = front ? L(17, 22, g) : L(-17, -16, g)
        let z = center + distance * (duty * 0.5 - phase + Ease.smooth(swing))
        let walkW = 8.6 - 1.4 * lift(swing)
        let runW = front ? 7.5 : 9.0
        let width = L(walkW, runW, g)
        let height = front ? L(10.5, 13, g) : L(9, 12, g)
        let amount = lift(swing)
        let y = height * amount * (1.39 - 0.8 * swing)
        curl = L(0.8, 0.9, g) * Ease.limit(amount * amount * (1.96 - 2.13 * swing) + 0.39 * amount * (1 - swing))
        return V((leg % 2 == 0 ? 1 : -1) * width, y, z)
    }
}
