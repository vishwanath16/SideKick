import AppKit

/// Carries out an action: sends keystrokes, media keys, mouse clicks, opens apps.
enum ActionPerformer {
    static func perform(_ action: Action) {
        switch action {
        case .passthrough, .doNothing:
            break
        case .shortcut(let s):
            sendShortcut(keyCode: s.keyCode, flags: s.flags)
        case .system(let a):
            perform(a)
        case .openApp(let path):
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path),
                                               configuration: NSWorkspace.OpenConfiguration(),
                                               completionHandler: nil)
        case .macro(let macro):
            MacroPlayer.shared.toggle(macro)
        }
    }

    static func perform(_ action: SystemAction) {
        if let s = action.shortcut {
            sendShortcut(keyCode: s.keyCode, flags: s.flags)
            return
        }
        switch action {
        case .missionControl: runMissionControl([])
        case .appExpose: runMissionControl(["2"])
        case .showDesktop: runMissionControl(["1"])
        case .launchpad: openLaunchpad()
        case .playPause: mediaKey(16)     // NX_KEYTYPE_PLAY
        case .nextTrack: mediaKey(17)     // NX_KEYTYPE_NEXT
        case .previousTrack: mediaKey(18) // NX_KEYTYPE_PREVIOUS
        case .volumeUp: mediaKey(0)       // NX_KEYTYPE_SOUND_UP
        case .volumeDown: mediaKey(1)     // NX_KEYTYPE_SOUND_DOWN
        case .mute: mediaKey(7)           // NX_KEYTYPE_MUTE
        case .middleClick: postMouseClick(button: 2)
        default: break
        }
    }

    // MARK: Keyboard

    static func sendShortcut(keyCode: UInt16, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        var flags = flags
        // Real arrow keys carry these flags; Spaces switching needs them.
        if (123...126).contains(keyCode) {
            flags.formUnion([.maskSecondaryFn, .maskNumericPad])
        }
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown) else { continue }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: MouseMonitor.syntheticMarker)
            event.post(tap: .cghidEventTap)
        }
    }

    static func mediaKey(_ key: Int32) {
        for isDown in [true, false] {
            let stateBits: Int32 = isDown ? 0xA00 : 0xB00
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(stateBits)),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8, // NX_SUBTYPE_AUX_CONTROL_BUTTONS
                data1: Int((key << 16) | stateBits),
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    // MARK: Mouse

    /// Posts a click of the given button at the current pointer position.
    static func postMouseClick(button: Int) {
        let location = CGEvent(source: nil)?.location ?? .zero
        for type in [CGEventType.otherMouseDown, .otherMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                                      mouseCursorPosition: location, mouseButton: .center) else { continue }
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button))
            event.setIntegerValueField(.eventSourceUserData, value: MouseMonitor.syntheticMarker)
            event.post(tap: .cgSessionEventTap)
        }
    }

    // MARK: System

    private static let missionControlApp = URL(fileURLWithPath: "/System/Applications/Mission Control.app")

    private static func runMissionControl(_ args: [String]) {
        let process = Process()
        process.executableURL = missionControlApp.appendingPathComponent("Contents/MacOS/Mission Control")
        process.arguments = args
        do {
            try process.run()
        } catch {
            NSWorkspace.shared.open(missionControlApp)
        }
    }

    private static func openLaunchpad() {
        let candidates = ["/System/Applications/Apps.app", "/System/Applications/Launchpad.app"]
        if let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }
}
