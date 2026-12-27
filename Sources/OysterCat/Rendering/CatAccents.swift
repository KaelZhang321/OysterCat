import Foundation
import CoreGraphics
import AppKit

// CoreGraphics drawing of soft ground shadow, comic slap impact lines, speech bubble ("MEOW!"),
// snooze Z's, purr hearts & vibration arcs, dizzy stars, loading spinner, trailing yarn thread,
// plus OysterCat 2.0 3D-projected accessories (all 10), status badges, and speech bubbles.
extension Cat {
    func shadow(_ g: CGContext) {
        // Soft contact at each foot and a diffuse, height-dependent cast shadow.
        let a = hips, b = chest
        let l = a.dot(Axes.camera.up), r = b.dot(Axes.camera.up)
        let x1 = CGFloat(a.x + l * 0.23)
        let y1 = CGFloat(Axes.below * (a.dot(Axes.camera.nose) + l * 0.08))
        let x2 = CGFloat(b.x + r * 0.23)
        let y2 = CGFloat(Axes.below * (b.dot(Axes.camera.nose) + r * 0.08))
        let alt = max(0.0, min(l, r) - 22.0)
        let shrink = 1.0 / (1.0 + alt * 0.012)
        let shadeA = max(2, Int((4.0 * shrink).rounded(.toNearestOrEven)))

        g.saveGState()
        g.setFillColor(ARGBColor(a: shadeA, r: 45, g: 32, b: 31).cgColor)

        let bx0 = min(x1, x2), by0 = min(y1, y2)
        let bdx = abs(x1 - x2), bdy = abs(y1 - y2)

        var fx = [CGFloat](repeating: 0, count: 4)
        var fy = [CGFloat](repeating: 0, count: 4)
        var fvis = [Bool](repeating: false, count: 4)
        for k in 0..<4 {
            let foot = paws[k]
            if foot.dot(Axes.camera.up) <= 14.0 {
                fvis[k] = true
                fx[k] = CGFloat(foot.x)
                fy[k] = CGFloat(Axes.below * foot.dot(Axes.camera.nose))
            }
        }
        let hasYarn = yarnRadius > 2.0
        let yx = CGFloat(yarnPos.x)
        let yy: CGFloat = hasYarn ? CGFloat(Axes.below * yarnPos.dot(Axes.camera.nose)) : 0

        for i in 0..<5 {
            let fi = Double(i)
            let width = CGFloat((13.0 + fi * 1.5) * shrink)
            g.fillEllipse(in: CGRect(x: bx0 - width, y: by0 - width * 0.35, width: bdx + width * 2.0, height: bdy + width * 0.7))

            let size = CGFloat(5.0 + fi * 0.9)
            let sy = size * 0.4
            let s2 = 2.0 * size
            let sy2 = 0.8 * size
            for k in 0..<4 where fvis[k] {
                g.fillEllipse(in: CGRect(x: fx[k] - size, y: fy[k] - sy, width: s2, height: sy2))
            }
            if hasYarn {
                let ys = CGFloat(yarnRadius * 0.92 + fi * 1.1)
                g.fillEllipse(in: CGRect(x: yx - ys, y: yy - ys * 0.38, width: 2.0 * ys, height: 0.76 * ys))
            }
        }
        g.restoreGState()
    }

    private static func fadeColor(_ c: ARGBColor, _ alpha: Double) -> ARGBColor {
        let a = Int((Ease.limit(alpha) * Double(c.a)).rounded(.toNearestOrEven))
        return ARGBColor(a: a, r: Int(c.r), g: Int(c.g), b: Int(c.b))
    }

    func drawSlap(_ g: CGContext, _ foot: V, _ power: Double, _ both: Bool) {
        if power <= 0.02 { return }
        let gx = CGFloat(foot.x + body.nose.x * 4.5)
        let gy = CGFloat(Axes.below * (foot.dot(Axes.camera.nose) + 4.5))
        let spread = 1.0 - power
        let baseAngle = atan2(body.nose.y * 0.45 + 0.2, body.nose.x)
        let alpha = Int((235.0 * Ease.limit(power * 1.25)).rounded(.toNearestOrEven))
        let ink = coat == Self.siamese
            ? ARGBColor(a: alpha, r: 78, g: 52, b: 55)
            : ARGBColor(a: alpha, r: 32, g: 26, b: 30)

        g.saveGState()
        g.setStrokeColor(ink.cgColor)
        g.setLineWidth(2.05)
        g.setLineCap(.round)

        let count = both ? 6 : 5
        let span = both ? 2.65 : 2.35
        for k in 0..<count {
            let u = Double(k) / Double(count - 1) - 0.5
            let ang = baseAngle + u * span
            let r0 = (both ? 10.5 : 7.5) + spread * 5.5 + (k % 2 == 0 ? 1.1 : 0.0)
            let r1 = r0 + (both ? 5.6 : 4.8) + 1.8 * power
            let x0 = gx + CGFloat(cos(ang) * r0)
            let y0 = gy + CGFloat(sin(ang) * r0 * 0.52)
            let x1 = gx + CGFloat(cos(ang) * r1)
            let y1 = gy + CGFloat(sin(ang) * r1 * 0.52)
            g.move(to: CGPoint(x: x0, y: y0))
            g.addLine(to: CGPoint(x: x1, y: y1))
        }
        g.strokePath()

        if power > 0.35 {
            let a = Ease.ramp(power, 0.35, 0.85)
            g.setFillColor(ARGBColor(a: Int(165.0 * a), r: 255, g: 214, b: 112).cgColor)
            let sx = gx + CGFloat(cos(baseAngle - 1.2) * (14.0 + spread * 6.0))
            let sy = gy + CGFloat(sin(baseAngle - 1.2) * (7.5 + spread * 3.0))
            g.fillEllipse(in: CGRect(x: sx - 2.1, y: sy - 2.1, width: 4.2, height: 4.2))
        }
        g.restoreGState()
    }

    func drawMeow(_ g: CGContext, _ alpha: Double) {
        if alpha <= 0.02 { return }
        let pop = 0.74 + 0.26 * Ease.smooth(alpha) + 0.095 * Ease.pulse(p.phase, 0.204, 0.079)
        let bx = CGFloat(Ease.bound(head.x + body.nose.x * 17.0, -60.0, 60.0))
        let by = CGFloat(Ease.bound(head.y - 62.0, -124.0, -52.0)) + CGFloat(sin(p.phase * Double.pi * 2.0) * 1.5)
        let a = Int((250.0 * Ease.limit(alpha)).rounded(.toNearestOrEven))
        let strokeA = Int((240.0 * Ease.limit(alpha)).rounded(.toNearestOrEven))

        g.saveGState()
        g.translateBy(x: bx, y: by)
        g.rotate(by: CGFloat((-3.2 + sin(p.phase * 8.0) * 2.75) * Double.pi / 180.0))
        g.scaleBy(x: CGFloat(pop), y: CGFloat(pop))

        let fillCol = ARGBColor(a: a, r: 255, g: 253, b: 250).cgColor
        let edgeCol = ARGBColor(a: strokeA, r: 34, g: 28, b: 34).cgColor
        g.setFillColor(fillCol)
        g.setStrokeColor(edgeCol)
        g.setLineWidth(2.15)

        let tx = CGFloat(Ease.bound((head.x - Double(bx)) * 0.55, -18.0, 18.0))
        let dot1 = CGRect(x: tx * 0.60 - 3.5, y: 15.5, width: 7.0, height: 5.6)
        g.fillEllipse(in: dot1)
        g.strokeEllipse(in: dot1)
        let dot2 = CGRect(x: tx * 0.88 - 2.2, y: 23.2, width: 4.4, height: 3.8)
        g.fillEllipse(in: dot2)
        g.strokeEllipse(in: dot2)

        let balloon = CGMutablePath()
        balloon.move(to: CGPoint(x: -36, y: 0))
        balloon.addCurve(to: CGPoint(x: 0, y: -14), control1: CGPoint(x: -35, y: -12), control2: CGPoint(x: -19, y: -14))
        balloon.addCurve(to: CGPoint(x: 36, y: 1), control1: CGPoint(x: 23, y: -14), control2: CGPoint(x: 36, y: -10))
        balloon.addCurve(to: CGPoint(x: 0, y: 13), control1: CGPoint(x: 36, y: 11), control2: CGPoint(x: 22, y: 14))
        balloon.addCurve(to: CGPoint(x: -36, y: 0), control1: CGPoint(x: -25, y: 13), control2: CGPoint(x: -37, y: 10))
        balloon.closeSubpath()
        g.addPath(balloon)
        g.drawPath(using: .fillStroke)

        g.setLineCap(.round)
        g.setLineJoin(.round)
        g.setLineWidth(2.55)

        g.addLines(between: [
            CGPoint(x: -28, y: 5), CGPoint(x: -26, y: -5), CGPoint(x: -22, y: 2),
            CGPoint(x: -18, y: -5), CGPoint(x: -17, y: 5)
        ])
        g.addLines(between: [
            CGPoint(x: -7, y: -6), CGPoint(x: -13, y: -6), CGPoint(x: -14, y: 4), CGPoint(x: -7, y: 4)
        ])
        g.move(to: CGPoint(x: -13, y: -1))
        g.addLine(to: CGPoint(x: -9, y: -1))
        g.addLines(between: [
            CGPoint(x: 8, y: -5), CGPoint(x: 10, y: 5), CGPoint(x: 15, y: -2),
            CGPoint(x: 17, y: 5), CGPoint(x: 22, y: -5)
        ])
        g.move(to: CGPoint(x: 27.5, y: -5.5))
        g.addLine(to: CGPoint(x: 26, y: 1))
        g.move(to: CGPoint(x: 25.2, y: 5))
        g.addLine(to: CGPoint(x: 25.7, y: 5))
        g.strokePath()

        g.strokeEllipse(in: CGRect(x: -4.2, y: -6.4, width: 9.2, height: 11.3))

        g.restoreGState()
    }

    func drawSnooze(_ g: CGContext, _ alpha: Double) {
        if alpha <= 0.02 { return }
        let ox = CGFloat(head.x + 20.0)
        let oy = CGFloat(head.y - 22.0)

        g.saveGState()
        g.setLineCap(.round)
        g.setLineJoin(.round)

        for k in 0..<3 {
            let u = Ease.fraction(beat * 0.32 + Double(k) / 3.0)
            let fade = Ease.window(u, 0.0, 0.18, 0.75, 1.0) * alpha
            if fade <= 0.02 { continue }
            let x = ox + CGFloat(u * 15.0 + sin(u * Double.pi * 2.0) * 1.8)
            let y = oy - CGFloat(u * 36.0)
            let sz = CGFloat(5.6 + u * 5.5)
            let a = Int((195.0 * fade).rounded(.toNearestOrEven))
            g.setStrokeColor(ARGBColor(a: a, r: 56, g: 51, b: 63).cgColor)
            g.setLineWidth(sz * 0.19)
            let slope = sz * CGFloat(0.15 * sin(9.0 * u))
            g.addLines(between: [
                CGPoint(x: x, y: y),
                CGPoint(x: x + sz * 0.83, y: y + slope),
                CGPoint(x: x - sz * 0.06, y: y + sz),
                CGPoint(x: x + sz * 0.83, y: y + sz + slope)
            ])
            g.strokePath()
        }
        g.restoreGState()
    }

    static func drawHeart(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ fill: ARGBColor, _ stroke: ARGBColor) {
        g.saveGState()
        g.translateBy(x: x, y: y)
        let s = size
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: s * 0.9))
        path.addCurve(to: CGPoint(x: 0, y: -s * 0.25), control1: CGPoint(x: -s * 1.2, y: s * 0.1), control2: CGPoint(x: -s * 1.15, y: -s * 0.85))
        path.addCurve(to: CGPoint(x: 0, y: s * 0.9), control1: CGPoint(x: s * 1.15, y: -s * 0.85), control2: CGPoint(x: s * 1.2, y: s * 0.1))
        path.closeSubpath()

        g.setFillColor(fill.cgColor)
        g.addPath(path)
        g.fillPath()

        if stroke.a > 0 {
            g.setStrokeColor(stroke.cgColor)
            g.setLineWidth(1.1)
            g.addPath(path)
            g.strokePath()
        }
        g.restoreGState()
    }

    func drawHearts(_ g: CGContext, _ alpha: Double) {
        if alpha <= 0.02 { return }
        let cx = CGFloat(head.x)
        let cy = CGFloat(head.y) - 22.0
        let gold = ARGBColor(a: 245, r: 232, g: 191, b: 72)
        let pink = ARGBColor(a: 245, r: 255, g: 142, b: 162)

        for k in 0..<3 {
            let u = Ease.fraction(p.phase * 0.55 + Double(k) * 0.333)
            let fade = Ease.window(u, 0.0, 0.16, 0.74, 1.0) * alpha
            if fade <= 0.02 { continue }
            let side: CGFloat = (k == 0) ? -19.0 : ((k == 1) ? 21.0 : 14.0)
            let hx = cx + side + CGFloat(sin(u * Double.pi * 2.0 + Double(k)) * 3.5)
            let hy = cy - CGFloat(u * 24.0) + (k == 2 ? 6.0 : 0.0)
            let sz = CGFloat(3.8 + sin(u * Double.pi) * 2.0)
            let baseCol = (k != 1) ? pink : gold
            Self.drawHeart(g, hx, hy, sz, Self.fadeColor(baseCol, fade), ARGBColor(a: Int(90.0 * fade), r: 255, g: 255, b: 255))
        }

        if alpha > 0.5 {
            let vib = Ease.ramp(alpha, 0.5, 0.85)
            let a = Int((125.0 * vib).rounded(.toNearestOrEven))
            let mx = CGFloat((hips.x + chest.x) * 0.5)
            let my = CGFloat((hips.y + chest.y) * 0.5 - 2.0)

            g.saveGState()
            g.setStrokeColor(ARGBColor(a: a, r: 130, g: 126, b: 134).cgColor)
            g.setLineWidth(1.45)
            g.setLineCap(.round)

            for s in [-1, 1] {
                for ring in 0..<2 {
                    let r = CGFloat(25.0 + Double(ring) * 4.5)
                    let startDeg: CGFloat = (s < 0) ? 152.0 : -28.0
                    let startRad = startDeg * .pi / 180.0
                    let endRad = (startDeg + 56.0) * .pi / 180.0
                    let xform = CGAffineTransform(translationX: mx, y: my).scaledBy(x: 1.0, y: 0.82)
                    let arc = CGMutablePath()
                    arc.addArc(center: .zero, radius: r, startAngle: startRad, endAngle: endRad, clockwise: false, transform: xform)
                    g.addPath(arc)
                    g.strokePath()
                }
            }
            g.restoreGState()
        }
    }

    static func drawStar(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ outer: CGFloat, _ fill: ARGBColor, _ edge: ARGBColor) {
        let inner = outer * 0.44
        let path = CGMutablePath()
        for i in 0..<10 {
            let ang = -Double.pi * 0.5 + Double(i) * Double.pi / 5.0
            let r = (i % 2 == 0) ? outer : inner
            let pt = CGPoint(x: x + CGFloat(cos(ang)) * r, y: y + CGFloat(sin(ang)) * r)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()

        g.saveGState()
        g.setFillColor(fill.cgColor)
        g.addPath(path)
        g.fillPath()
        if edge.a > 0 {
            g.setStrokeColor(edge.cgColor)
            g.setLineWidth(0.9)
            g.addPath(path)
            g.strokePath()
        }
        g.restoreGState()
    }

    func drawStars(_ g: CGContext, _ alpha: Double) {
        if alpha <= 0.02 { return }
        let cx = CGFloat(head.x * 0.65 + chest.x * 0.35)
        let topY = CGFloat(min(min(head.y, chest.y), min(paws[0].y, paws[1].y)))
        let cy = min(CGFloat(min(head.y, chest.y)) - 22.0, topY - 12.0)

        for k in 0..<4 {
            let ang = p.phase * 2.4 + Double(k) * Double.pi * 0.5
            let sx = cx + CGFloat(cos(ang) * 22.0)
            let sy = cy + CGFloat(sin(ang) * 7.5)
            let depth = CGFloat(0.82 + 0.22 * sin(ang))
            let a = Int((240.0 * alpha * (0.72 + 0.28 * sin(ang))).rounded(.toNearestOrEven))
            let fill = ARGBColor(a: a, r: 244, g: 200, b: 66)
            let rimCol = ARGBColor(a: Int(Double(a) * 0.55), r: 168, g: 120, b: 24)
            Self.drawStar(g, sx, sy, 4.3 * depth, fill, rimCol)
        }
    }

    func drawSpinner(_ g: CGContext, _ alpha: Double) {
        if alpha <= 0.02 { return }
        let spot = face.nose.z > 0.15
            ? head + face.project(0, 6.8, 17.2) * headSize
            : head + Axes.camera.up * 26.0
        let cx = CGFloat(spot.x)
        let cy = CGFloat(spot.y)
        let phase = Ease.fraction(beat * 1.25)
        let dots = 8

        g.saveGState()
        for k in 0..<dots {
            let ang = Double(k) * Ease.tau / Double(dots) - Double.pi * 0.5
            let dist = Ease.fraction(phase - Double(k) / Double(dots))
            let weight = Ease.limit(1.0 - dist * 1.15)
            let r = CGFloat(1.15 + 0.75 * weight)
            let dx = cx + CGFloat(cos(ang) * 4.8)
            let dy = cy + CGFloat(sin(ang) * 4.8)
            let bgA = Int(((40.0 + 105.0 * weight) * alpha).rounded(.toNearestOrEven))
            let fgA = Int(((65.0 + 190.0 * weight) * alpha).rounded(.toNearestOrEven))

            g.setFillColor(ARGBColor(a: bgA, r: 48, g: 42, b: 48).cgColor)
            g.fillEllipse(in: CGRect(x: dx - r - 0.55, y: dy - r - 0.55, width: 2.0 * (r + 0.55), height: 2.0 * (r + 0.55)))

            g.setFillColor(ARGBColor(a: fgA, r: 255, g: 255, b: 255).cgColor)
            g.fillEllipse(in: CGRect(x: dx - r, y: dy - r, width: 2.0 * r, height: 2.0 * r))
        }
        g.restoreGState()
    }

    func drawYarnThread(_ g: CGContext) {
        if yarnRadius < 3.0 { return }
        if yarnPos.z < max(head.z, chest.z) - 12.0 { return }
        let x = CGFloat(yarnPos.x)
        let y = CGFloat(yarnPos.y + yarnRadius * 0.68)
        let dir: CGFloat = body.nose.x >= 0 ? 1.0 : -1.0
        let wag = CGFloat(sin(beat * 3.6) * 2.4)

        g.saveGState()
        g.setStrokeColor(ARGBColor(a: 205, r: 190, g: 45, b: 89).cgColor)
        g.setLineWidth(1.65)
        g.setLineCap(.round)
        g.move(to: CGPoint(x: x + dir * 4.0, y: y))
        g.addCurve(
            to: CGPoint(x: x + dir * 23.0, y: y + 4.0 + wag * 0.5),
            control1: CGPoint(x: x + dir * 11.0, y: y + 6.0 + wag),
            control2: CGPoint(x: x + dir * 15.0, y: y - 2.0 - wag)
        )
        g.strokePath()
        g.restoreGState()
    }

    func accents(_ g: CGContext) {
        drawYarnThread(g)
        if p.slapL > 0.02 && p.slapR > 0.02 {
            drawSlap(g, (paws[0] + paws[1]) * 0.5, max(p.slapL, p.slapR), true)
        } else {
            if p.slapL > 0.02 { drawSlap(g, paws[0], p.slapL, false) }
            if p.slapR > 0.02 { drawSlap(g, paws[1], p.slapR, false) }
        }
        if p.spinner > 0.02 { drawSpinner(g, p.spinner) }
        if p.snooze > 0.02 { drawSnooze(g, p.snooze) }
        if p.hearts > 0.02 { drawHearts(g, p.hearts) }
        if p.stars > 0.02 { drawStars(g, p.stars) }
        if p.call > 0.02 { drawMeow(g, p.call) }
    }

    // MARK: - OysterCat 2.0 Convenience Pipeline & 3D-Projected Accessories

    /// Complete OysterCat 2.0 draw call: resolves built-in or `.oystercat` custom skin,
    /// renders the 3D volumetric cat + classic accents, and overlays all 3D-projected
    /// accessories, floating cyber pyramid crown, status badges, and speech bubble.
    func drawOyster(
        _ g: CGContext,
        skinId: String,
        customSkin: CustomSkinSpec?,
        accessories: [String],
        posture: Posture,
        time: Double,
        bubbleText: String,
        isSick: Bool,
        isHungry: Bool
    ) {
        let skinDef = Catalog.skin(id: skinId)
        let coatId: Int
        if let custom = customSkin {
            coatId = custom.patternType == "cyber" ? Self.cyberEgyptian : 0
        } else {
            coatId = skinDef.coatIndex
        }
        let prevCustom = self.customSkin
        self.customSkin = customSkin
        draw(g, coatId, posture, time)
        let isCyber = (customSkin?.hasCyberCrown == true)
            || (customSkin?.patternType == "cyber")
            || (customSkin == nil && (skinDef.isCyber || coatId == Self.cyberEgyptian))
        drawOysterExtras(
            g,
            accessories: accessories,
            isCyberSkin: isCyber,
            time: time,
            bubbleText: bubbleText,
            isSick: isSick,
            isHungry: isHungry
        )
        self.customSkin = prevCustom
    }

    /// Zero-copy high-FPS direct renderer into a reusable `PixelBuffer` (identical fast path to PawCursor-macOS!).
    func drawDirectOyster(
        dest: PixelBuffer,
        drawX: Float,
        drawY: Float,
        unit: Float,
        skinId: String,
        customSkin: CustomSkinSpec?,
        accessories: [String],
        posture: Posture,
        time: Double,
        bubbleText: String,
        isSick: Bool,
        isHungry: Bool
    ) {
        let skinDef = Catalog.skin(id: skinId)
        let coatId: Int
        if let custom = customSkin {
            coatId = custom.patternType == "cyber" ? Self.cyberEgyptian : 0
        } else {
            coatId = skinDef.coatIndex
        }
        let prevCustom = self.customSkin
        self.customSkin = customSkin
        drawDirect(dest: dest, drawX: drawX, drawY: drawY, unit: unit, coat: coatId, posture: posture, time: time)
        let isCyber = (customSkin?.hasCyberCrown == true)
            || (customSkin?.patternType == "cyber")
            || (customSkin == nil && (skinDef.isCyber || coatId == Self.cyberEgyptian))
        if isCyber || !accessories.isEmpty || !bubbleText.isEmpty || isSick || isHungry {
            let g = dest.context
            g.saveGState()
            g.translateBy(x: CGFloat(drawX), y: CGFloat(drawY))
            g.scaleBy(x: CGFloat(unit), y: CGFloat(unit))
            drawOysterExtras(
                g,
                accessories: accessories,
                isCyberSkin: isCyber,
                time: time,
                bubbleText: bubbleText,
                isSick: isSick,
                isHungry: isHungry
            )
            g.restoreGState()
        }
        self.customSkin = prevCustom
    }

    /// Draws all OysterCat 2.0 3D-projected accessories, floating holographic cyber crown,
    /// sick/hungry indicators, and soft rounded speech bubble in model-space coordinates.
    func drawOysterExtras(
        _ g: CGContext,
        accessories: [String],
        isCyberSkin: Bool,
        time: Double,
        bubbleText: String,
        isSick: Bool,
        isHungry: Bool
    ) {
        let accSet = Set(accessories)
        let showCyberCrown = isCyberSkin || accSet.contains("cyber_crown")

        // Back-anchored accessories first
        if accSet.contains("hero_cape") {
            drawHeroCape(g, time: time)
        }

        // Neck accessories anchored to chest/head junction
        if accSet.contains("scarf") {
            drawScarf(g, time: time)
        }
        if accSet.contains("bell_collar") {
            drawBellCollar(g, time: time)
        }
        if accSet.contains("bowtie") {
            drawBowtie(g)
        }

        // Eye-level accessories anchored to projected eyes
        if accSet.contains("sunglasses") {
            drawSunglasses(g)
        }

        // Head-anchored accessories
        if accSet.contains("detective_hat") {
            drawDetectiveHat(g)
        }
        if accSet.contains("orange_hat") {
            drawOrangeHat(g)
        }
        if accSet.contains("gold_crown") {
            drawGoldCrown(g, time: time)
        }
        if accSet.contains("ribbon_bow") {
            drawRibbonBow(g)
        }

        // Floating holographic Cyber Pyramid Crown (auto for Cyber Egyptian or equipped)
        if showCyberCrown {
            drawCyberPyramidCrown(g, time: time)
        }

        // Status badges (sick / hungry)
        if isSick {
            drawSickBadge(g, time: time)
        }
        if isHungry {
            drawHungryBadge(g, time: time)
        }

        // Soft rounded speech bubble
        if !bubbleText.isEmpty {
            drawSpeechBubble(g, text: bubbleText, time: time, extraTopLift: showCyberCrown ? 26.0 : 0.0)
        }
    }

    // MARK: - 10 Accessories in 3D Projected Coordinates

    private var headTiltAngle: CGFloat {
        CGFloat(atan2(face.up.x, -face.up.y))
    }

    private func drawHeroCape(_ g: CGContext, time: Double) {
        let collar = V.mix(chest, head, 0.36)
        let backRoot = collar - body.nose * 4.5 + body.up * 3.0
        let leftSh = backRoot + body.side * 11.5
        let rightSh = backRoot - body.side * 11.5
        let flutter = sin(time * 5.2) * 3.8 + cos(time * 2.9) * 1.6
        let tailAnchor = hips - body.nose * 13.0 + body.up * (5.5 + flutter * 0.35)
        let hemL = tailAnchor + body.side * 17.5 + Axes.camera.up * (-2.0 + flutter * 0.5)
        let hemR = tailAnchor - body.side * 17.5 + Axes.camera.up * (-2.0 - flutter * 0.4)
        let hemM = tailAnchor + Axes.camera.up * (-5.5 + flutter * 0.6)

        g.saveGState()
        // Flowing crimson cape body (visible especially when side/back facing or fluttering out from flanks)
        let capePath = CGMutablePath()
        capePath.move(to: CGPoint(x: leftSh.x, y: leftSh.y))
        capePath.addQuadCurve(
            to: CGPoint(x: hemL.x, y: hemL.y),
            control: CGPoint(x: (leftSh.x + hemL.x) * 0.5 + flutter * 0.4, y: (leftSh.y + hemL.y) * 0.5 - 3.0)
        )
        capePath.addQuadCurve(
            to: CGPoint(x: hemR.x, y: hemR.y),
            control: CGPoint(x: hemM.x, y: hemM.y)
        )
        capePath.addQuadCurve(
            to: CGPoint(x: rightSh.x, y: rightSh.y),
            control: CGPoint(x: (rightSh.x + hemR.x) * 0.5 - flutter * 0.3, y: (rightSh.y + hemR.y) * 0.5 - 3.0)
        )
        capePath.closeSubpath()

        let capeAlpha = body.nose.z > 0.45 ? 195 : 235
        g.setFillColor(ARGBColor(a: capeAlpha, r: 217, g: 59, b: 59).cgColor)
        g.addPath(capePath)
        g.fillPath()

        g.setStrokeColor(ARGBColor(a: capeAlpha, r: 138, g: 24, b: 30).cgColor)
        g.setLineWidth(1.4)
        g.addPath(capePath)
        g.strokePath()

        // Golden hero collar clasp on throat when front is visible
        if body.nose.z > -0.35 {
            let clasp = collar + body.nose * 11.2
            g.setFillColor(ARGBColor(rgb: 0xf4c542).cgColor)
            g.setStrokeColor(ARGBColor(rgb: 0x8c5b10).cgColor)
            g.setLineWidth(1.1)
            let r: CGFloat = 3.6
            g.fillEllipse(in: CGRect(x: CGFloat(clasp.x) - r, y: CGFloat(clasp.y) - r, width: r * 2, height: r * 2))
            g.strokeEllipse(in: CGRect(x: CGFloat(clasp.x) - r, y: CGFloat(clasp.y) - r, width: r * 2, height: r * 2))
        }
        g.restoreGState()
    }

    private func drawBellCollar(_ g: CGContext, time: Double) {
        let neck = V.mix(chest, head, 0.36)
        let leftPt = neck + body.side * 12.2 + body.nose * 3.0
        let rightPt = neck - body.side * 12.2 + body.nose * 3.0
        let frontPt = neck + body.nose * 12.6 - body.up * 2.2

        g.saveGState()
        g.setLineCap(.round)
        // Red collar strap wrapping around neck
        let strap = CGMutablePath()
        strap.move(to: CGPoint(x: leftPt.x, y: leftPt.y))
        strap.addQuadCurve(to: CGPoint(x: rightPt.x, y: rightPt.y), control: CGPoint(x: frontPt.x, y: frontPt.y))
        g.setStrokeColor(ARGBColor(rgb: 0x7c1d22).cgColor)
        g.setLineWidth(4.8)
        g.addPath(strap)
        g.strokePath()
        g.setStrokeColor(ARGBColor(rgb: 0xd94646).cgColor)
        g.setLineWidth(3.1)
        g.addPath(strap)
        g.strokePath()

        // Hanging gold bell when throat faces viewer/side
        if body.nose.z > -0.45 {
            let sway = CGFloat(sin(time * 4.4) * 0.9)
            let bx = CGFloat(frontPt.x) + sway
            let by = CGFloat(frontPt.y) + 3.2
            let br: CGFloat = 4.2
            g.setFillColor(ARGBColor(rgb: 0xf5b942).cgColor)
            g.setStrokeColor(ARGBColor(rgb: 0x8f5b12).cgColor)
            g.setLineWidth(1.1)
            let bellRect = CGRect(x: bx - br, y: by - br, width: br * 2, height: br * 2)
            g.fillEllipse(in: bellRect)
            g.strokeEllipse(in: bellRect)

            // Bell equatorial ridge & bottom key-slot
            g.move(to: CGPoint(x: bx - br * 0.85, y: by + 0.5))
            g.addLine(to: CGPoint(x: bx + br * 0.85, y: by + 0.5))
            g.strokePath()
            g.setFillColor(ARGBColor(rgb: 0x5c3808).cgColor)
            g.fillEllipse(in: CGRect(x: bx - 1.1, y: by + 1.0, width: 2.2, height: 2.2))

            // Specular gleam
            g.setFillColor(ARGBColor(a: 230, r: 255, g: 250, b: 224).cgColor)
            g.fillEllipse(in: CGRect(x: bx - 2.2, y: by - 2.6, width: 2.0, height: 1.8))
        }
        g.restoreGState()
    }

    private func drawBowtie(_ g: CGContext) {
        if body.nose.z < -0.40 { return }
        let neck = V.mix(chest, head, 0.36) + body.nose * 12.8 - body.up * 1.8
        let angle = CGFloat(atan2(body.side.y, body.side.x))
        let foreshorten = CGFloat(max(0.45, abs(body.side.x)))

        g.saveGState()
        g.translateBy(x: CGFloat(neck.x), y: CGFloat(neck.y))
        g.rotate(by: angle)
        g.scaleBy(x: foreshorten, y: 1.0)

        let bowFill = ARGBColor(rgb: 0xe04658).cgColor
        let bowEdge = ARGBColor(rgb: 0x7d1927).cgColor
        g.setFillColor(bowFill)
        g.setStrokeColor(bowEdge)
        g.setLineWidth(1.15)
        g.setLineJoin(.round)

        // Left & right velvet wings
        for sign: CGFloat in [-1, 1] {
            let wing = CGMutablePath()
            wing.move(to: .zero)
            wing.addCurve(
                to: CGPoint(x: sign * 9.5, y: -4.8),
                control1: CGPoint(x: sign * 3.5, y: -4.8),
                control2: CGPoint(x: sign * 8.2, y: -6.2)
            )
            wing.addCurve(
                to: CGPoint(x: sign * 9.5, y: 4.8),
                control1: CGPoint(x: sign * 10.8, y: -2.0),
                control2: CGPoint(x: sign * 10.8, y: 2.0)
            )
            wing.addCurve(
                to: .zero,
                control1: CGPoint(x: sign * 8.2, y: 6.2),
                control2: CGPoint(x: sign * 3.5, y: 4.8)
            )
            wing.closeSubpath()
            g.addPath(wing)
            g.drawPath(using: .fillStroke)

            // Soft velvet highlight crease
            g.setStrokeColor(ARGBColor(a: 150, r: 255, g: 168, b: 180).cgColor)
            g.setLineWidth(0.9)
            g.move(to: CGPoint(x: sign * 2.4, y: -1.4))
            g.addLine(to: CGPoint(x: sign * 6.8, y: -2.5))
            g.strokePath()
            g.setStrokeColor(bowEdge)
            g.setLineWidth(1.15)
        }

        // Center knot
        let knot = CGRect(x: -2.6, y: -2.8, width: 5.2, height: 5.6)
        g.fillRoundedRect(knot, radius: 2.0, color: ARGBColor(rgb: 0xc22b3e))
        g.strokeRoundedRect(knot, radius: 2.0, color: ARGBColor(rgb: 0x7d1927), lineWidth: 1.0)
        g.restoreGState()
    }

    private func drawScarf(_ g: CGContext, time: Double) {
        let neck = V.mix(chest, head, 0.35)
        let leftPt = neck + body.side * 14.5 + body.nose * 2.5
        let rightPt = neck - body.side * 14.5 + body.nose * 2.5
        let frontPt = neck + body.nose * 13.8 - body.up * 2.0
        let sway = sin(time * 3.1) * 2.2

        g.saveGState()
        g.setLineCap(.round)

        // Trailing knit scarf tail draped down the chest/side
        let tailStart = neck + body.nose * 11.5 - body.side * 5.0
        let tailPath = CGMutablePath()
        tailPath.move(to: CGPoint(x: tailStart.x - 3.2, y: tailStart.y))
        tailPath.addQuadCurve(
            to: CGPoint(x: tailStart.x - 5.5 + sway, y: tailStart.y + 18.0),
            control: CGPoint(x: tailStart.x - 6.0 + sway * 0.5, y: tailStart.y + 9.0)
        )
        tailPath.addLine(to: CGPoint(x: tailStart.x + 2.2 + sway, y: tailStart.y + 17.5))
        tailPath.addQuadCurve(
            to: CGPoint(x: tailStart.x + 3.6, y: tailStart.y),
            control: CGPoint(x: tailStart.x + 2.5 + sway * 0.4, y: tailStart.y + 9.0)
        )
        tailPath.closeSubpath()

        g.setFillColor(ARGBColor(rgb: 0x3f8ce8).cgColor)
        g.addPath(tailPath)
        g.fillPath()
        g.setStrokeColor(ARGBColor(rgb: 0x1e4e8c).cgColor)
        g.setLineWidth(1.1)
        g.addPath(tailPath)
        g.strokePath()

        // Cream knit stripes on trailing tail
        g.setStrokeColor(ARGBColor(rgb: 0xdff0ff).cgColor)
        g.setLineWidth(1.8)
        g.move(to: CGPoint(x: tailStart.x - 4.4 + sway * 0.65, y: tailStart.y + 11.5))
        g.addLine(to: CGPoint(x: tailStart.x + 2.4 + sway * 0.65, y: tailStart.y + 11.2))
        g.move(to: CGPoint(x: tailStart.x - 4.8 + sway * 0.85, y: tailStart.y + 15.0))
        g.addLine(to: CGPoint(x: tailStart.x + 2.1 + sway * 0.85, y: tailStart.y + 14.7))
        g.strokePath()

        // Main chunky knit collar wrap
        let wrap = CGMutablePath()
        wrap.move(to: CGPoint(x: leftPt.x, y: leftPt.y))
        wrap.addQuadCurve(to: CGPoint(x: rightPt.x, y: rightPt.y), control: CGPoint(x: frontPt.x, y: frontPt.y))
        g.setStrokeColor(ARGBColor(rgb: 0x1e4e8c).cgColor)
        g.setLineWidth(8.4)
        g.addPath(wrap)
        g.strokePath()
        g.setStrokeColor(ARGBColor(rgb: 0x3f8ce8).cgColor)
        g.setLineWidth(6.2)
        g.addPath(wrap)
        g.strokePath()

        // Soft knit rib accents across wrap
        g.setStrokeColor(ARGBColor(a: 185, r: 196, g: 228, b: 255).cgColor)
        g.setLineWidth(1.4)
        for u in [0.24, 0.42, 0.60, 0.78] {
            let a = V.quad(leftPt, frontPt, rightPt, u)
            g.move(to: CGPoint(x: a.x - 1.0, y: a.y - 2.3))
            g.addLine(to: CGPoint(x: a.x + 1.0, y: a.y + 2.3))
        }
        g.strokePath()
        g.restoreGState()
    }

    private func drawSunglasses(_ g: CGContext) {
        if face.nose.z < -0.10 { return }
        let lPos = head + face.transform(leftEye + V(0, 0.2, 2.6)) * headSize
        let rPos = head + face.transform(rightEye + V(0, 0.2, 2.6)) * headSize
        let mid = (lPos + rPos) * 0.5
        let d = lPos - rPos
        let dist = sqrt(d.x * d.x + d.y * d.y)
        if dist < 4.0 { return }
        let angle = CGFloat(atan2(d.y, d.x))
        let halfSpan = CGFloat(dist * 0.5)
        let lensW = max(5.8, min(11.0, halfSpan * 0.96))
        let lensH: CGFloat = 7.4

        g.saveGState()
        g.translateBy(x: CGFloat(mid.x), y: CGFloat(mid.y))
        g.rotate(by: angle)

        // Pixel-styled dark bridge & temples
        g.setFillColor(ARGBColor(rgb: 0x141822).cgColor)
        g.fill(CGRect(x: -halfSpan - lensW * 0.62, y: -lensH * 0.55, width: (halfSpan + lensW * 0.62) * 2.0, height: 2.2))

        for side: CGFloat in [-1, 1] {
            let cx = side * halfSpan
            let frameRect = CGRect(x: cx - lensW * 0.58, y: -lensH * 0.52, width: lensW * 1.16, height: lensH)
            g.fillRoundedRect(frameRect, radius: 1.6, color: ARGBColor(rgb: 0x121620))
            let innerRect = frameRect.insetBy(dx: 1.2, dy: 1.2)
            g.fillRoundedRect(innerRect, radius: 1.0, color: ARGBColor(a: 238, r: 28, g: 36, b: 56))

            // Iconic pixel white diagonal reflection blocks
            g.setFillColor(ARGBColor(a: 225, r: 242, g: 248, b: 255).cgColor)
            g.fill(CGRect(x: innerRect.minX + 1.2, y: innerRect.minY + 1.0, width: 2.0, height: 1.5))
            g.fill(CGRect(x: innerRect.minX + 2.8, y: innerRect.minY + 2.3, width: 2.0, height: 1.5))
        }
        g.restoreGState()
    }

    private func drawDetectiveHat(_ g: CGContext) {
        let top = head + face.project(0, 15.8, 1.0) * headSize
        g.saveGState()
        g.translateBy(x: CGFloat(top.x), y: CGFloat(top.y))
        g.rotate(by: headTiltAngle)

        // Tweed brown brim
        let brim = CGRect(x: -18.5, y: -2.0, width: 37.0, height: 7.4)
        g.setFillColor(ARGBColor(rgb: 0x694930).cgColor)
        g.setStrokeColor(ARGBColor(rgb: 0x3b2718).cgColor)
        g.setLineWidth(1.3)
        g.fillEllipse(in: brim)
        g.strokeEllipse(in: brim)

        // Crown dome
        let crown = CGMutablePath()
        crown.move(to: CGPoint(x: -11.8, y: 0.5))
        crown.addCurve(to: CGPoint(x: 0, y: -13.5), control1: CGPoint(x: -11.5, y: -10.5), control2: CGPoint(x: -6.0, y: -13.8))
        crown.addCurve(to: CGPoint(x: 11.8, y: 0.5), control1: CGPoint(x: 6.0, y: -13.8), control2: CGPoint(x: 11.5, y: -10.5))
        crown.closeSubpath()
        g.setFillColor(ARGBColor(rgb: 0x7a573b).cgColor)
        g.addPath(crown)
        g.drawPath(using: .fillStroke)

        // Subtle plaid stitch lines
        g.setStrokeColor(ARGBColor(a: 110, r: 58, g: 37, b: 22).cgColor)
        g.setLineWidth(0.85)
        g.move(to: CGPoint(x: 0, y: -13.0))
        g.addLine(to: CGPoint(x: 0, y: -1.5))
        g.move(to: CGPoint(x: -6.0, y: -10.5))
        g.addLine(to: CGPoint(x: -6.5, y: -1.5))
        g.move(to: CGPoint(x: 6.0, y: -10.5))
        g.addLine(to: CGPoint(x: 6.5, y: -1.5))
        g.strokePath()

        // Dark chocolate hatband + mini brass buckle
        g.fillRoundedRect(CGRect(x: -11.5, y: -3.2, width: 23.0, height: 3.4), radius: 1.2, color: ARGBColor(rgb: 0x3f2919))
        g.fillRoundedRect(CGRect(x: -2.4, y: -3.4, width: 4.8, height: 3.8), radius: 0.9, color: ARGBColor(rgb: 0xe6b54a))
        g.restoreGState()
    }

    private func drawOrangeHat(_ g: CGContext) {
        let top = head + face.project(0, 15.2, 1.5) * headSize
        g.saveGState()
        g.translateBy(x: CGFloat(top.x), y: CGFloat(top.y))
        g.rotate(by: headTiltAngle)

        // Plump mandarin orange plush dome
        let dome = CGRect(x: -13.5, y: -13.0, width: 27.0, height: 17.5)
        g.setFillColor(ARGBColor(rgb: 0xf28d35).cgColor)
        g.setStrokeColor(ARGBColor(rgb: 0xa64e12).cgColor)
        g.setLineWidth(1.3)
        g.fillEllipse(in: dome)
        g.strokeEllipse(in: dome)

        // Cute tangerine specular highlight & dimples
        g.setFillColor(ARGBColor(a: 150, r: 255, g: 215, b: 145).cgColor)
        g.fillEllipse(in: CGRect(x: -8.5, y: -10.2, width: 6.5, height: 3.2))
        g.setFillColor(ARGBColor(a: 120, r: 196, g: 92, b: 22).cgColor)
        g.fillEllipse(in: CGRect(x: 4.5, y: -7.0, width: 1.5, height: 1.5))
        g.fillEllipse(in: CGRect(x: 7.2, y: -4.2, width: 1.4, height: 1.4))

        // Green stem & lively leaf
        g.setStrokeColor(ARGBColor(rgb: 0x457d2c).cgColor)
        g.setLineWidth(2.0)
        g.setLineCap(.round)
        g.move(to: CGPoint(x: 0, y: -12.5))
        g.addQuadCurve(to: CGPoint(x: 1.5, y: -18.5), control: CGPoint(x: -0.5, y: -15.8))
        g.strokePath()

        let leaf = CGMutablePath()
        leaf.move(to: CGPoint(x: 0.8, y: -15.6))
        leaf.addQuadCurve(to: CGPoint(x: 10.5, y: -17.6), control: CGPoint(x: 5.2, y: -20.8))
        leaf.addQuadCurve(to: CGPoint(x: 0.8, y: -15.6), control: CGPoint(x: 6.0, y: -13.0))
        leaf.closeSubpath()
        g.setFillColor(ARGBColor(rgb: 0x58b849).cgColor)
        g.setStrokeColor(ARGBColor(rgb: 0x2f7024).cgColor)
        g.setLineWidth(1.0)
        g.addPath(leaf)
        g.drawPath(using: .fillStroke)
        g.restoreGState()
    }

    private func drawGoldCrown(_ g: CGContext, time: Double) {
        let top = head + face.project(0, 16.4, 1.2) * headSize
        g.saveGState()
        g.translateBy(x: CGFloat(top.x), y: CGFloat(top.y))
        g.rotate(by: headTiltAngle)

        let crown = CGMutablePath()
        crown.move(to: CGPoint(x: -10.5, y: 1.5))
        crown.addLine(to: CGPoint(x: -12.2, y: -10.5))
        crown.addLine(to: CGPoint(x: -4.8, y: -4.5))
        crown.addLine(to: CGPoint(x: 0, y: -13.5))
        crown.addLine(to: CGPoint(x: 4.8, y: -4.5))
        crown.addLine(to: CGPoint(x: 12.2, y: -10.5))
        crown.addLine(to: CGPoint(x: 10.5, y: 1.5))
        crown.closeSubpath()

        g.setFillColor(ARGBColor(rgb: 0xffd24d).cgColor)
        g.setStrokeColor(ARGBColor(rgb: 0xa66a0e).cgColor)
        g.setLineWidth(1.25)
        g.setLineJoin(.round)
        g.addPath(crown)
        g.drawPath(using: .fillStroke)

        // Base rim band
        g.fillRoundedRect(CGRect(x: -10.6, y: -1.8, width: 21.2, height: 3.6), radius: 1.2, color: ARGBColor(rgb: 0xe6a622))
        g.strokeRoundedRect(CGRect(x: -10.6, y: -1.8, width: 21.2, height: 3.6), radius: 1.2, color: ARGBColor(rgb: 0xa66a0e), lineWidth: 0.9)

        // Royal gems (ruby center, sapphire sides)
        g.setFillColor(ARGBColor(rgb: 0xe83b52).cgColor)
        g.fillEllipse(in: CGRect(x: -1.9, y: -1.6, width: 3.8, height: 3.2))
        g.setFillColor(ARGBColor(rgb: 0x3b96f0).cgColor)
        g.fillEllipse(in: CGRect(x: -7.5, y: -1.3, width: 2.8, height: 2.5))
        g.fillEllipse(in: CGRect(x: 4.7, y: -1.3, width: 2.8, height: 2.5))

        // Pearl tips
        let gleam = 205 + Int(50.0 * (0.5 + 0.5 * sin(time * 4.0)))
        g.setFillColor(ARGBColor(a: gleam, r: 255, g: 252, b: 235).cgColor)
        for pt in [CGPoint(x: -12.2, y: -11.0), CGPoint(x: 0, y: -14.2), CGPoint(x: 12.2, y: -11.0)] {
            g.fillEllipse(in: CGRect(x: pt.x - 1.6, y: pt.y - 1.6, width: 3.2, height: 3.2))
        }
        g.restoreGState()
    }

    private func drawRibbonBow(_ g: CGContext) {
        let earBase = head + face.project(12.2, 13.8, 3.6) * headSize
        g.saveGState()
        g.translateBy(x: CGFloat(earBase.x), y: CGFloat(earBase.y))
        g.rotate(by: headTiltAngle + 0.28)

        let pink = ARGBColor(rgb: 0xf584a8).cgColor
        let edge = ARGBColor(rgb: 0xa6385e).cgColor
        g.setFillColor(pink)
        g.setStrokeColor(edge)
        g.setLineWidth(1.1)

        // Cute ribbon tails
        for sign: CGFloat in [-1, 1] {
            let tail = CGMutablePath()
            tail.move(to: CGPoint(x: sign * 1.0, y: 1.0))
            tail.addLine(to: CGPoint(x: sign * 5.2, y: 8.2))
            tail.addLine(to: CGPoint(x: sign * 1.8, y: 6.4))
            tail.closeSubpath()
            g.addPath(tail)
            g.drawPath(using: .fillStroke)
        }

        // Sakura pink bow loops
        for sign: CGFloat in [-1, 1] {
            let loop = CGMutablePath()
            loop.move(to: .zero)
            loop.addCurve(to: CGPoint(x: sign * 8.4, y: -3.8), control1: CGPoint(x: sign * 3.0, y: -5.4), control2: CGPoint(x: sign * 7.8, y: -5.6))
            loop.addCurve(to: CGPoint(x: sign * 7.8, y: 3.8), control1: CGPoint(x: sign * 9.6, y: -1.0), control2: CGPoint(x: sign * 9.4, y: 2.0))
            loop.addCurve(to: .zero, control1: CGPoint(x: sign * 5.6, y: 4.8), control2: CGPoint(x: sign * 2.5, y: 2.8))
            loop.closeSubpath()
            g.addPath(loop)
            g.drawPath(using: .fillStroke)
        }

        g.setFillColor(ARGBColor(rgb: 0xffb3cb).cgColor)
        g.fillEllipse(in: CGRect(x: -2.4, y: -2.4, width: 4.8, height: 4.8))
        g.strokeEllipse(in: CGRect(x: -2.4, y: -2.4, width: 4.8, height: 4.8))
        g.restoreGState()
    }

    private func drawCyberPyramidCrown(_ g: CGContext, time: Double) {
        let bob = sin(time * 2.7) * 2.8
        let pulse = 0.5 + 0.5 * sin(time * 3.8)
        let anchor = head + Axes.camera.up * (33.5 * headSize + bob)
        let cx = CGFloat(anchor.x)
        let cy = CGFloat(anchor.y)

        g.saveGState()
        // Subtle cyan holographic halo ring directly beneath the floating pyramid
        let haloAlpha = Int(65.0 + 55.0 * pulse)
        g.setStrokeColor(ARGBColor(a: haloAlpha, r: 41, g: 242, b: 232).cgColor)
        g.setLineWidth(1.25)
        g.strokeEllipse(in: CGRect(x: cx - 12.5, y: cy + 8.0, width: 25.0, height: 6.2))
        g.setFillColor(ARGBColor(a: Int(28.0 + 24.0 * pulse), r: 41, g: 242, b: 232).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 10.5, y: cy + 8.6, width: 21.0, height: 4.8))

        if let img = Self.cyberCrownImage() {
            let aspect = CGFloat(img.height) / max(1.0, CGFloat(img.width))
            let drawW: CGFloat = 29.0 * CGFloat(headSize)
            let drawH: CGFloat = drawW * aspect
            let dest = CGRect(x: cx - drawW * 0.5, y: cy - drawH * 0.56, width: drawW, height: drawH)
            g.setAlpha(0.95)
            g.drawImageTopLeft(img, in: dest)
        } else {
            // Crisp holographic wireframe pyramid fallback if PNG is absent
            let apex = CGPoint(x: cx, y: cy - 13.0)
            let left = CGPoint(x: cx - 11.5, y: cy + 5.5)
            let right = CGPoint(x: cx + 11.5, y: cy + 5.5)
            let front = CGPoint(x: cx, y: cy + 9.2)

            let bodyPath = CGMutablePath()
            bodyPath.move(to: apex)
            bodyPath.addLine(to: left)
            bodyPath.addLine(to: front)
            bodyPath.addLine(to: right)
            bodyPath.closeSubpath()
            g.setFillColor(ARGBColor(a: 110, r: 41, g: 242, b: 232).cgColor)
            g.addPath(bodyPath)
            g.fillPath()

            g.setStrokeColor(ARGBColor(a: 240, r: 41, g: 242, b: 232).cgColor)
            g.setLineWidth(1.5)
            g.addPath(bodyPath)
            g.strokePath()
            g.move(to: apex)
            g.addLine(to: front)
            g.strokePath()

            // Golden Eye of Providence core
            g.setFillColor(ARGBColor(rgb: 0xeab243).cgColor)
            g.fillEllipse(in: CGRect(x: cx - 2.6, y: cy - 2.2, width: 5.2, height: 3.8))
        }
        g.restoreGState()
    }

    // MARK: - Status Badges & Soft Rounded Speech Bubble

    private func drawSickBadge(_ g: CGContext, time: Double) {
        let bob = CGFloat(sin(time * 3.4) * 1.8)
        let bx = CGFloat(head.x) + 23.0
        let by = CGFloat(head.y) - 24.0 + bob

        g.saveGState()
        // Soft pastel pill badge background
        let bg = CGRect(x: bx - 10.5, y: by - 10.5, width: 21.0, height: 21.0)
        g.setFillColor(ARGBColor(a: 235, r: 246, g: 240, b: 255).cgColor)
        g.setStrokeColor(ARGBColor(a: 220, r: 148, g: 112, b: 204).cgColor)
        g.setLineWidth(1.4)
        g.fillEllipse(in: bg)
        g.strokeEllipse(in: bg)

        // Cute thermometer / dizzy purple spiral
        g.setStrokeColor(ARGBColor(rgb: 0x8654cc).cgColor)
        g.setLineWidth(1.65)
        g.setLineCap(.round)
        let spiral = CGMutablePath()
        let turns = 2.1
        let steps = 28
        for i in 0...steps {
            let u = Double(i) / Double(steps)
            let ang = u * turns * Double.pi * 2.0 + time * 2.6
            let r = CGFloat(1.0 + u * 5.6)
            let pt = CGPoint(x: bx + CGFloat(cos(ang)) * r, y: by + CGFloat(sin(ang)) * r)
            if i == 0 { spiral.move(to: pt) } else { spiral.addLine(to: pt) }
        }
        g.addPath(spiral)
        g.strokePath()
        g.restoreGState()
    }

    private func drawHungryBadge(_ g: CGContext, time: Double) {
        let bob = CGFloat(sin(time * 3.0 + 1.2) * 2.0)
        let bx = CGFloat(head.x) - 24.0
        let by = CGFloat(head.y) - 26.0 + bob

        g.saveGState()
        // Thought bubble backdrop
        let bg = CGRect(x: bx - 12.5, y: by - 9.5, width: 25.0, height: 19.0)
        g.setFillColor(ARGBColor(a: 242, r: 255, g: 249, b: 238).cgColor)
        g.setStrokeColor(ARGBColor(a: 225, r: 214, g: 138, b: 64).cgColor)
        g.setLineWidth(1.35)
        g.fillEllipse(in: bg)
        g.strokeEllipse(in: bg)
        // Small thought bubble dot
        g.fillEllipse(in: CGRect(x: bx + 6.5, y: by + 9.5, width: 4.2, height: 3.6))
        g.strokeEllipse(in: CGRect(x: bx + 6.5, y: by + 9.5, width: 4.2, height: 3.6))

        // Crisp cute fishbone icon inside
        g.setStrokeColor(ARGBColor(rgb: 0xd97324).cgColor)
        g.setFillColor(ARGBColor(rgb: 0xd97324).cgColor)
        g.setLineWidth(1.45)
        g.setLineCap(.round)
        g.setLineJoin(.round)

        // Spine
        g.move(to: CGPoint(x: bx - 6.5, y: by))
        g.addLine(to: CGPoint(x: bx + 6.0, y: by))
        // Ribs
        for rx: CGFloat in [-2.0, 0.5, 3.0] {
            g.move(to: CGPoint(x: bx + rx, y: by - 3.2))
            g.addLine(to: CGPoint(x: bx + rx, y: by + 3.2))
        }
        // Tail fork
        g.move(to: CGPoint(x: bx + 5.8, y: by))
        g.addLine(to: CGPoint(x: bx + 8.6, y: by - 3.0))
        g.move(to: CGPoint(x: bx + 5.8, y: by))
        g.addLine(to: CGPoint(x: bx + 8.6, y: by + 3.0))
        g.strokePath()

        // Fish head triangle
        let fHead = CGMutablePath()
        fHead.move(to: CGPoint(x: bx - 8.6, y: by))
        fHead.addLine(to: CGPoint(x: bx - 4.4, y: by - 3.4))
        fHead.addLine(to: CGPoint(x: bx - 4.4, y: by + 3.4))
        fHead.closeSubpath()
        g.addPath(fHead)
        g.fillPath()
        g.restoreGState()
    }

    private func drawSpeechBubble(_ g: CGContext, text: String, time: Double, extraTopLift: CGFloat) {
        let fontSize: CGFloat = 10.5
        let measured = g.measureText(text, fontSize: fontSize, weight: .medium, maxWidth: 148.0)
        let padX: CGFloat = 9.0
        let padY: CGFloat = 4.8
        let bw = min(166.0, max(38.0, measured.width + padX * 2.0))
        let bh = max(20.0, measured.height + padY * 2.0)

        let bob = CGFloat(sin(time * 2.5) * 1.4)
        let cx = CGFloat(Ease.bound(head.x, -56.0, 56.0))
        let bottomY = CGFloat(head.y) - 36.0 - extraTopLift + bob
        let rect = CGRect(x: cx - bw * 0.5, y: bottomY - bh, width: bw, height: bh)
        let radius: CGFloat = min(10.0, bh * 0.48)

        g.saveGState()
        // Soft drop shadow
        let shadowRect = rect.offsetBy(dx: 0, dy: 2.0)
        g.fillRoundedRect(shadowRect, radius: radius, color: ARGBColor(a: 38, r: 30, g: 24, b: 36))

        // Bubble fill & crisp border
        g.fillRoundedRect(rect, radius: radius, color: ARGBColor(a: 248, r: 255, g: 252, b: 246))
        g.strokeRoundedRect(rect, radius: radius, color: ARGBColor(a: 215, r: 58, g: 48, b: 62), lineWidth: 1.35)

        // Tiny downward pointer tail toward the cat's head
        let tailX = max(rect.minX + 12.0, min(rect.maxX - 12.0, CGFloat(head.x)))
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: tailX - 4.0, y: rect.maxY - 0.8))
        tail.addLine(to: CGPoint(x: tailX, y: rect.maxY + 5.0))
        tail.addLine(to: CGPoint(x: tailX + 4.0, y: rect.maxY - 0.8))
        tail.closeSubpath()
        g.setFillColor(ARGBColor(a: 248, r: 255, g: 252, b: 246).cgColor)
        g.addPath(tail)
        g.fillPath()

        g.setStrokeColor(ARGBColor(a: 215, r: 58, g: 48, b: 62).cgColor)
        g.setLineWidth(1.35)
        g.setLineJoin(.round)
        g.move(to: CGPoint(x: tailX - 4.0, y: rect.maxY))
        g.addLine(to: CGPoint(x: tailX, y: rect.maxY + 5.0))
        g.addLine(to: CGPoint(x: tailX + 4.0, y: rect.maxY))
        g.strokePath()

        let textRect = rect.insetBy(dx: padX - 1.0, dy: padY - 1.0)
        g.drawTextTopLeft(
            text,
            in: textRect,
            fontSize: fontSize,
            weight: .medium,
            color: ARGBColor(rgb: 0x2c2430),
            align: .center,
            vCenter: true,
            lineBreak: .byTruncatingTail
        )
        g.restoreGState()
    }
}
