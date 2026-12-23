import AppKit

/// Watches the middle/side mouse buttons with a CGEventTap, swallows the ones that
/// are remapped, and works out Click / Double Click / Hold.
final class MouseMonitor {
    static let shared = MouseMonitor()

    /// Tag put on events SideKick creates itself, so the tap lets them through.
    static let syntheticMarker: Int64 = 0x5349_444B // "SIDK"

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// Set while the pointer is over the "+" box: presses go here instead of being remapped.
    var captureHandler: ((Int) -> Void)?
    /// Called for every middle/side press (for the button tester).
    var onButtonPressed: ((Int) -> Void)?

    private typealias Actions = [Trigger: Action]

    private struct Press {
        /// What each trigger does, decided at press time from the frontmost app's profile.
        var actions: Actions = [:]
        var holdTimer: Timer?
        var holdFired = false
        var isSecondClick = false
        var captured = false
    }

    /// Presses whose "down" we swallowed; their "up" and drags must be swallowed too.
    private var presses: [Int: Press] = [:]
    /// Single clicks waiting to see whether a second click follows.
    private var pendingClicks: [Int: (timer: Timer, actions: Actions)] = [:]

    private var store: ConfigStore { .shared }

    var isRunning: Bool { tap != nil }

    // MARK: Start / stop

    @discardableResult
    func start() -> Bool {
        if let tap {
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        let types: [CGEventType] = [.otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<MouseMonitor>.fromOpaque(refcon).takeUnretainedValue()
            return monitor.handle(type: type, event: event)
        }

        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false // no Accessibility permission yet
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        tap = newTap
        runLoopSource = source
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
        presses.values.forEach { $0.holdTimer?.invalidate() }
        presses.removeAll()
        pendingClicks.values.forEach { $0.timer.invalidate() }
        pendingClicks.removeAll()
    }

    // MARK: Event handling (runs on the main thread)

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        case .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel:
            break
        default:
            return pass
        }

        if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticMarker {
            return pass
        }

        if type == .scrollWheel {
            return ScrollEngine.shared.handle(event) ? nil : pass
        }

        let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))

        switch type {
        case .otherMouseDown:
            LightingController.shared.mouseClicked()
            if let notify = onButtonPressed {
                DispatchQueue.main.async { notify(button) }
            }
            if let capture = captureHandler, NSApp.isActive {
                presses[button] = Press(captured: true)
                DispatchQueue.main.async { capture(button) }
                return nil
            }
            return mouseDown(button) ? nil : pass

        case .otherMouseUp:
            return mouseUp(button) ? nil : pass

        default: // dragged
            return presses[button] != nil ? nil : pass
        }
    }

    /// Returns true if the event should be swallowed.
    private func mouseDown(_ button: Int) -> Bool {
        // Second press while waiting for a possible double click.
        if let pending = pendingClicks.removeValue(forKey: button) {
            pending.timer.invalidate()
            presses[button] = Press(actions: pending.actions, isSecondClick: true)
            return true
        }

        guard store.config.enabled else { return false }
        let frontApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let actions = store.resolvedActions(button: button, bundleID: frontApp)
        guard actions.values.contains(where: { $0 != .passthrough }) else { return false }

        presses[button]?.holdTimer?.invalidate()
        var press = Press(actions: actions)
        if Self.has(actions, .hold) {
            let timer = Timer(timeInterval: store.config.holdDelay, repeats: false) { [weak self] _ in
                self?.holdTimerFired(button)
            }
            RunLoop.main.add(timer, forMode: .common)
            press.holdTimer = timer
        }
        presses[button] = press
        return true
    }

    private func mouseUp(_ button: Int) -> Bool {
        guard let press = presses.removeValue(forKey: button) else { return false }
        press.holdTimer?.invalidate()

        if press.captured || press.holdFired { return true }

        if press.isSecondClick {
            run(press.actions[.doubleClick])
            return true
        }

        if Self.has(press.actions, .doubleClick) {
            let actions = press.actions
            let timer = Timer(timeInterval: store.config.doubleClickInterval, repeats: false) { [weak self] _ in
                self?.pendingClicks[button] = nil
                self?.singleClick(button, actions)
            }
            RunLoop.main.add(timer, forMode: .common)
            pendingClicks[button] = (timer, actions)
        } else {
            singleClick(button, press.actions)
        }
        return true
    }

    private func holdTimerFired(_ button: Int) {
        guard let press = presses[button] else { return }
        presses[button]?.holdFired = true
        run(press.actions[.hold])
    }

    private func singleClick(_ button: Int, _ actions: Actions) {
        if let action = actions[.click], action != .passthrough {
            ActionPerformer.perform(action)
        } else {
            // Click isn't remapped (only hold/double click are): replay the original click.
            ActionPerformer.postMouseClick(button: button)
        }
    }

    private func run(_ action: Action?) {
        if let action { ActionPerformer.perform(action) }
    }

    /// True if this trigger does something other than a normal click.
    private static func has(_ actions: Actions, _ trigger: Trigger) -> Bool {
        guard let action = actions[trigger] else { return false }
        return action != .passthrough
    }
}
