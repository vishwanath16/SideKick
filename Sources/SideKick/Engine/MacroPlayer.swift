import Foundation

/// Plays macros in the background, one at a time.
/// Triggering a macro while one is playing stops it instead.
final class MacroPlayer {
    static let shared = MacroPlayer()

    private var task: Task<Void, Never>?

    /// Call on the main thread.
    func toggle(_ macro: Macro) {
        if let task {
            task.cancel()
            self.task = nil
            return
        }
        task = Task { @MainActor [weak self] in
            for round in 1...macro.repeatCount {
                for (index, step) in macro.steps.enumerated() {
                    if Task.isCancelled { return }
                    ActionPerformer.sendShortcut(keyCode: step.shortcut.keyCode, flags: step.shortcut.flags)
                    // Nothing follows the last key, so don't wait: the next press should play again.
                    if round == macro.repeatCount && index == macro.steps.count - 1 { break }
                    // At least 5 ms, so apps receive the keys in order.
                    try? await Task.sleep(nanoseconds: UInt64(max(step.delay, 5)) * 1_000_000)
                }
            }
            if !Task.isCancelled { self?.task = nil }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
