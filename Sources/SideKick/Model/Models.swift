import AppKit
import CoreGraphics

// MARK: - Trigger (how the button is pressed)

enum Trigger: String, Codable, CaseIterable, Identifiable {
    case click, doubleClick, hold

    var id: String { rawValue }

    var title: String {
        switch self {
        case .click: return "Click"
        case .doubleClick: return "Double Click"
        case .hold: return "Hold"
        }
    }

    var sortOrder: Int { Trigger.allCases.firstIndex(of: self) ?? 0 }
}

// MARK: - Keyboard shortcut

struct KeyShortcut: Codable, Hashable {
    var keyCode: UInt16
    /// CGEventFlags raw value, limited to ⌘ ⇧ ⌃ ⌥.
    var modifiers: UInt64
    /// What to show for the key itself, e.g. "V" or "←".
    var keyName: String

    static let modifierMask: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]

    init(keyCode: UInt16, modifiers: CGEventFlags, keyName: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(Self.modifierMask).rawValue
        self.keyName = keyName
    }

    init(event: NSEvent) {
        self.init(keyCode: event.keyCode,
                  modifiers: Self.cgFlags(from: event.modifierFlags),
                  keyName: KeyNames.name(for: event.keyCode, event: event))
    }

    var flags: CGEventFlags { CGEventFlags(rawValue: modifiers) }

    var displayString: String { Self.symbols(for: flags) + keyName }

    static func cgFlags(from m: NSEvent.ModifierFlags) -> CGEventFlags {
        var f: CGEventFlags = []
        if m.contains(.command) { f.insert(.maskCommand) }
        if m.contains(.shift) { f.insert(.maskShift) }
        if m.contains(.control) { f.insert(.maskControl) }
        if m.contains(.option) { f.insert(.maskAlternate) }
        return f
    }

    static func symbols(for f: CGEventFlags) -> String {
        var s = ""
        if f.contains(.maskControl) { s += "⌃" }
        if f.contains(.maskAlternate) { s += "⌥" }
        if f.contains(.maskShift) { s += "⇧" }
        if f.contains(.maskCommand) { s += "⌘" }
        return s
    }
}

enum KeyNames {
    static let special: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦", 76: "⌤",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19",
    ]

    static func name(for keyCode: UInt16, event: NSEvent?) -> String {
        if let s = special[keyCode] { return s }
        if let chars = event?.characters(byApplyingModifiers: []), !chars.isEmpty,
           chars.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) {
            return chars.uppercased()
        }
        return "Key \(keyCode)"
    }
}

// MARK: - Built-in actions

enum SystemAction: String, Codable, CaseIterable, Identifiable {
    // System
    case missionControl, appExpose, showDesktop, launchpad, spaceLeft, spaceRight
    case spotlight, screenshot, screenshotToClipboard, lockScreen
    // Browser & tabs
    case back, forward, newTab, closeTab, reopenTab, nextTab, previousTab
    // Editing
    case copy, cut, paste, undo, redo, selectAll
    // Media
    case playPause, nextTrack, previousTrack, volumeUp, volumeDown, mute
    // Mouse
    case middleClick

    enum Category: String, CaseIterable {
        case system = "System"
        case browser = "Browser & Tabs"
        case editing = "Editing"
        case media = "Media"
        case mouse = "Mouse"
    }

    var id: String { rawValue }

    var category: Category {
        switch self {
        case .missionControl, .appExpose, .showDesktop, .launchpad, .spaceLeft, .spaceRight,
             .spotlight, .screenshot, .screenshotToClipboard, .lockScreen:
            return .system
        case .back, .forward, .newTab, .closeTab, .reopenTab, .nextTab, .previousTab:
            return .browser
        case .copy, .cut, .paste, .undo, .redo, .selectAll:
            return .editing
        case .playPause, .nextTrack, .previousTrack, .volumeUp, .volumeDown, .mute:
            return .media
        case .middleClick:
            return .mouse
        }
    }

    var title: String {
        switch self {
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Windows (Exposé)"
        case .showDesktop: return "Show Desktop"
        case .launchpad: return "Launchpad / Apps"
        case .spaceLeft: return "Space Left"
        case .spaceRight: return "Space Right"
        case .spotlight: return "Spotlight"
        case .screenshot: return "Screenshot Toolbar"
        case .screenshotToClipboard: return "Screenshot Area to Clipboard"
        case .lockScreen: return "Lock Screen"
        case .back: return "Back"
        case .forward: return "Forward"
        case .newTab: return "New Tab"
        case .closeTab: return "Close Tab"
        case .reopenTab: return "Reopen Closed Tab"
        case .nextTab: return "Next Tab"
        case .previousTab: return "Previous Tab"
        case .copy: return "Copy"
        case .cut: return "Cut"
        case .paste: return "Paste"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .selectAll: return "Select All"
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .mute: return "Mute"
        case .middleClick: return "Middle Click"
        }
    }

    /// Title shown in menus, with the shortcut it sends (if any).
    var menuTitle: String {
        if let s = shortcut { return "\(title)   \(s.displayString)" }
        return title
    }

    /// Actions that are simply a keyboard shortcut.
    var shortcut: KeyShortcut? {
        func k(_ code: UInt16, _ flags: CGEventFlags, _ name: String) -> KeyShortcut {
            KeyShortcut(keyCode: code, modifiers: flags, keyName: name)
        }
        switch self {
        case .spaceLeft: return k(123, .maskControl, "←")
        case .spaceRight: return k(124, .maskControl, "→")
        case .spotlight: return k(49, .maskCommand, "Space")
        case .screenshot: return k(23, [.maskShift, .maskCommand], "5")
        case .screenshotToClipboard: return k(21, [.maskControl, .maskShift, .maskCommand], "4")
        case .lockScreen: return k(12, [.maskControl, .maskCommand], "Q")
        case .back: return k(33, .maskCommand, "[")
        case .forward: return k(30, .maskCommand, "]")
        case .newTab: return k(17, .maskCommand, "T")
        case .closeTab: return k(13, .maskCommand, "W")
        case .reopenTab: return k(17, [.maskShift, .maskCommand], "T")
        case .nextTab: return k(48, .maskControl, "⇥")
        case .previousTab: return k(48, [.maskControl, .maskShift], "⇥")
        case .copy: return k(8, .maskCommand, "C")
        case .cut: return k(7, .maskCommand, "X")
        case .paste: return k(9, .maskCommand, "V")
        case .undo: return k(6, .maskCommand, "Z")
        case .redo: return k(6, [.maskShift, .maskCommand], "Z")
        case .selectAll: return k(0, .maskCommand, "A")
        default: return nil
        }
    }
}

// MARK: - Action (what happens)

enum Action: Hashable {
    /// Behave like a normal mouse button (no change).
    case passthrough
    /// Swallow the press; do nothing.
    case doNothing
    case shortcut(KeyShortcut)
    case system(SystemAction)
    case openApp(path: String)
    case macro(Macro)

    var title: String {
        switch self {
        case .passthrough: return "Normal Click"
        case .doNothing: return "Do Nothing"
        case .shortcut(let s): return s.displayString
        case .system(let a): return a.title
        case .openApp(let path):
            return "Open " + FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
        case .macro(let m): return m.title
        }
    }
}

extension Action: Codable {
    private enum CodingKeys: String, CodingKey { case type, shortcut, system, path, macro }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "passthrough": self = .passthrough
        case "doNothing": self = .doNothing
        case "shortcut": self = .shortcut(try c.decode(KeyShortcut.self, forKey: .shortcut))
        case "system": self = .system(try c.decode(SystemAction.self, forKey: .system))
        case "openApp": self = .openApp(path: try c.decode(String.self, forKey: .path))
        case "macro": self = .macro(try c.decode(Macro.self, forKey: .macro))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unknown action '\(other)'")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .passthrough: try c.encode("passthrough", forKey: .type)
        case .doNothing: try c.encode("doNothing", forKey: .type)
        case .shortcut(let s):
            try c.encode("shortcut", forKey: .type)
            try c.encode(s, forKey: .shortcut)
        case .system(let a):
            try c.encode("system", forKey: .type)
            try c.encode(a, forKey: .system)
        case .openApp(let path):
            try c.encode("openApp", forKey: .type)
            try c.encode(path, forKey: .path)
        case .macro(let m):
            try c.encode("macro", forKey: .type)
            try c.encode(m, forKey: .macro)
        }
    }
}

// MARK: - Mapping

struct Mapping: Identifiable, Hashable {
    var id = UUID()
    /// macOS button number: 2 = middle, 3 = "Button 4" (back), 4 = "Button 5" (forward), …
    var button: Int
    var trigger: Trigger
    var action: Action
}

extension Mapping: Codable {
    private enum CodingKeys: String, CodingKey { case id, button, trigger, action }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        button = try c.decode(Int.self, forKey: .button)
        trigger = try c.decode(Trigger.self, forKey: .trigger)
        // An action from a newer version we don't understand shouldn't wipe the whole setup.
        action = (try? c.decode(Action.self, forKey: .action)) ?? .passthrough
    }
}

// MARK: - Per-app profile

/// Button settings for one app. A button listed here replaces the All Apps
/// settings for that button while the app is active; other buttons fall back to All Apps.
struct AppProfile: Identifiable, Hashable {
    var id = UUID()
    var bundleID: String
    var name: String
    var mappings: [Mapping] = []
}

extension AppProfile: Codable {
    private enum CodingKeys: String, CodingKey { case id, bundleID, name, mappings }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        bundleID = try c.decode(String.self, forKey: .bundleID)
        name = (try? c.decode(String.self, forKey: .name)) ?? bundleID
        mappings = (try? c.decodeIfPresent([Mapping].self, forKey: .mappings)) ?? []
    }
}

// MARK: - Scrolling

enum ScrollModifier: String, Codable, CaseIterable, Identifiable {
    case none, shift, control, option, command

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .shift: return "⇧ Shift"
        case .control: return "⌃ Control"
        case .option: return "⌥ Option"
        case .command: return "⌘ Command"
        }
    }

    var flag: CGEventFlags? {
        switch self {
        case .none: return nil
        case .shift: return .maskShift
        case .control: return .maskControl
        case .option: return .maskAlternate
        case .command: return .maskCommand
        }
    }
}

struct ScrollSettings: Equatable {
    enum Smoothness: String, Codable, CaseIterable, Identifiable {
        case off, regular, high
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    enum Speed: String, Codable, CaseIterable, Identifiable {
        case low, medium, high
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    /// Master switch for everything scroll-related.
    var enabled = true
    var smoothness: Smoothness = .high
    /// Send trackpad-style (phased, momentum) events: enables swipe between pages etc.
    var trackpadSimulation = true
    var reverseDirection = false
    var speed: Speed = .medium
    /// Slow wheel movement scrolls in small, precise steps.
    var precision = false

    var horizontalModifier: ScrollModifier = .shift
    var zoomModifier: ScrollModifier = .command
    var swiftModifier: ScrollModifier = .control
    var preciseModifier: ScrollModifier = .option
}

extension ScrollSettings: Codable {
    private enum CodingKeys: String, CodingKey {
        case enabled, smoothness, trackpadSimulation, reverseDirection, speed, precision
        case horizontalModifier, zoomModifier, swiftModifier, preciseModifier
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ScrollSettings()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        smoothness = (try? c.decodeIfPresent(Smoothness.self, forKey: .smoothness)) ?? d.smoothness
        trackpadSimulation = (try? c.decodeIfPresent(Bool.self, forKey: .trackpadSimulation)) ?? d.trackpadSimulation
        reverseDirection = (try? c.decodeIfPresent(Bool.self, forKey: .reverseDirection)) ?? d.reverseDirection
        speed = (try? c.decodeIfPresent(Speed.self, forKey: .speed)) ?? d.speed
        precision = (try? c.decodeIfPresent(Bool.self, forKey: .precision)) ?? d.precision
        horizontalModifier = (try? c.decodeIfPresent(ScrollModifier.self, forKey: .horizontalModifier)) ?? d.horizontalModifier
        zoomModifier = (try? c.decodeIfPresent(ScrollModifier.self, forKey: .zoomModifier)) ?? d.zoomModifier
        swiftModifier = (try? c.decodeIfPresent(ScrollModifier.self, forKey: .swiftModifier)) ?? d.swiftModifier
        preciseModifier = (try? c.decodeIfPresent(ScrollModifier.self, forKey: .preciseModifier)) ?? d.preciseModifier
    }
}

// MARK: - Whole configuration (saved to disk)

struct Config {
    var version = 1
    var enabled = true
    var scroll = ScrollSettings()
    var lighting = LightingSettings()
    var pointer = PointerSettings()
    /// Seconds a button must be held before "Hold" fires.
    var holdDelay: Double = 0.35
    /// Max seconds between two clicks for "Double Click".
    var doubleClickInterval: Double = 0.30
    /// All Apps (default) button mappings.
    var mappings: [Mapping] = []
    /// App-specific overrides.
    var profiles: [AppProfile] = []
    /// Whether we already turned on "start at login" once (first launch).
    var didSetUpLoginItem = false

    /// Starter setup — matches the layout from the old app.
    static var defaults: Config {
        var c = Config()
        c.mappings = [
            Mapping(button: 2, trigger: .click,
                    action: .shortcut(KeyShortcut(keyCode: 21, modifiers: [.maskControl, .maskShift, .maskCommand], keyName: "4"))),
            Mapping(button: 2, trigger: .hold,
                    action: .shortcut(KeyShortcut(keyCode: 5, modifiers: [.maskShift, .maskCommand], keyName: "G"))),
            Mapping(button: 3, trigger: .click,
                    action: .shortcut(KeyShortcut(keyCode: 9, modifiers: .maskCommand, keyName: "V"))),
            Mapping(button: 4, trigger: .click,
                    action: .shortcut(KeyShortcut(keyCode: 8, modifiers: .maskCommand, keyName: "C"))),
        ]
        return c
    }
}

extension Config: Codable {
    private enum CodingKeys: String, CodingKey {
        case version, enabled, scroll, lighting, pointer, holdDelay, doubleClickInterval, mappings, profiles, didSetUpLoginItem
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config()
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? d.version
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        scroll = (try? c.decodeIfPresent(ScrollSettings.self, forKey: .scroll)) ?? d.scroll
        lighting = (try? c.decodeIfPresent(LightingSettings.self, forKey: .lighting)) ?? d.lighting
        pointer = (try? c.decodeIfPresent(PointerSettings.self, forKey: .pointer)) ?? d.pointer
        holdDelay = try c.decodeIfPresent(Double.self, forKey: .holdDelay) ?? d.holdDelay
        doubleClickInterval = try c.decodeIfPresent(Double.self, forKey: .doubleClickInterval) ?? d.doubleClickInterval
        mappings = try c.decodeIfPresent([Mapping].self, forKey: .mappings) ?? []
        profiles = (try? c.decodeIfPresent([AppProfile].self, forKey: .profiles)) ?? []
        didSetUpLoginItem = try c.decodeIfPresent(Bool.self, forKey: .didSetUpLoginItem) ?? false
    }
}

// MARK: - Names

enum ButtonNames {
    static func name(_ button: Int) -> String {
        switch button {
        case 0: return "Left Button"
        case 1: return "Right Button"
        case 2: return "Middle Button"
        default: return "Button \(button + 1)"
        }
    }
}
