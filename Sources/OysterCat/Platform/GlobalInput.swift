import Foundation
import AppKit
import CoreGraphics
import Carbon

/// Privacy-safe global input integration:
/// - Carbon global hotkeys (Option+O Dashboard, Cmd+Shift+G Ghost Mode) requiring zero Accessibility permissions.
/// - Privacy-safe keystroke rhythm beat monitor (NEVER reads key codes or characters).
/// - Global mouse click notifications and cursor/button queries in top-left screen coordinates.
final class GlobalInput {
    /// Fired when the user presses `Option + O`.
    var onToggleDashboard: (() -> Void)?

    /// Fired when the user presses `Cmd + Shift + G`.
    var onToggleGhostMode: (() -> Void)?

    /// Fired on keyDown beat for KuroCat Typing Desk mode.
    /// STRICTLY privacy-safe: never inspects characters, charactersIgnoringModifiers, or keyCode.
    var onKeystrokeBeat: (() -> Void)?

    /// Fired on global mouse click `(buttonIndex, topLeftPoint)` where 0 = left, 1 = right, 2 = middle/other.
    var onGlobalMouseClick: ((Int, CGPoint) -> Void)?

    private(set) var dashboardHotkeyRegistered: Bool = false
    private(set) var ghostHotkeyRegistered: Bool = false

    private static let hotkeySignature: OSType = 0x4F595354 // 'OYST'
    private static let dashboardHotkeyId: UInt32 = 1
    private static let ghostHotkeyId: UInt32 = 2

    private var isStarted: Bool = false
    private let inputLock = NSLock()
    private var pendingPressMask: Int = 0
    private var pendingWheelDelta: Int = 0

    func consumeRawInput() -> (press: Int, wheel: Int) {
        inputLock.lock()
        let p = pendingPressMask
        let w = pendingWheelDelta
        pendingPressMask = 0
        pendingWheelDelta = 0
        inputLock.unlock()
        return (p, w)
    }
    private var eventHandlerRef: EventHandlerRef?
    private var dashboardHotKeyRef: EventHotKeyRef?
    private var ghostHotKeyRef: EventHotKeyRef?

    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var globalMouseMonitor: Any?

    init() {}

    deinit {
        stop()
    }

    // MARK: - Static Cursor & Mouse State

    /// Current mouse pointer location in top-left CoreGraphics screen coordinates.
    static func cursorTopLeft() -> CGPoint {
        let appKitLocation = NSEvent.mouseLocation
        let screenHeight = DesktopWindowProbe.primaryScreenHeight()
        return CGPoint(x: appKitLocation.x, y: screenHeight - appKitLocation.y)
    }

    /// Current pressed mouse buttons bitmask (bit 0 = left, bit 1 = right, bit 2 = middle).
    static func currentButtonMask() -> Int {
        Int(truncatingIfNeeded: NSEvent.pressedMouseButtons)
    }

    // MARK: - Lifecycle

    func start() {
        guard !isStarted else { return }
        isStarted = true

        installCarbonHotkeys()
        installPrivacySafeKeyMonitors()
        installGlobalMouseMonitor()
    }

    func stop() {
        if let monitor = globalKeyMonitor {
            NSEvent.removeMonitor(monitor)
            globalKeyMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }

        if let ref = dashboardHotKeyRef {
            UnregisterEventHotKey(ref)
            dashboardHotKeyRef = nil
        }
        if let ref = ghostHotKeyRef {
            UnregisterEventHotKey(ref)
            ghostHotKeyRef = nil
        }
        dashboardHotkeyRegistered = false
        ghostHotkeyRegistered = false

        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }

        isStarted = false
    }

    // MARK: - Carbon Global Hotkeys (Permission-Free)

    private func installCarbonHotkeys() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let handlerCallback: EventHandlerUPP = { _, event, userData -> OSStatus in
            guard let event, let userData else {
                return OSStatus(eventNotHandledErr)
            }

            var hotKeyID = EventHotKeyID()
            let paramStatus = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard paramStatus == noErr, hotKeyID.signature == GlobalInput.hotkeySignature else {
                return OSStatus(eventNotHandledErr)
            }

            let instance = Unmanaged<GlobalInput>.fromOpaque(userData).takeUnretainedValue()
            let triggeredId = hotKeyID.id
            DispatchQueue.main.async { [weak instance] in
                guard let instance else { return }
                if triggeredId == GlobalInput.dashboardHotkeyId {
                    instance.onToggleDashboard?()
                } else if triggeredId == GlobalInput.ghostHotkeyId {
                    instance.onToggleGhostMode?()
                }
            }
            return noErr
        }

        let target = GetEventDispatcherTarget()
        let installStatus = InstallEventHandler(
            target,
            handlerCallback,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
        guard installStatus == noErr else {
            dashboardHotkeyRegistered = false
            ghostHotkeyRegistered = false
            return
        }

        // Option + O -> Toggle Dashboard
        let dashboardID = EventHotKeyID(
            signature: Self.hotkeySignature,
            id: Self.dashboardHotkeyId
        )
        let dashStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_O),
            UInt32(optionKey),
            dashboardID,
            target,
            0,
            &dashboardHotKeyRef
        )
        dashboardHotkeyRegistered = (dashStatus == noErr)

        // Cmd + Shift + G -> Toggle Ghost Mode
        let ghostID = EventHotKeyID(
            signature: Self.hotkeySignature,
            id: Self.ghostHotkeyId
        )
        let ghostStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_G),
            UInt32(cmdKey | shiftKey),
            ghostID,
            target,
            0,
            &ghostHotKeyRef
        )
        ghostHotkeyRegistered = (ghostStatus == noErr)
    }

    // MARK: - Privacy-Safe Keystroke Beat Monitors

    private func installPrivacySafeKeyMonitors() {
        // Strictly ignore the NSEvent payload — never read characters, charactersIgnoringModifiers, or keyCode.
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
            self?.onKeystrokeBeat?()
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.onKeystrokeBeat?()
            return event
        }
    }

    // MARK: - Global Mouse Click & Scroll Monitor

    private func installGlobalMouseMonitor() {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self else { return }
            if event.type == .scrollWheel {
                let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 3.0 : event.scrollingDeltaY * 40.0
                if abs(dy) >= 0.5 {
                    self.inputLock.lock()
                    self.pendingWheelDelta -= Int(dy.rounded())
                    self.inputLock.unlock()
                }
                return
            }
            let buttonIndex: Int
            let bit: Int
            switch event.type {
            case .leftMouseDown:
                buttonIndex = 0; bit = 1
            case .rightMouseDown:
                buttonIndex = 1; bit = 2
            case .otherMouseDown:
                buttonIndex = 2; bit = 4
            default:
                return
            }
            self.inputLock.lock()
            self.pendingPressMask |= bit
            self.inputLock.unlock()
            let point = Self.cursorTopLeft()
            self.onGlobalMouseClick?(buttonIndex, point)
        }
    }
}
