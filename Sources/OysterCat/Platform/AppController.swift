import Foundation
import AppKit

/// Master macOS application coordinator for OysterCat 2.0 (《桌面猫语》).
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let engine = GameEngine(headless: false)
    private let sound = SoundEngine(silentTestMode: false)
    private let globalInput = GlobalInput()
    private lazy var stage = DesktopStageWindow(engine: engine)
    private lazy var dashboard = DashboardWindow()

    private var statusItem: NSStatusItem?
    private let statusMenu = NSMenu()
    private var timer: Timer?
    private var currentIntervalMs: Double = 10.0
    private let bootTime = CFAbsoluteTimeGetCurrent()
    private var lastTickTime: Double = 0
    private var lastWindowProbeTime: Double = -5
    private var cachedWindowTop: CGRect? = nil
    private var lastAutoSaveTime: Double = 0
    private var dragAnchor: CGPoint = .zero
    private var draggingYarn: Bool = false
    private var shuttingDown: Bool = false
    private let openDashboardOnLaunch: Bool

    init(openDashboardOnLaunch: Bool = false) {
        self.openDashboardOnLaunch = openDashboardOnLaunch
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        wireCallbacks()
        setupStatusItem()
        setupGlobalInput()
        applyAudioAndStageSettings()

        stage.show()
        lastTickTime = CFAbsoluteTimeGetCurrent() - bootTime
        scheduleTimer(intervalMs: engine.save.settings.lowPower30FPS ? 33.3 : 10.0)

        if openDashboardOnLaunch {
            toggleDashboard()
        }

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self, selector: #selector(onExternalOpen), name: Notification.Name("com.kael.oystercat.open"), object: nil)
        dnc.addObserver(self, selector: #selector(onExternalExit), name: Notification.Name("com.kael.oystercat.exit"), object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        cleanup()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    @objc private func onExternalOpen() {
        if dashboard.isVisible { dashboard.activateWindow() } else { toggleDashboard() }
    }

    @objc private func onExternalExit() {
        quitApp()
    }

    func quitApp() {
        if shuttingDown { return }
        shuttingDown = true
        cleanup()
        NSApp.terminate(nil)
    }

    private func cleanup() {
        timer?.invalidate()
        timer = nil
        engine.saveToDisk()
        globalInput.stop()
        sound.dispose()
        dashboard.dispose()
        stage.dispose()
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    // MARK: - Wiring

    private func wireCallbacks() {
        engine.onSoundCue = { [weak self] cue in
            self?.sound.playCue(cue)
        }
        engine.onAchievementUnlocked = { [weak self] ach in
            self?.sound.playCue("chirp")
            if let self, let idx = self.engine.save.cats.indices.first {
                self.engine.save.cats[idx].showBubble("🏆 解锁成就: \(ach.title)", duration: 4.5)
            }
        }
        engine.onStateChanged = { [weak self] in
            self?.dashboard.refresh()
        }

        stage.onOpenDashboard = { [weak self] in self?.toggleDashboard() }
        stage.onSettingsChanged = { [weak self] in
            self?.applyAudioAndStageSettings()
            self?.engine.saveToDisk()
            self?.dashboard.refresh()
        }
        stage.onKittenSoundCue = { [weak self] cue in
            self?.sound.playCue(cue)
        }

        dashboard.onSettingsChanged = { [weak self] in
            self?.applyAudioAndStageSettings()
            self?.engine.saveToDisk()
        }
        dashboard.onSoundPreview = { [weak self] cue in
            self?.sound.playCue(cue)
        }
        dashboard.onTriggerMouseEvent = { [weak self] in
            guard let self else { return }
            self.engine.triggerRandomOrSpecificEvent(.mouseRaid, screenBounds: self.stage.stageBounds)
        }
        dashboard.onQuitRequested = { [weak self] in
            self?.quitApp()
        }
    }

    private func applyAudioAndStageSettings() {
        let s = engine.save.settings
        sound.setVolume(s.volume, muted: s.muted)
        sound.setAmbient(s.ambientMode)
        stage.syncGeometryAndPrivacy()
        scheduleTimer(intervalMs: s.lowPower30FPS ? 33.3 : 16.6)
    }

    // MARK: - Menu Bar

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = makeMenuBarIcon()
            button.image?.isTemplate = true
            button.toolTip = "桌面猫语 · OysterCat 2.0 (⌥O)"
            button.target = self
            button.action = #selector(onStatusBarClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusMenu.delegate = self
        statusItem = item
    }

    private func makeMenuBarIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18))
        img.lockFocus()
        NSColor.black.setFill()
        let cx: CGFloat = 9.0, cy: CGFloat = 10.2, s: CGFloat = 0.92
        NSBezierPath(ovalIn: NSRect(x: cx - 4.8 * s, y: 18 - (cy + 6.4 * s), width: 9.6 * s, height: 7.0 * s)).fill()
        NSBezierPath(ovalIn: NSRect(x: cx - 6.8 * s, y: 18 - (cy - 1.6 * s), width: 3.4 * s, height: 4.0 * s)).fill()
        NSBezierPath(ovalIn: NSRect(x: cx - 1.8 * s, y: 18 - (cy - 3.4 * s), width: 3.6 * s, height: 4.2 * s)).fill()
        NSBezierPath(ovalIn: NSRect(x: cx + 3.2 * s, y: 18 - (cy - 1.6 * s), width: 3.4 * s, height: 4.0 * s)).fill()
        img.unlockFocus()
        img.isTemplate = true
        return img
    }

    @objc private func onStatusBarClicked(_ sender: Any?) {
        guard let event = NSApp.currentEvent else {
            toggleDashboard()
            return
        }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            rebuildStatusMenu()
            statusItem?.menu = statusMenu
            statusItem?.button?.performClick(nil)
            statusItem?.menu = nil
        } else {
            toggleDashboard()
        }
    }

    private func rebuildStatusMenu() {
        statusMenu.removeAllItems()
        let s = engine.save.settings

        let openItem = NSMenuItem(title: "打开猫窝控制台", action: #selector(menuOpenDashboard), keyEquivalent: "o")
        openItem.keyEquivalentModifierMask = [.option]
        openItem.target = self
        statusMenu.addItem(openItem)

        let fishItem = NSMenuItem(title: "🐟 小鱼干 \(engine.save.fishCoins) · ✨ 毛球 \(engine.save.miracleHairballs)", action: nil, keyEquivalent: "")
        fishItem.isEnabled = false
        statusMenu.addItem(fishItem)

        statusMenu.addItem(.separator())

        let feedItem = NSMenuItem(title: "🐟 快速喂食当前猫咪", action: #selector(menuQuickFeed), keyEquivalent: "")
        feedItem.target = self
        statusMenu.addItem(feedItem)

        let mouseItem = NSMenuItem(title: "🐭 召唤桌面小老鼠", action: #selector(menuSpawnMouse), keyEquivalent: "")
        mouseItem.target = self
        statusMenu.addItem(mouseItem)

        let ghostItem = NSMenuItem(title: s.ghostMode ? "👁️ 关闭穿透模式" : "👻 一键穿透模式 (⌘⇧G)", action: #selector(menuToggleGhost), keyEquivalent: "")
        ghostItem.target = self
        statusMenu.addItem(ghostItem)

        let muteItem = NSMenuItem(title: s.muted ? "🔊 恢复声音" : "🔇 全部静音", action: #selector(menuToggleMute), keyEquivalent: "")
        muteItem.target = self
        statusMenu.addItem(muteItem)

        statusMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 桌面猫语 OysterCat", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        statusMenu.addItem(quitItem)
    }

    @objc private func menuOpenDashboard() { toggleDashboard() }
    @objc private func menuQuickFeed() {
        if let id = engine.selectedCat?.id { _ = engine.feedCat(id: id, foodId: "kibble") }
    }
    @objc private func menuSpawnMouse() {
        engine.triggerRandomOrSpecificEvent(.mouseRaid, screenBounds: stage.stageBounds)
    }
    @objc private func menuToggleGhost() { toggleGhostMode() }
    @objc private func menuToggleMute() {
        engine.save.settings.muted.toggle()
        applyAudioAndStageSettings()
        engine.saveToDisk()
    }
    @objc private func menuQuit() { quitApp() }

    // MARK: - Global Input

    private func setupGlobalInput() {
        globalInput.onToggleDashboard = { [weak self] in self?.toggleDashboard() }
        globalInput.onToggleGhostMode = { [weak self] in self?.toggleGhostMode() }
        globalInput.onKeystrokeBeat = { [weak self] in
            self?.stage.triggerKeystrokeBeat()
            self?.engine.onKeystrokeBeat()
        }
        globalInput.start()
    }

    func toggleDashboard() {
        if shuttingDown { return }
        if dashboard.isVisible {
            dashboard.hidePanel()
            return
        }
        let pt = GlobalInput.cursorTopLeft()
        let work = DesktopWindowProbe.mainWorkAreaTopLeft()
        dashboard.openNear(cursorTopLeft: pt, workArea: work, engine: engine)
    }

    func toggleGhostMode() {
        engine.save.settings.ghostMode.toggle()
        applyAudioAndStageSettings()
        engine.saveToDisk()
        dashboard.refresh()
    }

    // MARK: - Main Simulation & Render Loop

    private func scheduleTimer(intervalMs: Double) {
        if timer != nil && abs(currentIntervalMs - intervalMs) < 0.5 { return }
        timer?.invalidate()
        currentIntervalMs = intervalMs
        let t = Timer(timeInterval: intervalMs / 1000.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        if shuttingDown { return }
        let now = CFAbsoluteTimeGetCurrent() - bootTime
        let dt = max(0.004, min(0.06, now - lastTickTime))
        lastTickTime = now

        let cursorTopLeft = GlobalInput.cursorTopLeft()
        let stageBounds = stage.stageBounds

        // Periodically probe frontmost visible window top edge (every 1.2s) for physical window perching
        if engine.save.settings.allowWindowPerch && now - lastWindowProbeTime >= 1.2 {
            lastWindowProbeTime = now
            if let win = DesktopWindowProbe.detectFrontmostPerchableWindow(excludingPID: ProcessInfo.processInfo.processIdentifier) {
                let work = DesktopWindowProbe.mainWorkAreaTopLeft()
                cachedWindowTop = CGRect(
                    x: win.topLeftFrame.minX - work.minX,
                    y: win.topLeftFrame.minY - work.minY,
                    width: win.topLeftFrame.width,
                    height: 16.0
                )
            } else {
                cachedWindowTop = nil
            }
        } else if !engine.save.settings.allowWindowPerch {
            cachedWindowTop = nil
        }

        let raw = globalInput.consumeRawInput()
        let buttons = GlobalInput.currentButtonMask()
        if (raw.press & 1) != 0 { dragAnchor = cursorTopLeft }
        if (buttons & 1) == 0 {
            draggingYarn = false
        } else if abs(cursorTopLeft.x - dragAnchor.x) + abs(cursorTopLeft.y - dragAnchor.y) > 9.0 {
            draggingYarn = true
        }

        let work = DesktopWindowProbe.mainWorkAreaTopLeft()
        let localCursor = CGPoint(x: cursorTopLeft.x - work.minX, y: cursorTopLeft.y - work.minY)
        engine.step(
            dt: dt,
            nowUnix: Date().timeIntervalSince1970,
            screenBounds: stageBounds,
            cursorPos: localCursor,
            frontmostWindowTop: cachedWindowTop
        )

        stage.stepFrame(
            dt: dt,
            now: now,
            globalCursorTopLeft: cursorTopLeft,
            rawPress: raw.press,
            rawWheel: raw.wheel,
            draggingYarn: draggingYarn,
            overDashboard: dashboard.isVisible
        )

        // Adaptive PawCursor frame cadence: 10ms active (100fps!), 22ms calm, 48ms sleep, 33ms battery mode
        let targetMs: Double
        if engine.save.settings.lowPower30FPS {
            targetMs = 33.3
        } else if stage.primaryCatIsSleeping {
            targetMs = 48.0
        } else if stage.primaryCatIsCalm && raw.press == 0 && raw.wheel == 0 && !draggingYarn {
            targetMs = 22.0
        } else {
            targetMs = 10.0
        }
        scheduleTimer(intervalMs: targetMs)

        if now - lastAutoSaveTime >= 45.0 {
            lastAutoSaveTime = now
            engine.saveToDisk()
        }
    }
}
