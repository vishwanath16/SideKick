import AppKit
import Combine
import IOKit.hid

/// Drives the light on HyperX Pulsefire mice.
///
/// The packet format was documented by the OpenRGB project: a 264-byte feature report
/// that sets a live color. The mouse goes back to its own saved lighting soon after the
/// packets stop, so the color is re-sent continuously and effects are animated here.
/// Nothing is ever written to the mouse's memory.
final class LightingController: ObservableObject {
    static let shared = LightingController()

    enum Status: Equatable {
        case disabled, noMouse, needsPermission
        case active(String)
        case failed(String)
    }

    @Published private(set) var status: Status = .disabled

    /// Only models that OpenRGB lists with this exact packet format.
    /// Don't add others without evidence: these packets mean different things to other mice.
    private static let supported: [(vendor: Int, product: Int)] = [
        (0x0951, 0x16DE), // Pulsefire Core
        (0x03F0, 0x0D8F), // Pulsefire Core (HP)
        (0x0951, 0x16D7), // Pulsefire FPS Pro
    ]
    private static let reportID: UInt8 = 0x07
    private static let reportSize = 264
    private static let frameInterval = 0.04
    private static let retryInterval = 2.0

    // Everything below is used only on `queue`.
    private let queue = DispatchQueue(label: "app.sidekick.mouse.lighting", qos: .utility)
    private var settings = LightingSettings()
    private var device: IOHIDDevice?
    private var timer: DispatchSourceTimer?
    private var effectStart = ProcessInfo.processInfo.systemUptime
    private var lastClick: TimeInterval?
    private var clicks = 0
    private var activity: NSObjectProtocol?

    // Main thread only.
    private var cancellable: AnyCancellable?
    private var clickMonitors: [Any] = []

    func startup() {
        cancellable = ConfigStore.shared.$config
            .map(\.lighting)
            .removeDuplicates()
            .sink { [weak self] new in
                self?.updateClickMonitors(new)
                self?.queue.async { self?.apply(new) }
            }
    }

    /// Called for every mouse press; drives the effects that react to clicks.
    func mouseClicked() {
        let now = ProcessInfo.processInfo.systemUptime
        queue.async {
            self.lastClick = now
            self.clicks += 1
        }
    }

    // MARK: Permission

    /// The lighting interface also carries the mouse's keyboard keys, so macOS asks for Input Monitoring.
    static func requestAccess() {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Clicks

    /// Left and right clicks don't go through MouseMonitor, so watch them here, only while needed.
    private func updateClickMonitors(_ s: LightingSettings) {
        let needed = s.enabled && s.effect.usesClicks
        if needed, clickMonitors.isEmpty {
            let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
            if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in self?.mouseClicked() }) {
                clickMonitors.append(m)
            }
            if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
                self?.mouseClicked()
                return event
            }) {
                clickMonitors.append(m)
            }
        } else if !needed {
            clickMonitors.forEach(NSEvent.removeMonitor)
            clickMonitors.removeAll()
        }
    }

    // MARK: Engine (on `queue`)

    private func apply(_ new: LightingSettings) {
        if new.effect != settings.effect || new.colorMode != settings.colorMode || new.enabled != settings.enabled {
            effectStart = ProcessInfo.processInfo.systemUptime
            lastClick = nil
            clicks = 0
        }
        settings = new
        if new.enabled {
            if timer == nil { connect() }
        } else {
            disconnect()
            timer?.cancel()
            timer = nil
            publish(.disabled)
        }
    }

    private func schedule(every interval: Double) {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(5))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    private func tick() {
        if device == nil { connect() } else { sendFrame() }
    }

    private func connect() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matches = Self.supported.map {
            [kIOHIDVendorIDKey: $0.vendor, kIOHIDProductIDKey: $0.product] as CFDictionary
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let found = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first {
            IOHIDDeviceGetProperty($0, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int == Self.reportSize
        }

        guard let found else {
            publish(.noMouse)
            schedule(every: Self.retryInterval)
            return
        }
        let result = IOHIDDeviceOpen(found, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            publish(result == kIOReturnNotPermitted ? .needsPermission : .failed(Self.describe(result)))
            schedule(every: Self.retryInterval)
            return
        }
        device = found
        // Keep App Nap from pausing the animation while no window is open.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Animating mouse lighting")
        schedule(every: Self.frameInterval)
        if sendFrame() {
            let name = IOHIDDeviceGetProperty(found, kIOHIDProductKey as CFString) as? String
            publish(.active(name ?? "HyperX mouse"))
        }
    }

    private func disconnect() {
        if let device { IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone)) }
        device = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    @discardableResult
    private func sendFrame() -> Bool {
        guard let device else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        let color = settings.color(at: now - effectStart, sinceClick: lastClick.map { now - $0 }, clicks: clicks)
            .scaled(by: settings.idleMinutes > 0 ? settings.idleFactor(idle: Self.idleTime()) : 1)
        let packet = Self.packet(for: color)
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(Self.reportID), packet, packet.count)
        guard result == kIOReturnSuccess else {
            // Unplugged or asleep: drop the connection and look for the mouse again.
            disconnect()
            publish(.failed(Self.describe(result)))
            schedule(every: Self.retryInterval)
            return false
        }
        return true
    }

    /// Seconds since the mouse or keyboard was last used.
    private static func idleTime() -> TimeInterval {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 } // kCGAnyInputEventType
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    static func packet(for color: RGBColor) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: reportSize)
        p[0] = reportID
        p[1] = 0x0A // set live color
        p[2] = color.red
        p[3] = color.green
        p[4] = color.blue
        p[8] = 0xA0
        return p
    }

    private static func describe(_ code: IOReturn) -> String {
        String(format: "error 0x%08X", UInt32(bitPattern: code))
    }

    private func publish(_ new: Status) {
        DispatchQueue.main.async {
            if self.status != new { self.status = new }
        }
    }
}
