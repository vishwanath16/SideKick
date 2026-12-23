import Combine
import Foundation
import IOKit
import IOKit.hidsystem

/// Gives HyperX mice their own tracking speed, separate from System Settings › Mouse.
/// This is done by macOS, not the mouse: the mouse's own DPI steps are unchanged.
final class PointerController {
    static let shared = PointerController()

    private static let accelerationKey = "HIDMouseAcceleration" as CFString

    private let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private var settings = PointerSettings()
    private var timer: Timer?
    private var cancellable: AnyCancellable?

    func startup() {
        cancellable = ConfigStore.shared.$config
            .map(\.pointer)
            .removeDuplicates()
            .sink { [weak self] in self?.apply($0) }
    }

    /// Hands the mouse back to System Settings. Also called when quitting.
    func restore() {
        guard settings.enabled else { return }
        // com.apple.mouse.scaling is where macOS keeps the user's tracking speed.
        let system = UserDefaults.standard.object(forKey: "com.apple.mouse.scaling") as? Double ?? 1
        write(Int(system * 65536))
    }

    private func apply(_ new: PointerSettings) {
        if !new.enabled { restore() }
        settings = new
        timer?.invalidate()
        timer = nil
        guard new.enabled else { return }
        write(new.hidValue)
        // macOS resets the value when the mouse is plugged back in, so keep checking.
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.write(new.hidValue) }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func write(_ value: Int) {
        let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        for service in services
        where IOHIDServiceClientConformsTo(service, UInt32(kHIDPage_GenericDesktop), UInt32(kHIDUsage_GD_Mouse)) != 0 {
            guard let name = IOHIDServiceClientCopyProperty(service, "Product" as CFString) as? String,
                  name.localizedCaseInsensitiveContains("HyperX"),
                  IOHIDServiceClientCopyProperty(service, Self.accelerationKey) as? Int != value else { continue }
            IOHIDServiceClientSetProperty(service, Self.accelerationKey, value as CFNumber)
        }
    }
}
