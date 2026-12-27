import Foundation
import CoreGraphics

// OysterCat 2.0 3D Poses & Smooth Kinematics Bridge.
// Extends `Moves` with 11 expressive feline postures and provides `CatKinematicsBridge`
// for zero-snap Posture blending, continuous locomotion phase, 3D yaw steering, and cursor gaze.
extension Moves {
    /// Head lowered toward the floor food bowl with rhythmic chewing nods and happy ear twitches.
    static func eatAtBowl(_ t: Double) -> Posture {
        let chew = S(t * 2.1)
        let bite = max(0.0, chew)
        let breath = 0.5 - 0.5 * C(t * 0.7)
        let earTwitch = bump(Ease.fraction(t * 0.45), 0.62, 0.08)

        var p = Posture.stand()
        p.hips = V(0, 26.5 + 0.8 * breath, -16.5)
        p.chest = V(0, 20.5 + 0.9 * breath - 0.8 * bite, 13.5)
        p.head = V(0.5 * S(t * 0.9), 18.8 - 2.2 * bite, 31.8 + 1.2 * bite)
        p.look = V(0.04 * S(t * 0.8), 0.46 + 0.14 * bite, 0.05 * chew)
        p.fl = V(10.5, 0, 18.0)
        p.fr = V(-10.5, 0, 18.0)
        p.bl = V(10.0, 0, -16.5)
        p.br = V(-10.0, 0, -16.5)
        p.scale = 1.0 + 0.015 * breath
        p.mouth = 0.34 * bite
        p.open = 0.42 - 0.22 * bite
        p.happy = 0.52 + 0.18 * bite
        p.smile = 0.72
        p.blush = 0.42
        p.earL = 0.14 + 0.22 * earTwitch
        p.earR = 0.14 + 0.14 * bump(Ease.fraction(t * 0.45 + 0.25), 0.45, 0.07)
        p.spreadL = 0.16 + 0.18 * earTwitch
        p.spreadR = 0.16
        p.tail(0.78 + 0.12 * breath, 0.32 * S(t * 0.85), 0.72, 0.48 * S(t * 0.85 - 0.18))
        p.ripple = 0.10
        p.wave = Ease.tau * t * 0.8
        p.tiltTip = 0.30 * S(t * 1.1)
        return p
    }

    /// Authentic supine belly-up roll (`roll = .pi`) with head naturally turned sideways/upward,
    /// soft belly breathing, and paws gently curled in the air.
    static func bellyUp(_ t: Double) -> Posture {
        let breath = 0.5 - 0.5 * C(t * 0.52)
        let sway = S(t * 0.34)
        let kneadL = 0.5 + 0.5 * S(t * 1.15)
        let kneadR = 0.5 + 0.5 * S(t * 1.15 + 0.42)

        var p = Posture.stand()
        // In `roll = .pi`, model-space +y points toward the floor and -y points up into the air.
        p.roll = Double.pi
        p.pivot = 14.0
        p.offset.y = 4.0
        p.hips = V(0, 17.0 - 0.8 * breath, -13.5)
        p.chest = V(0.6 * sway, 17.0 - 1.4 * breath, 13.5)
        p.head = V(2.4 * sway, 22.5, 29.5)
        p.look = V(0.32 + 0.16 * sway, 0.46 + 0.06 * breath, -0.26 + 0.12 * sway)

        // Curled paws dangling adorably in the air
        p.fl = V(13.5 + 1.4 * kneadL, -13.5 - 2.2 * kneadL, 19.5 + 1.8 * kneadL)
        p.fr = V(-13.5 - 1.4 * kneadR, -12.5 - 2.2 * kneadR, 19.5 + 1.8 * kneadR)
        p.bl = V(14.0, -9.5 - 1.5 * kneadR, -13.5 + 1.5 * kneadR)
        p.br = V(-14.0, -9.5 - 1.5 * kneadL, -13.5 + 1.5 * kneadL)
        p.curlFL = 0.82 + 0.10 * kneadL
        p.curlFR = 0.82 + 0.10 * kneadR
        p.curlBL = 0.76
        p.curlBR = 0.76

        p.scale = 1.0 + 0.030 * breath
        p.ears(0.24, 0.28)
        p.open = 0.16
        p.happy = 0.86
        p.smile = 0.90
        p.blush = 0.72
        p.tail(0.34, 0.28 * sway, 0.45, -0.78 + 0.30 * C(t * 0.48))
        p.tiltTip = 0.36 * S(t * 0.8)
        return p
    }

    /// Classic feline downward-dog stretch: chest low, forepaws extended far forward,
    /// hips raised high, and tail arched proudly overhead.
    static func stretchBow(_ t: Double) -> Posture {
        let cycle = Ease.fraction(t * 0.36)
        let deep = hold(cycle, 0.08, 0.28, 0.74, 0.94)
        let breath = 0.5 - 0.5 * C(t * 0.8)
        let yawn = hold(cycle, 0.32, 0.44, 0.58, 0.70)

        var p = Posture.stand()
        p.hips = V(0, 29.0 + 10.2 * deep + 1.0 * breath, -16.5 - 4.2 * deep)
        p.chest = V(0, 29.0 - 16.0 * deep + 0.8 * breath, 14.0 + 3.5 * deep)
        p.head = V(0, 51.0 - 23.5 * deep, 23.5 + 6.5 * deep)
        p.look = V(0.05 * S(t * 0.7), -0.28 * deep, 0.05 * S(t * 0.9))

        p.fl = V(9.2 - 1.2 * deep, 0, 17.5 + 19.5 * deep)
        p.fr = V(-9.2 + 1.2 * deep, 0, 17.5 + 19.5 * deep)
        p.bl = V(10.0, 0, -17.0 - 2.5 * deep)
        p.br = V(-10.0, 0, -17.0 - 2.5 * deep)
        p.curlFL = 0.16 * deep
        p.curlFR = 0.16 * deep

        p.scale = 1.0 + 0.045 * deep
        p.tail(1.05 + 0.48 * deep, 0.12 * S(t * 0.7), 0.72 + 0.32 * deep, -0.35 + 0.25 * S(t * 1.2))
        p.tiltTip = 0.42 * deep * S(t * 2.4)
        p.ears(0.18 * deep, 0.22 * deep)
        p.open = 1.0 - 0.82 * deep
        p.happy = 0.75 * deep
        p.mouth = 0.55 * yawn
        p.smile = 0.70
        p.blush = 0.45 * deep
        return p
    }

    /// Cozy tucked bread-loaf posture with all four paws neatly folded under the chest & flanks.
    static func loaf(_ t: Double) -> Posture {
        let u = Ease.fraction(t * 0.24)
        let breath = 0.5 - 0.5 * C(u * 2.0)
        let sway = S(u)
        let blink = hold(u, 0.34, 0.38, 0.42, 0.48)

        var p = Posture.stand()
        p.hips = V(0, 14.5 + 0.85 * breath, -12.0)
        p.chest = V(0, 17.8 + 1.15 * breath, 10.0)
        p.head = V(0.7 * sway, 40.8 + 0.65 * breath, 17.8)
        p.look = V(0.14 * sway, 0.05 + 0.03 * breath, 0.06 * sway)

        // Paws tucked snugly underneath
        p.fl = V(6.6, 0, 11.2)
        p.fr = V(-6.6, 0, 11.2)
        p.bl = V(12.2, 0, -6.5)
        p.br = V(-12.2, 0, -6.5)
        p.curlFL = 0.76
        p.curlFR = 0.76
        p.curlBL = 0.72
        p.curlBR = 0.72

        p.scale = 1.0 + 0.024 * breath
        p.tail(-0.10, 2.26 + 0.06 * sway, 0.14, -2.08 + 0.20 * S(u - 0.12))
        p.tiltTip = 0.18 * S(u * 1.5)
        p.ears(0.10 + 0.04 * breath, 0.12)
        p.open = max(0.08, 0.64 - 0.56 * blink)
        p.happy = 0.38
        p.smile = 0.60
        p.blush = 0.34
        return p
    }

    /// Sitting inside a cardboard box with front paws resting on the rim and a curious head bob.
    static func boxPeek(_ t: Double) -> Posture {
        let u = Ease.fraction(t * 0.30)
        let peek = S(u)
        let bob = 0.5 - 0.5 * C(u * 2.0)
        let blink = hold(u, 0.70, 0.73, 0.76, 0.80)

        var p = Posture.stand()
        p.hips = V(0, 14.0, -7.0)
        p.chest = V(0.7 * peek, 35.5 + 1.4 * bob, 4.5)
        p.head = V(1.8 * peek, 64.0 + 2.4 * bob, 14.2)
        p.look = V(0.32 * peek, -0.08 + 0.08 * bob, 0.15 * peek)

        // Forepaws perched high on the front box rim
        p.fl = V(10.8, 22.0 + 0.9 * bob, 22.5)
        p.fr = V(-10.8, 22.0 + 0.9 * bob, 22.5)
        p.bl = V(13.0, 0, -3.5)
        p.br = V(-13.0, 0, -3.5)
        p.curlFL = 0.44
        p.curlFR = 0.44

        p.scale = 1.0 + 0.014 * bob
        p.tail(0.18, 2.15 + 0.18 * peek, 0.35, -1.75 + 0.28 * S(u * 1.4))
        p.earL = 0.06 + 0.16 * bump(u, 0.25, 0.08)
        p.earR = 0.06 + 0.16 * bump(u, 0.55, 0.08)
        p.spreadL = 0.10
        p.spreadR = 0.10
        p.open = 1.0 - 0.92 * blink
        p.pupil = 0.56
        p.spark = 0.62
        p.smile = 0.64
        p.blush = 0.38
        return p
    }

    /// KuroCat homage: sitting upright behind the typing desk with alternating keystroke paw taps.
    static func typingDesk(_ t: Double, leftTap: Double, rightTap: Double, lookX: Double) -> Posture {
        let lTap = Ease.limit(leftTap)
        let rTap = Ease.limit(rightTap)
        let active = max(lTap, rTap)
        let breath = 0.5 - 0.5 * C(t * 0.55)
        let idleHover = S(t * 1.4) * 1.2
        let lx = Ease.bound(lookX, -0.65, 0.65)

        var p = Posture.stand()
        p.hips = V(0, 15.0, -6.5)
        p.chest = V(1.1 * (rTap - lTap), 37.5 + 0.9 * breath - 0.7 * active, 5.2)
        p.head = V(1.8 * lx + 0.8 * (rTap - lTap), 65.2 + 0.6 * breath - 1.4 * active, 14.5)
        p.chestTilt = 0.12 * (lTap - rTap)
        p.look = V(lx * 0.55, 0.12 + 0.08 * active, 0.11 * (lTap - rTap))
        p.gazeX = lx * 0.7
        p.gazeY = 0.18 + 0.15 * active

        // Hovering front paws snapping down onto the mechanical keyboard
        p.fl = V(10.6, 28.5 - 7.8 * lTap + idleHover * (1.0 - lTap), 24.5 + 3.2 * lTap)
        p.fr = V(-10.6, 28.5 - 7.8 * rTap - idleHover * (1.0 - rTap), 24.5 + 3.2 * rTap)
        p.bl = V(14.5, 0, 2.0)
        p.br = V(-14.5, 0, 2.0)
        p.curlFL = 0.24 + 0.42 * lTap
        p.curlFR = 0.24 + 0.42 * rTap
        p.slapL = lTap > 0.62 ? Ease.limit((lTap - 0.62) * 2.2) * 0.65 : 0.0
        p.slapR = rTap > 0.62 ? Ease.limit((rTap - 0.62) * 2.2) * 0.65 : 0.0

        p.scale = 1.0 + 0.015 * breath - 0.018 * active
        p.tail(0.22, 2.15 + 0.22 * S(t * 0.9), 0.36, -1.75 + 0.38 * S(t * 1.3))
        p.ears(0.08 + 0.10 * active, 0.12 + 0.08 * active)
        p.open = 1.0 - hold(Ease.fraction(t * 0.22), 0.42, 0.45, 0.47, 0.51)
        p.spark = 0.38 + 0.45 * active
        p.smile = 0.66
        p.blush = 0.34 + 0.24 * active
        return p
    }

    /// Liquid elongated dangling cat when picked up by the user, with relaxed swaying dangling legs.
    static func pickedUp(_ t: Double, swayX: Double) -> Posture {
        let sway = Ease.bound(swayX, -1.2, 1.2) + 0.20 * sin(t * 3.6)
        let kick = sin(t * 5.2)

        var p = Posture.stand()
        p.ground = 0.0
        p.scale = 1.24
        p.offset.y = 8.0
        p.chest = V(0.8 * sway, 55.0, 4.0)
        p.head = V(1.6 * sway, 78.0, 9.5)
        p.hips = V(5.8 * sway, 21.5, -4.5)
        p.hipTilt = 0.16 * sway
        p.chestTilt = 0.08 * sway
        p.look = V(0.16 * sway, 0.12, -0.18 * sway)

        // Dangling front and elongated hind limbs
        p.fl = V(11.5 + 2.4 * sway, 32.0 + 1.8 * kick, 13.5)
        p.fr = V(-11.5 + 2.4 * sway, 32.0 - 1.8 * kick, 13.5)
        p.bl = V(8.8 + 7.5 * sway, 1.5 + 2.2 * kick, -5.5)
        p.br = V(-8.8 + 7.5 * sway, 1.5 - 2.2 * kick, -5.5)
        p.curlFL = 0.66
        p.curlFR = 0.66
        p.curlBL = 0.74
        p.curlBR = 0.74

        p.tail(-0.92, 0.35 * sway, 0.18, 0.65 * sway + 0.25 * sin(t * 2.8))
        p.ears(0.32, 0.40)
        p.open = 1.0
        p.pupil = 0.68
        p.blush = 0.40
        p.smile = 0.15
        return p
    }

    /// Cozy relaxed side-lying basking sprawl in a warm sunbeam.
    static func baskSun(_ t: Double) -> Posture {
        let breath = 0.5 - 0.5 * C(t * 0.46)
        let lazy = S(t * 0.28)

        var p = Posture.stand()
        p.roll = 1.18
        p.pivot = 12.0
        p.offset.y = 3.5
        p.hips = V(-2.0, 12.5 + 0.8 * breath, -15.5)
        p.chest = V(-1.5, 13.5 + 1.2 * breath, 12.5)
        p.head = V(1.5, 24.0 + 0.6 * breath, 26.5)
        p.look = V(0.24 + 0.08 * lazy, 0.24 + 0.04 * breath, -0.18)

        p.fl = V(13.5, -5.0, 26.0 + 1.5 * breath)
        p.fr = V(-12.0, -3.0, 24.0)
        p.bl = V(14.5, -4.5, -18.0)
        p.br = V(-12.5, -2.5, -16.5)
        p.curlFL = 0.38
        p.curlFR = 0.46
        p.curlBL = 0.34
        p.curlBR = 0.40

        p.scale = 1.0 + 0.032 * breath
        p.tail(0.10, 0.32 * lazy, 0.30, -0.62 + 0.26 * S(t * 0.42))
        p.tiltTip = 0.28 * S(t * 0.6)
        p.ears(0.20, 0.24)
        p.open = 0.06
        p.happy = 0.92
        p.smile = 0.88
        p.blush = 0.72
        return p
    }

    /// Proud trotting/bouncing celebration pose with glowing hearts and stars.
    static func celebrateCatch(_ t: Double) -> Posture {
        let step = Ease.fraction(t * 2.2)
        let bounce = abs(sin(t * Double.pi * 2.2))
        let sway = S(t * 1.1)
        let lLift = max(0.0, sin(t * Ease.tau * 2.2))
        let rLift = max(0.0, -sin(t * Ease.tau * 2.2))

        var p = Posture.stand()
        p.offset.y = 7.2 * bounce
        p.hips = V(-1.4 * sway, 29.0 + 2.0 * bounce, -16.0)
        p.chest = V(1.6 * sway, 33.5 + 2.6 * bounce, 14.5)
        p.head = V(2.0 * sway, 58.0 + 3.2 * bounce, 22.0)
        p.chestTilt = 0.14 * sway
        p.look = V(0.18 * sway, -0.16, 0.14 * sway)

        p.fl = V(10.0, 11.5 * lLift, 18.0 + 5.5 * lLift)
        p.fr = V(-10.0, 11.5 * rLift, 18.0 + 5.5 * rLift)
        p.bl = V(10.0, 6.5 * rLift, -16.5 + 3.0 * rLift)
        p.br = V(-10.0, 6.5 * lLift, -16.5 + 3.0 * lLift)
        p.curlFL = 0.55 * lLift
        p.curlFR = 0.55 * rLift

        p.scale = 1.0 + 0.04 * bounce
        p.tail(1.42, 0.24 * sway, 0.55, 0.45 * S(step))
        p.tiltTip = 0.50 * S(t * 2.6)
        p.ears(0.10, 0.14)
        p.open = 0.18
        p.happy = 0.88
        p.smile = 1.0
        p.blush = 0.82
        p.spark = 0.85
        p.hearts = 0.90
        p.stars = 0.75
        p.phase = t * 1.35
        return p
    }

    /// Sitting casually licking a raised paw to cover up a missed pounce, with rosy blush and sideways glance.
    static func embarrassedMiss(_ t: Double) -> Posture {
        let u = Ease.fraction(t * 0.42)
        let lick = 0.5 - 0.5 * C(u * 3.0)
        let glance = S(t * 0.55)

        var p = sit(t * 0.8, false)
        p.head += V(2.0, -3.5 - 1.6 * lick, 2.2)
        p.look = V(0.28 + 0.16 * glance, 0.24 + 0.12 * lick, -0.14)
        p.gazeX = 0.65 * glance
        p.gazeY = -0.15

        // Raise front-left paw neatly near muzzle as if grooming casually
        p.fl = V(8.2, 34.5 + 2.2 * lick, 21.5)
        p.groom = 0.72
        p.curlFL = 0.58 + 0.14 * lick
        p.mouth = 0.28 * lick

        p.ears(0.30, 0.36)
        p.tail(0.08, 2.28, 0.28, -1.95 + 0.42 * S(t * 1.4))
        p.tiltTip = 0.48 * S(t * 1.8)
        p.open = 0.70 - 0.25 * lick
        p.happy = 0.22
        p.smile = 0.36
        p.blush = 0.94
        return p
    }

    /// Curled sluggish resting pose with droopy airplane ears, slight shiver, and dizzy eyes.
    static func sickPose(_ t: Double) -> Posture {
        let breath = 0.5 - 0.5 * C(t * 0.42)
        let shiver = sin(t * 20.0) * 0.45

        var p = Posture.stand()
        p.hips = V(4.0 + shiver * 0.4, 12.0 + 0.7 * breath, -14.0)
        p.chest = V(-1.0 + shiver * 0.5, 13.0 + 0.85 * breath, 6.0)
        p.head = V(2.0 + shiver * 0.6, 25.5 - 0.55 * breath, 22.0)
        p.look = V(0.42, 0.24 + 0.04 * breath, 0.16)

        p.fl = V(11.0, 0, 10.0)
        p.fr = V(-4.5, 0, 11.5)
        p.bl = V(15.5, 0, -2.0)
        p.br = V(-9.5, 0, -9.5)
        p.curlFL = 0.74
        p.curlFR = 0.74
        p.curlBL = 0.68
        p.curlBR = 0.68

        p.scale = 0.98 + 0.020 * breath
        p.tail(-0.18, 1.62, 0.08, 2.15)
        p.ears(0.74, 0.70)
        p.open = 0.24
        p.dizzy = 0.65
        p.phase = t * 0.52
        p.blush = 0.36
        p.smile = 0.0
        return p
    }
}

// MARK: - PawCursor-Identical 3D Kitten Kinematics Bridge

/// Wraps the genuine PawCursor 2.0 `Kitten` engine (`Pursuit` + `Footwork.plant()` + `Moves` + `enliven()`)
/// so every OysterCat moves, turns, swats, rolls, purrs, washes, kneads, pounces, and sleeps with
/// 100% identical smoothness and zero-slip world-locked paws, while seamlessly blending OysterCat's
/// furniture & care postures (`eatAtBowl`, `playBox`, `typingDesk`, `pickedUp`).
final class CatKinematicsBridge {
    let kitten = Kitten()
    private(set) var lastPose = Posture.stand()
    private(set) var renderedX: Double = 0
    private(set) var renderedY: Double = 0
    private var initialized = false
    private var lastState: CatBehaviorState = .sit
    private var specialBlend: Double = 0
    private var lastSpecialPose = Posture.stand()
    private var swayFilter: Double = 0
    private var prevX: Double = 0

    // Smooth eye-gaze & external-state crossfade filters (eliminates all 1-frame snaps!)
    private var gazeSmoothX: Double = 0
    private var gazeSmoothY: Double = 0
    private var gazeWeight: Double = 0
    private var externalCrossfadeFrom = Posture.stand()
    private var externalCrossfadeTime: Double = 1.0

    // Step-by-step arrival state so returning to bed/bowl/box/tree ALWAYS walks via Kitten Pursuit + Footwork
    // instead of gliding in a frozen resting/furniture pose!
    private var arrivedAtGoal = false
    private var arrivalDemoFired = false
    private var lastGoalX: Double = 0
    private var lastGoalY: Double = 0
    private var settledSteerX: Double = 0
    private var settledSteerY: Double = 0
    private var perchLift: Double = 0
    private var wasExternalPosition = false

    /// True ONLY when the cat has finished walking to its bed/furniture/patrol spot and settled.
    /// Ensures AppController never throttles frame rate to 48ms while the cat is still walking back to bed!
    var isAtDestination: Bool { arrivedAtGoal && kitten.path.speed < 24.0 }

    func reset(facingRight: Bool = true) {
        initialized = false
        specialBlend = 0
        lastSpecialPose = Posture.stand()
        swayFilter = 0
        gazeSmoothX = 0
        gazeSmoothY = 0
        gazeWeight = 0
        externalCrossfadeTime = 1.0
        lastState = .sit
        lastPose = Posture.stand()
        arrivedAtGoal = false
        arrivalDemoFired = false
        perchLift = 0
        wasExternalPosition = false
    }

    @discardableResult
    func step(
        cat: CatModel,
        dt: Double,
        time: Double,
        cursorPos: CGPoint,
        typingLeft: Double,
        typingRight: Double,
        floorY: Double,
        screenWidth: Double = 1440.0,
        screenHeight: Double = 900.0,
        unit: Double = 1.16,
        press: Int = 0,
        scroll: Int = 0,
        grab: Bool = false,
        toy: Int = 0,
        followCursorDirectly: Bool = false
    ) -> Posture {
        let clampedDt = max(0.001, min(0.06, dt))
        let u = max(0.6, unit)
        let stateChanged = (cat.state != lastState)
        let clampedMinX = 56.0
        let clampedMaxX = max(clampedMinX + 120.0, screenWidth - 56.0)
        let dockBandMinY = max(60.0, floorY - 34.0) // Limited vertical patrol right above macOS Dock

        // Truly external/carried states where GameEngine owns screen position directly
        let isExternalPos = (cat.state == .pickedUp || cat.state == .rideVacuum || cat.state == .falling || cat.state == .typingDesk)
        let isElevatedPerch = (cat.state == .climbTree || cat.state == .perchWindow)

        // When entering or returning from pickedUp / vacuum / falling, smoothly crossfade poses
        // and land Kitten cleanly at current screen spot so it walks step-by-step without snapping!
        if initialized && wasExternalPosition != isExternalPos {
            externalCrossfadeFrom = lastPose
            externalCrossfadeTime = 0.0
        }
        if initialized && wasExternalPosition && !isExternalPos {
            let landX = Ease.bound(renderedX, clampedMinX, clampedMaxX)
            let landY = Ease.bound(renderedY, dockBandMinY, floorY)
            let landGround = V(landX / u, 0, landY / (u * Axes.below))
            kitten.path.landAt(landGround, facing: kitten.path.yaw, carryVel: .zero)
            kitten.x = landX
            kitten.y = landY
            arrivedAtGoal = false
            arrivalDemoFired = false
        }
        wasExternalPosition = isExternalPos

        let goalX: Double
        let goalY: Double
        if followCursorDirectly {
            goalX = Ease.bound(Double(cursorPos.x), clampedMinX, clampedMaxX)
            goalY = Ease.bound(Double(cursorPos.y), dockBandMinY, floorY)
        } else if isExternalPos {
            goalX = Ease.bound(cat.x, clampedMinX, clampedMaxX)
            goalY = max(60.0, min(floorY, floorY - cat.y))
        } else {
            // Walk step-by-step on the Dock Home Strip to every destination (cat bed, bowl, box, tree base, patrol spot)
            goalX = Ease.bound(cat.targetX, clampedMinX, clampedMaxX)
            let groundTargetOffset = isElevatedPerch ? 0.0 : min(34.0, max(0.0, cat.targetY))
            goalY = Ease.bound(floorY - groundTargetOffset, dockBandMinY, floorY)
        }

        if !initialized {
            // Initialize Kitten right at the cat's starting Dock position
            let startX = Ease.bound(cat.x, clampedMinX, clampedMaxX)
            let startY = Ease.bound(floorY - min(34.0, max(0.0, cat.y)), dockBandMinY, floorY)
            let startPixels = V(startX, 0, startY)
            let startGround = V(startX / u, 0, startY / (u * Axes.below))
            kitten.reset(startGround, startPixels, time)
            kitten.path.landAt(startGround, facing: cat.facingRight ? 0.82 : -0.82, carryVel: .zero)
            kitten.x = startX
            kitten.y = startY
            renderedX = startX
            renderedY = startY
            prevX = startX
            lastGoalX = goalX
            lastGoalY = goalY
            lastState = cat.state
            arrivedAtGoal = hypot(goalX - startX, goalY - startY) <= 20.0
            let holdDist = Pursuit.radius * u
            settledSteerX = startX + sin(kitten.path.yaw) * holdDist
            settledSteerY = startY + cos(kitten.path.yaw) * holdDist * Axes.below
            initialized = true
        }

        let goalMoved = hypot(goalX - lastGoalX, goalY - lastGoalY) > 26.0
        if stateChanged || goalMoved {
            lastGoalX = goalX
            lastGoalY = goalY
            if stateChanged {
                lastState = cat.state
                arrivalDemoFired = false
            }
            if hypot(goalX - kitten.x, goalY - kitten.y) > 22.0 {
                arrivedAtGoal = false
            }
        }

        let steerX: Double
        let steerY: Double
        var useFastRest = false
        var demoCmd = ""

        if followCursorDirectly {
            // Explicit Feather Wand / Laser Pointer chase
            steerX = goalX
            steerY = goalY
            arrivedAtGoal = false
        } else if isExternalPos {
            steerX = goalX
            steerY = goalY
            arrivedAtGoal = true
        } else {
            let dx = goalX - kitten.x
            let dy = goalY - kitten.y
            let dist = hypot(dx, dy)

            if !arrivedAtGoal && dist <= 20.0 {
                arrivedAtGoal = true
                // Freeze a single stationary steer point at exact Pursuit.radius ahead of the nose
                // so Kitten decelerates naturally to a full stop with ZERO gliding/drifting.
                let holdDist = Pursuit.radius * u
                settledSteerX = goalX + sin(kitten.path.yaw) * holdDist
                settledSteerY = goalY + cos(kitten.path.yaw) * holdDist * Axes.below
            } else if arrivedAtGoal && dist > 38.0 {
                arrivedAtGoal = false
                arrivalDemoFired = false
            }

            if !arrivedAtGoal {
                // PHASE 1: Step-by-step walk/trot using the EXACT same PawCursor Pursuit + Footwork.plant() engine!
                // Project virtual lure Pursuit.radius past (goalX, goalY) so Kitten walks all the way to the bed/bowl center.
                let leadPx = Pursuit.radius * u * 0.96
                let nx = dx / max(0.001, dist)
                let ny = dy / max(0.001, dist)
                steerX = goalX + nx * leadPx
                steerY = goalY + ny * leadPx
                // fastRest=true during AI waypoint navigation disables mouse-hover petting deadzones & random pounces
                // while preserving 100% authentic step-by-step walk/trot/gallop gait and world-locked paws!
                useFastRest = true
            } else {
                // PHASE 2: Arrived at destination (cat bed / bowl / box / tree / patrol point) — stay planted, zero gliding!
                steerX = settledSteerX
                steerY = settledSteerY

                // For sleep / loaf / baskSun, fastRest smoothly transitions sit -> lieDown -> sleep right in the bed
                // and keeps the cat curled up peacefully instead of auto-waking or sliding.
                if cat.state == .sleep || cat.state == .loaf || cat.state == .baskSun {
                    useFastRest = true
                }

                // Trigger one-shot arrival demo ONLY once we have actually arrived (never while walking!)
                if !arrivalDemoFired && kitten.path.speed < 36.0 {
                    switch cat.state {
                    case .wash:            demoCmd = "wash"
                    case .knead:           demoCmd = "knead"
                    case .roll:            demoCmd = "roll"
                    case .pet:             demoCmd = "purr360"
                    case .swat:            demoCmd = "pawLeft"
                    case .celebrateCatch:  demoCmd = "pounce"
                    case .embarrassedMiss: demoCmd = "wash"
                    case .scaredHide:      demoCmd = "spinFall"
                    case .idle, .sit:
                        // Occasionally perform PawCursor's signature spontaneous feline quirks
                        // (hind-leg ear scratch or batting at an imaginary floating butterfly!)
                        let r = Double.random(in: 0.0..<1.0)
                        if r < 0.18 { demoCmd = "earScratch" }
                        else if r < 0.33 { demoCmd = "peekBug" }
                    default: break
                    }
                    arrivalDemoFired = true
                }
            }
        }

        // State-aware natural cat speed caps (in model units/sec):
        // Calm strolling back to bed/furniture stays in a cozy 4-beat walk; trot/run/zoomies stay legible & graceful.
        let stateMaxSpeed: Double
        if followCursorDirectly {
            stateMaxSpeed = 340.0
        } else {
            switch cat.state {
            case .zoomies:                        stateMaxSpeed = 420.0
            case .run, .chaseEvent, .scaredHide:  stateMaxSpeed = 320.0
            case .trot:                           stateMaxSpeed = 210.0
            case .stalkEvent:                     stateMaxSpeed = 105.0
            default:                              stateMaxSpeed = 125.0
            }
        }

        var frame = FrameInput()
        frame.time = time
        frame.dt = clampedDt
        frame.x = steerX
        frame.y = steerY
        frame.width = max(320.0, screenWidth)
        frame.height = max(240.0, screenHeight)
        frame.unit = u
        frame.press = press
        frame.scroll = scroll
        frame.grab = grab
        frame.toy = toy
        frame.toyReaction = (toy != 0)
        frame.fastRest = useFastRest
        frame.gentleWake = !followCursorDirectly
        frame.maxSpeed = stateMaxSpeed
        frame.demo = demoCmd
        frame.reset = false

        kitten.step(frame)

        // Keep horizontal sway smooth for PickedUp liquid dangling
        let dxRate = (cat.x - prevX) / clampedDt
        prevX = cat.x
        swayFilter = Ease.mix(swayFilter, Ease.bound(-dxRate * 0.003, -1.0, 1.0), Ease.follow(10.0, clampedDt))

        var outPose = kitten.pose

        // Smoothly layer custom OysterCat furniture/pickup postures ONLY when actually arrived & slowed down!
        let specialTarget: Posture?
        let readyForFurniture = isExternalPos || (arrivedAtGoal && kitten.path.speed < 32.0)
        if readyForFurniture {
            let sideSign: Double = kitten.path.yaw >= 0 ? 1.0 : -1.0
            switch cat.state {
            case .eatAtBowl:
                var sp = Moves.eatAtBowl(time)
                sp.yaw = sideSign * 1.08
                specialTarget = sp
            case .playBox:
                var sp = Moves.boxPeek(time)
                sp.yaw = sideSign * 0.24
                specialTarget = sp
            case .typingDesk:
                let relX = Ease.bound((Double(cursorPos.x) - cat.x) / 260.0, -0.6, 0.6)
                var sp = Moves.typingDesk(time, leftTap: typingLeft, rightTap: typingRight, lookX: relX)
                sp.yaw = 0.08
                specialTarget = sp
            case .pickedUp:
                var sp = Moves.pickedUp(time, swayX: swayFilter)
                sp.yaw = 0.14
                specialTarget = sp
            case .scratchPost:
                var sp = makeScratchPostPose(time)
                sp.yaw = sideSign * 1.05
                specialTarget = sp
            case .bellyUp:
                var sp = Moves.bellyUp(time)
                sp.yaw = sideSign * 0.42
                specialTarget = sp
            case .stretch:
                var sp = Moves.stretchBow(time)
                sp.yaw = sideSign * 1.02
                specialTarget = sp
            default:
                specialTarget = nil
            }
        } else {
            specialTarget = nil
        }

        // Seamless entry AND exit easing for custom furniture/pickup poses (body leads, tail follows — zero 1-frame snap!)
        if let target = specialTarget {
            lastSpecialPose = target
            specialBlend = Ease.mix(specialBlend, 1.0, Ease.follow(5.5, clampedDt))
            let bodyT = Ease.smooth(specialBlend)
            let tailT = Ease.smooth(Ease.limit(specialBlend * 1.18 - 0.18))
            outPose = Posture.mix(outPose, target, bodyT, tailT)
        } else {
            specialBlend = Ease.mix(specialBlend, 0.0, Ease.follow(4.8, clampedDt))
            if specialBlend > 0.004 {
                let bodyT = Ease.smooth(specialBlend)
                let tailT = Ease.smooth(Ease.limit(specialBlend * 1.12))
                outPose = Posture.mix(outPose, lastSpecialPose, bodyT, tailT)
            } else {
                specialBlend = 0.0
            }
        }

        // Smooth crossfade across sudden external drag/drop/vacuum transitions (0.32s cubic ease)
        if externalCrossfadeTime < 0.32 {
            externalCrossfadeTime += clampedDt
            let t = Ease.smooth(externalCrossfadeTime / 0.32)
            let tailT = Ease.smooth(Ease.limit((externalCrossfadeTime - 0.05) / 0.32))
            outPose = Posture.mix(externalCrossfadeFrom, outPose, t, tailT)
        }

        // Smooth vertical perch climb/descent ONLY after walking step-by-step to the base of the tree/window
        let targetPerchLift: Double = (isElevatedPerch && arrivedAtGoal) ? max(0.0, min(floorY - 60.0, cat.targetY)) : 0.0
        perchLift = Ease.mix(perchLift, targetPerchLift, Ease.follow(targetPerchLift > perchLift ? 6.5 : 8.5, clampedDt))
        if abs(perchLift - targetPerchLift) < 0.6 { perchLift = targetPerchLift }

        if isExternalPos {
            renderedX = Ease.bound(cat.x, clampedMinX, clampedMaxX)
            renderedY = max(60.0, min(floorY, floorY - cat.y))
        } else {
            // Ground walking & bed/furniture arrival ALWAYS come from Kitten's world-locked step-by-step position!
            renderedX = Ease.bound(kitten.x, clampedMinX, clampedMaxX)
            let baseGroundY = Ease.bound(kitten.y, dockBandMinY, floorY)
            renderedY = max(60.0, baseGroundY - perchLift)
        }

        // Smooth pure eye-gaze tracking toward the mouse cursor (eyes glide smoothly without snapping or moving body!)
        let canTrackEyes = (outPose.open > 0.25 && outPose.snooze < 0.25 && cat.state != .sleep && cat.state != .pickedUp)
        gazeWeight = Ease.mix(gazeWeight, canTrackEyes ? 1.0 : 0.0, Ease.follow(canTrackEyes ? 6.0 : 4.5, clampedDt))
        if gazeWeight > 0.01 {
            let headScreenX = renderedX
            let headScreenY = renderedY - 46.0
            let dx = Double(cursorPos.x) - headScreenX
            let dy = Double(cursorPos.y) - headScreenY
            let targetGX = Ease.bound(dx / 240.0, -0.95, 0.95)
            let targetGY = Ease.bound(dy / 220.0, -0.80, 0.70)
            gazeSmoothX = Ease.mix(gazeSmoothX, targetGX, Ease.follow(8.5, clampedDt))
            gazeSmoothY = Ease.mix(gazeSmoothY, targetGY, Ease.follow(8.5, clampedDt))
            outPose.gazeX = Ease.mix(outPose.gazeX, gazeSmoothX, gazeWeight)
            outPose.gazeY = Ease.mix(outPose.gazeY, gazeSmoothY, gazeWeight)
        }

        lastPose = outPose
        return outPose
    }

    private func makeScratchPostPose(_ t: Double) -> Posture {
        let wave = sin(t * Ease.tau * 2.4)
        let lScratch = max(0.0, wave)
        let rScratch = max(0.0, -wave)
        var p = Posture.stand()
        p.hips = V(0, 18.0, -10.0)
        p.chest = V(1.2 * wave, 42.5 + 1.8 * abs(wave), 4.0)
        p.head = V(1.0 * wave, 66.5, 11.5)
        p.chestTilt = 0.14 * wave
        p.look = V(0.08 * wave, -0.22, 0.08 * wave)
        p.fl = V(9.5, 42.0 + 11.0 * lScratch - 6.0 * rScratch, 24.0 + 2.5 * lScratch)
        p.fr = V(-9.5, 42.0 + 11.0 * rScratch - 6.0 * lScratch, 24.0 + 2.5 * rScratch)
        p.bl = V(11.5, 0, -10.5)
        p.br = V(-11.5, 0, -10.5)
        p.curlFL = 0.35 + 0.45 * lScratch
        p.curlFR = 0.35 + 0.45 * rScratch
        p.tail(1.08, 0.25 * wave, 0.62, 0.40 * cos(t * 5.0))
        p.ears(0.16, 0.18)
        p.happy = 0.55
        p.open = 0.45
        p.smile = 0.74
        p.blush = 0.48
        return p
    }
}
