import Foundation
import CoreGraphics
import ImageIO

// Procedural 13-coat fur shading (12 realistic breeds + Kael's Cyber Egyptian Cat)
// plus dynamic `.oystercat` JSON custom skin support, facial mask, eye/pupil/glint,
// ear & paw pads, cyber pyramid crown loader, and portrait icon cache.
extension Cat {
    static let furs: [UInt32] = [
        0x181622, 0xff9d49, 0xfffdf8, 0xfff1d8, 0xc8cfd8, 0xc0906b,
        0xf5dfc0, 0xfffdf9, 0xfffaf2, 0x768296, 0xffdfb0, 0xf7f9fc,
        0x141924 // 12: Cyber Egyptian (deep obsidian)
    ]
    static let marks: [UInt32] = [
        0x050505, 0xc15b27, 0x868a94, 0x322b37, 0x424855, 0x4d3027,
        0x422d32, 0x221f2b, 0x6a4a3b, 0x525d70, 0x9e602e, 0x757f90,
        0x29f2e8 // 12: Cyber Egyptian (glowing cyan circuit markings)
    ]
    static let irises: [UInt32] = [
        0xffcc53, 0xffedaf, 0x55c8c5, 0xe6ba50, 0xc1df74, 0xcfde78,
        0x5dcafa, 0x88df74, 0x48b0fa, 0xf5a638, 0x5ad67c, 0x50d68a,
        0x22f0e6 // 12: Cyber Egyptian (glowing cyan iris)
    ]
    static let rims: [UInt32] = [
        0x3d364b, 0xb4520f, 0x716f78, 0x844b32, 0x384354, 0x55301f,
        0x825f55, 0x4f4b5c, 0x8a6d5e, 0x465062, 0x8c5b34, 0x667082,
        0x0d121b // 12: Cyber Egyptian (dark slate rim)
    ]

    static let cyberGold: UInt32 = 0xeab243
    static let cyberCyanGlow: UInt32 = 0x7dfff9

    private static var portraitCache = [Int: PixelBuffer]()
    private static var cachedCyberCrown: CGImage? = nil
    private static var cyberCrownAttempted = false

    /// Loads and caches `cyber_pyramid_crown.png` via `ResourceLoader.assetURL`.
    static func cyberCrownImage() -> CGImage? {
        if cyberCrownAttempted {
            return cachedCyberCrown
        }
        cyberCrownAttempted = true
        let url = ResourceLoader.assetURL("cyber_pyramid_crown.png")
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        cachedCyberCrown = cg
        return cg
    }

    /// Loads and caches `cat0.png`..`cat11.png` via `ResourceLoader.assetURL` and `PixelBuffer.fromPNG(url:)`.
    static func portrait(forCoat id: Int) -> PixelBuffer? {
        let clamped = max(0, min(12, id))
        let idx = clamped == Self.cyberEgyptian ? 0 : clamped
        if let cached = portraitCache[idx] {
            return cached
        }
        let url = ResourceLoader.assetURL("cat\(idx).png")
        guard let buf = PixelBuffer.fromPNG(url: url) else {
            return nil
        }
        portraitCache[idx] = buf
        return buf
    }

    @inline(__always)
    static func rgb(_ c: UInt32) -> UInt32 {
        return c | 0xff000000
    }

    @inline(__always)
    static func luminance(_ c: UInt32) -> Double {
        let r = Double((c >> 16) & 0xFF) / 255.0
        let g = Double((c >> 8) & 0xFF) / 255.0
        let b = Double(c & 0xFF) / 255.0
        return 0.299 * r + 0.587 * g + 0.114 * b
    }

    @inline(__always)
    static func scaleRGB(_ c: UInt32, _ factor: Double) -> UInt32 {
        let r = UInt32(Ease.bound(Double((c >> 16) & 0xFF) * factor, 0.0, 255.0))
        let g = UInt32(Ease.bound(Double((c >> 8) & 0xFF) * factor, 0.0, 255.0))
        let b = UInt32(Ease.bound(Double(c & 0xFF) * factor, 0.0, 255.0))
        return 0xff000000 | (r << 16) | (g << 8) | b
    }

    @inline(__always)
    static func blend(_ a: UInt32, _ b: UInt32, _ f: Double) -> UInt32 {
        let w: UInt32 = f <= 0 ? 0 : (f >= 1 ? 255 : UInt32(255.0 * f + 0.5))
        let iw: UInt32 = 255 &- w
        let r = (((a >> 16) & 255) &* iw &+ ((b >> 16) & 255) &* w &+ 127) / 255
        let g = (((a >> 8) & 255) &* iw &+ ((b >> 8) & 255) &* w &+ 127) / 255
        let v = ((a & 255) &* iw &+ (b & 255) &* w &+ 127) / 255
        return 0xff000000 | (r << 16) | (g << 8) | v
    }

    func palette() {
        let c = max(0, min(12, coat))
        coat = c

        if let spec = customSkin {
            let baseVal = CustomSkinSpec.parseHex(spec.baseHex) ?? Self.furs[0]
            let markVal = CustomSkinSpec.parseHex(spec.markHex) ?? Self.marks[0]
            let irisVal = CustomSkinSpec.parseHex(spec.irisHex) ?? Self.irises[0]
            let rimVal  = CustomSkinSpec.parseHex(spec.rimHex)  ?? Self.rims[0]
            let earVal  = CustomSkinSpec.parseHex(spec.earHex)  ?? 0xff918b
            let pawVal  = CustomSkinSpec.parseHex(spec.pawHex)  ?? 0xff9ea7

            fur = Self.rgb(baseVal)
            stripe = Self.rgb(markVal)
            iris = Self.rgb(irisVal)
            seam = Self.rgb(rimVal)
            earAccent = Self.rgb(earVal)
            pawAccent = Self.rgb(pawVal)
            activePattern = spec.patternType
            isCyberCoat = (spec.patternType == "cyber")

            let lum = Self.luminance(baseVal)
            let isDark = lum < 0.30
            border = isCyberCoat
                ? Self.blend(seam, stripe, 0.26)
                : (isDark ? Self.rgb(0xf4f5f7) : Self.blend(seam, Self.rgb(0x4a4654), 0.35))
            pupil = isCyberCoat ? Self.rgb(0x061018) : (isDark ? Self.rgb(0x0d0b17) : Self.rgb(0x211b26))
            muzzle = Self.blend(fur, Self.rgb(0xfff6e8), isDark ? 0.18 : 0.45)
            apricot = Self.blend(fur, earAccent, 0.65)
            peach = earAccent
            shadeLo = Self.scaleRGB(baseVal, isDark ? 0.56 : 0.78)
            shadeHi = isDark
                ? Self.blend(fur, isCyberCoat ? stripe : Self.rgb(0x525a72), isCyberCoat ? 0.16 : 0.35)
                : Self.blend(fur, Self.rgb(0xffffff), 0.75)
            lid = (isDark || isCyberCoat) ? iris : Self.blend(seam, Self.rgb(0x2c202a), 0.55)
            velvetHiK = isDark ? 0.44 : (lum > 0.85 ? 0.12 : 0.24)
            velvetLoK = isDark ? 0.22 : 0.26
        } else {
            activePattern = ""
            isCyberCoat = (c == Self.cyberEgyptian)
            fur = Self.rgb(Self.furs[c])
            stripe = Self.rgb(Self.marks[c])
            iris = Self.rgb(Self.irises[c])
            seam = Self.rgb(Self.rims[c])
            earAccent = isCyberCoat ? Self.rgb(Self.cyberGold) : Self.rgb(0xff918b)
            pawAccent = isCyberCoat ? Self.rgb(Self.marks[Self.cyberEgyptian]) : Self.rgb(0xff9ea7)

            border = Self.rgb(
                c == 2 ? 0x827c91 :
                c == 3 ? 0x8b695b :
                c == Self.siamese ? 0x896760 :
                c == Self.cow ? 0x585364 :
                c == Self.ragdoll ? 0x8b7064 :
                c == Self.golden ? 0x8e6340 :
                c == Self.silver ? 0x6d7688 :
                c == Self.cyberEgyptian ? 0x1d4757 : 0xf6f6f3
            )
            pupil = Self.rgb(
                c == 0 ? 0x0d0b17 :
                c == 1 ? 0x1d0d04 :
                c == Self.cyberEgyptian ? 0x051018 :
                (c == Self.siamese || c == Self.ragdoll) ? 0x191422 : 0x241f28
            )
            muzzle = Self.rgb(c == 4 ? 0xf3f4f5 : (c == Self.cyberEgyptian ? 0x1f2838 : 0xffda9e))
            apricot = Self.rgb(0xf48c45)
            peach = Self.rgb(0xff918b)
            shadeLo = Self.rgb(
                c == 0 ? 0x090810 :
                c == 1 ? 0xc96228 :
                c == 2 ? 0xd7d6e6 :
                c == 3 ? 0xd4b6a4 :
                c == 4 ? 0x8f9aad :
                c == 5 ? 0x8d6347 :
                c == Self.cow ? 0xd5d4e2 :
                c == Self.ragdoll ? 0xdcc8ba :
                c == Self.blue ? 0x4b5568 :
                c == Self.golden ? 0xd6a468 :
                c == Self.silver ? 0xc9d2df :
                c == Self.cyberEgyptian ? 0x080b12 : 0xc7a387
            )
            shadeHi = Self.rgb(
                c == 0 ? 0x3a3552 :
                c == Self.cyberEgyptian ? 0x2c425e :
                (c == 2 || c == Self.cow || c == Self.silver) ? 0xffffff :
                c == Self.blue ? 0xb4c2d8 : 0xfff9ee
            )
            lid = (c == 0 || c == Self.cyberEgyptian) ? iris :
                (c == Self.siamese || c == Self.ragdoll) ? Self.rgb(0xa5dbfd) :
                c == Self.blue ? Self.rgb(0x282e3b) : Self.rgb(0x36222b)

            velvetHiK = c == 0 ? 0.46 :
                c == Self.cyberEgyptian ? 0.48 :
                c == 2 ? 0.0 :
                (c == Self.cow || c == Self.silver) ? 0.14 :
                c == Self.blue ? 0.34 : 0.22
            velvetLoK = c == 0 ? 0.18 :
                c == Self.cyberEgyptian ? 0.22 :
                c == 2 ? 0.30 :
                c == Self.blue ? 0.28 :
                c == Self.cow ? 0.26 : 0.24
        }

        eyeSize = 5.53 + 0.28 * p.spark
        eyeRSq = eyeSize * eyeSize
        invEyeR = 1.0 / eyeSize
        eyeOpen = Ease.limit(p.open * (1.0 - 1.15 * p.happy))
        let pVal = Ease.bound(p.pupil, -0.6, 1.0)
        let pr = eyeSize - 1.54 + 0.64 * pVal
        pupilRSq = pr * pr
        let narrow = 1.0 + 0.22 * max(0.0, -pVal)
        uNarrowSq = narrow * narrow
        glintSq = (1.84 + 0.36 * max(0.0, pVal)) * Ease.ramp(eyeOpen, 0.18, 0.78)
        glint2Sq = 0.48 * Ease.ramp(eyeOpen, 0.34, 0.86)

        // Keep the socket in the face. Let the pupil lead with a smaller,
        // independent movement inside the iris.
        irisX = Ease.bound(p.gazeX, -1.0, 1.0) * 0.88
        irisY = Ease.bound(p.gazeY, -1.0, 1.0) * 0.77
        let turn = irisX * 0.055
        let eyeY = 1.95 + irisY * 0.61
        let hVal = sqrt(1.0 - eyeY * eyeY / 256.0)
        leftEye = V(20.8 * hVal * sin(0.485 + turn), eyeY, 17.2 * hVal * cos(0.485 + turn))
        rightEye = V(20.8 * hVal * sin(turn - 0.485), eyeY, 17.2 * hVal * cos(turn - 0.485))

        // Hoist per-frame body & head frame invariants out of the per-pixel loop.
        brow = body.transform(back)
        bodyFwd = body.transform(forward)
        bodyAcr = body.transform(across)
        invLen = 1.0 / length
        invHead = 1.0 / headSize
        let yang = beat * 2.6
        yarnCa = cos(yang)
        yarnSa = sin(yang)
        invYarnR = 1.0 / max(1.0, yarnRadius)

        let segCount = Double(Self.segments)
        let pulse = 0.5 + 0.5 * sin(beat * 3.0)
        for j in 0...Self.segments {
            let f = Double(j) / segCount
            if customSkin != nil {
                switch activePattern {
                case "solid":
                    tailBase[j] = fur
                case "tuxedo":
                    tailBase[j] = Self.blend(stripe, fur, Ease.ramp(f, 0.76, 0.90))
                case "calico":
                    let tc = Self.blend(fur, apricot, Ease.ramp(f, 0.14, 0.36))
                    tailBase[j] = Self.blend(tc, stripe, Ease.ramp(f, 0.54, 0.78))
                case "siamese":
                    tailBase[j] = Self.blend(Self.blend(fur, stripe, 0.35), stripe, Ease.ramp(f, 0.0, 0.60))
                case "cyber":
                    if f > 0.86 {
                        tailBase[j] = earAccent
                    } else if Ease.fraction(f * 5.0 + 0.08) < 0.22 {
                        tailBase[j] = Self.blend(stripe, Self.rgb(Self.cyberCyanGlow), 0.22 * pulse)
                    } else {
                        tailBase[j] = fur
                    }
                default: // tabby
                    tailBase[j] = (f > 0.855 || Ease.fraction(f * 4.6 + 0.11) < 0.33) ? stripe : fur
                }
            } else if c == 0 || c == 2 || c == Self.blue {
                tailBase[j] = fur
            } else if c == Self.cyberEgyptian {
                if f > 0.86 {
                    tailBase[j] = earAccent
                } else if Ease.fraction(f * 5.0 + 0.08) < 0.22 {
                    tailBase[j] = Self.blend(stripe, Self.rgb(Self.cyberCyanGlow), 0.25 * pulse)
                } else {
                    tailBase[j] = fur
                }
            } else if c == Self.siamese {
                tailBase[j] = Self.blend(Self.rgb(0x916650), stripe, Ease.ramp(f, 0.0, 0.56))
            } else if c == Self.cow {
                tailBase[j] = Self.blend(stripe, fur, Ease.ramp(f, 0.76, 0.90))
            } else if c == Self.ragdoll {
                tailBase[j] = Self.blend(Self.rgb(0xa6836c), stripe, Ease.ramp(f, 0.05, 0.65))
            } else if c == Self.golden {
                tailBase[j] = Self.blend(Self.blend(fur, Self.rgb(0xd29452), 0.35), stripe, Ease.ramp(f, 0.22, 0.85))
            } else if c == Self.silver {
                tailBase[j] = Self.blend(fur, stripe, Ease.ramp(f, 0.18, 0.88) * 0.72)
            } else if c == 3 {
                let tc = Self.blend(fur, apricot, Ease.ramp(f, 0.14, 0.36))
                tailBase[j] = Self.blend(tc, stripe, Ease.ramp(f, 0.54, 0.78))
            } else {
                tailBase[j] = (f > 0.855 || Ease.fraction(f * 4.6 + 0.11) < 0.33) ? stripe : fur
            }
        }
    }

    @inline(__always)
    func velvet(_ color: UInt32, _ shade: Double) -> UInt32 {
        if shade > 0 {
            return velvetHiK == 0 ? color : Self.blend(color, shadeHi, shade * velvetHiK)
        }
        return Self.blend(color, shadeLo, -shade * velvetLoK)
    }

    /// Kael's Cyber Egyptian Cat procedural body shader:
    /// Deep obsidian coat, glowing cyan stepped circuit traces along spine & flanks,
    /// and a royal golden Egyptian collar with a glowing cyan chest core.
    func cyberBody(_ rx: Double, _ ry: Double, _ rz: Double) -> (color: UInt32, emissive: Bool) {
        let u = (rx * bodyFwd.x + ry * bodyFwd.y + rz * bodyFwd.z) * invLen
        let high = rx * brow.x + ry * brow.y + rz * brow.z
        let side = rx * bodyAcr.x + ry * bodyAcr.y + rz * bodyAcr.z
        let aSide = abs(side)

        // 1. Egyptian golden neck/chest broad collar (usekh)
        if u > 0.80 && u < 1.24 {
            // Central cyan core amulet on front chest
            let dcU = (u - 0.98) * 14.0
            let dcS = aSide
            if high < 4.0 && dcU * dcU + dcS * dcS < 9.5 {
                let pulse = 0.5 + 0.5 * sin(beat * 3.4)
                return (Self.blend(stripe, Self.rgb(Self.cyberCyanGlow), 0.35 * pulse), true)
            }
            // Gold collar band with fine obsidian trim rings
            let collarBand = (u > 0.84 && u < 1.16)
            if collarBand {
                let rimLine = abs(u - 0.865) < 0.018 || abs(u - 1.135) < 0.018 || abs(u - 1.00) < 0.015
                if rimLine {
                    return (seam, false)
                }
                // Subtle golden geometric chevron inlay
                let seg = Ease.fraction(aSide * 0.22)
                if seg < 0.14 && u > 0.90 && u < 1.10 {
                    return (Self.blend(earAccent, stripe, 0.55), true)
                }
                return (earAccent, false)
            }
        }

        // 2. Glowing cyan circuit traces along dorsal spine & stepped flank ribs
        let pulse = 0.5 + 0.5 * sin(beat * 2.8 - u * 5.2)
        let glowCol = Self.blend(stripe, Self.rgb(Self.cyberCyanGlow), 0.24 * pulse)

        // Dorsal central spine bus
        if high > 5.5 && u > 0.04 && u < 0.80 && aSide < 1.25 {
            return (glowCol, true)
        }

        // Three stepped PCB rib traces branching down each flank with 45-deg jog + glowing end node
        let traceUs: (Double, Double, Double) = (0.18, 0.44, 0.68)
        let u0 = traceUs.0, u1 = traceUs.1, u2 = traceUs.2
        let du0 = abs(u - u0), du1 = abs(u - u1), du2 = abs(u - u2)
        let minDu = min(du0, min(du1, du2))
        let nearestU = (minDu == du0) ? u0 : ((minDu == du1) ? u1 : u2)

        // Angular step jog halfway down the rib
        let jogShift = (high < 4.0 && high > -4.5) ? 0.065 : 0.0
        let shiftedDu = abs(u - (nearestU + jogShift))

        if high > -5.5 && aSide > 2.0 && aSide < 14.5 {
            // Vertical-ish flank trace
            if (high >= 4.0 && minDu < 0.030) || (high < 4.0 && shiftedDu < 0.030) {
                return (glowCol, true)
            }
            // Connecting diagonal jog bar around high ≈ 4.0
            if abs(high - 4.0) < 1.15 && u >= nearestU - 0.02 && u <= nearestU + 0.085 {
                return (glowCol, true)
            }
            // Circuit pad node at lower end of flank trace
            let nodeU = (u - (nearestU + 0.065)) * 22.0
            let nodeH = high + 4.8
            if nodeU * nodeU + nodeH * nodeH < 3.6 {
                return (Self.blend(stripe, Self.rgb(Self.cyberCyanGlow), 0.45 * pulse), true)
            }
        }

        // Fine golden hip trim accent
        if u > -0.10 && u < 0.04 && high > 3.0 && aSide < 9.5 && abs(u + 0.02) < 0.024 {
            return (earAccent, false)
        }

        return (fur, false)
    }

    func calicoBody(_ rx: Double, _ ry: Double, _ rz: Double) -> UInt32 {
        let u = (rx * bodyFwd.x + ry * bodyFwd.y + rz * bodyFwd.z) * invLen
        let high = rx * brow.x + ry * brow.y + rz * brow.z
        let side = rx * bodyAcr.x + ry * bodyAcr.y + rz * bodyAcr.z
        let wave = 0.05 * sin(side * 0.22) + 0.04 * cos(high * 0.25)
        let backClip = Ease.ramp(high, -5.5, 4.5)

        let du1 = u - 0.66 + wave, dh1 = high - 7.5, ds1 = side - 5.5
        let g1 = du1 * du1 * (1.0 / 0.18) + dh1 * dh1 * (1.0 / 210.0) + ds1 * ds1 * (1.0 / 260.0)
        var ginger = backClip * Ease.ramp(g1, 1.42, 0.54)

        let du2 = u - 0.10, dh2 = high - 2.5, ds2 = side - 9.0
        let g2 = du2 * du2 * (1.0 / 0.09) + dh2 * dh2 * (1.0 / 115.0) + ds2 * ds2 * (1.0 / 135.0)
        let g2v = Ease.ramp(high, -6.0, 2.5) * Ease.ramp(g2, 1.30, 0.48)
        if g2v > ginger { ginger = g2v }

        let du3 = u - 0.18 - wave, dh3 = high - 8.0, ds3 = side + 5.0
        let c1 = du3 * du3 * (1.0 / 0.19) + dh3 * dh3 * (1.0 / 215.0) + ds3 * ds3 * (1.0 / 260.0)
        let charcoal = backClip * Ease.ramp(c1, 1.42, 0.54)

        let col = ginger > 0 ? Self.blend(fur, apricot, ginger) : fur
        return charcoal > 0 ? Self.blend(col, stripe, charcoal) : col
    }

    func cowBody(_ rx: Double, _ ry: Double, _ rz: Double) -> UInt32 {
        let u = (rx * bodyFwd.x + ry * bodyFwd.y + rz * bodyFwd.z) * invLen
        let high = rx * brow.x + ry * brow.y + rz * brow.z
        let side = rx * bodyAcr.x + ry * bodyAcr.y + rz * bodyAcr.z
        let wave = 0.05 * sin(side * 0.20) + 0.04 * cos(high * 0.24)
        let backClip = Ease.ramp(high, -4.5, 5.0)
        let du1 = u - 0.54 + wave, dh1 = high - 8.5, ds1 = side - 3.8
        let g1 = du1 * du1 * (1.0 / 0.21) + dh1 * dh1 * (1.0 / 225.0) + ds1 * ds1 * (1.0 / 255.0)
        var spot = backClip * Ease.ramp(g1, 1.38, 0.52)
        let du2 = u - 0.06 - wave, dh2 = high - 6.5, ds2 = side + 6.5
        let g2 = du2 * du2 * (1.0 / 0.14) + dh2 * dh2 * (1.0 / 185.0) + ds2 * ds2 * (1.0 / 195.0)
        let s2 = Ease.ramp(high, -5.0, 3.5) * Ease.ramp(g2, 1.36, 0.50)
        if s2 > spot { spot = s2 }
        let du3 = u - 0.44, dh3 = high - 1.5, ds3 = side + 10.5
        let g3 = du3 * du3 * (1.0 / 0.065) + dh3 * dh3 * (1.0 / 95.0) + ds3 * ds3 * (1.0 / 115.0)
        let s3 = Ease.ramp(high, -5.5, 2.0) * Ease.ramp(g3, 1.26, 0.46)
        if s3 > spot { spot = s3 }
        return spot > 0 ? Self.blend(fur, stripe, spot) : fur
    }

    func trunkCoat(_ qx: Double, _ qy: Double, _ qz: Double) -> UInt32 {
        let rx = qx - hips.x
        let ry = qy - hips.y
        let rz = qz - hips.z

        if customSkin != nil {
            switch activePattern {
            case "solid":
                return fur
            case "calico":
                return calicoBody(rx, ry, rz)
            case "tuxedo":
                return cowBody(rx, ry, rz)
            case "cyber":
                return cyberBody(rx, ry, rz).color
            case "siamese":
                let u = (rx * bodyFwd.x + ry * bodyFwd.y + rz * bodyFwd.z) * invLen
                let high = rx * brow.x + ry * brow.y + rz * brow.z
                let saddle = Ease.ramp(high, -6.0, 16.0) * Ease.ramp(u, 1.2, -0.3)
                return saddle > 0 ? Self.blend(fur, stripe, saddle * 0.48) : fur
            default: // tabby
                let u = (rx * bodyFwd.x + ry * bodyFwd.y + rz * bodyFwd.z) * invLen
                let high = rx * brow.x + ry * brow.y + rz * brow.z
                if u > 1.08 || high <= -4.0 { return fur }
                let mark = u * 4.0 + 0.08 * sin(high * 0.28)
                return abs(mark - mark.rounded(.toNearestOrEven)) < 0.04 + 0.16 * Ease.limit((high + 4.0) * (1.0 / 15.0)) ? stripe : fur
            }
        }

        if coat == 0 || coat == 2 || coat == Self.blue { return fur }
        if coat == Self.cyberEgyptian { return cyberBody(rx, ry, rz).color }
        if coat == 3 { return calicoBody(rx, ry, rz) }
        if coat == Self.cow { return cowBody(rx, ry, rz) }

        let u = (rx * bodyFwd.x + ry * bodyFwd.y + rz * bodyFwd.z) * invLen
        let high = rx * brow.x + ry * brow.y + rz * brow.z

        if coat == Self.siamese {
            let saddle = Ease.ramp(high, -6.0, 16.0) * Ease.ramp(u, 1.2, -0.3)
            return saddle > 0 ? Self.blend(fur, Self.rgb(0xc99f77), saddle * 0.68) : fur
        }
        if coat == Self.ragdoll {
            let saddle = Ease.ramp(high, -1.5, 14.5) * Ease.ramp(u, 1.02, 0.15)
            let fawn = Self.blend(fur, Self.rgb(0xc8a98e), saddle * 0.72)
            let spineShade = Ease.ramp(high, 5.0, 16.5) * Ease.ramp(u, 0.88, 0.08)
            return spineShade > 0 ? Self.blend(fawn, Self.rgb(0x92705d), spineShade * 0.48) : fawn
        }
        if coat == Self.golden {
            let tip = Ease.ramp(high, -2.5, 14.0) * Ease.ramp(u, 1.18, -0.15)
            let warm = Self.blend(fur, Self.rgb(0xdc9852), tip * 0.78)
            let ridge = Ease.ramp(high, 5.5, 16.5) * Ease.ramp(u, 1.02, -0.05)
            return ridge > 0 ? Self.blend(warm, stripe, ridge * 0.52) : warm
        }
        if coat == Self.silver {
            let mist = Ease.ramp(high, -1.0, 15.5) * Ease.ramp(u, 1.15, -0.15)
            let silverCol = Self.blend(fur, Self.rgb(0xadb7c6), mist * 0.68)
            let ridge = Ease.ramp(high, 6.5, 16.5) * Ease.ramp(u, 1.0, -0.05)
            return ridge > 0 ? Self.blend(silverCol, stripe, ridge * 0.44) : silverCol
        }
        if u > 1.08 { return fur }
        if coat == 4 && u < 0.47 {
            let side = rx * bodyAcr.x + ry * bodyAcr.y + rz * bodyAcr.z
            if abs(side) > 8.0 {
                let whorl = (u - 0.03) * length
                let r = whorl * whorl + (high - 1.0) * (high - 1.0)
                if r < 143.0 {
                    return (r < 19.0 || (r > 58.0 && r < 126.0)) ? stripe : fur
                }
            }
        }
        if coat == 1 {
            if u <= -0.17 || u >= 0.94 || high <= -1.5 { return fur }
            let s = (u + 0.16) * 4.25 + 0.06 * sin(high * 0.36 + u * 5.0)
            let t = Ease.limit((high + 1.5) * (1.0 / 15.0))
            return abs(s - s.rounded(.toNearestOrEven)) < 0.18 * sqrt(t) ? stripe : fur
        }
        if high <= -5.0 { return fur }
        let mark = u * (coat == 4 ? 3.0 : 4.0) + 0.09 * sin(high * 0.25)
        return abs(mark - mark.rounded(.toNearestOrEven)) < 0.038 + 0.16 * Ease.limit((high + 5.0) * (1.0 / 16.0)) ? stripe : fur
    }

    func yarnPigment(_ qx: Double, _ qy: Double, _ qz: Double, _ shade: Double) -> UInt32 {
        let rx0 = (qx - yarnPos.x) * invYarnR
        let ry0 = (qy - yarnPos.y) * invYarnR
        let rz0 = (qz - yarnPos.z) * invYarnR
        let lx = rx0 * body.side.x + ry0 * body.side.y + rz0 * body.side.z
        let ly = rx0 * body.up.x + ry0 * body.up.y + rz0 * body.up.z
        let lz = rx0 * body.nose.x + ry0 * body.nose.y + rz0 * body.nose.z
        let ry = ly * yarnCa - lz * yarnSa
        let rz = ly * yarnSa + lz * yarnCa
        let g1 = abs(sin((lx * 0.86 + ry * 0.50) * 13.5))
        let g2 = abs(sin((ry * 0.82 - rz * 0.57) * 12.0 + 0.7))
        let g3 = abs(sin((rz * 0.78 + lx * 0.62) * 11.5 + 1.4))
        let groove = g1 < g2 ? (g1 < g3 ? g1 : g3) : (g2 < g3 ? g2 : g3)
        let pink = Self.rgb(0xff69b4)
        let deep = Self.rgb(0xbe2d59)
        let hi = Self.rgb(0xffd6e6)
        var col = Self.blend(deep, pink, Ease.ramp(groove, 0.10, 0.38))
        if shade > 0 {
            col = Self.blend(col, hi, shade * 0.52)
        } else {
            col = Self.blend(col, deep, -shade * 0.38)
        }
        return col
    }

    func pigment(_ qx: Double, _ qy: Double, _ qz: Double, _ id: Int, _ shade: Double) -> UInt32 {
        if id == Self.trunkPart {
            if isCyberCoat {
                let res = cyberBody(qx - hips.x, qy - hips.y, qz - hips.z)
                return res.emissive ? res.color : velvet(res.color, shade)
            }
            return velvet(trunkCoat(qx, qy, qz), shade)
        }
        if id >= Self.tailPart {
            let tcol = tailBase[id - Self.tailPart]
            if isCyberCoat && tcol != fur && tcol != earAccent {
                return tcol // Self-luminous cyan tail ring
            }
            return velvet(tcol, shade)
        }
        if id == Self.skullPart {
            let dx = qx - head.x
            let dy = qy - head.y
            let dz = qz - head.z
            let tx = (dx * face.side.x + dy * face.side.y + dz * face.side.z) * invHead
            let ty = (dx * face.up.x + dy * face.up.y + dz * face.up.z) * invHead
            let tz = (dx * face.nose.x + dy * face.nose.y + dz * face.nose.z) * invHead
            return mask(tx, ty, tz, shade)
        }
        if id == Self.earPart {
            let dx = qx - head.x
            let dy = qy - head.y
            let dz = qz - head.z
            let tx = (dx * face.side.x + dy * face.side.y + dz * face.side.z) * invHead
            let ty = (dx * face.up.x + dy * face.up.y + dz * face.up.z) * invHead
            let tz = (dx * face.nose.x + dy * face.nose.y + dz * face.nose.z) * invHead

            if isCyberCoat {
                // Golden Egyptian ear tips + thin glowing cyan ring below tip
                if ty > 23.2 {
                    return velvet(earAccent, shade * 0.65 + 0.18)
                }
                if ty > 21.8 && ty <= 23.2 {
                    return stripe
                }
                // Inner ear triangle glows subtle gold-cyan
                if ty > 15.8 && ty < 22.0 && tz > 1.5 {
                    let ax = abs(tx) - 12.4
                    if abs(ax) < (28.6 - ty) * 0.32 && ax * ax + (ty - 19.8) * (ty - 19.8) * 0.24 < 12.5 {
                        return Self.blend(earAccent, stripe, 0.35)
                    }
                }
                return velvet(fur, shade)
            }

            var baseColor: UInt32
            if customSkin != nil {
                switch activePattern {
                case "calico":
                    baseColor = tx < 0 ? stripe : apricot
                case "tuxedo":
                    baseColor = stripe
                case "siamese":
                    baseColor = Self.blend(fur, stripe, Ease.ramp(ty, 7.0, 19.0))
                default:
                    baseColor = fur
                }
            } else {
                baseColor = (coat == 3) ? (tx < 0 ? stripe : apricot) : ((coat == Self.cow || coat == Self.ragdoll) ? stripe : fur)
                if coat == Self.siamese {
                    baseColor = Self.blend(fur, stripe, Ease.ramp(ty, 7.0, 19.0))
                } else if coat == Self.golden {
                    baseColor = Self.blend(fur, stripe, Ease.ramp(ty, 8.0, 25.0) * 0.82)
                } else if coat == Self.silver {
                    baseColor = Self.blend(fur, stripe, Ease.ramp(ty, 10.0, 26.0) * 0.72)
                }
            }

            if ty > 16.0 && ty < 28.5 && tz > 1.7 {
                let ax = abs(tx) - 12.4
                if abs(ax) < (28.6 - ty) * 0.34 && ax * ax + (ty - 20.0) * (ty - 20.0) * 0.23 < 13.0 {
                    let innerTint = customSkin != nil ? earAccent : peach
                    return Self.blend(baseColor, innerTint, coat == 0 ? 0.7 : (coat == Self.blue ? 0.48 : 0.64))
                }
            }
            return velvet(baseColor, shade)
        }
        if id == Self.yarnPart { return yarnPigment(qx, qy, qz, shade) }

        // Leg / Tip
        let leg = (id - Self.legPart) & 3
        var lcol = fur
        var legEmissive = false
        let m = mounts[leg]
        let pw = paws[leg]
        let mdx = qx - m.x, mdy = qy - m.y, mdz = qz - m.z
        let mSq = mdx * mdx + mdy * mdy + mdz * mdz
        let rootBlend = mSq >= 225.0 ? 0.0 : (mSq <= 25.0 ? 1.0 : Ease.ramp(sqrt(mSq), 15.0, 5.0))

        if isCyberCoat {
            let pdx = qx - pw.x, pdy = qy - pw.y, pdz = qz - pw.z
            let d = pdx * pdx + pdy * pdy + pdz * pdz
            // Golden ankle cuff right above the paw + glowing cyan circuit band on mid-leg
            if d > 44.0 && d < 74.0 {
                lcol = earAccent
            } else if d > 135.0 && d < 176.0 {
                let pulse = 0.5 + 0.5 * sin(beat * 3.2 + Double(leg) * 1.1)
                lcol = Self.blend(stripe, Self.rgb(Self.cyberCyanGlow), 0.22 * pulse)
                legEmissive = true
            } else if rootBlend > 0 {
                let res = cyberBody(qx - hips.x, qy - hips.y, qz - hips.z)
                lcol = Self.blend(fur, res.color, rootBlend * 0.85)
                if res.emissive && rootBlend > 0.55 { legEmissive = true }
            }
        } else if customSkin != nil {
            switch activePattern {
            case "siamese":
                let pdx = qx - pw.x, pdy = qy - pw.y, pdz = qz - pw.z
                let along = sqrt(pdx * pdx + pdy * pdy + pdz * pdz)
                let wgt = Ease.ramp(along, leg < 2 ? 16.5 : 18.8, 7.0)
                let topFur = rootBlend > 0 ? Self.blend(fur, trunkCoat(qx, qy, qz), rootBlend) : fur
                lcol = Self.blend(topFur, stripe, wgt)
            case "calico":
                if rootBlend > 0 { lcol = Self.blend(fur, calicoBody(qx - hips.x, qy - hips.y, qz - hips.z), rootBlend) }
            case "tuxedo":
                if rootBlend > 0 { lcol = Self.blend(fur, cowBody(qx - hips.x, qy - hips.y, qz - hips.z), rootBlend) }
            case "tabby":
                if rootBlend > 0 { lcol = Self.blend(fur, trunkCoat(qx, qy, qz), rootBlend * 0.85) }
                let pdx = qx - pw.x, pdy = qy - pw.y, pdz = qz - pw.z
                let d = pdx * pdx + pdy * pdy + pdz * pdz
                if (d > 70.0 && d < 108.0) || (d > 167.0 && d < 220.0) {
                    lcol = stripe
                }
            default:
                break
            }
        } else if coat == Self.siamese {
            let pdx = qx - pw.x, pdy = qy - pw.y, pdz = qz - pw.z
            let along = sqrt(pdx * pdx + pdy * pdy + pdz * pdz)
            let wgt = Ease.ramp(along, leg < 2 ? 16.5 : 18.8, 7.0)
            let topFur = rootBlend > 0 ? Self.blend(fur, trunkCoat(qx, qy, qz), rootBlend) : fur
            lcol = Self.blend(Self.blend(topFur, Self.rgb(0xa87e64), Ease.ramp(along, 23.0, 11.0)), stripe, wgt)
        } else if coat == 3 {
            if rootBlend > 0 {
                lcol = Self.blend(fur, calicoBody(qx - hips.x, qy - hips.y, qz - hips.z), rootBlend)
            }
        } else if coat == Self.cow {
            if rootBlend > 0 {
                lcol = Self.blend(fur, cowBody(qx - hips.x, qy - hips.y, qz - hips.z), rootBlend)
            }
        } else if coat == Self.ragdoll || coat == Self.blue || coat == Self.golden || coat == Self.silver {
            if rootBlend > 0 && coat != Self.blue {
                lcol = Self.blend(fur, trunkCoat(qx, qy, qz), rootBlend * 0.75)
            }
        } else if coat == 1 {
            if rootBlend > 0 {
                lcol = Self.blend(fur, trunkCoat(qx, qy, qz), rootBlend * 0.85)
            }
            if leg >= 2 {
                let t = (qx - pw.x) * body.up.x + (qy - pw.y) * body.up.y + (qz - pw.z) * body.up.z
                if t > 5.0 && t < 16.0 && abs(t - 11.0) > 2.0 && abs(t - 11.0) < 3.25
                    && abs(mdx * body.side.x + mdy * body.side.y + mdz * body.side.z) > 4.5 {
                    lcol = stripe
                }
            }
        } else if coat >= 4 {
            if rootBlend > 0 {
                lcol = Self.blend(fur, trunkCoat(qx, qy, qz), rootBlend * 0.85)
            }
            let pdx = qx - pw.x, pdy = qy - pw.y, pdz = qz - pw.z
            let d = pdx * pdx + pdy * pdy + pdz * pdz
            if d < 105.0 && leg < 2 {
                lcol = muzzle
            } else if (d > 70.0 && d < 108.0) || (d > 167.0 && d < 220.0) {
                lcol = stripe
            }
        }

        if id >= Self.tipPart {
            let sole = legSole[leg]
            if sole > 0.12 {
                let pc = pawCenters[leg]
                let pa = pawAxes[leg]
                let px = qx - pc.x, py = qy - pc.y, pz = qz - pc.z
                let ly = (px * pa.up.x + py * pa.up.y + pz * pa.up.z) * (1.0 / 1.055)
                if ly < -0.9 {
                    let lx = (px * pa.side.x + py * pa.side.y + pz * pa.side.z) * (1.0 / 1.055)
                    let lz = (px * pa.nose.x + py * pa.nose.y + pz * pa.nose.z) * (1.0 / 1.055)
                    let mainPad = lx * lx * (1.0 / 6.2) + (lz + 0.85) * (lz + 0.85) * (1.0 / 3.9)
                    let toeC = lx * lx * (1.0 / 1.32) + (lz - 3.68) * (lz - 3.68) * (1.0 / 1.48)
                    let toeL = (lx - 2.76) * (lx - 2.76) * (1.0 / 1.22) + (lz - 2.54) * (lz - 2.54) * (1.0 / 1.34)
                    let toeR = (lx + 2.76) * (lx + 2.76) * (1.0 / 1.22) + (lz - 2.54) * (lz - 2.54) * (1.0 / 1.34)
                    if mainPad < 1.0 || toeC < 1.0 || toeL < 1.0 || toeR < 1.0 {
                        var pad: UInt32
                        if customSkin != nil || isCyberCoat {
                            pad = pawAccent
                        } else {
                            pad = coat == 0 ? Self.rgb(0x664e5f) :
                                coat == Self.siamese ? Self.rgb(0x7c4e53) :
                                coat == Self.blue ? Self.rgb(0x565466) :
                                coat == Self.golden ? Self.rgb(0x5c3e34) :
                                coat == Self.silver ? Self.rgb(0x585664) : Self.rgb(0xff9ea7)
                        }
                        let lifted: Double = (leg == 0) ? p.wristL : ((leg == 1) ? p.wristR : 0.0)
                        if lifted > 0 && !isCyberCoat {
                            pad = Self.blend(pad, Self.rgb(0xff9baf), lifted * 0.90)
                        }
                        return Self.blend(velvet(lcol, shade), pad, Ease.ramp(sole, 0.12, 0.45))
                    }
                }
            }
        }
        return legEmissive ? lcol : velvet(lcol, shade)
    }

    func markings(_ tx: Double, _ ty: Double, _ tz: Double) -> UInt32 {
        let x = abs(tx)

        if isCyberCoat {
            // Cyber Egyptian geometric forehead diamond/chevron & Eye-of-Horus cheek circuits!
            if tz > 4.2 {
                // Forehead glowing cyan inverted chevron + central golden third-eye diamond
                if ty > 6.4 && ty < 14.2 {
                    let dyD = ty - 10.6
                    if x * 1.15 + abs(dyD) < 2.35 {
                        return earAccent
                    }
                    let chev = abs((ty - 7.8) - x * 0.48)
                    if chev < 0.72 && x > 2.2 && x < 9.2 {
                        return stripe
                    }
                    if abs(x - 6.2) < 0.65 && ty > 10.0 && ty < 14.0 {
                        return stripe
                    }
                }
                // Sleek Egyptian kohl / cyber circuit eyeliner wing extending from outer eye corners
                if x > 12.2 && x < 19.6 && abs(ty - (1.8 - 0.16 * (x - 12.2))) < 0.75 {
                    return stripe
                }
                // Subtle golden cheek accent bar
                if x > 11.8 && x < 17.8 && abs(ty + 2.4 + 0.12 * (x - 11.8)) < 0.65 {
                    return earAccent
                }
            }
            return fur
        }

        if customSkin != nil {
            switch activePattern {
            case "solid":
                return fur
            case "siamese":
                if tz <= 1.0 { return fur }
                let eye = (x - 7.3) * (x - 7.3) * (1.0 / 110.0) + (ty + 0.25) * (ty + 0.25) * (1.0 / 84.0)
                let nose = x * x * (1.0 / 142.0) + (ty + 5.0) * (ty + 5.0) * (1.0 / 114.0)
                let msk = eye < nose ? eye : nose
                let depth = Ease.ramp(tz, 1.0, 10.0)
                return Self.blend(fur, stripe, depth * Ease.ramp(msk, 1.85, 0.42))
            case "calico":
                let wVal = 1.4 * sin(0.18 * tz)
                let dxC = tx + 11.5 - wVal, dyC = ty - 10.2, dzC = tz + 1.5
                let dChar = dxC * dxC * (1.0 / 185.0) + dyC * dyC * (1.0 / 115.0) + dzC * dzC * (1.0 / 320.0)
                let dxG = tx - 11.8 - wVal, dyG = ty - 9.6, dzG = tz + 0.5
                let dGing = dxG * dxG * (1.0 / 195.0) + dyG * dyG * (1.0 / 125.0) + dzG * dzG * (1.0 / 320.0)
                let kChar = Ease.ramp(dChar, 1.28, 0.62) * Ease.ramp(tx, 1.5, -3.0)
                let kGing = Ease.ramp(dGing, 1.28, 0.62) * Ease.ramp(tx, -1.5, 3.0)
                let col = kGing > 0 ? Self.blend(fur, apricot, kGing) : fur
                return kChar > 0 ? Self.blend(col, stripe, kChar) : col
            case "tuxedo":
                let frontFade = Ease.ramp(tz, 1.0, 8.5)
                let blazeWidth = 1.0 + max(0.0, 11.5 - ty) * 0.46
                let blaze = 1.0 - frontFade * (1.0 - Ease.ramp(x, blazeWidth, blazeWidth + 3.6))
                let crown = Ease.ramp(ty, 5.6 - 0.24 * tz + 0.08 * x, 10.8 - 0.24 * tz + 0.08 * x) * blaze
                let backCap = Ease.ramp(tz, 4.5, -4.5) * Ease.ramp(ty, -4.5, 3.5)
                let k = max(crown, backCap) * Ease.ramp(ty, -2.0, 2.6)
                return k > 0 ? Self.blend(fur, stripe, k) : fur
            default: // tabby
                if tz > 5.6 {
                    if ty > 4.8 && (x < 0.17 * (ty - 4.0) || abs(x - 3.68 - 0.2 * ty) < 0.17 * (ty - 5.6)) {
                        return stripe
                    }
                    if x > 12.8 && x < 20.0 && abs(abs(ty + 0.18 * (x - 12.8) + 2.4) - 2.0) < 1.04 {
                        return stripe
                    }
                }
                return fur
            }
        }

        if coat == Self.siamese {
            if tz <= 1.0 { return fur }
            let eye = (x - 7.3) * (x - 7.3) * (1.0 / 110.0) + (ty + 0.25) * (ty + 0.25) * (1.0 / 84.0)
            let nose = x * x * (1.0 / 142.0) + (ty + 5.0) * (ty + 5.0) * (1.0 / 114.0)
            let msk = eye < nose ? eye : nose
            let depth = Ease.ramp(tz, 1.0, 10.0)
            let warm = Self.blend(fur, Self.rgb(0xb48667), depth * Ease.ramp(msk, 2.35, 0.72))
            return Self.blend(warm, stripe, depth * Ease.ramp(msk, 1.64, 0.36))
        }
        if coat == 2 && tz > 0 && ty > 0 {
            let u = x * (1.0 / 7.6)
            if u < 1.0 {
                let v = (0.75 * tz - 0.661 * ty) * 1.25
                if v >= -1.8 - 5.9 * sqrt(4.0 * u * (1.0 - u)) && v <= 9.2 - 11.0 * u * sqrt(u) {
                    return stripe
                }
            }
        }
        if coat == 3 {
            let wVal = 1.4 * sin(0.18 * tz)
            let dxC = tx + 11.5 - wVal, dyC = ty - 10.2, dzC = tz + 1.5
            let dChar = dxC * dxC * (1.0 / 185.0) + dyC * dyC * (1.0 / 115.0) + dzC * dzC * (1.0 / 320.0)
            let dxG = tx - 11.8 - wVal, dyG = ty - 9.6, dzG = tz + 0.5
            let dGing = dxG * dxG * (1.0 / 195.0) + dyG * dyG * (1.0 / 125.0) + dzG * dzG * (1.0 / 320.0)
            let kChar = Ease.ramp(dChar, 1.28, 0.62) * Ease.ramp(tx, 1.5, -3.0)
            let kGing = Ease.ramp(dGing, 1.28, 0.62) * Ease.ramp(tx, -1.5, 3.0)
            let col = kGing > 0 ? Self.blend(fur, apricot, kGing) : fur
            return kChar > 0 ? Self.blend(col, stripe, kChar) : col
        }
        if coat == Self.cow {
            let frontFade = Ease.ramp(tz, 1.0, 8.5)
            let blazeWidth = 1.0 + max(0.0, 11.5 - ty) * 0.46
            let blaze = 1.0 - frontFade * (1.0 - Ease.ramp(x, blazeWidth, blazeWidth + 3.6))
            let crown = Ease.ramp(ty, 5.6 - 0.24 * tz + 0.08 * x, 10.8 - 0.24 * tz + 0.08 * x) * blaze
            let backCap = Ease.ramp(tz, 4.5, -4.5) * Ease.ramp(ty, -4.5, 3.5)
            let wVal = 0.9 * sin(0.18 * tz)
            let dxL = tx + 11.4 - wVal, dyL = ty - 9.0, dzL = tz - 1.0
            let dL = dxL * dxL * (1.0 / 185.0) + dyL * dyL * (1.0 / 118.0) + dzL * dzL * (1.0 / 310.0)
            let dxR = tx - 11.8 - wVal, dyR = ty - 8.2, dzR = tz - 1.2
            let dR = dxR * dxR * (1.0 / 195.0) + dyR * dyR * (1.0 / 128.0) + dzR * dzR * (1.0 / 310.0)
            let bangsL = Ease.ramp(dL, 1.30, 0.58) * blaze
            let bangsR = Ease.ramp(dR, 1.32, 0.58) * blaze
            var k = crown
            if backCap > k { k = backCap }
            if bangsL > k { k = bangsL }
            if bangsR > k { k = bangsR }
            k *= Ease.ramp(ty, -2.0, 2.6)
            return k > 0 ? Self.blend(fur, stripe, k) : fur
        }
        if coat == Self.ragdoll {
            let frontFade = Ease.ramp(tz, 0.5, 8.0)
            let blazeWidth = 1.1 + max(0.0, 11.2 - ty) * 0.54
            let blaze = 1.0 - frontFade * (1.0 - Ease.ramp(x, blazeWidth, blazeWidth + 4.0))
            let crown = Ease.ramp(ty, 5.0 - 0.22 * tz, 10.5 - 0.22 * tz) * blaze
            let backCap = Ease.ramp(tz, 4.0, -4.5) * Ease.ramp(ty, -4.0, 4.0)
            let dx = x - 11.2, dy = ty - 5.8, dz = tz - 2.2
            let cheekMask = Ease.ramp(dx * dx * (1.0 / 145.0) + dy * dy * (1.0 / 115.0) + dz * dz * (1.0 / 240.0), 1.35, 0.52) * blaze
            var k = crown
            if backCap > k { k = backCap }
            if cheekMask > k { k = cheekMask }
            k *= Ease.ramp(ty, -3.2, 2.4)
            let warm = Self.blend(fur, Self.rgb(0xb48e76), Ease.limit(k * 1.15) * 0.65)
            return k > 0 ? Self.blend(warm, stripe, Ease.ramp(k, 0.20, 0.92)) : fur
        }
        if coat == Self.blue { return fur }
        if coat == Self.golden {
            let crown = Ease.ramp(ty, 4.0 - 0.18 * tz, 14.5 - 0.18 * tz)
            let backMist = Ease.ramp(tz, 5.0, -4.0) * Ease.ramp(ty, -5.0, 6.0) * 0.62
            let k = crown > backMist ? crown : backMist
            let warm = Self.blend(fur, Self.rgb(0xdc9852), k * 0.75)
            return k > 0.25 ? Self.blend(warm, stripe, Ease.ramp(k, 0.25, 1.0) * 0.48) : warm
        }
        if coat == Self.silver {
            let crown = Ease.ramp(ty, 5.0 - 0.16 * tz, 15.0 - 0.16 * tz)
            let backMist = Ease.ramp(tz, 5.0, -4.0) * Ease.ramp(ty, -5.0, 6.0) * 0.58
            let k = crown > backMist ? crown : backMist
            let mist = Self.blend(fur, Self.rgb(0xaeb8c8), k * 0.65)
            return k > 0.3 ? Self.blend(mist, stripe, Ease.ramp(k, 0.3, 1.0) * 0.38) : mist
        }
        if (coat == 1 || coat >= 4) && tz > 5.6 {
            if coat >= 4 && ty < -2.4 && tx * tx * (1.0 / 72.4) + (ty + 7.2) * (ty + 7.2) * (1.0 / 16.6) < 1.0 {
                return muzzle
            }
            if ty > 4.8 && (x < 0.17 * (ty - 4.0) || abs(x - 3.68 - 0.2 * ty) < 0.17 * (ty - 5.6)) {
                return stripe
            }
            if x > 12.8 && x < 20.0 && abs(abs(ty + 0.18 * (x - 12.8) + 2.4) - 2.0) < 1.04 {
                return stripe
            }
        }
        return fur
    }

    func mask(_ tx: Double, _ ty: Double, _ tz: Double, _ shade: Double) -> UInt32 {
        let marked = markings(tx, ty, tz)
        let isEmissiveFace = isCyberCoat && (marked == stripe)
        let baseColor = isEmissiveFace ? marked : velvet(marked, shade)
        if tz < 4.5 { return baseColor }
        let ax = abs(tx)
        let eye = tx > 0 ? leftEye : rightEye
        let u = (tx - eye.x) * 1.035
        let v = ty - eye.y
        let rLim = eyeSize + 1.0
        if abs(u) < rLim && abs(v) < rLim {
            if p.dizzy > 0.12 {
                let d2 = u * u + v * v
                if d2 < eyeRSq {
                    let d = sqrt(d2)
                    if cos(atan2(v, u) - d * 3.05 + p.phase * Ease.tau) > 0.05 {
                        return lid
                    }
                }
            } else {
                let arc = (1.22 - 2.32 * u * u / eyeRSq) * (2.0 * Ease.ramp(p.happy, 0.12, 0.58) - 1.0)
                let seamY = arc * (1.0 - eyeOpen)
                let aperture = eyeSize * eyeOpen + 0.25
                let d = u * u + v * v
                if eyeOpen < 0.48 && abs(u) < eyeSize * 0.95 && abs(v - seamY - aperture * 0.46) < 0.99 {
                    return lid
                }
                if eyeOpen > 0.12 && d < eyeRSq && abs(v - seamY) < aperture {
                    if (coat == Self.golden || coat == Self.silver) && customSkin == nil && d > eyeRSq * 0.80 {
                        return Self.rgb(0x2c2832)
                    }
                    let x = u - irisX
                    let y = v - irisY
                    let glow = (x + 1.32) * (x + 1.32) + (y - 1.6) * (y - 1.6)
                    if glow < glintSq || (x - 1.45) * (x - 1.45) + (y + 1.15) * (y + 1.15) < glint2Sq {
                        return Self.rgb(0xfffefc)
                    }
                    if x * x * uNarrowSq + y * y >= pupilRSq {
                        if isCyberCoat {
                            return Self.blend(iris, Self.rgb(Self.cyberCyanGlow), Ease.limit(-v * invEyeR) * 0.65 + 0.15)
                        }
                        return Self.blend(iris, Self.rgb(0xfff7d7), Ease.limit(-v * invEyeR) * 0.60)
                    }
                    return pupil
                }
            }
        }
        if p.mouth > 0.08 && ax < 6.0 && ty < -2.0 {
            let y = (ty + 6.75) / p.mouth
            let m = tx * tx * (1.0 / 19.0) + y * y * (1.0 / 16.0)
            if m < 1.0 {
                if y > 1.55 && abs(ax - 2.25) < 0.58 * (y - 1.55) {
                    return Self.rgb(0xfff6e6)
                }
                return y < -0.35 + 0.12 * tx * tx ? peach : Self.rgb((coat == 0 || isCyberCoat) ? 0xa32a38 : 0x7c3235)
            }
        }
        if ty < -0.8 && ty > -9.0 && ax > 7.7 {
            let d = (ax - 12.65) * (ax - 12.65) * (1.0 / 17.0) + (ty + 4.15) * (ty + 4.15) * (1.0 / 4.5)
            if d < 1.0 {
                let blushCol = isCyberCoat ? Self.rgb(0x5ff5f0) : Self.rgb(0xff8c92)
                return Self.blend(baseColor, blushCol, (0.28 + 0.44 * p.blush) * (1.0 - d * d))
            }
        }
        if ax < 3.5 && ty < -1.5 && ty > -6.7 {
            if ty > -3.95 && ty < -1.96 && ax < (ty + 4.08) * 0.94 && ax < 1.65 {
                if isCyberCoat { return earAccent }
                return (coat == 0 || coat == Self.siamese) ? Self.rgb(0xfca6a1) :
                    (coat == Self.cow || coat == Self.ragdoll) ? Self.rgb(0xf29098) :
                    coat == Self.blue ? Self.rgb(0x434857) :
                    (coat == Self.golden || coat == Self.silver) ? Self.rgb(0xd8706e) : Self.rgb(0xae625f)
            }
            if p.mouth < 0.13 && abs(ty + 4.1 + p.smile * 0.58 - 0.44 * (ax - 1.5) * (ax - 1.5)) < 0.48 && ax < 2.94 {
                if isCyberCoat { return Self.blend(earAccent, stripe, 0.35) }
                return (coat == 0 || coat == Self.siamese) ? Self.rgb(0xf7b6a4) :
                    coat == Self.blue ? Self.rgb(0x3a3f4d) : Self.rgb(0x673f39)
            }
        }
        return baseColor
    }
}
