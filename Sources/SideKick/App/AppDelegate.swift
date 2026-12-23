import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var enabledItem: NSMenuItem!
    private var profileItem: NSMenuItem!
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpMainMenu()
        setUpStatusItem()
        AppState.shared.startup()
        LightingController.shared.startup()
        PointerController.shared.startup()

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(showSettings), name: .sideKickShowSettings, object: nil)

        // Show the window on first run or when permission is still missing.
        // A normal start at login stays quietly in the menu bar.
        if ConfigStore.shared.isFirstLaunch || !Accessibility.isTrusted {
            showSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        PointerController.shared.restore()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    // MARK: Menu bar icon

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: "SideKick")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = "SideKick"

        let menu = NSMenu()
        menu.delegate = self

        let header = NSMenuItem(title: "SideKick", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        profileItem = NSMenuItem(title: "Profile: All Apps", action: nil, keyEquivalent: "")
        profileItem.isEnabled = false
        menu.addItem(profileItem)

        enabledItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
        enabledItem.target = self
        menu.addItem(enabledItem)
        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit SideKick", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        statusItem.menu = menu

        ConfigStore.shared.$config
            .map(\.enabled)
            .removeDuplicates()
            .sink { [weak self] enabled in
                if !enabled { MacroPlayer.shared.stop() }
                self?.statusItem.button?.appearsDisabled = !enabled
            }
            .store(in: &cancellables)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let state = AppState.shared
        let front = NSWorkspace.shared.frontmostApplication
        if let profile = ConfigStore.shared.activeProfile(for: front?.bundleIdentifier) {
            profileItem.title = "Profile: \(profile.name)"
        } else {
            profileItem.title = "Profile: All Apps" + (front?.localizedName.map { " (in \($0))" } ?? "")
        }
        if !state.isTrusted {
            enabledItem.title = "Needs Accessibility Access…"
            enabledItem.state = .off
        } else {
            enabledItem.title = "Enabled"
            enabledItem.state = ConfigStore.shared.config.enabled ? .on : .off
        }
    }

    @objc private func toggleEnabled() {
        guard AppState.shared.isTrusted else {
            showSettings()
            return
        }
        ConfigStore.shared.config.enabled.toggle()
    }

    // MARK: Settings window

    @objc func showSettings() {
        if settingsWindow == nil {
            let root = SettingsView()
                .environmentObject(ConfigStore.shared)
                .environmentObject(AppState.shared)
            let window = NSWindow(contentViewController: NSHostingController(rootView: root))
            window.title = "SideKick"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        MouseMonitor.shared.captureHandler = nil
    }

    /// Minimal main menu so ⌘W / ⌘Q work while the settings window is focused.
    private func setUpMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        appMenu.addItem(NSMenuItem(title: "Quit SideKick", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)
        NSApp.mainMenu = main
    }
}
