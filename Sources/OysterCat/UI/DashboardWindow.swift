import Foundation
import AppKit
import CoreGraphics
import UniformTypeIdentifiers

// OysterCat 2.0 (《桌面猫语》) — Studio-grade Native macOS 6-Tab Control Panel.
// Frameless rounded NSWindow with 60fps 3D volumetric cat preview stage,
// warm tangerine + slate palette, auto Dark/Light mode, scroll views, and headless snapshot support.
final class DashboardWindow: NSObject, NSWindowDelegate {
    // MARK: - Layout Constants (984 × 650 logical space)
    static let logicalW: CGFloat = 984
    static let logicalH: CGFloat = 650
    static let titleH: CGFloat = 62
    static let leftW: CGFloat = 362
    static let rx: CGFloat = 408
    static let rw: CGFloat = 552

    static let stageCardRect = CGRect(x: 24, y: 80, width: 362, height: 386)
    static let stageViewportRect = CGRect(x: 25, y: 112, width: 360, height: 250)
    static let rightContentRect = CGRect(x: 408, y: 134, width: 552, height: 498)

    static let tabTitles: [String] = ["猫窝", "商店", "家具", "换装", "图鉴", "设置"]
    static let volSteps: [Int] = [0, 25, 50, 75, 100]
    static let presetAdoptNames: [String] = [
        "团子", "年糕", "麻薯", "奶酪", "奥利奥",
        "芝麻", "布丁", "柚子", "摩卡", "小橘", "可乐", "糯米"
    ]

    // MARK: - Callbacks
    var onSettingsChanged: (() -> Void)?
    var onQuitRequested: (() -> Void)?
    var onVisibilityChanged: ((Bool) -> Void)?
    var onSoundPreview: ((String) -> Void)?
    var onTriggerMouseEvent: (() -> Void)?

    // MARK: - Hit Zones & Scroll State
    struct HitZone {
        var rect: CGRect
        var tag: String
        var index: Int
        var key: String
    }

    var zones: [HitZone] = []
    var recording: Bool = false
    var activeClipRect: CGRect? = nil
    var activeScrollOffset: CGFloat = 0

    // Per-tab scroll offsets & max bounds (tabs 0..5)
    var scrollOffsets: [CGFloat] = Array(repeating: 0, count: 6)
    var scrollMaxes: [CGFloat] = Array(repeating: 0, count: 6)
    var activeScrollViewport: CGRect = .zero

    // MARK: - Theme Palette (updated by DashboardPaint.colors)
    var dark: Bool = false
    var paper = ARGBColor.white
    var panel = ARGBColor.white
    var muted = ARGBColor.white
    var line = ARGBColor.white
    var peach = ARGBColor.white
    var accent = ARGBColor.white
    var accentInk = ARGBColor.white
    var ink = ARGBColor.white
    var soft = ARGBColor.white
    var green = ARGBColor.white
    var warning = ARGBColor.white
    var cyan = ARGBColor.white
    var gold = ARGBColor.white
    var blue = ARGBColor.white

    // MARK: - Engine & UI State
    weak var engine: GameEngine?
    var activeTab: Int = 0         // 0:猫窝 1:商店 2:家具 3:换装 4:图鉴 5:设置
    var shopCategory: Int = 0      // 0:粮食药品 1:交互家具 2:护肝自动设施
    var codexSubTab: Int = 0       // 0:猫咪日记 1:成就 2:明信片与战利品

    // Adopt modal overlay state (inline inside right panel)
    var showAdoptSheet: Bool = false
    var adoptNameIndex: Int = 0
    var adoptSkinId: String = "orange_tabby"

    // Hover & pointer state
    var hoverTag: String = ""
    var hoverIndex: Int = -1
    var hoverKey: String = ""
    var pressedTag: String = ""
    var pressedIndex: Int = -1
    var pressedKey: String = ""
    var stageInside: Bool = false
    var stagePointer = CGPoint(x: 180, y: 140)

    // Stage 3D preview & animation state (live Kitten + dedicated zero-flicker CALayer)
    var previewCat: Cat?
    let previewKitten = Kitten()
    var previewStageReset: Bool = true
    var previewQueuedDemo: String = ""
    var previewSpecialBlend: Double = 0.0
    var previewLastSpecial = Posture.stand()
    var previewGazeX: Double = 0.0
    var previewGazeY: Double = 0.0
    var stageTime: Double = 0.0
    var lastTickUptime: Double = 0.0
    var previewReaction: PreviewReaction = .idle
    var previewReactionEnd: Double = 0.0
    var previewBubble: String = ""
    var previewBubbleEnd: Double = 0.0
    var previewTapPhase: Double = 0.0

    // Dedicated GPU-composited stage layer (100% zero-flicker 60fps preview!)
    private var stageLayer: CALayer?
    private var stageBuffer: PixelBuffer?
    private var stageBufW: Int = 0
    private var stageBufH: Int = 0
    var usesDedicatedStageLayer: Bool { stageLayer != nil }

    // Toast feedback banner at bottom-left
    var toastText: String = ""
    var toastIsError: Bool = false
    var toastEndTime: Double = 0.0

    // Cached portrait CGImages (coats 0..11)
    var portraitImages: [CGImage?] = Array(repeating: nil, count: 12)
    var portraitBuffers: [PixelBuffer?] = Array(repeating: nil, count: 12)

    // Window & scale
    var dpi: CGFloat = 1.0
    var lastWorkArea: CGRect = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private var _window: DashboardPanelWindow?
    private var contentView: DashboardContentView?
    private var stageTimer: Timer?
    private var currentTimerIntervalMs: Int = 0

    enum PreviewReaction {
        case idle
        case happyPet
        case eat
        case stretch
        case typing
    }

    var isVisible: Bool {
        _window?.isVisible ?? false
    }

    override init() {
        super.init()
    }

    deinit {
        dispose()
    }

    // MARK: - Window Lifecycle

    @discardableResult
    private func ensureWindow() -> DashboardPanelWindow {
        if let existing = _window {
            return existing
        }
        let rect = NSRect(x: 0, y: 0, width: Self.logicalW, height: Self.logicalH)
        let win = DashboardPanelWindow(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.title = "桌面猫语 · OysterCat 2.0"
        win.hasShadow = true
        win.isOpaque = false
        win.backgroundColor = .clear
        win.level = .floating
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        win.acceptsMouseMovedEvents = true
        win.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        win.delegate = self

        let view = DashboardContentView(frame: NSRect(origin: .zero, size: rect.size))
        view.owner = self
        view.autoresizingMask = [.width, .height]
        win.contentView = view

        // Dedicated child CALayer for the left 3D preview stage — completely eliminates 60fps NSView partial-redraw flicker!
        let sLayer = CALayer()
        sLayer.isOpaque = false
        sLayer.contentsGravity = .resize
        sLayer.masksToBounds = true
        sLayer.zPosition = 5
        view.layer?.addSublayer(sLayer)
        stageLayer = sLayer

        _window = win
        contentView = view
        applyWindowChrome()
        return win
    }

    static func detectDarkTheme() -> Bool {
        guard let appearance = NSApp?.effectiveAppearance else {
            return false
        }
        return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    func applyWindowChrome() {
        guard let view = contentView, let layer = view.layer else { return }
        layer.cornerRadius = 16
        layer.masksToBounds = true
        layer.borderWidth = 1.0
        layer.borderColor = (dark ? Self.c(0x3B404B) : Self.c(0xD8D2C8)).cgColor
        updateStageLayerFrame()
    }

    private func updateStageLayerFrame() {
        guard let sLayer = stageLayer else { return }
        let scale = max(1.0, _window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sLayer.contentsScale = scale
        sLayer.cornerRadius = 20.0 * dpi
        sLayer.frame = CGRect(
            x: Self.stageCardRect.minX * dpi,
            y: Self.stageCardRect.minY * dpi,
            width: Self.stageCardRect.width * dpi,
            height: Self.stageCardRect.height * dpi
        )
        CATransaction.commit()
    }

    func openNear(cursorTopLeft: CGPoint, workArea: CGRect, engine: GameEngine) {
        self.engine = engine
        self.lastWorkArea = workArea
        let win = ensureWindow()
        let wasVisible = win.isVisible

        dark = Self.detectDarkTheme()
        let maxScaleW = max(0.6, (workArea.width - 28) / Self.logicalW)
        let maxScaleH = max(0.6, (workArea.height - 28) / Self.logicalH)
        dpi = max(0.75, min(1.0, min(maxScaleW, maxScaleH)))

        let w = ceil(Self.logicalW * dpi)
        let h = ceil(Self.logicalH * dpi)
        if previewCat == nil {
            previewCat = Cat(density: 3)
        }

        let centerX = workArea.minX + (workArea.width - w) * 0.5
        let centerY = workArea.minY + (workArea.height - h) * 0.5
        let cx = cursorTopLeft.x - w * 0.5
        let cy = cursorTopLeft.y - h * 0.5
        let pad = round(16 * dpi)
        let x = max(workArea.minX + pad, min(workArea.maxX - w - pad, (centerX + cx * 2.0) / 3.0))
        let y = max(workArea.minY + pad, min(workArea.maxY - h - pad, (centerY + cy * 2.0) / 3.0))

        let appKitFrame = DesktopWindowProbe.topLeftRectToAppKit(
            CGRect(x: round(x), y: round(y), width: w, height: h)
        )
        win.setFrame(appKitFrame, display: false)
        contentView?.frame = NSRect(origin: .zero, size: appKitFrame.size)
        win.sharingType = engine.save.settings.hideFromCapture ? .none : .readOnly

        hoverTag = ""
        hoverIndex = -1
        hoverKey = ""
        showAdoptSheet = false
        previewStageReset = true
        previewSpecialBlend = 0.0
        lastTickUptime = ProcessInfo.processInfo.systemUptime
        applyWindowChrome()

        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(contentView)
        NSApp?.activate(ignoringOtherApps: true)
        startStageTimer(intervalMs: engine.save.settings.lowPower30FPS ? 33 : 16)
        refresh()
        renderStageLayer()
        if !wasVisible {
            onVisibilityChanged?(true)
        }
    }

    func hidePanel() {
        stopStageTimer()
        showAdoptSheet = false
        let wasVisible = isVisible
        _window?.orderOut(nil)
        if wasVisible {
            onVisibilityChanged?(false)
        }
    }

    func activateWindow() {
        guard let win = _window else { return }
        NSApp?.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(contentView)
    }

    func refresh() {
        if let win = _window, let eng = engine {
            win.sharingType = eng.save.settings.hideFromCapture ? .none : .readOnly
        }
        contentView?.needsDisplay = true
        if isVisible {
            renderStageLayer()
        }
    }

    func dispose() {
        stopStageTimer()
        for i in 0..<portraitImages.count {
            portraitImages[i] = nil
            portraitBuffers[i] = nil
        }
        previewCat = nil
        stageBuffer = nil
        stageBufW = 0
        stageBufH = 0
        stageLayer?.removeFromSuperlayer()
        stageLayer = nil
        _window?.delegate = nil
        _window?.orderOut(nil)
        _window?.close()
        _window = nil
        contentView = nil
    }

    // MARK: - Headless Snapshot (safe without NSWindow / NSApp)

    func snapshot(engine: GameEngine, tab: Int, darkMode: Bool, dpi: Float = 1.5) -> PixelBuffer {
        self.engine = engine
        self.activeTab = max(0, min(Self.tabTitles.count - 1, tab))
        self.stageTime = 1.25
        if previewCat == nil {
            previewCat = Cat(density: 3)
        }
        let sc = max(1.0, CGFloat(dpi))
        let w = Int(ceil(Self.logicalW * sc))
        let h = Int(ceil(Self.logicalH * sc))
        let buf = PixelBuffer(width: w, height: h)
        let ctx = buf.context
        ctx.saveGState()
        ctx.scaleBy(x: sc, y: sc)
        renderTo(context: ctx, darkMode: darkMode, recordZones: true)
        ctx.restoreGState()
        return buf
    }

    // MARK: - Stage Timer (60fps / 30fps)

    private func startStageTimer(intervalMs: Int) {
        if stageTimer != nil && currentTimerIntervalMs == intervalMs {
            return
        }
        stopStageTimer()
        currentTimerIntervalMs = intervalMs
        let timer = Timer(timeInterval: Double(intervalMs) / 1000.0, repeats: true) { [weak self] _ in
            self?.tickStage()
        }
        RunLoop.main.add(timer, forMode: .common)
        stageTimer = timer
    }

    private func stopStageTimer() {
        stageTimer?.invalidate()
        stageTimer = nil
        currentTimerIntervalMs = 0
    }

    private func tickStage() {
        guard isVisible else { return }
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let dt = max(0.004, min(0.06, nowUptime - lastTickUptime))
        lastTickUptime = nowUptime
        stageTime += dt
        previewTapPhase += dt

        if previewReaction != .idle && stageTime >= previewReactionEnd {
            previewReaction = .idle
        }
        if !previewBubble.isEmpty && stageTime >= previewBubbleEnd {
            previewBubble = ""
        }
        if !toastText.isEmpty && stageTime >= toastEndTime {
            toastText = ""
            refresh()
            return
        }

        // Step live PawCursor-identical Kitten inside the left preview stage!
        stepPreviewKitten(dt: dt)

        // Adapt timer frequency if power mode changed
        if let lowPower = engine?.save.settings.lowPower30FPS {
            let desiredMs = lowPower ? 33 : 16
            if desiredMs != currentTimerIntervalMs {
                startStageTimer(intervalMs: desiredMs)
            }
        }

        // Render left stage into its dedicated GPU-composited CALayer — 100% flicker-free!
        renderStageLayer()

        // Only refresh the full panel every ~0.5s when Pomodoro countdown is ticking
        if let eng = engine, eng.pomodoroActive, Int(stageTime * 2) != Int((stageTime - dt) * 2) {
            contentView?.needsDisplay = true
        }
    }

    private func stepPreviewKitten(dt: Double) {
        let vw = Double(Self.stageViewportRect.width)
        let vh = Double(Self.stageViewportRect.height)
        let u = 1.32
        var f = FrameInput()
        f.time = stageTime
        f.dt = dt
        // Anchor preview Kitten calmly in the center of the stage card so it breathes, blinks, sits, and wags naturally
        f.x = vw * 0.5 - 29.55 * u
        f.y = vh * 0.78 + 11.07 * u
        f.width = vw
        f.height = vh
        f.unit = u
        f.gentleWake = true
        f.maxSpeed = 160.0
        f.demo = previewQueuedDemo
        f.reset = previewStageReset
        previewQueuedDemo = ""
        previewStageReset = false
        previewKitten.step(f)

        // Smooth eye-tracking toward pointer when hovering over stage card
        let targetGX = stageInside ? Ease.bound(Double((stagePointer.x - Self.stageViewportRect.width * 0.5) / 140.0), -0.85, 0.85) : sin(stageTime * 0.65) * 0.16
        let targetGY = stageInside ? Ease.bound(Double((stagePointer.y - Self.stageViewportRect.height * 0.45) / 120.0), -0.65, 0.55) : 0.0
        previewGazeX = Ease.mix(previewGazeX, targetGX, Ease.follow(8.5, dt))
        previewGazeY = Ease.mix(previewGazeY, targetGY, Ease.follow(8.5, dt))
    }

    func renderStageLayer() {
        guard let sLayer = stageLayer, isVisible else { return }
        let scale = max(1.0, _window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
        let totalScale = dpi * scale
        let pw = max(2, Int(ceil(Self.stageCardRect.width * totalScale)))
        let ph = max(2, Int(ceil(Self.stageCardRect.height * totalScale)))
        if stageBuffer == nil || stageBufW != pw || stageBufH != ph {
            stageBuffer = PixelBuffer(width: pw, height: ph)
            stageBufW = pw
            stageBufH = ph
        }
        guard let buf = stageBuffer else { return }
        buf.clear()
        let ctx = buf.context
        ctx.saveGState()
        ctx.scaleBy(x: totalScale, y: totalScale)
        ctx.translateBy(x: -Self.stageCardRect.minX, y: -Self.stageCardRect.minY)
        let prevRecording = recording
        recording = false
        colors(dark)
        Self.setQuality(ctx)
        paintLeftStage(ctx, full: true)
        recording = prevRecording
        ctx.restoreGState()

        if let cg = buf.makeCGImage() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sLayer.contentsScale = scale
            sLayer.contents = cg
            CATransaction.commit()
        }
    }

    // MARK: - Toast & Preview Feedback Helpers

    func showToast(_ message: String, isError: Bool = false, duration: Double = 3.2) {
        toastText = message
        toastIsError = isError
        toastEndTime = stageTime + duration
    }

    func triggerPreview(_ reaction: PreviewReaction, bubble: String, duration: Double = 2.6) {
        previewReaction = reaction
        previewReactionEnd = stageTime + duration
        if reaction == .happyPet {
            previewQueuedDemo = "purr360"
        }
        if !bubble.isEmpty {
            previewBubble = bubble
            previewBubbleEnd = stageTime + duration
        }
    }

    func currentPreviewPosture(for cat: CatModel?) -> Posture {
        let t = stageTime
        let dt = 1.0 / 60.0
        var base = previewStageReset ? Moves.sit(t, true) : previewKitten.pose

        // Smoothly layer interactive preview reactions over live Kitten without hard cuts
        let special: Posture?
        switch previewReaction {
        case .eat:
            var sp = Moves.eatAtBowl(t)
            sp.yaw = 0.72
            special = sp
        case .happyPet:
            special = nil // handled live by previewKitten's silky purr360!
        case .stretch:
            var sp = Moves.stretchBow(t)
            sp.yaw = 0.75
            special = sp
        case .typing:
            let lTap = max(0, sin(t * 14.0))
            let rTap = max(0, sin(t * 14.0 + .pi))
            let lookX = Double((stagePointer.x - 180.0) / 180.0) * 0.45
            special = Moves.typingDesk(t, leftTap: lTap, rightTap: rTap, lookX: lookX)
        case .idle:
            if let cat, cat.isWorkMode {
                let lTap = max(0, sin(t * 9.0))
                let rTap = max(0, sin(t * 9.0 + .pi))
                let lookX = stageInside ? Double((stagePointer.x - 180.0) / 180.0) * 0.45 : sin(t * 0.7) * 0.2
                special = Moves.typingDesk(t, leftTap: lTap, rightTap: rTap, lookX: lookX)
            } else {
                special = nil
            }
        }

        if let sp = special {
            previewLastSpecial = sp
            previewSpecialBlend = Ease.mix(previewSpecialBlend, 1.0, Ease.follow(6.0, dt))
            base = Posture.mix(base, sp, Ease.smooth(previewSpecialBlend))
        } else {
            previewSpecialBlend = Ease.mix(previewSpecialBlend, 0.0, Ease.follow(5.5, dt))
            if previewSpecialBlend > 0.004 {
                base = Posture.mix(base, previewLastSpecial, Ease.smooth(previewSpecialBlend))
            } else {
                previewSpecialBlend = 0.0
            }
        }

        if base.open > 0.25 && base.snooze < 0.25 {
            base.gazeX = previewGazeX
            base.gazeY = previewGazeY
        }
        return base
    }

    // MARK: - NSWindowDelegate & Appearance

    func windowWillClose(_ notification: Notification) {
        stopStageTimer()
        onVisibilityChanged?(false)
    }

    func handleAppearanceChange() {
        let nextDark = Self.detectDarkTheme()
        if nextDark != dark {
            dark = nextDark
            applyWindowChrome()
            refresh()
        }
    }

    // MARK: - Drawing Entry Point

    func handleDraw(_ ctx: CGContext, dirtyRect: CGRect) {
        ctx.saveGState()
        ctx.scaleBy(x: dpi, y: dpi)
        renderTo(context: ctx, darkMode: dark, recordZones: true)
        ctx.restoreGState()
    }

    // MARK: - Hit Testing & Mouse / Keyboard / Scroll Input

    private func hitTest(_ logicalPoint: CGPoint) -> HitZone? {
        for z in zones.reversed() {
            if z.rect.contains(logicalPoint) {
                return z
            }
        }
        return nil
    }

    func applyHoverCursor() {
        guard isVisible else { return }
        if !hoverTag.isEmpty && hoverTag != "none" && hoverTag != "modalBg" {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    func handleMouseMove(_ viewPoint: CGPoint) {
        let pt = CGPoint(x: viewPoint.x / dpi, y: viewPoint.y / dpi)
        let wasInside = stageInside
        stageInside = Self.stageViewportRect.contains(pt)
        if stageInside {
            stagePointer = CGPoint(x: pt.x - Self.stageViewportRect.minX, y: pt.y - Self.stageViewportRect.minY)
        }
        let hit = hitTest(pt)
        let nextTag = hit?.tag ?? ""
        let nextIdx = hit?.index ?? -1
        let nextKey = hit?.key ?? ""
        if nextTag != hoverTag || nextIdx != hoverIndex || nextKey != hoverKey {
            hoverTag = nextTag
            hoverIndex = nextIdx
            hoverKey = nextKey
            applyHoverCursor()
            refresh()
        } else if wasInside != stageInside {
            applyHoverCursor()
        }
    }

    func handleMouseExited() {
        stageInside = false
        if !hoverTag.isEmpty {
            hoverTag = ""
            hoverIndex = -1
            hoverKey = ""
            NSCursor.arrow.set()
            refresh()
        }
    }

    func handleMouseDown(_ viewPoint: CGPoint, event: NSEvent) {
        let pt = CGPoint(x: viewPoint.x / dpi, y: viewPoint.y / dpi)
        let hit = hitTest(pt)

        // Titlebar drag when clicking empty area in header
        if hit == nil && pt.y <= Self.titleH {
            _window?.performDrag(with: event)
            return
        }

        pressedTag = hit?.tag ?? ""
        pressedIndex = hit?.index ?? -1
        pressedKey = hit?.key ?? ""
    }

    func handleMouseUp(_ viewPoint: CGPoint) {
        let pt = CGPoint(x: viewPoint.x / dpi, y: viewPoint.y / dpi)
        defer {
            pressedTag = ""
            pressedIndex = -1
            pressedKey = ""
        }
        guard let hit = hitTest(pt) else { return }
        if hit.tag == pressedTag && hit.index == pressedIndex && hit.key == pressedKey {
            dispatchAction(tag: hit.tag, index: hit.index, key: hit.key, point: pt)
        }
    }

    func handleScrollWheel(_ viewPoint: CGPoint, event: NSEvent) {
        let pt = CGPoint(x: viewPoint.x / dpi, y: viewPoint.y / dpi)
        guard !showAdoptSheet else { return }
        guard activeTab >= 0 && activeTab < scrollMaxes.count else { return }
        let maxS = scrollMaxes[activeTab]
        guard maxS > 0, Self.rightContentRect.contains(pt) else { return }

        let delta: CGFloat = event.hasPreciseScrollingDeltas
            ? event.scrollingDeltaY * 1.15
            : event.scrollingDeltaY * 22.0
        let next = max(0, min(maxS, scrollOffsets[activeTab] - delta))
        if abs(next - scrollOffsets[activeTab]) > 0.25 {
            scrollOffsets[activeTab] = next
            refresh()
        }
    }

    func handleKeyDown(_ event: NSEvent) -> Bool {
        if event.keyCode == 53 { // Escape
            if showAdoptSheet {
                showAdoptSheet = false
                refresh()
            } else {
                hidePanel()
            }
            return true
        }
        return false
    }

    // MARK: - Action Dispatch

    private func dispatchAction(tag: String, index: Int, key: String, point: CGPoint) {
        guard let eng = engine else { return }
        let cat = eng.selectedCat

        switch tag {
        case "hide":
            hidePanel()
            return

        case "tab":
            if index >= 0 && index < Self.tabTitles.count {
                activeTab = index
                showAdoptSheet = false
                refresh()
            }
            return

        case "ghost":
            eng.save.settings.ghostMode.toggle()
            eng.saveToDisk()
            onSettingsChanged?()
            showToast(eng.save.settings.ghostMode ? "已开启穿透模式（点击穿透桌面）" : "已关闭穿透模式")
            refresh()
            return

        case "audioMute":
            eng.save.settings.muted.toggle()
            eng.saveToDisk()
            onSettingsChanged?()
            if !eng.save.settings.muted {
                onSoundPreview?("meow")
            }
            refresh()
            return

        case "stage":
            if let cat {
                let localY = point.y - Self.stageViewportRect.minY
                let zone = localY < 135 ? "head" : "belly"
                eng.petCat(id: cat.id, zone: zone)
                triggerPreview(
                    zone == "head" ? .happyPet : .stretch,
                    bubble: zone == "head" ? "呼噜噜~ ♡" : "咪呜！好痒~"
                )
                onSoundPreview?("purr")
                showToast("摸了摸 \(cat.name) 的\(zone == "head" ? "小脑袋" : "软肚皮") · 心情 UP!")
                onSettingsChanged?()
                refresh()
            }
            return

        case "quickFeed":
            if let cat {
                let preferred = ["kibble", "freeze_dried", "cat_strip", "gourmet_can"]
                let pick = preferred.first { (eng.save.foodInventory[$0] ?? 0) > 0 } ?? "kibble"
                if eng.feedCat(id: cat.id, foodId: pick) {
                    let foodName = Catalog.foodDef(pick)?.name ?? "猫粮"
                    triggerPreview(.eat, bubble: "啊呜啊呜~真香!")
                    onSoundPreview?("eat")
                    showToast("已给 \(cat.name) 喂食 \(foodName)")
                    onSettingsChanged?()
                } else {
                    showToast("猫粮库存不足，请去【商店】补货！", isError: true)
                }
                refresh()
            }
            return

        case "quickPet":
            if let cat {
                eng.petCat(id: cat.id, zone: "head")
                triggerPreview(.happyPet, bubble: "呼噜呼噜~ ♪")
                onSoundPreview?("purr")
                showToast("\(cat.name) 开心地蹭了蹭你的手！")
                onSettingsChanged?()
                refresh()
            }
            return

        case "quickWork":
            if let cat {
                eng.toggleWorkMode(catId: cat.id)
                let nowWorking = eng.selectedCat?.isWorkMode ?? false
                triggerPreview(nowWorking ? .typing : .stretch, bubble: nowWorking ? "开始搬砖! ⌨️" : "伸个懒腰休息啦~")
                onSoundPreview?(nowWorking ? "click" : "meow")
                showToast(nowWorking ? "\(cat.name) 进入趴桌敲键盘模式（小鱼干 ×1.5）" : "\(cat.name) 退出工作模式")
                onSettingsChanged?()
                refresh()
            }
            return

        case "quickMouse":
            eng.triggerRandomOrSpecificEvent(.mouseRaid, screenBounds: lastWorkArea)
            onTriggerMouseEvent?()
            triggerPreview(.stretch, bubble: "发现老鼠！准备扑击！")
            onSoundPreview?("alert")
            showToast("🐭 桌面老鼠已空降！快看猫咪的表现！")
            refresh()
            return

        // MARK: Tab 0 — 猫窝
        case "selectCat":
            if !key.isEmpty {
                eng.save.selectedCatId = key
                eng.saveToDisk()
                triggerPreview(.idle, bubble: "喵？叫我吗~", duration: 1.8)
                onSoundPreview?("meow")
                onSettingsChanged?()
                refresh()
            }
            return

        case "openAdopt":
            if eng.save.cats.count >= 5 {
                showToast("猫窝已满员（最多 5 只猫咪同屏）", isError: true)
            } else {
                adoptNameIndex = eng.save.cats.count % Self.presetAdoptNames.count
                adoptSkinId = eng.save.ownedSkinIds.first ?? "orange_tabby"
                showAdoptSheet = true
            }
            refresh()
            return

        case "adoptCancel":
            showAdoptSheet = false
            refresh()
            return

        case "adoptPickName":
            adoptNameIndex = index % Self.presetAdoptNames.count
            refresh()
            return

        case "adoptPickSkin":
            adoptSkinId = key
            refresh()
            return

        case "adoptConfirm":
            let name = Self.presetAdoptNames[adoptNameIndex % Self.presetAdoptNames.count]
            if eng.adoptNewCat(name: name, skinId: adoptSkinId) {
                showAdoptSheet = false
                triggerPreview(.happyPet, bubble: "你好新主人！🐾")
                onSoundPreview?("meow")
                showToast("🎉 成功领养新伙伴【\(name)】！")
                onSettingsChanged?()
            } else {
                showToast("领养失败（可能已达 5 只上限或小鱼干不足）", isError: true)
            }
            refresh()
            return

        case "careFeed":
            if let cat {
                if eng.feedCat(id: cat.id, foodId: key) {
                    let foodName = Catalog.foodDef(key)?.name ?? key
                    triggerPreview(key == "medicine" ? .stretch : .eat, bubble: key == "medicine" ? "精神恢复啦！✨" : "太好吃了喵！")
                    onSoundPreview?("eat")
                    showToast("已使用 \(foodName) 照顾 \(cat.name)")
                    onSettingsChanged?()
                } else {
                    let foodName = Catalog.foodDef(key)?.name ?? key
                    showToast("\(foodName) 库存为 0，快去【商店】购买吧！", isError: true)
                }
                refresh()
            }
            return

        case "careEvent":
            eng.triggerRandomOrSpecificEvent(nil, screenBounds: lastWorkArea)
            onTriggerMouseEvent?()
            let title = eng.activeEvent?.kind.title ?? "随机桌面事件"
            triggerPreview(.stretch, bubble: "咦？发生了什么！")
            onSoundPreview?("alert")
            showToast("⚡ 已触发突发事件：\(title)")
            refresh()
            return

        // MARK: Tab 1 — 商店
        case "shopCat":
            shopCategory = max(0, min(2, index))
            scrollOffsets[1] = 0
            refresh()
            return

        case "buyFood":
            if eng.buyFood(id: key) {
                let name = Catalog.foodDef(key)?.name ?? key
                onSoundPreview?("coin")
                showToast("已购入 \(name) ×1")
                onSettingsChanged?()
            } else {
                showToast("🐟 小鱼干不足，多多互动或专注赚取吧！", isError: true)
            }
            refresh()
            return

        case "buyFurniture":
            if eng.buyFurniture(id: key) {
                let name = Catalog.furnitureDef(key)?.name ?? key
                onSoundPreview?("coin")
                showToast("已购置【\(name)】，快去【家具】页摆放吧！")
                onSettingsChanged?()
            } else {
                showToast("小鱼干或奇迹毛球不足！", isError: true)
            }
            refresh()
            return

        // MARK: Tab 2 — 家具
        case "toggleFurn":
            eng.togglePlaceFurniture(id: key, screenWidth: Double(max(800, lastWorkArea.width)))
            let placed = eng.save.placedFurniture.contains { $0.kindId == key }
            let name = Catalog.furnitureDef(key)?.name ?? key
            onSoundPreview?("click")
            showToast(placed ? "已将【\(name)】摆放到桌面底部猫窝" : "已收起【\(name)】")
            onSettingsChanged?()
            refresh()
            return

        case "refillBowl":
            if let idx = eng.save.placedFurniture.firstIndex(where: { $0.id == key }) {
                eng.save.placedFurniture[idx].fillLevel = 100
                eng.saveToDisk()
                onSoundPreview?("eat")
                showToast("已把食盆装满香脆猫粮 100%！")
                onSettingsChanged?()
            }
            refresh()
            return

        case "cleanLitter":
            eng.cleanLitterBox(furnitureId: key)
            onSoundPreview?("click")
            showToast("✨ 猫砂盆清理完成！清洁度 100%")
            onSettingsChanged?()
            refresh()
            return

        // MARK: Tab 3 — 换装
        case "pickSkin":
            guard let cat else { return }
            let isCustom = eng.save.customSkins.contains { $0.id == key }
            let owned = isCustom || eng.save.ownedSkinIds.contains(key)
            if owned {
                eng.equipSkin(catId: cat.id, skinId: key)
                let label = isCustom
                    ? (eng.save.customSkins.first { $0.id == key }?.name ?? key)
                    : Catalog.skin(id: key).name
                triggerPreview(.stretch, bubble: "新造型好看吗？✨")
                onSoundPreview?("meow")
                showToast("已为 \(cat.name) 换上【\(label)】")
                onSettingsChanged?()
            } else {
                if eng.buySkin(id: key) {
                    eng.equipSkin(catId: cat.id, skinId: key)
                    let label = Catalog.skin(id: key).name
                    triggerPreview(.happyPet, bubble: "解锁新花色啦！")
                    onSoundPreview?("coin")
                    showToast("已解锁并换上【\(label)】！")
                    onSettingsChanged?()
                } else {
                    showToast("小鱼干或奇迹毛球不足，无法解锁该花色", isError: true)
                }
            }
            refresh()
            return

        case "importSkin":
            openCustomSkinImporter()
            return

        case "pickAcc":
            guard let cat else { return }
            if eng.save.ownedAccessoryIds.contains(key) {
                eng.toggleAccessory(catId: cat.id, accessoryId: key)
                let name = Catalog.accessories.first { $0.id == key }?.name ?? key
                let equipped = eng.selectedCat?.accessories.contains(key) ?? false
                triggerPreview(.stretch, bubble: equipped ? "戴上超帅气！" : "轻装上阵~")
                onSoundPreview?("click")
                showToast(equipped ? "已佩戴【\(name)】" : "已取下【\(name)】")
                onSettingsChanged?()
            } else {
                if eng.buyAccessory(id: key) {
                    eng.toggleAccessory(catId: cat.id, accessoryId: key)
                    let name = Catalog.accessories.first { $0.id == key }?.name ?? key
                    onSoundPreview?("coin")
                    showToast("已购买并佩戴【\(name)】！")
                    onSettingsChanged?()
                } else {
                    showToast("小鱼干或奇迹毛球不足，无法购买配饰", isError: true)
                }
            }
            refresh()
            return

        // MARK: Tab 4 — 图鉴
        case "codexSub":
            codexSubTab = max(0, min(2, index))
            scrollOffsets[4] = 0
            refresh()
            return

        // MARK: Tab 5 — 设置
        case "pomodoro":
            eng.startStopPomodoro()
            onSoundPreview?("click")
            showToast(eng.pomodoroActive ? "🍅 25分钟番茄专注已启动，猫咪陪你一起心流！" : "已结束本轮番茄计时")
            onSettingsChanged?()
            refresh()
            return

        case "ambient":
            let modes = AmbientSoundMode.allCases
            if index >= 0 && index < modes.count {
                eng.save.settings.ambientMode = modes[index]
                eng.saveToDisk()
                onSoundPreview?(modes[index].rawValue)
                onSettingsChanged?()
                showToast("环境白噪音已切换为：\(modes[index].label)")
                refresh()
            }
            return

        case "playTool":
            let tools = DesktopPlayTool.allCases
            if index >= 0 && index < tools.count {
                eng.save.settings.activeTool = tools[index]
                eng.saveToDisk()
                onSoundPreview?("click")
                onSettingsChanged?()
                showToast("桌面逗猫工具：\(tools[index].label)")
                refresh()
            }
            return

        case "eventFreq":
            let freqs = EventFrequency.allCases
            if index >= 0 && index < freqs.count {
                eng.save.settings.eventFrequency = freqs[index]
                eng.saveToDisk()
                onSettingsChanged?()
                showToast("突发事件频率：\(freqs[index].label)")
                refresh()
            }
            return

        case "toggleCapture":
            eng.save.settings.hideFromCapture.toggle()
            eng.saveToDisk()
            onSettingsChanged?()
            showToast(eng.save.settings.hideFromCapture ? "已开启录屏隐身" : "已关闭录屏隐身")
            refresh()
            return

        case "togglePerch":
            eng.save.settings.allowWindowPerch.toggle()
            eng.saveToDisk()
            onSettingsChanged?()
            showToast(eng.save.settings.allowWindowPerch ? "允许猫咪爬上活跃窗口顶栏" : "已关闭窗口顶栏攀爬")
            refresh()
            return

        case "toggleLowPower":
            eng.save.settings.lowPower30FPS.toggle()
            eng.saveToDisk()
            onSettingsChanged?()
            showToast(eng.save.settings.lowPower30FPS ? "已切换为 30fps 省电模式" : "已恢复 60fps 丝滑模式")
            refresh()
            return

        case "volStep":
            if index >= 0 && index < Self.volSteps.count {
                let vol = Self.volSteps[index]
                eng.save.settings.volume = vol
                eng.save.settings.muted = (vol == 0)
                eng.saveToDisk()
                if vol > 0 {
                    onSoundPreview?("meow")
                }
                onSettingsChanged?()
                refresh()
            }
            return

        case "quit":
            eng.saveToDisk()
            onQuitRequested?()
            return

        default:
            break
        }
    }

    // MARK: - NSOpenPanel for .oystercat JSON Skin Import

    private func openCustomSkinImporter() {
        guard let eng = engine else { return }
        let panel = NSOpenPanel()
        panel.title = "导入 .oystercat 自定义皮肤"
        panel.message = "选择符合 OysterCat v1 规范的 .oystercat 或 .json 皮肤文件"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var types: [UTType] = [.json]
        if let oysterType = UTType(filenameExtension: "oystercat") {
            types.insert(oysterType, at: 0)
        }
        panel.allowedContentTypes = types

        let handleResponse: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
            guard let self, resp == .OK, let url = panel.url else { return }
            do {
                let data = try Data(contentsOf: url)
                let result = eng.importCustomSkin(jsonData: data)
                switch result {
                case .success(let spec):
                    if let cat = eng.selectedCat {
                        eng.equipSkin(catId: cat.id, skinId: spec.id)
                    }
                    self.triggerPreview(.happyPet, bubble: "新定制皮肤真酷！🎨")
                    self.onSoundPreview?("coin")
                    self.showToast("✨ 已导入并穿戴自定义皮肤【\(spec.name)】")
                    self.onSettingsChanged?()
                case .failure(let err):
                    self.showToast("皮肤校验失败：\(err.localizedDescription)", isError: true, duration: 4.5)
                }
            } catch {
                self.showToast("无法读取皮肤文件：\(error.localizedDescription)", isError: true, duration: 4.5)
            }
            self.refresh()
        }

        if let win = _window {
            panel.beginSheetModal(for: win, completionHandler: handleResponse)
        } else {
            handleResponse(panel.runModal())
        }
    }
}

// MARK: - Borderless Keyable Floating Panel Window

private final class DashboardPanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// MARK: - Flipped CoreGraphics Dashboard View

private final class DashboardContentView: NSView {
    weak var owner: DashboardWindow?
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        owner?.handleAppearanceChange()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let owner else { return }
        owner.handleDraw(ctx, dirtyRect: dirtyRect)
    }

    override func cursorUpdate(with event: NSEvent) {
        owner?.applyHoverCursor()
    }

    override func mouseMoved(with event: NSEvent) {
        owner?.handleMouseMove(convert(event.locationInWindow, from: nil))
    }

    override func mouseDragged(with event: NSEvent) {
        owner?.handleMouseMove(convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        owner?.handleMouseExited()
    }

    override func mouseDown(with event: NSEvent) {
        owner?.handleMouseDown(convert(event.locationInWindow, from: nil), event: event)
    }

    override func mouseUp(with event: NSEvent) {
        owner?.handleMouseUp(convert(event.locationInWindow, from: nil))
    }

    override func scrollWheel(with event: NSEvent) {
        owner?.handleScrollWheel(convert(event.locationInWindow, from: nil), event: event)
    }

    override func keyDown(with event: NSEvent) {
        if owner?.handleKeyDown(event) == true {
            return
        }
        super.keyDown(with: event)
    }
}
