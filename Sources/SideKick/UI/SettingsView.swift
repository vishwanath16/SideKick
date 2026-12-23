import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            ButtonsTab()
                .tabItem { Label("Buttons", systemImage: "computermouse") }
            ScrollingTab()
                .tabItem { Label("Scrolling", systemImage: "arrow.up.and.down") }
            LightsTab()
                .tabItem { Label("Lights & Pointer", systemImage: "lightbulb") }
            GeneralTab()
                .tabItem { Label("General", systemImage: "gearshape") }
            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .padding()
        .frame(width: 620, height: 660)
    }
}

// MARK: - Shared pieces

struct PermissionBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text("SideKick needs Accessibility access").font(.headline)
                Text("This lets it read your mouse buttons and send shortcuts. Turn on SideKick in System Settings › Privacy & Security › Accessibility. It starts working right away — no restart needed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Grant Access…") { Accessibility.requestAccess() }
                    Button("Open System Settings") { Accessibility.openSettings() }
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
    }
}

enum Panels {
    static func pickApp() -> String? {
        let panel = NSOpenPanel()
        panel.title = "Choose an App"
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static func exportConfig(_ store: ConfigStore) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "SideKick Settings.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.export(to: url) } catch { showError("Couldn't export settings", error) }
    }

    static func importConfig(_ store: ConfigStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.importConfig(from: url) } catch { showError("Couldn't import settings", error) }
    }

    static func confirm(_ title: String, _ message: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    static func showError(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }
}
