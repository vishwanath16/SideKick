import SwiftUI

struct LightsTab: View {
    @EnvironmentObject var store: ConfigStore
    @ObservedObject private var lights = LightingController.shared

    private var lighting: Binding<LightingSettings> { $store.config.lighting }
    private var pointer: Binding<PointerSettings> { $store.config.pointer }

    var body: some View {
        Form {
            Section {
                Toggle("Control the mouse light", isOn: Binding(
                    get: { store.config.lighting.enabled },
                    set: { on in
                        if on { LightingController.requestAccess() }
                        store.config.lighting.enabled = on
                    }))
                statusRow
            } header: {
                Text("Lighting")
            } footer: {
                Text("Works with HyperX Pulsefire Core and Pulsefire FPS Pro. SideKick must be running: when it quits, the mouse goes back to the lighting saved in its own memory.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Effect") {
                Picker("Effect", selection: Binding(
                    get: { store.config.lighting.effect },
                    set: { new in
                        var l = store.config.lighting
                        // Color Cycle starts as a rainbow; the colors can still be changed below.
                        if new == .colorCycle && l.effect != new && l.colorMode == .single { l.colorMode = .rainbow }
                        l.effect = new
                        store.config.lighting = l
                    })) {
                    ForEach(LightingSettings.Effect.allCases) { Text($0.title).tag($0) }
                }
                if store.config.lighting.effect != .off {
                    Picker("Colors", selection: lighting.colorMode) {
                        ForEach(LightingSettings.ColorMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if store.config.lighting.effect != .off && store.config.lighting.colorMode == .single {
                    ColorPicker("Color", selection: color, supportsOpacity: false)
                    LabeledContent("Presets") {
                        HStack(spacing: 8) {
                            ForEach(Self.presets, id: \.name) { preset in
                                Button { store.config.lighting.color = preset.color } label: {
                                    Circle()
                                        .fill(Color(preset.color))
                                        .frame(width: 20, height: 20)
                                        .overlay(Circle().stroke(Color.primary.opacity(
                                            store.config.lighting.color == preset.color ? 0.9 : 0.2), lineWidth: 2))
                                }
                                .buttonStyle(.plain)
                                .help(preset.name)
                                .accessibilityLabel(preset.name)
                            }
                        }
                    }
                }
                if store.config.lighting.effect != .off && store.config.lighting.colorMode == .multiple {
                    LabeledContent("Your colors") { colorListRow }
                }
                if store.config.lighting.effect != .off {
                    PercentSlider(title: "Brightness", value: lighting.brightness)
                }
                if store.config.lighting.usesSpeed {
                    PercentSlider(title: "Speed", value: lighting.speed)
                }
                if store.config.lighting.effect != .off {
                    Picker("Turn off when idle", selection: lighting.idleMinutes) {
                        ForEach(LightingSettings.idleChoices, id: \.self) { minutes in
                            Text(minutes == 0 ? "Never" : minutes == 1 ? "After 1 minute" : "After \(minutes) minutes").tag(minutes)
                        }
                    }
                    .help("Turns the light off while you're not using the mouse or keyboard")
                }
            }
            .disabled(!store.config.lighting.enabled)

            Section {
                Toggle("Use a separate pointer speed for HyperX mice", isOn: pointer.enabled)
                Group {
                    LabeledContent("Pointer speed") {
                        HStack {
                            Slider(value: pointer.speed, in: PointerSettings.speedRange)
                            Text(String(format: "%.1f", store.config.pointer.speed))
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                    .disabled(store.config.pointer.disableAcceleration)
                    Toggle("Turn off pointer acceleration", isOn: pointer.disableAcceleration)
                }
                .disabled(!store.config.pointer.enabled)
            } header: {
                Text("Pointer")
            } footer: {
                Text("The macOS tracking speed slider ends at 3.0. This doesn't change the mouse's own DPI: use the DPI button on the mouse for that. With acceleration off, only the DPI button changes the speed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var statusRow: some View {
        switch lights.status {
        case .disabled:
            EmptyView()
        case .active(let name):
            Label("Connected to \(name)", systemImage: "checkmark.circle.fill").foregroundColor(.green)
        case .noMouse:
            Label("No supported HyperX mouse found", systemImage: "cable.connector.slash").foregroundColor(.secondary)
        case .failed(let message):
            Label("Couldn't reach the mouse (\(message)). Trying again…", systemImage: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
        case .needsPermission:
            VStack(alignment: .leading, spacing: 6) {
                Label("Input Monitoring access needed", systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                Text("macOS treats the mouse's lighting connection like a keyboard, so it needs this permission. SideKick only sends colors and doesn't read your typing. If the light doesn't change after you allow it, quit and reopen SideKick.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open System Settings") {
                    LightingController.requestAccess()
                    LightingController.openPrivacySettings()
                }
            }
        }
    }

    private var colorListRow: some View {
        let count = store.config.lighting.colors.count
        let range = LightingSettings.colorCountRange
        return HStack(spacing: 6) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 6), count: 6), alignment: .trailing, spacing: 6) {
                ForEach(0..<count, id: \.self) { index in
                    ColorPicker("Color \(index + 1)", selection: listColor(index), supportsOpacity: false).labelsHidden()
                }
            }
            .frame(width: 294)
            Button {
                let used = store.config.lighting.colors
                let new = RGBColor.rainbow.first { !used.contains($0) }
                store.config.lighting.colors.append(new ?? RGBColor.rainbow[0])
            } label: { Image(systemName: "plus") }
                .disabled(count >= range.upperBound)
                .help("Add a color")
                .accessibilityLabel("Add a color")
            Button { store.config.lighting.colors.removeLast() } label: { Image(systemName: "minus") }
                .disabled(count <= range.lowerBound)
                .help("Remove the last color")
                .accessibilityLabel("Remove the last color")
        }
    }

    private func listColor(_ index: Int) -> Binding<Color> {
        // The color panel can still send a change after its color was removed, so check the index.
        Binding(
            get: {
                let colors = store.config.lighting.colors
                return Color(colors.indices.contains(index) ? colors[index] : .black)
            },
            set: { new in
                guard let c = RGBColor(new), store.config.lighting.colors.indices.contains(index) else { return }
                store.config.lighting.colors[index] = c
            })
    }

    private var color: Binding<Color> {
        Binding(
            get: { Color(store.config.lighting.color) },
            set: { new in
                if let c = RGBColor(new) { store.config.lighting.color = c }
            })
    }

    private static let presets: [(name: String, color: RGBColor)] = [
        ("Red", RGBColor(red: 255, green: 0, blue: 0)),
        ("Orange", RGBColor(red: 255, green: 90, blue: 0)),
        ("Yellow", RGBColor(red: 255, green: 200, blue: 0)),
        ("Green", RGBColor(red: 0, green: 255, blue: 0)),
        ("Cyan", RGBColor(red: 0, green: 255, blue: 255)),
        ("Blue", RGBColor(red: 0, green: 0, blue: 255)),
        ("Purple", RGBColor(red: 150, green: 0, blue: 255)),
        ("White", RGBColor(red: 255, green: 255, blue: 255)),
    ]
}

private extension RGBColor {
    init?(_ color: Color) {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
        self.init(red: byte(c.redComponent), green: byte(c.greenComponent), blue: byte(c.blueComponent))
    }
}

private extension Color {
    init(_ c: RGBColor) {
        self.init(.sRGB, red: Double(c.red) / 255, green: Double(c.green) / 255, blue: Double(c.blue) / 255)
    }
}

private struct PercentSlider: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: $value, in: 0...1)
                Text("\(Int((value * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            }
        }
    }
}
