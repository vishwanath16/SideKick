import Carbon.HIToolbox
import SwiftUI

struct ButtonsTab: View {
    @EnvironmentObject var store: ConfigStore
    @EnvironmentObject var state: AppState
    /// nil = All Apps
    @State private var selectedProfile: UUID?

    private var profile: AppProfile? { store.profile(selectedProfile) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !state.isTrusted {
                PermissionBanner()
            } else if !store.config.enabled {
                HStack {
                    Image(systemName: "pause.circle.fill").foregroundColor(.secondary)
                    Text("SideKick is turned off — your buttons work normally.")
                    Spacer()
                    Button("Turn On") { store.config.enabled = true }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
            }

            ProfileBar(selected: $selectedProfile)

            CaptureBox(profileID: selectedProfile)

            Group {
                if let profile {
                    Text("These settings apply only while **\(profile.name)** is the active app.\nButtons you don't customize here use your **All Apps** settings.")
                } else {
                    Text("Move the pointer inside the **+** box, then click a side or middle mouse button to add it.\nThen choose what **Click**, **Double Click** or **Hold** should do.")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)

            ButtonList(profileID: selectedProfile)

            HStack {
                Spacer()
                if let profile {
                    Button("Remove \u{201C}\(profile.name)\u{201D} Profile…") {
                        if Panels.confirm("Remove the \(profile.name) profile?",
                                          "\(profile.name) will use your All Apps settings again.",
                                          button: "Remove") {
                            selectedProfile = nil
                            store.removeProfile(profile.id)
                        }
                    }
                } else {
                    Button("Restore Defaults…") {
                        if Panels.confirm("Restore default buttons?",
                                          "Your All Apps button setup will be replaced with the starter setup. App profiles are kept.",
                                          button: "Restore") {
                            store.restoreDefaults()
                        }
                    }
                }
            }
        }
        .onChange(of: store.config.profiles) { profiles in
            if let id = selectedProfile, !profiles.contains(where: { $0.id == id }) {
                selectedProfile = nil
            }
        }
    }
}

// MARK: - Profile bar (All Apps + one chip per app)

struct ProfileBar: View {
    @Binding var selected: UUID?
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ProfileChip(title: "All Apps",
                                icon: Image(systemName: "square.grid.2x2.fill"),
                                isSelected: selected == nil) { selected = nil }
                    ForEach(store.config.profiles) { profile in
                        ProfileChip(title: profile.name,
                                    icon: Image(nsImage: AppIcons.icon(bundleID: profile.bundleID)),
                                    isSelected: selected == profile.id) { selected = profile.id }
                            .contextMenu {
                                Button("Remove Profile") {
                                    if selected == profile.id { selected = nil }
                                    store.removeProfile(profile.id)
                                }
                            }
                    }
                }
                .padding(.vertical, 2)
            }
            AddAppMenu { bundleID, name in
                selected = store.addProfile(bundleID: bundleID, name: name)
            }
        }
    }
}

private struct ProfileChip: View {
    let title: String
    let icon: Image
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                icon
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 18, height: 18)
                Text(title).lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct AddAppMenu: View {
    let onPick: (_ bundleID: String, _ name: String) -> Void
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        Menu {
            let existing = Set(store.config.profiles.map(\.bundleID))
            let apps = RunningApps.list().filter { !existing.contains($0.bundleID) }
            if !apps.isEmpty {
                Section("Running Apps") {
                    ForEach(apps, id: \.bundleID) { app in
                        Button {
                            onPick(app.bundleID, app.name)
                        } label: {
                            Label { Text(app.name) } icon: { Image(nsImage: app.icon) }
                        }
                    }
                }
                Divider()
            }
            Button("Choose from Applications Folder…") {
                DispatchQueue.main.async {
                    guard let path = Panels.pickApp(),
                          let bundleID = Bundle(path: path)?.bundleIdentifier else { return }
                    onPick(bundleID, AppIcons.displayName(path: path))
                }
            }
        } label: {
            Label("Add App", systemImage: "plus")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Make settings that apply only in a specific app")
    }
}

enum RunningApps {
    struct App {
        let bundleID: String
        let name: String
        let icon: NSImage
    }

    static func list() -> [App] {
        let me = Bundle.main.bundleIdentifier
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> App? in
                guard let id = app.bundleIdentifier, id != me, seen.insert(id).inserted else { return nil }
                return App(bundleID: id,
                           name: app.localizedName ?? id,
                           icon: AppIcons.icon(bundleID: id, size: 16))
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

enum AppIcons {
    static func icon(bundleID: String, size: CGFloat = 32) -> NSImage {
        let image: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            image = NSWorkspace.shared.icon(for: .application)
        }
        let copy = image.copy() as! NSImage
        copy.size = NSSize(width: size, height: size)
        return copy
    }

    static func displayName(path: String) -> String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}

// MARK: - Button list

struct ButtonList: View {
    let profileID: UUID?
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        let buttons = store.buttons(in: profileID)
        let inherited = profileID.map { store.inheritedButtons(for: $0) } ?? []

        if buttons.isEmpty && inherited.isEmpty {
            VStack {
                Spacer()
                Text("No buttons yet").foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(buttons, id: \.self) { button in
                    Section {
                        ForEach(store.mappings(for: button, in: profileID)) { mapping in
                            MappingRow(mapping: mapping)
                        }
                    } header: {
                        ButtonHeader(button: button, profileID: profileID)
                    }
                }
                if let profileID, !inherited.isEmpty {
                    Section {
                        ForEach(inherited, id: \.self) { button in
                            InheritedRow(button: button, profileID: profileID)
                        }
                    } header: {
                        Text("Using All Apps settings")
                            .font(.headline)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.25)))
        }
    }
}

struct InheritedRow: View {
    let button: Int
    let profileID: UUID
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        HStack(spacing: 10) {
            Text(ButtonNames.name(button))
            Text(summary)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            Button("Customize") { store.addButton(button, to: profileID) }
                .help("Give this button different actions in this app")
        }
        .padding(.vertical, 3)
    }

    private var summary: String {
        store.mappings(for: button, in: nil)
            .map { "\($0.trigger.title): \($0.action.title)" }
            .joined(separator: " · ")
    }
}

// MARK: - "+" capture box

struct CaptureBox: View {
    let profileID: UUID?
    @EnvironmentObject var store: ConfigStore
    @EnvironmentObject var state: AppState
    @State private var hovering = false
    @State private var message: String?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.secondary.opacity(hovering ? 0.16 : 0.07))
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(hovering ? Color.accentColor : Color.secondary.opacity(0.35),
                              style: StrokeStyle(lineWidth: hovering ? 2 : 1, dash: hovering ? [] : [6]))
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 38, weight: .light))
                Text(statusText)
                    .font(.callout)
            }
            .foregroundColor(hovering ? .accentColor : .secondary)
        }
        .frame(height: 105)
        .contentShape(Rectangle())
        .onHover { inside in
            hovering = inside
            MouseMonitor.shared.captureHandler = inside ? { button in handleCapture(button) } : nil
        }
        .onDisappear {
            MouseMonitor.shared.captureHandler = nil
        }
    }

    private var statusText: String {
        if let message { return message }
        if !state.isRunning { return "Grant Accessibility access first" }
        return hovering ? "Now click a mouse button" : "Point here"
    }

    private func handleCapture(_ button: Int) {
        let name = ButtonNames.name(button)
        message = store.addButton(button, to: profileID) ? "Added \(name)" : "\(name) is already in the list"
        let shown = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if message == shown { message = nil }
        }
    }
}

// MARK: - Rows

struct ButtonHeader: View {
    let button: Int
    let profileID: UUID?
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        let existing = Set(store.mappings(for: button, in: profileID).map(\.trigger))
        let missing = Trigger.allCases.filter { !existing.contains($0) }

        HStack {
            Text(ButtonNames.name(button))
                .font(.headline)
                .foregroundColor(.primary)
            Spacer()
            if !missing.isEmpty {
                Menu {
                    ForEach(missing) { trigger in
                        Button(trigger.title) { store.addTrigger(trigger, to: button, in: profileID) }
                    }
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Add Double Click or Hold for this button")
            }
            Button {
                store.removeButton(button, from: profileID)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help(profileID == nil ? "Remove this button" : "Stop customizing — use All Apps settings")
        }
        .padding(.vertical, 2)
    }
}

struct MappingRow: View {
    let mapping: Mapping
    @EnvironmentObject var store: ConfigStore
    @State private var isRecording = false
    @State private var isEditingMacro = false

    var body: some View {
        HStack(spacing: 10) {
            Button {
                store.removeMapping(mapping.id)
            } label: {
                Image(systemName: "minus.circle.fill").foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Remove")

            Text(mapping.trigger.title)
            Spacer()

            Group {
                if isRecording {
                    ShortcutRecorder(
                        onRecord: { shortcut in
                            store.setAction(.shortcut(shortcut), for: mapping.id)
                            isRecording = false
                        },
                        onCancel: { isRecording = false }
                    )
                } else {
                    ActionMenu(
                        current: mapping.action,
                        onSelect: { store.setAction($0, for: mapping.id) },
                        onRecord: { isRecording = true },
                        onMacro: { isEditingMacro = true }
                    )
                }
            }
            .frame(width: 250)
        }
        .padding(.vertical, 3)
        .sheet(isPresented: $isEditingMacro) {
            MacroEditor(
                macro: currentMacro ?? Macro(),
                onSave: { macro in
                    store.setAction(.macro(macro), for: mapping.id)
                    isEditingMacro = false
                },
                onCancel: { isEditingMacro = false }
            )
        }
    }

    private var currentMacro: Macro? {
        if case .macro(let macro) = mapping.action { return macro }
        return nil
    }
}

// MARK: - Action picker

struct ActionMenu: View {
    let current: Action
    let onSelect: (Action) -> Void
    let onRecord: () -> Void
    let onMacro: () -> Void

    var body: some View {
        Menu {
            Button("Record Keyboard Shortcut…", action: onRecord)
            Button(isMacro ? "Edit Macro…" : "Create Macro…", action: onMacro)
            Divider()
            ForEach(SystemAction.Category.allCases, id: \.self) { category in
                Menu(category.rawValue) {
                    ForEach(SystemAction.allCases.filter { $0.category == category }) { item in
                        Button(item.menuTitle) { onSelect(.system(item)) }
                    }
                }
            }
            Button("Open App…") {
                DispatchQueue.main.async {
                    if let path = Panels.pickApp() { onSelect(.openApp(path: path)) }
                }
            }
            Divider()
            Button("Normal Click (no change)") { onSelect(.passthrough) }
            Button("Do Nothing (disable button)") { onSelect(.doNothing) }
        } label: {
            Text(current.title).lineLimit(1)
        }
    }

    private var isMacro: Bool {
        if case .macro = current { return true }
        return false
    }
}

// MARK: - Shortcut recorder

struct ShortcutRecorder: View {
    let onRecord: (KeyShortcut) -> Void
    let onCancel: () -> Void

    @State private var monitor: Any?
    @State private var resignObserver: NSObjectProtocol?
    @State private var hotKeyModeToken: UnsafeMutableRawPointer?
    @State private var liveModifiers = ""

    var body: some View {
        HStack(spacing: 6) {
            Text(liveModifiers.isEmpty ? "Type a shortcut…" : liveModifiers)
                .foregroundColor(liveModifiers.isEmpty ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).stroke(Color.accentColor, lineWidth: 1.5))
            Button("Cancel", action: onCancel)
        }
        .onAppear(perform: start)
        .onDisappear(perform: stop)
    }

    private func start() {
        // macOS handles its own shortcuts (⌃⇧⌘4 screenshots, ⌘Space Spotlight, ⌃← Spaces…)
        // before any app sees the keys. Turn them off while recording so they can be
        // recorded too. Needs Accessibility access, which SideKick already has.
        if hotKeyModeToken == nil {
            hotKeyModeToken = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled))
        }
        // Never leave the system shortcuts off once the user leaves the window:
        // switching apps or closing Settings ends recording.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: nil, queue: .main
        ) { _ in onCancel() }

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                liveModifiers = KeyShortcut.symbols(for: KeyShortcut.cgFlags(from: event.modifierFlags))
                return event
            }
            let mods = KeyShortcut.cgFlags(from: event.modifierFlags)
            if event.keyCode == 53 && mods.isEmpty { // plain Esc cancels
                onCancel()
                return nil
            }
            onRecord(KeyShortcut(event: event))
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        if let hotKeyModeToken { PopSymbolicHotKeyMode(hotKeyModeToken) }
        hotKeyModeToken = nil
    }
}
