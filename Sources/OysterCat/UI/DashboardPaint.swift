import Foundation
import AppKit
import CoreGraphics

// CoreGraphics Studio-grade design system for OysterCat 2.0 DashboardWindow:
// Warm cream paper / slate dark palette, warm tangerine accent, mint green, cyber cyan,
// 5-axis Feline Five radar chart, header bar, and 60fps interactive 3D cat stage.
extension DashboardWindow {
    static func c(_ rgb: UInt32, alpha: Int = 255) -> ARGBColor {
        ARGBColor(rgb: rgb, alpha: alpha)
    }

    static func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: w, height: h)
    }

    static func setQuality(_ g: CGContext) {
        g.setAllowsAntialiasing(true)
        g.setShouldAntialias(true)
        g.interpolationQuality = .high
        g.setAllowsFontSmoothing(true)
        g.setShouldSmoothFonts(true)
        g.setAllowsFontSubpixelPositioning(true)
        g.setShouldSubpixelPositionFonts(true)
    }

    func colors(_ d: Bool) {
        dark = d
        paper     = Self.c(d ? 0x1F2229 : 0xFFFEFD)
        panel     = Self.c(d ? 0x2B303A : 0xF4F2EE)
        muted     = Self.c(d ? 0xA8B2C2 : 0x626D7C)
        line      = Self.c(d ? 0x3D4452 : 0xE6E3DD)
        ink       = Self.c(d ? 0xF5F6FA : 0x1E293B)
        soft      = Self.c(d ? 0x262A33 : 0xFFFFFF)
        peach     = Self.c(d ? 0x483126 : 0xFFF4E9)
        accent    = Self.c(d ? 0xF58140 : 0xEA641D)
        accentInk = Self.c(d ? 0xFFB580 : 0xBA480F)
        green     = Self.c(d ? 0x71D6B3 : 0x268467)
        warning   = Self.c(d ? 0xFF968A : 0xC43B2E)
        cyan      = Self.c(d ? 0x29F2E8 : 0x0D9488)
        gold      = Self.c(d ? 0xFFD25A : 0xD98A16)
        blue      = Self.c(d ? 0x6AA9FF : 0x2B6FD6)
    }

    // MARK: - Typography & Drawing Primitives

    func write(
        _ g: CGContext,
        _ str: String,
        _ rect: CGRect,
        _ size: CGFloat,
        _ color: ARGBColor,
        bold: Bool = false,
        left: Bool = false,
        right: Bool = false
    ) {
        if str.isEmpty { return }
        let weight: NSFont.Weight = bold ? .bold : .regular
        var fontSize = size
        if str.count > 2 && rect.width > 12 {
            let measuredWidth = g.measureText(str, fontSize: fontSize, weight: weight, maxWidth: 1200).width
            if measuredWidth > rect.width && fontSize > 9.5 {
                fontSize = max(9.5, floor(fontSize * 2.0 * rect.width / measuredWidth) / 2.0)
            }
        }
        let align: NSTextAlignment = left ? .left : (right ? .right : .center)
        g.drawTextTopLeft(
            str,
            in: rect,
            fontSize: fontSize,
            weight: weight,
            color: color,
            align: align,
            vCenter: true,
            lineBreak: .byTruncatingTail
        )
    }

    func writeWrapped(
        _ g: CGContext,
        _ str: String,
        _ rect: CGRect,
        _ size: CGFloat,
        _ color: ARGBColor,
        bold: Bool = false
    ) {
        if str.isEmpty { return }
        g.drawTextTopLeft(
            str,
            in: rect,
            fontSize: size,
            weight: bold ? .semibold : .regular,
            color: color,
            align: .left,
            vCenter: false,
            lineBreak: .byWordWrapping
        )
    }

    static func fillRound(
        _ g: CGContext,
        _ rect: CGRect,
        _ radius: CGFloat,
        _ fill: ARGBColor,
        _ border: ARGBColor,
        _ penW: CGFloat
    ) {
        if fill.a > 0 {
            g.fillRoundedRect(rect, radius: radius, color: fill)
        }
        if border.a > 0 && penW > 0 {
            g.strokeRoundedRect(rect, radius: radius, color: border, lineWidth: penW)
        }
    }

    static func dot(_ g: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat, _ color: ARGBColor) {
        g.setFillColor(color.cgColor)
        g.fillEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: 2 * radius, height: 2 * radius))
    }

    func divider(_ g: CGContext, _ x1: CGFloat, _ y: CGFloat, _ x2: CGFloat) {
        g.saveGState()
        g.setStrokeColor(line.cgColor)
        g.setLineWidth(1.0)
        g.beginPath()
        g.move(to: CGPoint(x: x1, y: y))
        g.addLine(to: CGPoint(x: x2, y: y))
        g.strokePath()
        g.restoreGState()
    }

    func check(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, color: ARGBColor? = nil) {
        Self.dot(g, x, y, 8.0, color ?? accent)
        g.saveGState()
        g.setStrokeColor(ARGBColor.white.cgColor)
        g.setLineWidth(1.75)
        g.setLineCap(.round)
        g.setLineJoin(.round)
        g.beginPath()
        g.move(to: CGPoint(x: x - 3.3, y: y))
        g.addLine(to: CGPoint(x: x - 0.6, y: y + 2.6))
        g.addLine(to: CGPoint(x: x + 3.5, y: y - 3.0))
        g.strokePath()
        g.restoreGState()
    }

    static func drawPawIcon(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ ink: ARGBColor, _ scale: CGFloat) {
        g.setFillColor(ink.cgColor)
        g.fillEllipse(in: CGRect(x: x - 4.8 * scale, y: y - 0.6 * scale, width: 9.6 * scale, height: 7.0 * scale))
        g.fillEllipse(in: CGRect(x: x - 6.8 * scale, y: y - 5.6 * scale, width: 3.4 * scale, height: 4.0 * scale))
        g.fillEllipse(in: CGRect(x: x - 1.8 * scale, y: y - 7.6 * scale, width: 3.6 * scale, height: 4.2 * scale))
        g.fillEllipse(in: CGRect(x: x + 3.2 * scale, y: y - 5.6 * scale, width: 3.4 * scale, height: 4.0 * scale))
    }

    // MARK: - Hit Zones & Scroll Regions

    func addZone(_ rect: CGRect, _ tag: String, _ index: Int = 0, key: String = "") {
        guard recording else { return }
        var r = rect.offsetBy(dx: 0, dy: -activeScrollOffset)
        if let clip = activeClipRect {
            r = r.intersection(clip)
            if r.isNull || r.width < 2 || r.height < 2 {
                return
            }
        }
        zones.append(HitZone(rect: r, tag: tag, index: index, key: key))
    }

    func isHover(_ tag: String, _ index: Int = 0, key: String = "") -> Bool {
        hoverTag == tag && hoverIndex == index && hoverKey == key
    }

    func beginScrollArea(_ g: CGContext, viewport: CGRect, tabIndex: Int) -> CGFloat {
        let clamped = max(0, min(scrollMaxes[tabIndex], scrollOffsets[tabIndex]))
        scrollOffsets[tabIndex] = clamped
        activeScrollViewport = viewport
        g.saveGState()
        g.clip(to: viewport)
        g.translateBy(x: 0, y: -clamped)
        activeClipRect = viewport
        activeScrollOffset = clamped
        return clamped
    }

    func endScrollArea(_ g: CGContext, viewport: CGRect, contentHeight: CGFloat, tabIndex: Int) {
        activeClipRect = nil
        activeScrollOffset = 0
        g.restoreGState()

        let maxScroll = max(0, contentHeight - viewport.height)
        scrollMaxes[tabIndex] = maxScroll
        if scrollOffsets[tabIndex] > maxScroll {
            scrollOffsets[tabIndex] = maxScroll
        }

        if maxScroll > 1 {
            let trackX = viewport.maxX - 4.5
            let trackH = viewport.height - 8
            let thumbH = max(28, trackH * (viewport.height / contentHeight))
            let ratio = scrollOffsets[tabIndex] / maxScroll
            let thumbY = viewport.minY + 4 + (trackH - thumbH) * ratio
            Self.fillRound(
                g,
                Self.r(trackX, thumbY, 3.8, thumbH),
                2,
                muted.withAlpha(dark ? 110 : 85),
                .clear,
                0
            )
        }
    }

    // MARK: - Reusable Studio Components

    func btn(
        _ g: CGContext,
        _ rect: CGRect,
        _ label: String,
        _ tag: String,
        _ id: Int = 0,
        key: String = "",
        on: Bool = false,
        primary: Bool = false,
        size: CGFloat = 12.5,
        radius: CGFloat = 9
    ) {
        let hover = isHover(tag, id, key: key)
        if primary {
            let fill = hover ? Self.c(dark ? 0xFF9354 : 0xD35212) : accent
            Self.fillRound(g, rect, radius, fill, .clear, 0)
            write(g, label, rect, size, .white, bold: true)
        } else {
            Self.fillRound(
                g,
                rect,
                radius,
                (on || hover) ? peach : soft,
                on ? accent : (hover ? accent : line),
                on ? 1.55 : 1.0
            )
            write(g, label, rect, size, (on || hover) ? accentInk : ink, bold: on || hover)
        }
        addZone(rect, tag, id, key: key)
    }

    func bar(
        _ g: CGContext,
        _ rect: CGRect,
        _ labels: [String],
        _ active: Int,
        _ tag: String,
        _ fs: CGFloat
    ) {
        guard !labels.isEmpty else { return }
        Self.fillRound(g, rect, 12, panel, .clear, 0)
        let w = (rect.width - 6) / CGFloat(labels.count)
        for i in 0..<labels.count {
            let chip = Self.r(rect.minX + 3 + CGFloat(i) * w, rect.minY + 3, w, rect.height - 6)
            if i == active {
                let shadow = chip.offsetBy(dx: 0, dy: 1.4)
                Self.fillRound(g, shadow, 9, ARGBColor(a: 22, r: 0, g: 0, b: 0), .clear, 0)
                Self.fillRound(g, chip, 9, soft, .clear, 0)
            } else if isHover(tag, i) {
                Self.fillRound(g, chip, 9, peach, .clear, 0)
            }
            write(g, labels[i], chip, fs, i == active ? accentInk : ink, bold: true)
            addZone(chip, tag, i)
        }
    }

    func progressBar(
        _ g: CGContext,
        _ rect: CGRect,
        value: Double,
        maxValue: Double = 100.0,
        fillColor: ARGBColor,
        trackColor: ARGBColor? = nil
    ) {
        let ratio = CGFloat(max(0, min(1, value / max(0.001, maxValue))))
        let radius = rect.height * 0.5
        Self.fillRound(g, rect, radius, trackColor ?? panel, .clear, 0)
        if ratio > 0.01 {
            let fillW = max(rect.height, rect.width * ratio)
            Self.fillRound(g, Self.r(rect.minX, rect.minY, min(rect.width, fillW), rect.height), radius, fillColor, .clear, 0)
        }
    }

    func toggleRow(_ g: CGContext, _ rect: CGRect, _ label: String, _ tag: String, _ on: Bool) {
        let hover = isHover(tag, 0)
        Self.fillRound(g, rect, 11, hover ? peach : soft, hover ? accent : line, 1.0)
        write(g, label, Self.r(rect.minX + 12, rect.minY, rect.width - 64, rect.height), 12.5, ink, bold: true, left: true)
        let sx = rect.maxX - 50
        let sy = rect.midY - 10.5
        Self.fillRound(g, Self.r(sx, sy, 38, 21), 10.5, on ? accent : Self.c(dark ? 0x555E6C : 0xC5C8CE), .clear, 0)
        Self.dot(g, sx + (on ? 27.5 : 10.5), rect.midY, 7.5, .white)
        addZone(rect, tag, 0)
    }

    // MARK: - 5-Axis Feline Five Personality Radar Chart

    func personalityRadar(_ g: CGContext, center: CGPoint, radius: CGFloat, personality: FelineFivePersonality) {
        // 5 axes starting from top (-90 deg) clockwise
        let axes: [(String, Double)] = [
            ("勇敢", personality.courage),
            ("粘人", personality.social),
            ("活力", personality.activity),
            ("好奇", personality.curiosity),
            ("干饭", personality.appetite)
        ]
        let count = axes.count
        let startAngle: CGFloat = -.pi * 0.5

        func pointAt(index: Int, frac: CGFloat) -> CGPoint {
            let ang = startAngle + CGFloat(index) * (2.0 * .pi / CGFloat(count))
            return CGPoint(x: center.x + cos(ang) * radius * frac, y: center.y + sin(ang) * radius * frac)
        }

        // Concentric pentagon webs (3 rings: 33%, 66%, 100%)
        g.saveGState()
        for ring in [0.34, 0.67, 1.0] as [CGFloat] {
            g.setStrokeColor(line.withAlpha(ring == 1.0 ? 220 : 140).cgColor)
            g.setLineWidth(ring == 1.0 ? 1.15 : 0.85)
            g.beginPath()
            for i in 0..<count {
                let pt = pointAt(index: i, frac: ring)
                if i == 0 { g.move(to: pt) } else { g.addLine(to: pt) }
            }
            g.closePath()
            g.strokePath()
        }

        // Spokes
        g.setStrokeColor(line.withAlpha(150).cgColor)
        g.setLineWidth(0.85)
        for i in 0..<count {
            g.beginPath()
            g.move(to: center)
            g.addLine(to: pointAt(index: i, frac: 1.0))
            g.strokePath()
        }

        // Neutral 0-value dashed pentagon (frac = 0.5 since range is -50..+50)
        g.setStrokeColor(muted.withAlpha(90).cgColor)
        g.setLineWidth(0.8)
        g.setLineDash(phase: 0, lengths: [3, 3])
        g.beginPath()
        for i in 0..<count {
            let pt = pointAt(index: i, frac: 0.5)
            if i == 0 { g.move(to: pt) } else { g.addLine(to: pt) }
        }
        g.closePath()
        g.strokePath()
        g.setLineDash(phase: 0, lengths: [])

        // Data polygon (-50..+50 mapped to 0.14..1.0)
        var dataPts: [CGPoint] = []
        for i in 0..<count {
            let norm = CGFloat((axes[i].1 + 50.0) / 100.0)
            let frac = 0.14 + max(0, min(1, norm)) * 0.86
            dataPts.append(pointAt(index: i, frac: frac))
        }

        g.setFillColor(accent.withAlpha(dark ? 82 : 62).cgColor)
        g.beginPath()
        for i in 0..<count {
            if i == 0 { g.move(to: dataPts[i]) } else { g.addLine(to: dataPts[i]) }
        }
        g.closePath()
        g.fillPath()

        g.setStrokeColor(accent.cgColor)
        g.setLineWidth(1.85)
        g.setLineJoin(.round)
        g.beginPath()
        for i in 0..<count {
            if i == 0 { g.move(to: dataPts[i]) } else { g.addLine(to: dataPts[i]) }
        }
        g.closePath()
        g.strokePath()

        for pt in dataPts {
            Self.dot(g, pt.x, pt.y, 3.0, accent)
            Self.dot(g, pt.x, pt.y, 1.3, .white)
        }
        g.restoreGState()

        // Axis labels around outer perimeter
        for i in 0..<count {
            let pt = pointAt(index: i, frac: 1.27)
            let labelRect = Self.r(pt.x - 22, pt.y - 9, 44, 18)
            write(g, axes[i].0, labelRect, 10.5, muted, bold: true)
        }
    }

    // MARK: - Portrait & Cyber Egyptian Skin Renderer

    func drawSkinPortrait(_ g: CGContext, skinId: String, customSkin: CustomSkinSpec?, box: CGRect) {
        if let custom = customSkin {
            drawCustomSkinPortrait(g, spec: custom, box: box)
            return
        }
        let def = Catalog.skin(id: skinId)
        if def.coatIndex == 12 || def.isCyber {
            drawCyberEgyptianPortrait(g, box: box)
            return
        }
        let coat = max(0, min(11, def.coatIndex))
        if portraitImages[coat] == nil {
            if let buf = Cat.portrait(forCoat: coat) {
                portraitBuffers[coat] = buf
                portraitImages[coat] = buf.makeCGImage()
            } else if let buf = PixelBuffer.fromPNG(url: ResourceLoader.assetURL("cat\(coat).png")) {
                portraitBuffers[coat] = buf
                portraitImages[coat] = buf.makeCGImage()
            }
        }
        if let img = portraitImages[coat] {
            g.drawImageTopLeft(img, in: box)
        }
    }

    private func drawCyberEgyptianPortrait(_ g: CGContext, box: CGRect) {
        let inset = box.insetBy(dx: 4, dy: 4)
        let cx = inset.midX
        let cy = inset.midY
        let rad = min(inset.width, inset.height) * 0.44

        g.saveGState()
        // Sleek dark obsidian badge
        g.setFillColor(Self.c(0x111520).cgColor)
        g.fillEllipse(in: CGRect(x: cx - rad, y: cy - rad, width: rad * 2, height: rad * 2))

        // Glowing cyan holographic ring
        g.setStrokeColor(Self.c(0x29F2E8, alpha: 90).cgColor)
        g.setLineWidth(4.0)
        g.strokeEllipse(in: CGRect(x: cx - rad, y: cy - rad, width: rad * 2, height: rad * 2))
        g.setStrokeColor(Self.c(0x29F2E8).cgColor)
        g.setLineWidth(1.6)
        g.strokeEllipse(in: CGRect(x: cx - rad, y: cy - rad, width: rad * 2, height: rad * 2))

        // Base sleek black cat portrait inside the ring
        let inner = CGRect(x: cx - rad * 0.86, y: cy - rad * 0.72, width: rad * 1.72, height: rad * 1.72)
        g.addEllipse(in: CGRect(x: cx - rad + 1.5, y: cy - rad + 1.5, width: (rad - 1.5) * 2, height: (rad - 1.5) * 2))
        g.clip()
        if portraitImages[0] == nil, let buf = Cat.portrait(forCoat: 0) {
            portraitBuffers[0] = buf
            portraitImages[0] = buf.makeCGImage()
        }
        if let blackImg = portraitImages[0] {
            g.drawImageTopLeft(blackImg, in: inner)
        }
        // Subtle gold circuit accents across forehead
        g.setStrokeColor(Self.c(0xFFD24D, alpha: 210).cgColor)
        g.setLineWidth(1.2)
        g.move(to: CGPoint(x: cx - 7, y: cy - 3))
        g.addLine(to: CGPoint(x: cx, y: cy - 8))
        g.addLine(to: CGPoint(x: cx + 7, y: cy - 3))
        g.strokePath()
        g.restoreGState()

        // Floating holographic pyramid crown
        let crownW = inset.width * 0.52
        let crownH = inset.height * 0.44
        let crownRect = CGRect(x: cx - crownW * 0.5, y: inset.minY - 4, width: crownW, height: crownH)
        if let crownImg = Cat.cyberCrownImage() {
            g.drawImageTopLeft(crownImg, in: crownRect)
        }
    }

    private func drawCustomSkinPortrait(_ g: CGContext, spec: CustomSkinSpec, box: CGRect) {
        let baseCol = Self.c(CustomSkinSpec.parseHex(spec.baseHex) ?? 0x333844)
        let markCol = Self.c(CustomSkinSpec.parseHex(spec.markHex) ?? 0xEA641D)
        let irisCol = Self.c(CustomSkinSpec.parseHex(spec.irisHex) ?? 0x29F2E8)
        let rimCol  = Self.c(CustomSkinSpec.parseHex(spec.rimHex)  ?? 0xFFFFFF)

        let cx = box.midX
        let cy = box.midY + 4
        let r = min(box.width, box.height) * 0.34

        g.saveGState()
        // Cat ears
        let earPath = CGMutablePath()
        earPath.move(to: CGPoint(x: cx - r * 0.85, y: cy - r * 0.3))
        earPath.addLine(to: CGPoint(x: cx - r * 0.62, y: cy - r * 1.22))
        earPath.addLine(to: CGPoint(x: cx - r * 0.15, y: cy - r * 0.78))
        earPath.closeSubpath()
        earPath.move(to: CGPoint(x: cx + r * 0.85, y: cy - r * 0.3))
        earPath.addLine(to: CGPoint(x: cx + r * 0.62, y: cy - r * 1.22))
        earPath.addLine(to: CGPoint(x: cx + r * 0.15, y: cy - r * 0.78))
        earPath.closeSubpath()
        g.setFillColor(baseCol.cgColor)
        g.addPath(earPath)
        g.fillPath()

        // Head circle
        let headRect = CGRect(x: cx - r, y: cy - r * 0.9, width: r * 2, height: r * 1.8)
        g.setFillColor(baseCol.cgColor)
        g.fillEllipse(in: headRect)

        // Marking patch
        g.setFillColor(markCol.withAlpha(215).cgColor)
        g.fillEllipse(in: CGRect(x: cx - r * 0.42, y: cy - r * 0.78, width: r * 0.84, height: r * 0.56))

        // Eyes
        Self.dot(g, cx - r * 0.36, cy - r * 0.05, r * 0.16, irisCol)
        Self.dot(g, cx + r * 0.36, cy - r * 0.05, r * 0.16, irisCol)
        Self.dot(g, cx - r * 0.36, cy - r * 0.05, r * 0.07, .black)
        Self.dot(g, cx + r * 0.36, cy - r * 0.05, r * 0.07, .black)

        // Rim outline
        g.setStrokeColor(rimCol.withAlpha(180).cgColor)
        g.setLineWidth(1.5)
        g.strokeEllipse(in: headRect)
        g.restoreGState()

        if spec.hasCyberCrown, let crownImg = Cat.cyberCrownImage() {
            let cw = box.width * 0.46
            let ch = box.height * 0.36
            g.drawImageTopLeft(crownImg, in: CGRect(x: cx - cw * 0.5, y: box.minY, width: cw, height: ch))
        }
    }

    // MARK: - Header Bar (y = 0 .. 62)

    func header(_ g: CGContext) {
        divider(g, 0, Self.titleH, Self.logicalW)

        // App icon (warm tangerine paw badge)
        Self.fillRound(g, Self.r(24, 15, 32, 32), 10, accent, .clear, 0)
        Self.drawPawIcon(g, 40, 32, .white, 1.42)

        // Brand title + Hotkey pill
        write(g, "桌面猫语 · OysterCat 2.0", Self.r(64, 0, 224, 62), 17, ink, bold: true, left: true)
        let keyRect = Self.r(292, 19, 54, 24)
        Self.fillRound(g, keyRect, 6, panel, line, 1)
        write(g, "⌥ + O", keyRect, 11.5, muted, bold: true)

        // Economy counters: Dried Fish & Miracle Hairballs
        let fishCoins = engine?.save.fishCoins ?? 0
        let hairballs = engine?.save.miracleHairballs ?? 0

        let fishPill = Self.r(384, 16, 114, 30)
        Self.fillRound(g, fishPill, 15, peach, accent.withAlpha(70), 1.0)
        write(g, "🐟 \(fishCoins)", fishPill, 13, accentInk, bold: true)

        let ballPill = Self.r(506, 16, 98, 30)
        Self.fillRound(g, ballPill, 15, panel, line, 1.0)
        write(g, "✨ \(hairballs)", ballPill, 13, ink, bold: true)

        // Live status or Pomodoro countdown badge
        let statusRect = Self.r(616, 16, 162, 30)
        if let eng = engine, eng.pomodoroActive {
            let mins = Int(max(0, eng.pomodoroRemaining)) / 60
            let secs = Int(max(0, eng.pomodoroRemaining)) % 60
            Self.fillRound(g, statusRect, 15, green.withAlpha(dark ? 45 : 28), green.withAlpha(140), 1.0)
            write(g, String(format: "🍅 专注中 %02d:%02d", mins, secs), statusRect, 12, green, bold: true)
        } else {
            let catCount = engine?.save.cats.count ?? 1
            Self.dot(g, 628, 31, 3.8, green)
            write(g, "生态在线 · \(catCount) 只猫咪", Self.r(638, 16, 140, 30), 12.5, muted, bold: true, left: true)
        }

        // Ghost Mode Toggle button
        let ghostOn = engine?.save.settings.ghostMode ?? false
        btn(g, Self.r(788, 14, 128, 34), ghostOn ? "👻 穿透中" : "👻 穿透模式", "ghost", 0, on: ghostOn, size: 12)

        // Close × button
        let close = Self.r(926, 14, 34, 34)
        let closeHover = isHover("hide", 0)
        if closeHover {
            Self.fillRound(g, close, 9, panel, .clear, 0)
        }
        g.saveGState()
        g.setStrokeColor((closeHover ? warning : muted).cgColor)
        g.setLineWidth(1.75)
        g.setLineCap(.round)
        g.beginPath()
        g.move(to: CGPoint(x: 937, y: 25))
        g.addLine(to: CGPoint(x: 949, y: 37))
        g.move(to: CGPoint(x: 937, y: 37))
        g.addLine(to: CGPoint(x: 949, y: 25))
        g.strokePath()
        g.restoreGState()
        addZone(close, "hide", 0)
    }

    // MARK: - Left Interactive 3D Cat Stage & Quick Actions

    func paintLeftStage(_ g: CGContext, full: Bool) {
        let shape = Self.stageCardRect
        let cat = engine?.selectedCat
        let isCyber = (cat?.skinId == "cyber_egyptian") || (engine?.save.customSkins.first(where: { $0.id == cat?.skinId })?.hasCyberCrown == true)

        g.saveGState()
        g.addPath(CGContext.roundedRectPath(shape, radius: 20))
        g.clip()

        // Studio gradient backdrop (cyber obsidian glow for Cyber Egyptian Cat; warm cream/amber otherwise)
        let c0: ARGBColor
        let c1: ARGBColor
        if isCyber {
            c0 = Self.c(dark ? 0x161B29 : 0x1A2233)
            c1 = Self.c(dark ? 0x102530 : 0x132E3B)
        } else {
            c0 = Self.c(dark ? 0x353139 : 0xFFF6EA)
            c1 = Self.c(dark ? 0x3D3028 : 0xFFE9CD)
        }

        if let grad = CGGradient(
            colorsSpace: PixelBuffer.colorSpace,
            colors: [c0.cgColor, c1.cgColor] as CFArray,
            locations: [0.0, 1.0]
        ) {
            let rad: CGFloat = 55.0 * .pi / 180.0
            let dx = cos(rad), dy = sin(rad)
            let halfExtent = 0.5 * (shape.width * abs(dx) + shape.height * abs(dy))
            g.drawLinearGradient(
                grad,
                start: CGPoint(x: shape.midX - dx * halfExtent, y: shape.midY - dy * halfExtent),
                end: CGPoint(x: shape.midX + dx * halfExtent, y: shape.midY + dy * halfExtent),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        // Studio halftone dot floor texture
        let dotBase = isCyber ? Self.c(0x29F2E8) : (dark ? ARGBColor.white : Self.c(0xC68146))
        for y in 0..<12 {
            let alpha = Int((isCyber ? 36.0 : 30.0) * sin(Double(y) * .pi / 12.0))
            if alpha <= 0 { continue }
            g.setFillColor(dotBase.withAlpha(alpha).cgColor)
            let py = CGFloat(244 + y * 16)
            for x in 0..<21 {
                g.fillEllipse(in: CGRect(x: CGFloat(34 + 17 * x), y: py, width: 2, height: 2))
            }
        }

        // Cyber glowing floor ring if Cyber Egyptian
        if isCyber {
            g.saveGState()
            g.setStrokeColor(Self.c(0x29F2E8, alpha: 65).cgColor)
            g.setLineWidth(2.0)
            g.strokeEllipse(in: CGRect(x: shape.midX - 88, y: 288, width: 176, height: 42))
            g.restoreGState()
        }

        // 60fps 3D Volumetric Cat render
        if previewCat == nil {
            previewCat = Cat(density: 3)
        }
        g.saveGState()
        g.clip(to: Self.stageViewportRect)
        let catCenterX = Self.stageViewportRect.midX
        let catFloorY = Self.stageViewportRect.minY + Self.stageViewportRect.height * 0.80
        let ageScale = CGFloat(cat?.ageStage(nowUnix: Date().timeIntervalSince1970).visualScale ?? 1.0)
        let zoom: CGFloat = 1.32 * ageScale

        g.translateBy(x: catCenterX, y: catFloorY)
        g.scaleBy(x: zoom, y: zoom)

        let skinId = cat?.skinId ?? "black_cat"
        let customSpec = engine?.save.customSkins.first { $0.id == skinId }
        let accessories = cat?.accessories ?? []
        let pose = currentPreviewPosture(for: cat)
        let bubble = !previewBubble.isEmpty ? previewBubble : (cat?.bubbleText ?? "")
        let isSick = cat?.isSick ?? false
        let isHungry = (cat?.needs.hunger ?? 100) < 30

        previewCat?.drawOyster(
            g,
            skinId: skinId,
            customSkin: customSpec,
            accessories: accessories,
            posture: pose,
            time: stageTime,
            bubbleText: bubble,
            isSick: isSick,
            isHungry: isHungry
        )
        g.restoreGState()

        if full {
            addZone(Self.stageViewportRect, "stage", 0)
        }

        // Top-left state pill inside stage
        let stateLabel: String
        if let cat {
            stateLabel = cat.isWorkMode ? "⌨️ 趴桌敲键盘中" : cat.state.chineseLabel
        } else {
            stateLabel = "实时 3D 预览"
        }
        let stageTextColor = isCyber ? Self.c(0xE6F7F7) : ink
        let stageMutedColor = isCyber ? Self.c(0x8BB3BD) : muted
        let stageAccentColor = isCyber ? Self.c(0x29F2E8) : accentInk

        Self.dot(g, 43, 104, 3.4, isCyber ? Self.c(0x29F2E8) : accent)
        write(g, stateLabel, Self.r(52, 91, 185, 26), 12, stageAccentColor, bold: true, left: true)

        // Top-right sound quick-toggle pill
        let soundRect = Self.r(270, 91, 102, 26)
        let vol = engine?.save.settings.volume ?? 50
        let mutedFlag = (engine?.save.settings.muted ?? false) || vol == 0
        Self.fillRound(
            g,
            soundRect,
            13,
            isHover("audioMute", 0) ? (isCyber ? Self.c(0x1E3A47) : soft) : ARGBColor.white.withAlpha(dark || isCyber ? 32 : 175),
            .clear,
            0
        )
        let sx: CGFloat = 284
        g.saveGState()
        g.setStrokeColor((mutedFlag ? stageMutedColor : green).cgColor)
        g.setLineWidth(1.8)
        g.setLineCap(.round)
        g.beginPath()
        for i in 0..<5 {
            let h: CGFloat = mutedFlag ? 1 : (i == 2 ? 5.5 : (abs(i - 2) == 1 ? 3.0 : 1.2))
            let px = sx + CGFloat(i) * 3.3
            g.move(to: CGPoint(x: px, y: 104 - h))
            g.addLine(to: CGPoint(x: px, y: 104 + h))
        }
        if mutedFlag {
            g.move(to: CGPoint(x: sx, y: 110))
            g.addLine(to: CGPoint(x: sx + 13, y: 98))
        }
        g.strokePath()
        g.restoreGState()
        write(g, mutedFlag ? "静音" : "\(vol)%", Self.r(304, 91, 60, 26), 11.5, mutedFlag ? stageMutedColor : stageTextColor, bold: true)
        if full {
            addZone(soundRect, "audioMute", 0)
        }

        if !full {
            g.restoreGState()
            return
        }

        // Bottom metadata inside stage card: Name + Age Stage + Personality Tags
        let nowUnix = Date().timeIntervalSince1970
        let catName = cat?.name ?? "煤球"
        let ageLabel = cat?.ageStage(nowUnix: nowUnix).displayName ?? "幼猫"
        let bondLv = cat?.stats.bondLevel ?? 1
        write(g, "\(catName)  ·  \(ageLabel)  Lv.\(bondLv)", Self.r(36, 366, 338, 30), 18, stageTextColor, bold: true)

        // Personality tags row
        let tags = cat?.personality.dominantTags ?? ["温顺平衡"]
        var pillStrings = tags
        if cat?.isSick == true { pillStrings.append("🤒 轻微感冒") }
        else if (cat?.needs.hunger ?? 100) < 30 { pillStrings.append("🍽 饿肚子了") }
        else if isCyber { pillStrings.append("🔺 赛博埃及") }

        let pillCount = min(3, pillStrings.count)
        let pillW: CGFloat = 94
        let pillGap: CGFloat = 8
        let totalW = CGFloat(pillCount) * pillW + CGFloat(max(0, pillCount - 1)) * pillGap
        var px = shape.midX - totalW * 0.5
        for i in 0..<pillCount {
            let pRect = Self.r(px, 402, pillW, 24)
            let isAlert = pillStrings[i].contains("感冒") || pillStrings[i].contains("饿")
            let bg = isAlert
                ? warning.withAlpha(dark || isCyber ? 55 : 32)
                : (isCyber ? Self.c(0x163844) : ARGBColor.white.withAlpha(dark ? 34 : 185))
            let fg = isAlert ? warning : (isCyber ? Self.c(0x6FF7F0) : accentInk)
            Self.fillRound(g, pRect, 12, bg, .clear, 0)
            write(g, pillStrings[i], pRect, 11, fg, bold: true)
            px += pillW + pillGap
        }

        write(g, "点击舞台猫咪摸头互动 · 悬停可触发反应", Self.r(36, 434, 338, 22), 11.5, stageMutedColor)
        g.restoreGState()

        // Subtle card border
        Self.fillRound(g, shape, 20, .clear, isCyber ? Self.c(0x29F2E8, alpha: 90) : line, 1.0)
    }

    func leftColumn(_ g: CGContext) {
        if usesDedicatedStageLayer {
            // Stage card is rendered cleanly in its dedicated GPU-composited stageLayer (zero flicker!).
            // Still register its interactive hit zones so clicking the cat or mute button works seamlessly.
            addZone(Self.stageViewportRect, "stage", 0)
            addZone(Self.r(270, 91, 102, 26), "audioMute", 0)
        } else {
            paintLeftStage(g, full: true)
        }

        let cat = engine?.selectedCat
        let isWorking = cat?.isWorkMode ?? false
        let quickItems: [(String, String, Bool, Bool)] = [
            ("🍽 喂猫粮", "quickFeed", false, true),
            ("🤚 摸摸头", "quickPet", false, false),
            (isWorking ? "⌨️ 正在敲键盘" : "⌨️ 敲键盘模式", "quickWork", isWorking, false),
            ("🐭 召唤老鼠!", "quickMouse", false, false)
        ]

        let bw: CGFloat = 176
        let bh: CGFloat = 52
        let gap: CGFloat = 10
        for i in 0..<4 {
            let col = i % 2
            let row = i / 2
            let rect = Self.r(24 + CGFloat(col) * (bw + gap), 480 + CGFloat(row) * (bh + gap), bw, bh)
            let item = quickItems[i]
            btn(g, rect, item.0, item.1, 0, on: item.2, primary: item.3, size: 13.5, radius: 13)
        }

        // Bottom toast or status caption
        let noteRect = Self.r(24, 606, Self.leftW, 28)
        if !toastText.isEmpty {
            let bg = toastIsError ? warning.withAlpha(dark ? 45 : 26) : green.withAlpha(dark ? 40 : 24)
            let fg = toastIsError ? warning : green
            Self.fillRound(g, noteRect, 9, bg, .clear, 0)
            write(g, toastText, noteRect.insetBy(dx: 8, dy: 0), 11.5, fg, bold: true)
        } else {
            let skinName = cat.map { c in
                engine?.save.customSkins.first(where: { $0.id == c.skinId })?.name ?? Catalog.skin(id: c.skinId).name
            } ?? "玄猫"
            write(g, "当前造型：\(skinName) · 自动保存已启用", noteRect, 11.5, muted)
        }
    }

    // MARK: - Master Render Pipeline

    func renderTo(context g: CGContext, darkMode: Bool, recordZones: Bool) {
        recording = recordZones
        if recording {
            zones.removeAll(keepingCapacity: true)
        }
        colors(darkMode)
        Self.setQuality(g)

        // Window background fill
        g.setFillColor(paper.cgColor)
        g.fill(CGRect(x: 0, y: 0, width: Self.logicalW, height: Self.logicalH))

        header(g)
        leftColumn(g)

        // 6-Tab segmented navigation bar on right panel
        bar(g, Self.r(Self.rx, 80, Self.rw, 42), Self.tabTitles, activeTab, "tab", 13.5)

        switch activeTab {
        case 0: pageHome(g)
        case 1: pageShop(g)
        case 2: pageFurniture(g)
        case 3: pageWardrobe(g)
        case 4: pageCodex(g)
        case 5: pageSettings(g)
        default: pageHome(g)
        }

        // Inline Adopt-Cat modal overlay (drawn on top if active)
        if showAdoptSheet {
            drawAdoptOverlay(g)
        }
    }
}
