import Foundation

extension Moves {
    private static func counterStep(_ foot: V, _ angle: Double) -> V {
        V(
            foot.x * cos(angle) - foot.z * sin(angle),
            foot.y,
            foot.z * cos(angle) + foot.x * sin(angle)
        )
    }

    // The strike is an overlay. A walking kitten can swat without resetting
    // its stride; the other three paws counter-rotate to support the wind-up.
    static func swat(_ p: inout Posture, paw: Int, t: Double, facing: Double, moving: Double) {
        let pair = paw == 3
        let sign: Double = paw == 2 ? -1 : 1
        let hand = sign == 1 ? 0 : 1
        let turn = sign * facing
        let rear = 1 - fade(turn, -0.68, 0.68) * fade(turn, 2.22, 1.53)
        let coil = pair ? hold(t, 0, 0.084, 0.086, 0.27) : 0.37 * bump(t, 0.056, 0.056)
        let up = pair ? fade(t, 0.07, 0.238) : fade(t, 0.012, 0.212)
        let release = pair ? 0.282 : 0.25
        var down = Ease.limit((t - release) / (0.4 - release))
        down *= down
        let high = up * (1 - down)
        let press = down * (1 - fade(t, pair ? 0.58 : 0.565, 0.765))
        let wind = pair ? -0.78 * sin(facing) * hold(t, 0.04, 0.24, 0.29, 0.4) : sign * 0.45 * rear * high
        let mass = 1 - 0.55 * moving
        let push = hold(t, 0.4, 0.536, 0.54, 0.619)
        let shift = pair ? 0 : sign * (-4 * high + 2 * press)
        let arch = high * (pair ? 13.5 : 6.5) - 4.5 * coil
        p.yaw += wind * (1 - 0.6 * moving)
        p.hips += V(
            0,
            pair ? -7 * Ease.limit(coil + high) : -7 * high - 1.5 * press,
            (pair ? 3.1 : L(1.5, 3.5, rear)) * high + (pair ? 5.5 : 4.5) * press
        ) * mass
        p.chest += V(
            shift,
            arch - press * (pair ? 10 : 6.5) - push * (pair ? 0.86 : 0.7),
            high * (pair ? -14 : -12 + 5 * rear) + (pair ? -0.5 * coil : 0) + 4 * press
        ) * (1 - 0.3 * moving)
        // Lead with the wrist, then let the head and ears catch up with
        // the shoulders. One small counter-bob follows the landing.
        let headUp = (pair ? 12 : 4) * high - 6 * coil + 2.6 * bump(t, 0.716, 0.143)
        let load = fade(t, 0.275, 0.446) * (1 - fade(t, pair ? 0.56 : 0.54, 0.87))
        p.head += V(
            pair ? 0 : -9 * sign * high,
            headUp - load * (pair ? 16 : 12) - push * (pair ? 1.45 : 1),
            (pair ? -14 : -11 + 2.5 * rear) * high + (pair ? 3 : 2) * load
        ) * (1 - 0.15 * moving)
        p.look += V(
            pair ? 0 : sign * ((0.07 - 0.04 * rear) * high + 0.105 * press),
            pair ? 0.107 * coil - 0.07 * high + 0.28 * load : 0.033 * high + 0.245 * load,
            pair ? 0 : sign * (-(0.24 + 0.04 * rear) * high + 0.09 * press)
        )
        if !pair {
            // Transfer weight away from the supporting wrist on impact.
            p.chestTilt += sign * 0.174 * (high + 0.67 * press)
            p.chest += V(0, 2.4, -2.9) * press
        }
        let ear = pair
            ? 0.18 * high + 0.14 * coil + 0.54 * load - 0.09 * bump(t, 0.66, 0.08)
            : 0.16 * high + 0.46 * load - 0.08 * bump(t, 0.64, 0.08)
        p.earL += ear
        p.earR += ear
        p.spreadL += 0.17 * load
        p.spreadR += 0.17 * load
        // Elastic squash-and-stretch: lengthen at peak windup, compress on impact, rebound softly.
        let squash = bump(t, 0.45, 0.095) * (pair ? 0.085 : 0.055)
        let rebound = bump(t, 0.63, 0.12) * (pair ? 0.034 : 0.022)
        p.scale *= 1 + (pair ? 0.062 : 0.035) * high - squash + rebound
        p.spark = max(p.spark, Ease.limit((high + press) * 0.95))
        p.blush = max(p.blush, 0.48 * Ease.limit(high + press))
        p.open *= 1 - 0.21 * coil - 0.34 * bump(t, 0.452, 0.068)
        p.gazeY += 0.34 * high - 0.48 * press
        p.look.y += 0.066 * high
        p.tiltTip += sign * 0.32 * bump(t, 0.66, 0.24)
        let tailAction = hold(t, 0.29, 0.46, 0.59, 0.83)
        p.tailRise += pair ? -0.42 * hold(t, 0.13, 0.31, 0.34, 0.45) + 0.44 * tailAction : 0.22 * tailAction
        p.tailSide += pair ? 0 : sign * (-0.19 * high + 0.10 * press)
        p.hook += pair ? 0.42 * high : sign * (-0.18 * high + 0.28 * press)
        let pull = Ease.limit((t - (pair ? 0.57 : 0.55)) / (pair ? 0.43 : 0.45))
        let recoil = 7.4 * pow(lift(pull), 1.45)
        let recovery = 1 - pow(1 - pull, 2.3)
        let flare = t < 0.4 ? 0 : pow(Ease.limit(1 - (t - 0.4) / 0.34), 1.25)
        for i in 0..<4 {
            let side: Double = i % 2 == 0 ? 1 : -1
            if i < 2 && (i == hand || pair) {
                let start = p.foot(i)
                let raise = pair ? V(34 * side, 56, 12) : V((24 + 11 * rear) * side, 49 + 5 * rear, 27 - 14 * rear)
                let contact = V(side * (pair ? 7.5 : 5), 0, 40)
                // Open the wrists outside the shoulders before lifting them
                // past the cheeks, including when starting from a low stance.
                let tucked = V(23 * side, 30, 32)
                let takeoff = V.quad(start, tucked, raise, up) + V(side * 3.6, 2.8, 5.6) * coil
                let goal = V.mix(contact, start, recovery) + V.Y * recoil
                let sweep = V((pair ? 28 : 22) * side, 34, 45)
                p.put(i, V.quad(takeoff, sweep, goal, down))
                let wrist = hold(t, pair ? 0.09 : 0.055, 0.21, release, 0.38)
                if i == 0 { p.wristL = wrist } else { p.wristR = wrist }
                let curl = 0.52 * coil + 0.48 * bump(t, 0.10, 0.095) + 0.08 * recoil
                if i == 0 {
                    p.curlFL = curl
                    p.slapL = flare
                } else {
                    p.curlFR = curl
                    p.slapR = flare
                }
            } else {
                let foot = p.foot(i)
                var planted = counterStep(foot, wind)
                if i < 2 { planted.z -= press }
                p.put(i, V.mix(planted, foot, moving))
            }
        }
    }

    static func roll(_ phase: Double) -> Posture {
        var p = Posture.stand()
        p.pitch = Ease.tau * phase
        p.pivot = 25.5
        p.offset.y = 2.2 * Ease.smooth(0.5 + 0.5 * C(phase - 0.36))
        p.hips = V(0, 27, -14)
        p.chest = V(0, 30.5, 0)
        p.head = V(0, 29.5, 18.5)
        p.look.y = 0.62
        p.fl = V(11, 5, 5.5)
        p.fr = V(-11, 5, 5.5)
        p.bl = V(10, 6, -11.5)
        p.br = V(-10, 6, -11.5)
        p.curlFL = 1
        p.curlFR = 1
        p.curlBL = 1
        p.curlBR = 1
        p.tail(0.84, 0, 0.83, 0)
        p.tuck = 1
        p.ears(1.17, 0)
        p.open = 1 - hold(Ease.fraction(phase), 0.035, 0.15, 0.61, 0.83)
        p.happy = 0.86 * (1 - p.open)
        return p
    }

    static func call(_ p: inout Posture, age: Double, volume: Double) {
        let t = Ease.limit(age / 1.1)
        let voice = hold(t, 0.018, 0.178, 0.71, 0.98)
        let liftVal = voice * (0.78 + 0.22 * volume) - 0.12 * bump(t, 0.035, 0.051)
        p.hips.y -= 1.5 * liftVal
        p.chest += V(0, 3, 1.5) * liftVal
        p.head += V(0, 6, 3) * liftVal
        p.look.y -= 0.335 * liftVal
        p.look.z += 0.033 * S(t * 2.7 - 0.34) * voice
        p.earL += 0.35 * voice
        p.earR += 0.35 * voice
        p.spreadL += 0.28 * voice
        p.spreadR += 0.28 * voice
        p.tailRise = L(p.tailRise, 1.15, voice)
        p.bend = L(p.bend, 0.44, voice)
        p.happy = hold(t, 0.048, 0.144, 0.79, 0.96)
        p.mouth = hold(t, 0.065, 0.165, 0.79, 0.94) * (0.97 + 0.06 * S(t * 7))
        p.call = hold(t, 0.09, 0.174, 0.79, 0.94)
        p.phase = t
    }

    static func carry(_ p: inout Posture, time: Double, weight: Double) {
        var q = p
        // Playful kitten pounce-crouch: alternating gentle paw batting on the
        // yarn ball, eager rump wiggle, perked ears and excited tail swish.
        let t = time / 2.2
        let sway = S(t)
        let bob = sway * sway
        let bat = S(time * 2.6)
        let batL = max(0, bat)
        let batR = max(0, -bat)
        q.hips = V(2.1 * sway, 32.5 + 0.8 * bob, -20.75 + 0.9 * C(t))
        q.chest = V(-0.8 * bat, 18.0 + 1.1 * bob, 11.6 - 0.75 * bob)
        q.head = V(-0.9 * bat, 40.8 + 1.3 * bob, 19.8 - 0.75 * bob)
        q.hipTilt = 0.12 * sway
        q.chestTilt = 0.11 * bat
        q.look = V(0.07 * sway, 0.085 + 0.04 * bob, 0.09 * sway)
        q.fl = V(6.6, 12.5 + 3.6 * batL, 40 + 2.2 * batL)
        q.fr = V(-6.6, 12.5 + 3.6 * batR, 40 + 2.2 * batR)
        q.bl.z -= 5
        q.br.z -= 5
        q.tail(1.32 + 0.08 * bob, 0.28 * sway, 0.62, -0.14 + 0.28 * C(t))
        q.ripple = 0.22
        q.wave = Ease.tau * t * 1.5
        q.tiltTip = 0.45 * S(t * 1.5 - 0.2)
        q.ears(0.20 + 0.06 * bob, 0.16)
        q.open = 1 - bump(Ease.fraction(t), 0.5, 0.04)
        q.curlFL = 0.42 + 0.28 * batL
        q.curlFR = 0.42 + 0.28 * batR
        q.spark = 0.88
        q.blush = 0.56
        q.smile = 0.75
        q.stretch = 1
        p = Posture.mix(p, q, 0.9 * weight)
        p.fl = V.mix(p.fl, q.fl, weight)
        p.fr = V.mix(p.fr, q.fr, weight)
    }

    static func wake(_ t: Double) -> Posture {
        var p = sleep(0)
        let peek = fade(t, 0.01, 0.128)
        let rise = fade(t, 0.18, 0.338)
        let bow = fade(t, 0.34, 0.5)
        let up = fade(t, 0.604, 0.752)
        let yawn = hold(t, 0.37, 0.44, 0.51, 0.59)
        p.snooze = 1 - fade(t, 0, 0.05)
        p.head.y += 6.8 * peek
        p.look = V.mix(p.look, V(0.45, 0, 0.07), peek)
        p = Posture.mix(p, Posture.stand(), rise)
        p.open = Ease.limit(0.52 * peek - 0.45 * bump(t, 0.175, 0.042) + 0.14 * rise - 0.66 * bow + 0.46 * up + 0.54 * fade(t, 0.865, 0.935) - 0.43 * bump(t, 0.85, 0.057))
        p.hips.y = L(12, 22, fade(t, 0.209, 0.367)) + 11.5 * bow - 4.8 * up
        p.hips.z = L(-15, -14, rise) - 5.0 * bow + 2.2 * up
        p.chest = V.mix(V(-2, 12, 5), V(0, 19, 7), rise) + V(0, -7.2, 0) * bow
        p.head = V.mix(V(4, p.head.y, 24.5), V(0, 39.5, 18), rise) + V(0, -14.0, 3.2) * bow
        p.look.y += 0.06 * rise - 0.31 * bow
        p.scale = 1 + 0.04 * bow * (1 - up)
        p.mouth = 0.62 * yawn
        p.happy = 0.55 * yawn
        p.blush = 0.48 * yawn
        p.tailRise = -0.17 + 1.90 * fade(t, 0.237, 0.524)
        p.tailSide = 1.47 * (1 - fade(t, 0.218, 0.449))
        p.bend = 0.98 * fade(t, 0.21, 0.419) - 0.25 * fade(t, 0.5, 0.65)
        p.hook = 2.44 - 2.88 * fade(t, 0.225, 0.421)
        p.tiltTip = 0.42 * yawn * S(t * 14)
        p.fl.z = 9 + 9 * rise + 22 * fade(t, 0.32, 0.502)
        p.fr.z = 12 + 6 * rise + 22 * fade(t, 0.32, 0.502)
        p.fl.y = 4 * bump(t, 0.30, 0.07) + 5 * bump(t, 0.669, 0.067)
        p.fr.y = 3 * bump(t, 0.325, 0.07) + 4 * bump(t, 0.695, 0.063)
        let bz = L(p.bl.z, -18, rise)
        p.bl.z = bz
        p.br.z = bz
        let open = p.open
        let mouth = p.mouth
        let happy = p.happy
        let blush = p.blush
        p = Posture.mix(p, idle(0), up)
        p.open = open
        p.mouth = mouth
        p.happy = happy
        p.blush = blush
        let shake = hold(t, 0.747, 0.785, 0.875, 0.923) * S(t * 16.5 + 0.24)
        p.look.x += shake * 0.21
        p.look.z += shake * 0.25
        p.earL += shake * 0.32
        p.earR -= shake * 0.32
        p.spreadL += abs(shake) * 0.22
        p.spreadR += abs(shake) * 0.22
        p.head.y += bump(t, 0.766, 0.132) * 2.2
        return p
    }

    private static func roundedTurn(_ time: Double, _ start: Double, _ end: Double, _ ease: Double) -> Double {
        // Constant speed through the middle; finite acceleration on both ends.
        let t = Ease.bound(time - start, 0, end - start)
        let d = end - start
        let w = t < ease
            ? t * t / (2 * ease)
            : (t > d - ease ? d - ease - (d - t) * (d - t) / (2 * ease) : t - 0.5 * ease)
        return w / (d - ease)
    }

    // One diagonal pair travels while the other keeps its footprints.
    // Work in angles so a varying turn rate cannot drag planted feet.
    private static func prance(_ p: inout Posture, angle: Double, total: Double, steps: Int, height: Double) {
        let stepsD = Double(steps)
        let phase = stepsD * Ease.limit(angle / total)
        if phase <= 0 || phase >= stepsD { return }
        let stride = total / stepsD
        let d = p.chest - p.hips
        let facing = V(d.x, 0, max(10, d.z)).unit(.Z)
        for i in 0..<4 {
            let first: Double = (i == 0 || i == 3) ? 0 : 1
            let slot = first + 2 * floor((phase - first) / 2)
            let u = Ease.limit(phase - slot)
            let bias = first == 0 ? 0.19 : -0.19
            let from = slot < 2 ? 0 : (slot - 0.5 + bias) * stride
            let to = slot < 0 ? 0 : (slot >= stepsD - 2 ? total : (slot + 1.5 + bias) * stride)
            let mark = L(from, to, fade(u, 0.04, 0.96))
            let home = p.foot(i) + V.Z * 1.8
            var foot = counterStep(home, angle - mark) - facing * 1.8
            let liftVal = lift(u)
            foot.y = height * liftVal * liftVal * (i < 2 ? 1 : 0.82)
            if i < 2 { foot.z += 4.2 * liftVal * liftVal }
            p.put(i, foot)
        }
    }

    static func purr(_ t: Double) -> Posture {
        var p = Posture.stand()
        let wind = bump(t, 0.076, 0.081)
        let up = hold(t, 0.087, 0.179, 0.795, 0.948)
        p.yaw = Ease.tau * roundedTurn(t, 0.083, 0.897, 0.14)
        let cycle = 6 * p.yaw / Ease.tau
        p.hips.y += up * (2.3 + 0.8 * S(cycle + 0.03)) - 2.5 * wind
        p.chest.y += up * (3.5 + 0.9 * S(cycle - 0.063)) - 3 * wind
        p.hips.x = -1.3 * up * C(cycle)
        p.chest.x = -p.hips.x
        p.hipTilt = 0.07 * up * C(cycle)
        p.chestTilt = -p.hipTilt
        p.head += V(0, up * (5 + S(cycle + 0.06)) - 4.5 * wind, -up)
        p.look = V(0.244 * up, -0.12 * up + 0.12 * wind, 0.12 * up * S(t - 0.052))
        prance(&p, angle: p.yaw, total: Ease.tau, steps: 12, height: 11)
        p.tail(0.873 + 0.698 * hold(t, 0.055, 0.17, 0.85, 0.979), 0, L(0.83, 0.1, up), -0.4 - 0.18 * up + 0.15 * up * C(cycle * 2))
        p.happy = hold(t, 0.08, 0.16, 0.9, 0.98)
        p.hearts = hold(t, 0.17, 0.25, 0.88, 0.955)
        p.phase = t * 2
        return p
    }

    // The tumble has four independent rhythms: spin, wobble, flop and rise.
    // Model the rapid spin with a decelerating angular velocity, not a
    // shortest-path rotation, so a dropped frame cannot reverse it.
    private static func spinAngle(_ t: Double) -> Double {
        return 2 * Ease.tau * roundedTurn(t, 0.044, 0.407, 0.104)
            - 0.611 * hold(t, 0.4, 0.617, 0.82, 0.934)
    }

    static func stumble(_ t: Double) -> Posture {
        var p = Posture.stand()
        let crouch = fade(t, 0, 0.05)
        let rise = fade(t, 0.05, 0.13)
        let fadeVal = fade(t, 0.345, 0.415)
        let spin = rise * (1 - fadeVal)
        let angle = spinAngle(t)
        p.yaw = angle
        p.chestTilt = -0.106 * spin * S(t * 9.5 - 0.068)
        p.hips.y -= 7 * crouch - 3 * rise + 2 * fadeVal
        p.chest.y -= 4.2 * crouch - 3.2 * rise + 2 * fadeVal
        p.head.y -= 9 * crouch - 6 * rise + 4 * fadeVal
        p.look = V(-0.24 * (crouch - rise), -0.03 * spin, 0.12 * spin * C(t * 12))
        p.tail(0.873 - 0.35 * spin, 0.24 * (crouch - rise) - 0.44 * spin, 0.83 - 0.66 * spin, -0.39 + 0.8 * (crouch - rise) - 1.27 * spin)
        if t < 0.407 {
            prance(&p, angle: 2 * Ease.tau * roundedTurn(t, 0.044, 0.407, 0.104), total: 2 * Ease.tau, steps: 16, height: 8.5)
        }
        p.dizzy = fade(t, 0.135, 0.178)
        p.phase = t * 5.25
        if t < 0.375 { return p }
        let wobble = hold(t, 0.375, 0.414, 0.50, 0.57)
        p.roll += wobble * (-0.16 + 0.43 * fade(t, 0.431, 0.516))
        let wx = wobble * (2.7 - 6.7 * fade(t, 0.433, 0.511))
        p.hips.x = wx
        p.chest.x = wx
        p.head.x = 1.32 * p.hips.x
        p.head.y += wobble * fade(t, 0.439, 0.51)
        let stumbleAmt = wobble * fade(t, 0.418, 0.51)
        p.fl += V(8.5, 11.5, 12.5) * stumbleAmt
        p.bl += V(4, 8, -3) * stumbleAmt
        // Set the supporting forepaw out before tipping onto the shoulder.
        let brace = fade(t, 0.401, 0.48)
        p.fr += V(-8, 4.5 * bump(t, 0.437, 0.036), 12) * brace
        p.tailSide += 0.49 * wobble * C(t * 6 + 0.33)
        p.hook += 1.4 * wobble * C(t * 5 + 0.82)
        if t <= 0.51 { return p }
        var side = Posture.stand()
        side.hips = V(0, 1, -10.5)
        side.chest = V(0, 1, 18)
        side.head = V(0, 14, 33)
        side.look = V(0.16, 0.44, 0.12)
        side.offset.y = 7
        side.roll = Double.pi / 2
        side.fl = V(21, -12, 28)
        side.fr = V(-20, -18, 33)
        side.bl = V(17, -13, -16)
        side.br = V(-17, -13, -13)
        let fall = Ease.limit((t - 0.51) / 0.06)
        p = Posture.mix(p, side, fall * fall)
        p.head.y += 4 * bump(t, 0.55, 0.02)
        p.hips.x += 5.5 * bump(t, 0.555, 0.019)
        p.chest.x += 5.5 * bump(t, 0.555, 0.019)
        // Keep the toes beyond the shoulder as the weight rolls onto it.
        p.fl.x += 4 * bump(t, 0.555, 0.019)
        p.fr.z += 5 * bump(t, 0.555, 0.019)
        if t > 0.57 {
            var flop = Posture.stand()
            let toes = S(t * 15)
            let kick = C(t * 13.2)
            flop.offset.y = 9 + 4 * bump(t, 0.607, 0.037)
            flop.roll = 2.618 + 0.27 * bump(t, 0.61, 0.021)
            flop.hips = V(-10.39, 19, -7.5)
            flop.chest = V(-10.39, 19, 20)
            flop.head = V(-12.39, 28, 36)
            flop.look = V(-0.44, 1.08, 0.09)
            flop.fl = V(13.6, -19, 22 + 2.7 * toes)
            flop.fr = V(-34.4, -15, 22 - 3 * kick)
            flop.bl = V(15.6, -14, -13 - 3 * toes)
            flop.br = V(-28.4, -17.5 + kick, -13 + 2 * toes)
            flop.tail(0.44, 0, 0.35 * S(t * 10 - 0.16), -0.96)
            p = Posture.mix(side, flop, fade(t, 0.57, 0.61))
            if t > 0.82 {
                var crouched = Posture.stand()
                crouched.hips = V(4, 14, -16.5)
                crouched.chest = V(3.5, 19, 12)
                crouched.head = V(4, 38, 21)
                crouched.offset.y = 3.45
                crouched.roll = 0.71
                crouched.look = V(0.05, 0.24, 0.12)
                crouched.fl = V(14, -5, 28)
                crouched.fr = V(-17, 5, 32)
                crouched.bl = V(15, -5, -17)
                crouched.br = V(-12, 4, -17)
                let knee = fade(t, 0.82, 0.88)
                p = Posture.mix(flop, crouched, knee)
                p.hips.y -= 3.2 * bump(t, 0.86, 0.023)
                p.chest.y -= 3.2 * bump(t, 0.86, 0.023)
                p = Posture.mix(p, idle(0), fade(t, 0.88, 0.96))
                p.roll = t < 0.88 ? p.roll : 0.71 * (1 - fade(t, 0.875, 0.931))
                p.look.z += 0.13 * bump(t, 0.92, 0.045)
            }
        }
        p.yaw = angle
        p.dizzy = 1 - fade(t, 0.852, 0.887)
        p.stars = hold(t, 0.536, 0.58, 0.865, 0.896)
        p.phase = t * 5.25
        return p
    }

    static func wash(_ t: Double) -> Posture {
        var p = sit(t * 2.45, false)
        // Each stroke starts and ends beside the muzzle. Lift out around the
        // cheek, fold the ear, then brush down along the surface of the face.
        let active = hold(t, 0.035, 0.165, 0.86, 0.975)
        let u = Ease.fraction(Ease.limit((t - 0.145) / 0.71) * 2)
        let lick = hold(u, 0, 0.105, 0.16, 0.30)
        let side = hold(u, 0.15, 0.47, 0.55, 0.955)
        let high = hold(u, 0.235, 0.505, 0.555, 0.83)
        let reach = bump(u, 0.32, 0.166)
        let brush = bump(u, 0.545, 0.135)
        p.chest.y += 1.3 * active
        p.head += V(0.65 + 1.4 * high, -3.8 - 2.8 * lick - 1.35 * high, 1.4 + 0.8 * lick) * active
        p.look = V.mix(p.look, V(0.24 - 0.15 * side, 0.24 + 0.13 * lick - 0.11 * high, -0.11 - 0.21 * high), active)

        // Work in the moving face frame. The normal offset leaves room for
        // the pad, so it passes over the cheek instead of through the eye.
        let az = 0.155 + 0.98 * side
        let el = -0.46 + 0.925 * high + 0.035 * lick
        let n = V(sin(az) * cos(el), sin(el), cos(az) * cos(el))
        let r = Posture.skullRadii
        let surface = V(r.x * n.x, r.y * n.y, r.z * n.z) * 1.075
        let normal = V(n.x / r.x, n.y / r.y, n.z / r.z).unit(.Z)
        let face = Axes(.X, .Y, .Z).turn(p.look.x, p.look.y, p.look.z)
        let aim = face.transform(surface + normal * (5.65 + 5.4 * reach - 0.26 * lick))
        let horizontal = sqrt(p.scale)
        let wrist = p.headCenter + V(aim.x * horizontal, aim.y / p.scale - Posture.ankleHeight, aim.z * horizontal)
        p.fl = V.mix(p.fl, wrist, active) + V(3, 0, 6) * (4 * active * (1 - active))
        p.groom = active
        p.curlFL = (0.45 + 0.12 * lick - 0.11 * high) * active
        p.earL += (0.73 * brush - 0.13 * bump(u, 0.716, 0.112)) * active
        p.spreadL += 0.25 * brush * active
        p.mouth = 0.46 * lick * active
        p.happy = (0.84 * high + 0.34 * lick) * active
        p.open = 1 - (0.97 * high + 0.64 * lick) * active
        p.blush = 0.62 * active
        p.smile = 0.78 * active
        p.tiltTip = 0.48 * S(t * 2)
        return p
    }

    static func knead(_ t: Double) -> Posture {
        var p = Posture.stand()
        let active = hold(t, 0.012, 0.18, 0.82, 0.99)
        let step = 4 * Ease.limit((t - 0.035) / 0.93)
        let wave = S(step)
        // A brief double-support beat separates each lift. Keep the moving
        // wrist forward of the chest, then return it to the same footprint.
        let left = pow(max(0, wave), 1.65)
        let right = pow(max(0, -wave), 1.65)
        let reachL = hold(step, 0.08, 0.42, 3.08, 3.42)
        let reachR = hold(step, 0.58, 0.92, 3.58, 3.92)
        let sway = wave * active
        let press = (1 - C(step * 2 - 0.18)) * 0.5 * active
        p.hips = V(0.85 * sway, 28.5 + 2.0 * active, -17)
        p.chest = V(-1.65 * sway, 29.5 - 4.75 * active - 1.3 * press, 13)
        p.head = V(-1.35 * sway, 53 - 5.2 * active - 1.6 * press, 22.8 - 3.1 * active)
        p.chestTilt = 0.13 * sway
        p.hipTilt = -0.055 * sway
        p.look = V(0.27 * active, 0.16 * active + 0.04 * press, 0.11 * sway)
        p.fl = V(10 + 1.15 * reachL + left, (6.4 + 2.2 * reachL) * left, 17 + 11.6 * reachL + 3.2 * left)
        p.fr = V(-10 - 1.15 * reachR - right, (6.4 + 2.2 * reachR) * right, 17 + 11.6 * reachR + 3.2 * right)
        p.curlFL = 0.50 * left
        p.curlFR = 0.50 * right
        p.tail(0.94 + 0.25 * active, 0.15 * sway, 0.74, 0.36 * S(step * 0.5))
        p.ripple = 0.13
        p.wave = Ease.tau * t * 1.5
        p.ears(0.14 * active, 0.13 * active)
        p.happy = 0.86 * active
        p.open = 1 - 0.86 * active
        p.blush = 0.76 * active
        p.smile = 0.90 * active
        p.tiltTip = 0.46 * C(step * 0.5)
        p.hearts = 0.50 * hold(t, 0.18, 0.30, 0.75, 0.90)
        p.phase = t * 2
        return p
    }

    // Continuous 4-phase feline pounce without any branch discontinuity:
    // low predator crouch -> hind-leg push-off -> true parabolic airborne arc ->
    // front-paws-first cushioned touchdown & spring rebound.
    static func pounce(_ t: Double, height: Double) -> Posture {
        var p = Posture.stand()
        let coil = hold(t, 0, 0.13, 0.20, 0.30)
        let push = bump(t, 0.29, 0.085)
        let u = Ease.limit((t - 0.26) / 0.52)
        let airArc = 4 * u * (1 - u)
        let loft = pow(max(0, airArc), 0.92)
        let air = hold(t, 0.24, 0.34, 0.72, 0.82)
        let ascend = Ease.ramp(u, 0.62, 0) * air
        let dive = Ease.ramp(u, 0.52, 1) * air
        let frontTouch = bump(t, 0.79, 0.075)
        let land = bump(t, 0.84, 0.085)
        let rebound = bump(t, 0.94, 0.055)
        let wiggle = coil * S(t * 13)

        // Smooth vertical lift and spine pitch across all phases
        p.offset.y = height * loft
        p.pitch = -0.19 * push * (1 - ascend) - 0.21 * ascend + 0.16 * dive + 0.055 * frontTouch
        p.pivot = 18

        // Spine & head: crouch low -> lift chest on push-off -> stretch in air -> front-first absorb
        p.hips = V(
            1.6 * wiggle,
            28 + 4.6 * coil - 1.5 * push - 2.0 * loft - 4.2 * land,
            -16.5 - 3.0 * coil - 2.5 * push - 5.2 * loft - 1.2 * land
        )
        p.chest = V(
            -0.6 * wiggle,
            29.5 - 10.5 * coil + 2.8 * push + 0.8 * loft - 5.7 * frontTouch - 4.8 * land,
            14 - 1.6 * coil + 2.8 * push + 5.2 * loft + 1.8 * frontTouch
        )
        p.head = V(
            -0.6 * wiggle,
            53 - 16.2 * coil + 1.5 * push - 5.5 * loft - 7.5 * frontTouch - 6.5 * land,
            23 + 2.2 * coil + 4.5 * push + 8.2 * loft + 2.0 * frontTouch
        )
        p.hipTilt = 0.13 * wiggle
        p.look = V(0, 0.16 * coil - 0.16 * push - 0.12 * ascend + 0.22 * dive + 0.14 * land, 0.06 * wiggle)

        // Front paws: tucked in crouch -> reach up & out on push-off -> extend forward -> touch down FIRST
        let fLift = 8 * push * (1 - ascend) + 10 * ascend - 2.5 * dive
        let fReach = 10.4 * coil + 10 * push + 19 * loft + 7.0 * frontTouch + 3.5 * land
        p.fl = V(10 + 1.7 * coil - 1.5 * loft, max(0, fLift), 17 + fReach)
        p.fr = V(-p.fl.x, p.fl.y, p.fl.z)
        let fCurl = 0.12 * coil + 0.28 * push + 0.25 * ascend + 0.12 * dive
        p.curlFL = fCurl
        p.curlFR = fCurl

        // Hind paws: stay grounded pushing off during launch -> trail sleekly through apex -> swing under AFTER front paws
        let bAir = hold(t, 0.30, 0.40, 0.75, 0.85)
        let bBack = -2.2 * coil - 8.5 * push - 19 * ascend - 13 * loft + 17 * dive
        let bLift = max(0, 4.5 * bAir * (1 - 0.65 * dive))
        p.bl = V(10.2 - 0.6 * loft, bLift, -17 + bBack)
        p.br = V(-10.2 + 0.6 * loft, bLift, -17 + bBack)
        p.curlBL = 0.24 * bAir
        p.curlBR = 0.24 * bAir

        // Tail: dips low & twitches in crouch -> streams smoothly behind in flight -> lifts gently on recovery
        let tailPitch = L(0.92 - 0.66 * coil, 0.24 + 0.22 * dive, air)
        let tailSide = 0.28 * wiggle * (1 - air)
        let tailCurl = L(0.80 - 0.44 * coil, 0.20 + 0.26 * loft, air)
        let tailHook = L(0.46 * S(t * 6), 0.16 * S(u * 1.5), air)
        p.tail(tailPitch, tailSide, tailCurl, tailHook)
        p.ripple = 0.24 * air
        p.wave = -Ease.tau * u
        p.tiltTip = 0.58 * coil * S(t * 11) * (1 - air)

        // Ears, stretch/squash & expression
        p.ears(0.38 * coil + 0.24 * push + 0.22 * ascend + 0.10 * dive + 0.22 * land, 0.26 * coil + 0.16 * air + 0.12 * land)
        p.scale = 1 - 0.08 * coil + 0.04 * push + 0.10 * loft - 0.085 * land + 0.03 * rebound
        p.spark = Ease.limit(coil * 0.85 + air * 0.95 + land * 0.45)
        p.blush = 0.42 * coil + 0.46 * air + 0.30 * land
        p.smile = 0.62

        // Soft front-paw touchdown accent lines right as front paws meet ground
        if t >= 0.76 && t < 0.88 {
            let puff = pow(Ease.limit(1 - (t - 0.76) / 0.12), 1.4) * 0.50
            p.slapL = puff
            p.slapR = puff
        }
        return p
    }

    // Easter Egg 1: Authentic feline hind-leg ear scratch!
    // Kitten tilts its head down to meet its lifted left hind paw, rapidly scratches
    // the folded ear 5 times while squinting happily, sets foot down, and shakes its head.
    static func earScratch(_ t: Double) -> Posture {
        var p = sit(t * 2.4, false)
        let lean = hold(t, 0.04, 0.16, 0.66, 0.78)
        let scratch = hold(t, 0.16, 0.24, 0.62, 0.70)
        let thump = sin((t - 0.18) * Ease.tau * 7.5)
        let kick = max(0, thump) * scratch
        let shake = hold(t, 0.79, 0.83, 0.91, 0.96) * S((t - 0.79) * 18)

        // Hunch & lean head down-left to meet the lifted hind foot naturally (no leg over-stretch)
        p.hips += V(-1.8 * lean, 1.5 * lean, 1.5 * lean)
        p.chest += V(-2.2 * lean + 0.6 * kick, -4.2 * lean - 0.8 * kick, 2.2 * lean)
        p.head += V(8.5 * lean + 0.9 * kick, -12.5 * lean - 1.2 * kick, 3.2 * lean)
        p.hipTilt = -0.22 * lean
        p.chestTilt = -0.18 * lean + 0.06 * kick
        p.look = V(
            -0.32 * lean + 0.28 * shake,
            0.34 * lean + 0.06 * kick,
            0.48 * lean + 0.06 * kick + 0.36 * shake
        )

        // Support weight steadily on front paws (right front paw slightly wider for balance)
        p.fl = V(6.5, 0, 17.5)
        p.fr = V(-10.5, 0, 16.5)

        // Lift left hind leg right up to the folded left ear and rapidly thump-scratch!
        let restBL = p.bl
        let scratchBL = V(17.5 + 1.8 * kick, 25.5 + 8.5 * kick, 5.5 + 4.8 * kick)
        p.bl = V.mix(restBL, scratchBL, lean)
        p.curlBL = (0.32 + 0.52 * kick) * lean

        // Fold left ear tightly under the scratching toes, then flop both ears during head shake
        p.earL += 0.88 * lean + 0.18 * kick + shake * 0.38
        p.earR += 0.14 * lean - shake * 0.38
        p.spreadL += 0.28 * lean + abs(shake) * 0.34
        p.spreadR += abs(shake) * 0.34

        p.tail(0.78 - 0.12 * lean, -0.45 * lean, 0.75, 0.48 * S(t * 8))
        p.tiltTip = 0.55 * lean * S(t * 12)
        p.happy = 0.82 * lean
        p.open = 1 - 0.85 * lean
        p.blush = 0.62 * lean
        p.smile = 0.78
        return p
    }

    // Easter Egg 2: Kitten suddenly spots an invisible floating speck/butterfly overhead,
    // tracks it with big sparkling eyes, rears up to bat at the air twice, then blinks innocently.
    static func peekBug(_ t: Double) -> Posture {
        var p = sit(t * 2.6, false)
        let track = hold(t, 0.03, 0.12, 0.78, 0.90)
        let rear = hold(t, 0.30, 0.40, 0.66, 0.78)
        let bat1 = bump(t, 0.45, 0.075)
        let bat2 = bump(t, 0.59, 0.075)
        let sweep = S((t - 0.05) * 1.25)

        // Lift chest & gaze upward tracking the imaginary floating butterfly
        p.hips.y += 1.2 * rear
        p.chest += V(1.6 * sweep * track, 6.8 * rear, -1.8 * rear)
        p.head += V(2.4 * sweep * track, 7.2 * rear + 1.5 * track, -2.2 * rear)
        p.chestTilt = 0.14 * sweep * track
        p.look = V(
            0.38 * sweep * track,
            -0.38 * track - 0.14 * rear,
            0.20 * sweep * track
        )
        p.gazeX = 0.55 * sweep * track
        p.gazeY = -0.78 * track

        // Alternating cute upward air-swats with front paws
        let idleL = p.fl
        let idleR = p.fr
        let upL = V(12 + 3 * bat1, 34 + 15 * bat1, 22 + 6 * bat1)
        let upR = V(-12 - 3 * bat2, 34 + 15 * bat2, 22 + 6 * bat2)
        p.fl = V.mix(idleL, upL, Ease.limit(rear * 0.75 + bat1))
        p.fr = V.mix(idleR, upR, Ease.limit(rear * 0.75 + bat2))
        p.curlFL = (0.28 + 0.55 * bat1) * Ease.limit(rear + bat1)
        p.curlFR = (0.28 + 0.55 * bat2) * Ease.limit(rear + bat2)

        // Innocent double-blink at the end ("nothing happened!")
        let blinkEnd = bump(t, 0.85, 0.032) + bump(t, 0.93, 0.032)
        p.open = Ease.limit(1 - 0.92 * blinkEnd)
        p.ears(0.26 * track + 0.12 * rear, 0.24 * track)
        p.tail(0.75 + 0.25 * track, 0.35 * sweep * track, 0.72, 0.45 * S(t * 7))
        p.tiltTip = 0.58 * track * S(t * 10)
        p.spark = Ease.limit(0.95 * track)
        p.blush = 0.52 * track + 0.35 * rear
        p.smile = 0.72
        p.pupil = 0.95 * track
        return p
    }

    // Blissful petting / head-scritches reaction: leans cheek and crown affectionately
    // into the cursor, closes eyes into happy crescents, arches gently with purr breathing,
    // raises a swaying question-mark tail, and emits warm hearts.
    static func pet(_ time: Double, lean: Double, sitting: Bool) -> Posture {
        var p = sitting ? sit(time * 0.85, false) : idle(time * 0.85)
        let sway = S(time * 0.55)
        let purr = S(time * 4.2)
        let tilt = Ease.bound(lean, -1, 1)

        if sitting {
            p.chest += V(1.6 * tilt, 2.0 + 0.55 * purr, 1.5)
            p.head += V(3.8 * tilt + 1.0 * sway, 2.6 + 0.45 * purr, 2.2)
            p.chestTilt = 0.14 * tilt
            p.look = V(-0.18 * tilt, -0.24 + 0.04 * purr, 0.28 * tilt + 0.08 * sway)
            p.tail(0.42, 2.15 + 0.16 * sway, 0.48, -1.65 + 0.38 * S(time * 0.9))
        } else {
            p.hips += V(-1.0 * tilt, 1.8 + 0.45 * purr, 1.2)
            p.chest += V(1.8 * tilt, 3.2 + 0.65 * purr, 0.6)
            p.head += V(3.6 * tilt + 1.0 * sway, 3.0 + 0.50 * purr, 1.6)
            p.chestTilt = 0.15 * tilt
            p.hipTilt = -0.08 * tilt
            p.look = V(-0.20 * tilt, -0.26 + 0.04 * purr, 0.30 * tilt + 0.08 * sway)
            p.tail(1.24, 0.22 * sway, 0.58, 0.44 * S(time * 1.1))
        }
        p.ears(0.24 + 0.04 * purr, 0.28)
        p.tiltTip = 0.46 * S(time * 1.3)
        p.scale = 1 + 0.024 * purr
        p.happy = 0.94
        p.open = 0.08
        p.blush = 0.86
        p.smile = 0.96
        p.hearts = 0.84
        p.phase = time * 1.15
        return p
    }

    // Sudden surprise mini-hop ("Halloween cat" quick arch): brief arched spine,
    // crisp small vertical hop, airplane ears, puffed upright tail, wide hunter pupils,
    // then cushioned landing and quick composed recovery.
    static func startle(_ t: Double) -> Posture {
        var p = Posture.stand()
        let pop = hold(t, 0, 0.12, 0.30, 0.52)
        let hop = lift(Ease.limit((t - 0.05) / 0.34))
        let land = bump(t, 0.44, 0.09)

        p.offset.y = 17 * hop
        p.hips = V(0, 28 + 6.8 * pop - 3.5 * land, -16.5 + 4.6 * pop)
        p.chest = V(0, 29.5 + 4.8 * pop - 4.8 * land, 14 - 3.8 * pop)
        p.head = V(0, 53 - 3.5 * pop - 5.2 * land, 23 + 2.8 * pop)
        p.look = V(0, 0.14 * pop, 0.06 * S(t * 9) * pop)

        // Paws splay slightly during the crisp startled jump
        p.fl = V(11.5, 6 * hop, 16.5 + 3 * pop)
        p.fr = V(-11.5, 6 * hop, 16.5 + 3 * pop)
        p.bl = V(12.2, 5 * hop, -15.5 - 2 * pop)
        p.br = V(-12.2, 5 * hop, -15.5 - 2 * pop)
        let c = 0.35 * hop
        p.curlFL = c
        p.curlFR = c
        p.curlBL = c
        p.curlBR = c

        p.ears(0.55 * pop + 0.18 * land, 0.52 * pop + 0.14 * land)
        p.tail(1.48 * pop + 0.87 * (1 - pop), 0, 1.25 * pop + 0.83 * (1 - pop), -0.25 * pop)
        p.scale = 1 + 0.06 * hop - 0.08 * land
        p.open = 1.08
        p.pupil = Ease.limit(pop * 1.1)
        p.spark = Ease.limit(pop)
        p.blush = 0.25 * pop
        return p
    }
}
