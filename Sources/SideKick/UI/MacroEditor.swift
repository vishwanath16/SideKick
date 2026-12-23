import SwiftUI

struct MacroEditor: View {
    @State var macro: Macro
    let onSave: (Macro) -> Void
    let onCancel: () -> Void

    @State private var isRecording = false
    /// The step whose delay is being typed.
    @FocusState private var focusedStep: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Macro").font(.headline)
            Text("The steps are sent in order. Press the mouse button again to stop a macro that is still playing.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            List {
                ForEach($macro.steps) { $step in
                    HStack {
                        Text(step.shortcut.displayString)
                        Spacer()
                        Text("then wait").foregroundStyle(.secondary)
                        TextField("Delay", value: Binding(
                            get: { step.delay },
                            set: { step.delay = min(max($0, Macro.delayRange.lowerBound), Macro.delayRange.upperBound) }
                        ), format: .number)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 64)
                            .focused($focusedStep, equals: step.id)
                            .overlay {
                                if focusedStep == step.id {
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(Color.accentColor, lineWidth: 2)
                                        .allowsHitTesting(false)
                                } else {
                                    // In a list, a clicked text field waits about half a second (the
                                    // double-click time) before it takes focus. A button doesn't wait.
                                    Button { focusedStep = step.id } label: {
                                        Color.clear.contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .focusable(false)
                                    .accessibilityHidden(true)
                                    .onContinuousHover { phase in
                                        if case .active = phase { NSCursor.iBeam.set() } else { NSCursor.arrow.set() }
                                    }
                                }
                            }
                            .help("Milliseconds to wait before the next step")
                        Text("ms").foregroundStyle(.secondary)
                        Stepper("Delay", value: $step.delay, in: Macro.delayRange, step: 50)
                            .labelsHidden()
                        Button {
                            macro.steps.removeAll { $0.id == step.id }
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundColor(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("Remove this step")
                    }
                }
                .onMove { macro.steps.move(fromOffsets: $0, toOffset: $1) }
            }
            .frame(height: 220)
            .overlay {
                if macro.steps.isEmpty { Text("No steps yet").foregroundStyle(.secondary) }
            }

            HStack {
                if isRecording {
                    ShortcutRecorder(
                        onRecord: { shortcut in
                            macro.steps.append(MacroStep(shortcut: shortcut))
                            isRecording = false
                        },
                        onCancel: { isRecording = false }
                    )
                    .frame(width: 250)
                } else {
                    Button { isRecording = true } label: { Label("Add Key or Shortcut", systemImage: "plus") }
                }
                Spacer()
                Stepper("Play \(macro.repeatCount)×", value: $macro.repeatCount, in: Macro.repeatRange)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Save") { onSave(macro) }
                    .buttonStyle(.borderedProminent)
                    .disabled(macro.steps.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
