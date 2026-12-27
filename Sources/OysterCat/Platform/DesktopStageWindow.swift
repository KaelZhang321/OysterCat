import Foundation
import AppKit
import QuartzCore

/// Tight per-cat hardware-composited overlay window (~260×260 pt) using the exact same
/// zero-copy `PixelBuffer` + `Cat.drawDirectOyster()` + `CALayer` fast path as PawCursor-macOS.
private final class CatSpriteOverlay {
    private final class SpritePanel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private final class SpriteView: NSView {
        weak var owner: CatSpriteOverlay?
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            owner?.onMouseDown?(event)
        }
        override func mouseDragged(with event: NSEvent) {
            owner?.onMouseDragged?(event)
        }
        override func mouseUp(with event: NSEvent) {
            owner?.onMouseUp?(event)
        }
        override func rightMouseDown(with event: NSEvent) {
            owner?.onRightMouseDown?(event, self)
        }
    }

    let catId: String
    private let panel: SpritePanel
    private let view: SpriteView
    private let hostLayer = CALayer()
    private var buffer: PixelBuffer?
    private var sidePx: Int = 0
    private var isVisible: Bool = false

    var onMouseDown: ((NSEvent) -> Void)?
    var onMouseDragged: ((NSEvent) -> Void)?
    var onMouseUp: ((NSEvent) -> Void)?
    var onRightMouseDown: ((NSEvent, NSView) -> Void)?

    init(catId: String) {
        self.catId = catId
        let p = SpritePanel(
            contentRect: NSRect(x: -20000, y: -20000, width: 1, height: 1),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.title = "OysterCat · \(catId)"
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false

        let v = SpriteView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        v.wantsLayer = true
        hostLayer.contentsGravity = .resize
        hostLayer.actions = [
            "contents": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "opacity": NSNull()
        ]
        v.layer = hostLayer
        p.contentView = v
        self.panel = p
        self.view = v
        v.owner = self
    }

    func ensureBuffer(sidePixels: Int) -> PixelBuffer {
        let clamped = max(64, min(960, sidePixels))
        if let existing = buffer, sidePx == clamped { return existing }
        let next = PixelBuffer(width: clamped, height: clamped)
        buffer = next
        sidePx = clamped
        return next
    }

    func present(
        buffer: PixelBuffer,
        topLeftOrigin: CGPoint,
        logicalSide: CGFloat,
        opacity: CGFloat,
        hideFromCapture: Bool,
        interactive: Bool
    ) {
        guard let cg = buffer.makeCGImage() else { return }
        let appKitRect = DesktopWindowProbe.topLeftRectToAppKit(
            CGRect(origin: topLeftOrigin, size: CGSize(width: logicalSide, height: logicalSide))
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.setFrame(appKitRect, display: false)
        hostLayer.frame = CGRect(origin: .zero, size: CGSize(width: logicalSide, height: logicalSide))
        hostLayer.contentsScale = logicalSide > 0 ? CGFloat(buffer.width) / logicalSide : 1.0
        hostLayer.contents = cg
        panel.alphaValue = opacity
        panel.sharingType = hideFromCapture ? .none : .readOnly
        panel.ignoresMouseEvents = !interactive
        CATransaction.commit()

        if !isVisible {
            panel.orderFrontRegardless()
            isVisible = true
        }
    }

    func raiseToTop() {
        if isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        if isVisible {
            panel.orderOut(nil)
            isVisible = false
        }
    }

    func dispose() {
        hide()
        buffer = nil
        panel.close()
    }
}

/// High-FPS dual-layer macOS desktop stage:
/// 1. Per-cat tight `~260×260` `CatSpriteOverlay` windows (`Cat.drawDirectOyster` -> `CALayer`, 10ms / 100fps zero-lag!).
/// 2. Slim bottom Home Strip Back/Front windows (`height = 200pt` right above macOS Dock) for furniture occlusion, treats & events.
/// 3. On-demand Play Tool overlay (only shown while Feather Wand / Laser / Throw Fish / Brush / Rain / Moth is active).
final class DesktopStageWindow {
    private final class PassivePanel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private final class StripView: NSView {
        var drawHandler: ((CGContext, CGRect) -> Void)?
        var onDown: ((CGPoint, NSEvent) -> Void)?
        var onDrag: ((CGPoint) -> Void)?
        var onUp: ((CGPoint) -> Void)?
        var onRight: ((CGPoint, NSEvent, NSView) -> Void)?

        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            guard let ctx = NSGraphicsContext.current?.cgContext else { return }
            drawHandler?(ctx, bounds)
        }
        override func mouseDown(with event: NSEvent) {
            onDown?(convert(event.locationInWindow, from: nil), event)
        }
        override func mouseDragged(with event: NSEvent) {
            onDrag?(convert(event.locationInWindow, from: nil))
        }
        override func mouseUp(with event: NSEvent) {
            onUp?(convert(event.locationInWindow, from: nil))
        }
        override func rightMouseDown(with event: NSEvent) {
            onRight?(convert(event.locationInWindow, from: nil), event, self)
        }
    }

    private weak var engine: GameEngine?
    private var catRenderer = Cat(density: 3)
    private var catRendererDensity: Int = 3
    private var catOverlays: [String: CatSpriteOverlay] = [:]
    private var bridges: [String: CatKinematicsBridge] = [:]

    // Slim Home Strip back & front occlusion windows (only 200pt tall above macOS Dock!)
    private let stripBackPanel: PassivePanel
    private let stripBackView = StripView()
    private let stripFrontPanel: PassivePanel
    private let stripFrontView = StripView()
    private let stripHeight: CGFloat = 210.0

    // On-demand Play Tool / High-Altitude Event overlay (hidden during normal idle!)
    private let toolPanel: PassivePanel
    private let toolView = StripView()
    private var toolPanelVisible: Bool = false

    // Direct play tool physics state
    private var featherRope: [CGPoint] = Array(repeating: .zero, count: 5)
    private var laserTrail: [CGPoint] = []
    private var typingLeftPulse: Double = 0
    private var typingRightPulse: Double = 0
    private var typingAlternate: Bool = false

    // Interaction state
    private var draggedCatId: String? = nil
    private var draggedFurnitureId: String? = nil
    private var dragStartPt: CGPoint = .zero
    private var didDrag: Bool = false
    private var hoveredCatId: String? = nil
    private var hoverSeconds: Double = 0
    private var brushAccum: Double = 0
    private var featherHitCooldown: Double = 0
    private var currentCursorLocal: CGPoint = .zero
    private var prevCursorLocal: CGPoint = .zero
    private var petStrokeCharge: Double = 0
    private var petStrokeCooldown: Double = 0
    private var currentTime: Double = 0
    private var stripRedrawAccum: Double = 0
    private var lastRaiseTime: Double = 0
    private var workAreaTopLeft: CGRect = CGRect(x: 0, y: 0, width: 1440, height: 860)
    private var backingScale: CGFloat = 2.0

    var onOpenDashboard: (() -> Void)?
    var onSettingsChanged: (() -> Void)?
    var onKittenSoundCue: ((String) -> Void)?

    /// Exposed so AppController can adapt timer interval (10ms active, 22ms calm, 48ms sleep) just like PawCursor!
    private(set) var primaryCatIsCalm: Bool = false
    private(set) var primaryCatIsSleeping: Bool = false

    init(engine: GameEngine) {
        self.engine = engine
        let work = DesktopWindowProbe.mainWorkAreaTopLeft()
        self.workAreaTopLeft = work
        self.backingScale = max(1.0, NSScreen.main?.backingScaleFactor ?? 2.0)

        let stripRectTopLeft = CGRect(x: work.minX, y: work.maxY - stripHeight, width: work.width, height: stripHeight)
        let stripAppKit = DesktopWindowProbe.topLeftRectToAppKit(stripRectTopLeft)

        stripBackPanel = DesktopStageWindow.makeOverlayPanel(frame: stripAppKit, level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1), title: "OysterCat Strip Back")
        stripBackView.frame = NSRect(origin: .zero, size: stripAppKit.size)
        stripBackPanel.contentView = stripBackView

        stripFrontPanel = DesktopStageWindow.makeOverlayPanel(frame: stripAppKit, level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1), title: "OysterCat Strip Front")
        stripFrontView.frame = NSRect(origin: .zero, size: stripAppKit.size)
        stripFrontPanel.contentView = stripFrontView

        let fullAppKit = DesktopWindowProbe.topLeftRectToAppKit(work)
        toolPanel = DesktopStageWindow.makeOverlayPanel(frame: fullAppKit, level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2), title: "OysterCat Tools")
        toolView.frame = NSRect(origin: .zero, size: fullAppKit.size)
        toolPanel.contentView = toolView

        wireViews()
    }

    private static func makeOverlayPanel(frame: NSRect, level: NSWindow.Level, title: String) -> PassivePanel {
        let p = PassivePanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.title = title
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = true
        p.level = level
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        return p
    }

    private func wireViews() {
        stripBackView.drawHandler = { [weak self] ctx, bounds in
            self?.renderStripBack(into: ctx, bounds: bounds)
        }
        stripBackView.onDown = { [weak self] pt, ev in
            guard let self else { return }
            let workPt = CGPoint(x: pt.x, y: pt.y + (self.workAreaTopLeft.height - self.stripHeight))
            self.handleStripMouseDown(at: workPt, event: ev)
        }
        stripBackView.onDrag = { [weak self] pt in
            guard let self else { return }
            let workPt = CGPoint(x: pt.x, y: pt.y + (self.workAreaTopLeft.height - self.stripHeight))
            self.handleStripMouseDragged(at: workPt)
        }
        stripBackView.onUp = { [weak self] pt in
            guard let self else { return }
            let workPt = CGPoint(x: pt.x, y: pt.y + (self.workAreaTopLeft.height - self.stripHeight))
            self.handleStripMouseUp(at: workPt)
        }
        stripBackView.onRight = { [weak self] pt, ev, view in
            guard let self else { return }
            let workPt = CGPoint(x: pt.x, y: pt.y + (self.workAreaTopLeft.height - self.stripHeight))
            self.handleRightClick(catId: nil, at: workPt, event: ev, in: view)
        }

        stripFrontView.drawHandler = { [weak self] ctx, bounds in
            self?.renderStripFront(into: ctx, bounds: bounds)
        }

        toolView.drawHandler = { [weak self] ctx, bounds in
            self?.renderToolOverlay(into: ctx, bounds: bounds)
        }
        toolView.onDown = { [weak self] pt, ev in
            self?.handleToolMouseDown(at: pt, event: ev)
        }
        toolView.onDrag = { [weak self] pt in
            self?.handleToolMouseDragged(at: pt)
        }
        toolView.onRight = { [weak self] pt, ev, view in
            self?.handleRightClick(catId: nil, at: pt, event: ev, in: view)
        }
    }

    func show() {
        syncGeometryAndPrivacy()
        stripBackPanel.orderFrontRegardless()
        stripFrontPanel.orderFrontRegardless()
        stripBackView.needsDisplay = true
        stripFrontView.needsDisplay = true
    }

    func hide() {
        stripBackPanel.orderOut(nil)
        stripFrontPanel.orderOut(nil)
        toolPanel.orderOut(nil)
        toolPanelVisible = false
        for ov in catOverlays.values { ov.hide() }
    }

    func dispose() {
        hide()
        for ov in catOverlays.values { ov.dispose() }
        catOverlays.removeAll()
        stripBackPanel.close()
        stripFrontPanel.close()
        toolPanel.close()
    }

    func triggerKeystrokeBeat() {
        typingAlternate.toggle()
        if typingAlternate { typingLeftPulse = 1.0 } else { typingRightPulse = 1.0 }
    }

    func syncGeometryAndPrivacy() {
        guard let engine else { return }
        let work = DesktopWindowProbe.mainWorkAreaTopLeft()
        let scale = max(1.0, NSScreen.main?.backingScaleFactor ?? 2.0)
        backingScale = scale
        if abs(work.width - workAreaTopLeft.width) > 1 || abs(work.height - workAreaTopLeft.height) > 1 || work.origin != workAreaTopLeft.origin {
            workAreaTopLeft = work
            let stripTopLeft = CGRect(x: work.minX, y: work.maxY - stripHeight, width: work.width, height: stripHeight)
            let stripAppKit = DesktopWindowProbe.topLeftRectToAppKit(stripTopLeft)
            stripBackPanel.setFrame(stripAppKit, display: false)
            stripBackView.frame = NSRect(origin: .zero, size: stripAppKit.size)
            stripFrontPanel.setFrame(stripAppKit, display: false)
            stripFrontView.frame = NSRect(origin: .zero, size: stripAppKit.size)

            let fullAppKit = DesktopWindowProbe.topLeftRectToAppKit(work)
            toolPanel.setFrame(fullAppKit, display: false)
            toolView.frame = NSRect(origin: .zero, size: fullAppKit.size)
        }
        let s = engine.save.settings
        let share: NSWindow.SharingType = s.hideFromCapture ? .none : .readOnly
        let alpha: CGFloat = s.ghostMode ? CGFloat(max(0.2, min(1.0, s.ghostOpacity))) : 1.0
        for p in [stripBackPanel, stripFrontPanel, toolPanel] {
            p.sharingType = share
            p.alphaValue = alpha
        }
        stripBackView.needsDisplay = true
        stripFrontView.needsDisplay = true
    }

    var stageBounds: CGRect {
        CGRect(origin: .zero, size: workAreaTopLeft.size)
    }

    private var floorY: Double {
        Double(workAreaTopLeft.height) - 4.0
    }

    // MARK: - 100Hz High-FPS Cat Loop (Zero Full-Screen Redraw!)

    func stepFrame(
        dt: Double,
        now: Double,
        globalCursorTopLeft: CGPoint,
        rawPress: Int,
        rawWheel: Int,
        draggingYarn: Bool,
        overDashboard: Bool
    ) {
        guard let engine else { return }
        currentTime = now
        typingLeftPulse = max(0, typingLeftPulse - dt * 5.2)
        typingRightPulse = max(0, typingRightPulse - dt * 5.2)
        featherHitCooldown = max(0, featherHitCooldown - dt)

        let localCursor = CGPoint(
            x: globalCursorTopLeft.x - workAreaTopLeft.minX,
            y: globalCursorTopLeft.y - workAreaTopLeft.minY
        )
        let cursorSpeed = hypot(Double(localCursor.x - prevCursorLocal.x), Double(localCursor.y - prevCursorLocal.y)) / max(0.004, dt)
        prevCursorLocal = localCursor
        currentCursorLocal = localCursor
        petStrokeCooldown = max(0, petStrokeCooldown - dt)

        let settings = engine.save.settings
        let tool = settings.activeTool
        updatePlayTools(tool: tool, cursor: localCursor, dt: dt)

        let activeToolId: Int = {
            switch tool {
            case .laserPointer: return 1
            case .throwFish: return 2
            case .featherWand: return 4
            default: return 0
            }
        }()

        let ghost = settings.ghostMode
        let catOpacity: CGFloat = ghost ? CGFloat(max(0.2, min(1.0, settings.ghostOpacity))) : 1.0
        let maxCats = settings.maxVisibleCats
        let visibleCats = Array(engine.save.cats.filter { $0.activeOnDesktop && !$0.isAway }.prefix(maxCats))
        let visibleIds = Set(visibleCats.map { $0.id })

        // Hide overlays for cats no longer visible
        for (id, ov) in catOverlays where !visibleIds.contains(id) {
            ov.hide()
        }

        let nowUnix = Date().timeIntervalSince1970
        var newHoveredId: String? = nil

        for (index, cat) in visibleCats.enumerated() {
            let bridge = bridges[cat.id] ?? {
                let b = CatKinematicsBridge()
                b.reset(facingRight: cat.facingRight)
                bridges[cat.id] = b
                return b
            }()

            let isPrimary = (cat.id == engine.save.selectedCatId) || (index == 0)
            let isSpecialTask = (
                cat.state == .eatAtBowl ||
                cat.state == .playBox ||
                cat.state == .typingDesk ||
                cat.state == .pickedUp ||
                cat.state == .rideVacuum ||
                cat.state == .climbTree ||
                cat.state == .perchWindow ||
                cat.state == .falling ||
                cat.state == .chaseEvent ||
                cat.state == .stalkEvent ||
                cat.state == .scratchPost ||
                cat.state == .useLitter
            )
            // Electronic Pet Autonomy: cats follow OysterCat's own UtilityAI logic on the Dock Home Strip.
            // Only follow the cursor when the user explicitly activates Feather Wand or Laser Pointer!
            let followCursor = isPrimary && (tool == .featherWand || tool == .laserPointer) && !isSpecialTask && !overDashboard && !ghost

            let ageScale = cat.ageStage(nowUnix: nowUnix).visualScale
            let logicalUnit = 1.08 * ageScale
            let pixelUnit = Float(logicalUnit * Double(backingScale))

            let pose = bridge.step(
                cat: cat,
                dt: dt,
                time: now,
                cursorPos: localCursor,
                typingLeft: typingLeftPulse,
                typingRight: typingRightPulse,
                floorY: floorY,
                screenWidth: Double(workAreaTopLeft.width),
                screenHeight: Double(workAreaTopLeft.height),
                unit: logicalUnit,
                press: 0,
                scroll: 0,
                grab: false,
                toy: followCursor ? activeToolId : 0,
                followCursorDirectly: followCursor
            )

            // Sync primary cat's live Kitten sound cues & adaptive cadence cleanly!
            // CRITICAL: Only enter 48ms sleep / 22ms calm throttle once ACTUALLY ARRIVED & settled —
            // never throttle to 20fps while the cat is walking back to its bed or moving!
            if isPrimary {
                let k = bridge.kitten
                let settled = bridge.isAtDestination
                primaryCatIsSleeping = settled && (k.state == "sleep")
                primaryCatIsCalm = settled && (k.state == "idle" || k.state == "sit")
                if k.hit == 1 { onKittenSoundCue?("pat") }
                else if k.hit == 2 { onKittenSoundCue?("tap") }
                else if k.hit == 3 { onKittenSoundCue?("both") }
                if k.voice { onKittenSoundCue?("meow") }
                if let mc = k.motionCue, !mc.isEmpty { onKittenSoundCue?(mc) }
            }

            // Keep GameEngine's logical ground position synced to Kitten's smooth world-locked rendered position
            // across all ground-walking & bed/furniture-approaching states so nothing ever glides or desyncs.
            let isExternalPos = (cat.state == .pickedUp || cat.state == .rideVacuum || cat.state == .falling || cat.state == .typingDesk)
            let isElevatedPerch = (cat.state == .climbTree || cat.state == .perchWindow)
            if !isExternalPos, let modelIdx = engine.save.cats.firstIndex(where: { $0.id == cat.id }) {
                engine.save.cats[modelIdx].x = bridge.renderedX
                if !isElevatedPerch {
                    engine.save.cats[modelIdx].y = max(0, min(34.0, floorY - bridge.renderedY))
                }
            }

            // Match PawCursor-macOS Retina supersampling density (density=3 on Retina 2x displays!)
            let needDensity = pixelUnit > 1.85 ? 3 : 2
            if needDensity != catRendererDensity {
                catRenderer = Cat(density: needDensity)
                catRendererDensity = needDensity
            }

            let overlay = overlayForCat(cat.id)
            let sidePx = min(960, Int(ceil(224.0 * Double(pixelUnit))))
            let buf = overlay.ensureBuffer(sidePixels: sidePx)
            let logicalSide = CGFloat(sidePx) / backingScale

            // Exact PawCursor pixel-space rounding (`ox = round(x_px - side*0.5), oy = round(y_px - side*0.7)`)
            let catScreenX = workAreaTopLeft.minX + CGFloat(bridge.renderedX)
            let catScreenY = workAreaTopLeft.minY + CGFloat(bridge.renderedY)
            let oxPx = round(catScreenX * backingScale - CGFloat(sidePx) * 0.5)
            let oyPx = round(catScreenY * backingScale - CGFloat(sidePx) * 0.7)
            let originX = oxPx / backingScale
            let originY = oyPx / backingScale
            let drawXPx = Float(catScreenX * backingScale - oxPx)
            let drawYPx = Float(catScreenY * backingScale - oyPx)

            let customSpec = engine.save.customSkins.first { $0.id == cat.skinId }
            buf.clear()
            catRenderer.drawDirectOyster(
                dest: buf,
                drawX: drawXPx,
                drawY: drawYPx,
                unit: pixelUnit,
                skinId: cat.skinId,
                customSkin: customSpec,
                accessories: cat.accessories,
                posture: pose,
                time: now,
                bubbleText: cat.bubbleTimer > 0 ? cat.bubbleText : "",
                isSick: cat.isSick,
                isHungry: cat.needs.hunger < 25.0
            )

            // Hover & hit detection tightly around the cat's body
            let bodyDist = hypot(Double(localCursor.x) - bridge.renderedX, Double(localCursor.y) - (bridge.renderedY - 38.0))
            let overThisCat = !ghost && !overDashboard && bodyDist < 48.0
            if overThisCat { newHoveredId = cat.id }

            // Gentle PawCursor-style direct hover-stroke petting (stroking slowly directly over the cat's head/back)
            if overThisCat && draggedCatId == nil && tool == .none && petStrokeCooldown <= 0 &&
               cursorSpeed >= 24.0 && cursorSpeed <= 340.0 && cat.state != .pickedUp && cat.state != .falling {
                petStrokeCharge += dt * 1.9
                if petStrokeCharge >= 1.0 {
                    petStrokeCharge = 0
                    petStrokeCooldown = 5.5
                    let zone = (Double(localCursor.y) < bridge.renderedY - 46.0) ? "head" : "back"
                    engine.petCat(id: cat.id, zone: zone)
                }
            } else if !overThisCat && newHoveredId == nil {
                petStrokeCharge = max(0, petStrokeCharge - dt * 2.5)
            }

            // Interactive ONLY when cursor is actually over this cat or dragging it (rest stays 100% click-through!)
            let interactive = !ghost && !overDashboard && (overThisCat || draggedCatId == cat.id)
            overlay.present(
                buffer: buf,
                topLeftOrigin: CGPoint(x: originX, y: originY),
                logicalSide: logicalSide,
                opacity: catOpacity,
                hideFromCapture: settings.hideFromCapture,
                interactive: interactive
            )
        }

        // Hover card timer (0.35s)
        if let hid = newHoveredId, draggedCatId == nil {
            if hoveredCatId == hid { hoverSeconds += dt }
            else { hoveredCatId = hid; hoverSeconds = 0 }
        } else if draggedCatId == nil {
            hoveredCatId = nil
            hoverSeconds = 0
        }

        // Update slim Home Strip (30Hz throttle — zero wasted CPU!)
        let overFurnitureOrEvent = !ghost && !overDashboard && (
            draggedFurnitureId != nil ||
            hitTestFurniture(at: localCursor) != nil ||
            hitTestEvent(at: localCursor)
        )
        stripBackPanel.ignoresMouseEvents = !overFurnitureOrEvent

        stripRedrawAccum += dt
        if stripRedrawAccum >= (1.0 / 30.0) || draggedFurnitureId != nil || hoverSeconds >= 0.35 {
            stripRedrawAccum = 0
            stripBackView.needsDisplay = true
            stripFrontView.needsDisplay = true
        }

        // Show on-demand Play Tool / High-Altitude Event overlay ONLY when needed!
        let needsToolOverlay = (tool != .none) || (engine.activeEvent?.kind == .rainStorm) || (engine.activeEvent?.kind == .mothSpot)
        if needsToolOverlay {
            toolPanel.ignoresMouseEvents = ghost || overDashboard || !(tool == .throwFish || tool == .brush)
            if !toolPanelVisible {
                toolPanel.orderFrontRegardless()
                toolPanelVisible = true
            }
            toolView.needsDisplay = true
        } else if toolPanelVisible {
            toolPanel.orderOut(nil)
            toolPanelVisible = false
        }

        // Periodic gentle z-order refresh (every 3s, identical to PawCursor)
        if now > lastRaiseTime {
            stripBackPanel.orderFrontRegardless()
            for cat in visibleCats { catOverlays[cat.id]?.raiseToTop() }
            stripFrontPanel.orderFrontRegardless()
            if toolPanelVisible { toolPanel.orderFrontRegardless() }
            lastRaiseTime = now + 3.0
        }
    }

    private func overlayForCat(_ catId: String) -> CatSpriteOverlay {
        if let existing = catOverlays[catId] { return existing }
        let ov = CatSpriteOverlay(catId: catId)
        ov.onMouseDown = { [weak self] _ in
            guard let self, let engine = self.engine else { return }
            let pt = self.currentCursorLocal
            self.dragStartPt = pt
            self.didDrag = false
            engine.save.selectedCatId = catId
            if engine.save.settings.activeTool == .brush {
                engine.onBrushStroke(catId: catId)
            } else {
                self.draggedCatId = catId
            }
        }
        ov.onMouseDragged = { [weak self] _ in
            guard let self, let engine = self.engine else { return }
            let pt = CGPoint(
                x: GlobalInput.cursorTopLeft().x - self.workAreaTopLeft.minX,
                y: GlobalInput.cursorTopLeft().y - self.workAreaTopLeft.minY
            )
            if engine.save.settings.activeTool == .brush {
                self.brushAccum += 1
                if self.brushAccum >= 8 { self.brushAccum = 0; engine.onBrushStroke(catId: catId) }
                return
            }
            let moved = hypot(pt.x - self.dragStartPt.x, pt.y - self.dragStartPt.y)
            if !self.didDrag && moved > 10.0 {
                self.didDrag = true
                engine.pickUpCat(id: catId)
            }
            if self.didDrag {
                let h = max(0.0, self.floorY - Double(pt.y) - 18.0)
                engine.dragCat(id: catId, x: Double(pt.x), heightAboveFloor: h)
            }
        }
        ov.onMouseUp = { [weak self] _ in
            guard let self, let engine = self.engine else { return }
            if self.draggedCatId == catId {
                if self.didDrag {
                    engine.dropCat(id: catId)
                } else {
                    engine.petCat(id: catId, zone: "head")
                }
                self.draggedCatId = nil
                self.didDrag = false
            }
        }
        ov.onRightMouseDown = { [weak self] ev, view in
            guard let self else { return }
            self.handleRightClick(catId: catId, at: self.currentCursorLocal, event: ev, in: view)
        }
        catOverlays[catId] = ov
        return ov
    }

    // MARK: - Strip & Tool Rendering

    private func renderStripBack(into g: CGContext, bounds: CGRect) {
        guard let engine else { return }
        g.clear(bounds)
        let localFloorY = Double(bounds.height) - 4.0
        WorldRenderer.drawFurnitureBack(g, items: engine.save.placedFurniture, floorY: localFloorY, time: currentTime)
        WorldRenderer.drawThrownTreats(g, treats: engine.thrownTreats, floorY: localFloorY)

        if let ev = engine.activeEvent, ev.kind != .rainStorm && ev.kind != .mothSpot {
            WorldRenderer.drawActiveEvent(g, event: ev, bounds: bounds, floorY: localFloorY, time: currentTime)
        }

        // 0.35s Hover Mini Status Card
        if let hid = hoveredCatId, hoverSeconds >= 0.35, draggedCatId == nil,
           let cat = engine.save.cats.first(where: { $0.id == hid }),
           let bridge = bridges[hid] {
            let alpha = min(1.0, (hoverSeconds - 0.35) / 0.18)
            let dark = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let stripTopY = workAreaTopLeft.height - stripHeight
            let relY = max(8.0, min(Double(bounds.height) - 118.0, bridge.renderedY - Double(stripTopY) - 110.0))
            let anchor = CGPoint(
                x: max(12.0, min(Double(bounds.width) - 210.0, bridge.renderedX + 52.0)),
                y: relY
            )
            WorldRenderer.drawHoverCard(g, cat: cat, anchorTopLeft: anchor, alpha: alpha, darkMode: dark)
        }
    }

    private func renderStripFront(into g: CGContext, bounds: CGRect) {
        guard let engine else { return }
        g.clear(bounds)
        let localFloorY = Double(bounds.height) - 4.0
        WorldRenderer.drawFurnitureFront(g, items: engine.save.placedFurniture, floorY: localFloorY, time: currentTime)
    }

    private func renderToolOverlay(into g: CGContext, bounds: CGRect) {
        guard let engine else { return }
        g.clear(bounds)
        if let ev = engine.activeEvent, (ev.kind == .rainStorm || ev.kind == .mothSpot) {
            WorldRenderer.drawActiveEvent(g, event: ev, bounds: bounds, floorY: floorY, time: currentTime)
        }
        let tool = engine.save.settings.activeTool
        if tool != .none {
            WorldRenderer.drawPlayTool(
                g,
                tool: tool,
                cursor: currentCursorLocal,
                trail: laserTrail,
                ropePoints: featherRope,
                time: currentTime
            )
        }
    }

    private func updatePlayTools(tool: DesktopPlayTool, cursor: CGPoint, dt: Double) {
        guard let engine else { return }
        if tool == .featherWand {
            if featherRope[0] == .zero {
                for i in 0..<featherRope.count { featherRope[i] = cursor }
            }
            featherRope[0] = cursor
            let segLen: CGFloat = 18.0
            let gravity: CGFloat = 22.0 * CGFloat(dt) * 10.0
            for i in 1..<featherRope.count {
                var p = featherRope[i]
                p.y += gravity
                let prev = featherRope[i - 1]
                let dx = p.x - prev.x
                let dy = p.y - prev.y
                let dist = max(0.001, hypot(dx, dy))
                let target = CGPoint(x: prev.x + dx / dist * segLen, y: prev.y + dy / dist * segLen)
                featherRope[i] = CGPoint(
                    x: p.x + (target.x - p.x) * min(1.0, CGFloat(dt) * 18.0),
                    y: p.y + (target.y - p.y) * min(1.0, CGFloat(dt) * 18.0)
                )
            }
            if let tip = featherRope.last, featherHitCooldown <= 0 {
                for cat in engine.save.cats where cat.activeOnDesktop && !cat.isAway {
                    let bx = bridges[cat.id]?.renderedX ?? cat.x
                    let by = (bridges[cat.id]?.renderedY ?? (floorY - cat.y)) - 42.0
                    if hypot(Double(tip.x) - bx, Double(tip.y) - by) < 56.0 {
                        engine.onFeatherWandHit(catId: cat.id)
                        featherHitCooldown = 0.85
                        break
                    }
                }
            }
        } else {
            featherRope = Array(repeating: .zero, count: 5)
        }

        if tool == .laserPointer {
            if laserTrail.isEmpty || hypot(cursor.x - laserTrail.last!.x, cursor.y - laserTrail.last!.y) > 2.5 {
                laserTrail.append(cursor)
                if laserTrail.count > 16 { laserTrail.removeFirst() }
            } else if !laserTrail.isEmpty {
                laserTrail.removeFirst()
            }
        } else if !laserTrail.isEmpty {
            laserTrail.removeAll()
        }
    }

    // MARK: - Strip / Tool Interaction Handlers

    private func hitTestFurniture(at pt: CGPoint) -> String? {
        guard let engine else { return nil }
        for item in engine.save.placedFurniture.reversed() {
            guard let def = Catalog.furnitureDef(item.kindId) else { continue }
            if abs(Double(pt.x) - item.x) <= def.width * 0.52 && Double(pt.y) >= floorY - def.height && Double(pt.y) <= floorY + 6 {
                return item.id
            }
        }
        return nil
    }

    private func hitTestEvent(at pt: CGPoint) -> Bool {
        guard let ev = engine?.activeEvent, !ev.resolved else { return false }
        let ey = floorY - ev.y - 24.0
        return hypot(Double(pt.x) - ev.x, Double(pt.y) - ey) < 58.0
    }

    private func handleStripMouseDown(at pt: CGPoint, event: NSEvent) {
        guard let engine else { return }
        dragStartPt = pt
        didDrag = false
        if hitTestEvent(at: pt) {
            _ = engine.clickEvent(at: pt, floorY: floorY)
            return
        }
        if let fid = hitTestFurniture(at: pt) {
            draggedFurnitureId = fid
        }
    }

    private func handleStripMouseDragged(at pt: CGPoint) {
        guard let engine, let fid = draggedFurnitureId else { return }
        if hypot(pt.x - dragStartPt.x, pt.y - dragStartPt.y) > 6.0 {
            didDrag = true
            let clampedX = max(55.0, min(Double(workAreaTopLeft.width) - 55.0, Double(pt.x)))
            engine.moveFurniture(id: fid, newX: clampedX)
        }
    }

    private func handleStripMouseUp(at pt: CGPoint) {
        guard let engine, let fid = draggedFurnitureId else { return }
        if !didDrag, let item = engine.save.placedFurniture.first(where: { $0.id == fid }) {
            if item.kindId == "litter_box" || item.kindId == "auto_litter" {
                engine.cleanLitterBox(furnitureId: fid)
            } else if item.kindId == "food_bowl" || item.kindId == "auto_feeder" {
                if let cid = engine.selectedCat?.id { _ = engine.feedCat(id: cid, foodId: "kibble") }
            }
        }
        draggedFurnitureId = nil
        didDrag = false
    }

    private func handleToolMouseDown(at pt: CGPoint, event: NSEvent) {
        guard let engine else { return }
        if engine.save.settings.activeTool == .throwFish {
            engine.throwTreat(at: pt, floorY: floorY)
        } else if engine.save.settings.activeTool == .brush {
            for cat in engine.save.cats where cat.activeOnDesktop && !cat.isAway {
                let bx = bridges[cat.id]?.renderedX ?? cat.x
                let by = (bridges[cat.id]?.renderedY ?? (floorY - cat.y)) - 38.0
                if hypot(Double(pt.x) - bx, Double(pt.y) - by) < 52.0 {
                    engine.onBrushStroke(catId: cat.id)
                    break
                }
            }
        }
    }

    private func handleToolMouseDragged(at pt: CGPoint) {
        guard let engine, engine.save.settings.activeTool == .brush else { return }
        brushAccum += 1
        if brushAccum >= 10 {
            brushAccum = 0
            for cat in engine.save.cats where cat.activeOnDesktop && !cat.isAway {
                let bx = bridges[cat.id]?.renderedX ?? cat.x
                let by = (bridges[cat.id]?.renderedY ?? (floorY - cat.y)) - 38.0
                if hypot(Double(pt.x) - bx, Double(pt.y) - by) < 52.0 {
                    engine.onBrushStroke(catId: cat.id)
                    break
                }
            }
        }
    }

    private func handleRightClick(catId: String?, at pt: CGPoint, event: NSEvent, in view: NSView) {
        guard let engine else { return }
        if engine.save.settings.activeTool != .none {
            engine.save.settings.activeTool = .none
            onSettingsChanged?()
            return
        }
        let menu = NSMenu()
        if let cid = catId, let cat = engine.save.cats.first(where: { $0.id == cid }) {
            engine.save.selectedCatId = cid
            let title = NSMenuItem(title: "🐱 \(cat.name) · \(cat.state.chineseLabel)", action: nil, keyEquivalent: "")
            title.isEnabled = false
            menu.addItem(title)
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem(title: "🐟 喂猫粮") { _ = engine.feedCat(id: cid, foodId: "kibble") })
            menu.addItem(ClosureMenuItem(title: "💛 摸摸头") { engine.petCat(id: cid, zone: "head") })
            menu.addItem(ClosureMenuItem(title: cat.isWorkMode ? "🐾 退出敲键盘模式" : "⌨️ 趴桌敲键盘工作模式") { engine.toggleWorkMode(catId: cid) })
            menu.addItem(ClosureMenuItem(title: "🐭 触发抓老鼠突发事件") {
                engine.triggerRandomOrSpecificEvent(.mouseRaid, screenBounds: self.stageBounds)
            })
            menu.addItem(.separator())
        }
        menu.addItem(ClosureMenuItem(title: "🎛️ 打开猫窝控制台 (⌥O)") { [weak self] in self?.onOpenDashboard?() })
        menu.addItem(ClosureMenuItem(title: engine.save.settings.ghostMode ? "👁️ 关闭穿透模式" : "👻 开启穿透模式 (⌘⇧G)") { [weak self] in
            engine.save.settings.ghostMode.toggle()
            self?.syncGeometryAndPrivacy()
            self?.onSettingsChanged?()
        })
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        self.target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { handler() }
}
