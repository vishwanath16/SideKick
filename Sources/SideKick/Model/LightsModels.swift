import Foundation

// MARK: - Lighting

struct RGBColor: Codable, Hashable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8

    static let black = RGBColor(red: 0, green: 0, blue: 0)

    func scaled(by factor: Double) -> RGBColor {
        let f = min(max(factor, 0), 1)
        func s(_ v: UInt8) -> UInt8 { UInt8((Double(v) * f).rounded()) }
        return RGBColor(red: s(red), green: s(green), blue: s(blue))
    }

    /// The color part of the way (0…1) from this one to another.
    func blended(with other: RGBColor, amount: Double) -> RGBColor {
        let t = min(max(amount, 0), 1)
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) + (Double(b) - Double(a)) * t).rounded()) }
        return RGBColor(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }

    /// Twelve colors that look clearly different on the mouse. An even walk around the color
    /// wheel would spend most of its time on red, green and blue.
    static let rainbow = [
        RGBColor(red: 255, green: 0, blue: 0),    // red
        RGBColor(red: 255, green: 90, blue: 0),   // orange
        RGBColor(red: 255, green: 200, blue: 0),  // yellow
        RGBColor(red: 140, green: 255, blue: 0),  // lime
        RGBColor(red: 0, green: 255, blue: 0),    // green
        RGBColor(red: 0, green: 255, blue: 120),  // teal
        RGBColor(red: 0, green: 255, blue: 255),  // cyan
        RGBColor(red: 0, green: 120, blue: 255),  // sky blue
        RGBColor(red: 0, green: 0, blue: 255),    // blue
        RGBColor(red: 150, green: 0, blue: 255),  // purple
        RGBColor(red: 255, green: 0, blue: 255),  // magenta
        RGBColor(red: 255, green: 0, blue: 100),  // pink
    ]
}

struct LightingSettings: Equatable {
    enum Effect: String, Codable, CaseIterable, Identifiable {
        case solid, breathing, heartbeat, candle, colorCycle, clickFade, clickColor, off

        var id: String { rawValue }

        var title: String {
            switch self {
            case .solid: return "Solid"
            case .breathing: return "Breathing"
            case .heartbeat: return "Heartbeat"
            case .candle: return "Candle"
            case .colorCycle: return "Color Cycle"
            case .clickFade: return "Fade on Click"
            case .clickColor: return "Change on Click"
            case .off: return "Lights Off"
            }
        }

        var usesClicks: Bool { self == .clickFade || self == .clickColor }
    }

    /// Which colors an effect uses. Every effect works with each of these.
    enum ColorMode: String, Codable, CaseIterable, Identifiable {
        case single, multiple, rainbow

        var id: String { rawValue }

        var title: String {
            switch self {
            case .single: return "Single"
            case .multiple: return "Multiple"
            case .rainbow: return "Rainbow"
            }
        }
    }

    var usesSpeed: Bool {
        switch effect {
        case .off, .clickColor: return false
        case .solid: return colorMode != .single
        default: return true
        }
    }

    static let colorCountRange = 2...12
    /// Choices for turning the light off when the Mac isn't being used; 0 = never.
    static let idleChoices = [0, 1, 5, 10, 30]

    /// When off, SideKick never talks to the mouse and it shows its own saved lighting.
    var enabled = false
    var effect: Effect = .solid
    var color = RGBColor(red: 255, green: 0, blue: 0)
    /// 0…1
    var brightness: Double = 1
    /// 0 (slow) … 1 (fast)
    var speed: Double = 0.5
    var colorMode: ColorMode = .single
    /// Used when `colorMode` is multiple.
    var colors = [RGBColor(red: 255, green: 0, blue: 0), RGBColor(red: 0, green: 0, blue: 255)]
    /// Minutes without mouse or keyboard use before the light goes off; 0 = never.
    var idleMinutes = 0

    /// How much light to keep after `idle` seconds without use: 1, then down to 0 over a second.
    func idleFactor(idle: TimeInterval) -> Double {
        guard idleMinutes > 0 else { return 1 }
        return min(max(1 - (idle - Double(idleMinutes) * 60), 0), 1)
    }

    /// The colors the effect moves through, in order. Never empty.
    private var palette: [RGBColor] {
        switch colorMode {
        case .single: return [color]
        case .multiple: return colors.isEmpty ? [color] : colors
        case .rainbow: return RGBColor.rainbow
        }
    }

    /// The color to show `time` seconds into the effect.
    /// `sinceClick` is the time since the last mouse click, or nil if there was none.
    /// `clicks` is how many clicks there were since the effect started.
    func color(at time: TimeInterval, sinceClick: TimeInterval?, clicks: Int = 0) -> RGBColor {
        let palette = self.palette
        func pick(_ n: Int) -> RGBColor { palette[max(n, 0) % palette.count] }
        /// Moves from one color to the next, spending `seconds` on each.
        func drift(_ list: [RGBColor], seconds: Double) -> RGBColor {
            let position = max(time, 0) / seconds
            let n = Int(position)
            return list[n % list.count].blended(with: list[(n + 1) % list.count], amount: position - Double(n))
        }
        /// With a single color, effects that switch colors go between it and a dim version.
        let shades = palette.count > 1 ? palette : [palette[0], palette[0].scaled(by: 0.2)]

        switch effect {
        case .off:
            return .black
        case .solid:
            guard palette.count > 1 else { return palette[0].scaled(by: brightness) }
            let hold = 5 - 4.5 * speed // 5 s … 0.5 s for each color
            let n = Int(max(time, 0) / hold)
            guard n > 0 else { return pick(0).scaled(by: brightness) }
            return pick(n - 1).blended(with: pick(n), amount: (time - Double(n) * hold) / 0.2).scaled(by: brightness)
        case .breathing:
            let period = 8 - 7 * speed // 8 s … 1 s
            // The color changes while the light is dark.
            return pick(Int(time / period)).scaled(by: brightness * (1 - cos(2 * .pi * time / period)) / 2)
        case .heartbeat:
            // At most 2.5 pulses a second, to stay under the 3 flashes a second that can trigger seizures.
            let period = 2.4 - 1.6 * speed // 2.4 s … 0.8 s
            let phase = (time / period).truncatingRemainder(dividingBy: 1)
            func pulse(_ center: Double) -> Double { exp(-pow((phase - center) / 0.07, 2)) }
            return pick(Int(time / period)).scaled(by: brightness * min(0.06 + pulse(0.2) + 0.55 * pulse(0.45), 1))
        case .candle:
            // Waves that never line up look random but stay smooth.
            let t = time * (0.4 + 1.2 * speed)
            let flicker = 0.72 + 0.14 * sin(t * 5.3) + 0.09 * sin(t * 8.9 + 1.3) + 0.05 * sin(t * 14.7 + 4.1)
            return drift(palette, seconds: 8 - 6 * speed).scaled(by: brightness * flicker)
        case .colorCycle:
            // Rainbow: 30 s … 3 s for all twelve. Fewer colors get longer each, so they don't flicker.
            let seconds = colorMode == .rainbow ? 2.5 - 2.25 * speed : 3.3 - 2.9 * speed
            return drift(shades, seconds: seconds).scaled(by: brightness)
        case .clickFade:
            guard let sinceClick else { return .black }
            let duration = 2 - 1.7 * speed // 2 s … 0.3 s
            return pick(clicks - 1).scaled(by: brightness * (1 - max(0, sinceClick) / duration))
        case .clickColor:
            guard clicks > 0, let sinceClick else { return shades[0].scaled(by: brightness) }
            return shades[(clicks - 1) % shades.count]
                .blended(with: shades[clicks % shades.count], amount: sinceClick / 0.2)
                .scaled(by: brightness)
        }
    }
}

extension LightingSettings: Codable {
    private enum CodingKeys: String, CodingKey { case enabled, effect, color, brightness, speed, colorMode, colors, idleMinutes }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LightingSettings()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        effect = (try? c.decodeIfPresent(Effect.self, forKey: .effect)) ?? d.effect
        color = (try? c.decodeIfPresent(RGBColor.self, forKey: .color)) ?? d.color
        brightness = min(max((try? c.decodeIfPresent(Double.self, forKey: .brightness)) ?? d.brightness, 0), 1)
        speed = min(max((try? c.decodeIfPresent(Double.self, forKey: .speed)) ?? d.speed, 0), 1)
        // Before color modes existed, Color Cycle was always a rainbow.
        colorMode = (try? c.decodeIfPresent(ColorMode.self, forKey: .colorMode)) ?? (effect == .colorCycle ? .rainbow : .single)
        let list = (try? c.decodeIfPresent([RGBColor].self, forKey: .colors)) ?? d.colors
        colors = Self.colorCountRange.contains(list.count) ? list : d.colors
        let idle = (try? c.decodeIfPresent(Int.self, forKey: .idleMinutes)) ?? d.idleMinutes
        idleMinutes = Self.idleChoices.contains(idle) ? idle : d.idleMinutes
    }
}

// MARK: - Pointer speed

struct PointerSettings: Equatable {
    static let speedRange = 0.0...6.0

    /// When off, the mouse follows System Settings › Mouse.
    var enabled = false
    /// Same scale as the macOS tracking speed, whose slider ends at 3.
    var speed: Double = 1
    var disableAcceleration = false

    /// Value for the HIDMouseAcceleration property (16.16 fixed point; negative = no acceleration).
    var hidValue: Int { disableAcceleration ? -65536 : Int(speed * 65536) }
}

extension PointerSettings: Codable {
    private enum CodingKeys: String, CodingKey { case enabled, speed, disableAcceleration }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PointerSettings()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        let s = (try? c.decodeIfPresent(Double.self, forKey: .speed)) ?? d.speed
        speed = min(max(s, Self.speedRange.lowerBound), Self.speedRange.upperBound)
        disableAcceleration = (try? c.decodeIfPresent(Bool.self, forKey: .disableAcceleration)) ?? d.disableAcceleration
    }
}

// MARK: - Macros

struct MacroStep: Codable, Hashable, Identifiable {
    var id = UUID()
    var shortcut: KeyShortcut
    /// Milliseconds to wait after this step.
    var delay: Int = 50
}

struct Macro: Codable, Hashable {
    static let delayRange = 0...10_000
    static let repeatRange = 1...100

    var steps: [MacroStep] = []
    var repeatCount = 1

    var title: String {
        let keys = steps.map(\.shortcut.displayString).joined(separator: " ")
        return "Macro: \(keys)" + (repeatCount > 1 ? " ×\(repeatCount)" : "")
    }
}

extension Macro {
    private enum CodingKeys: String, CodingKey { case steps, repeatCount }

    /// Limits values from edited or imported settings files, like the other settings above.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        steps = try c.decode([MacroStep].self, forKey: .steps).map {
            var step = $0
            step.delay = min(max(step.delay, Self.delayRange.lowerBound), Self.delayRange.upperBound)
            return step
        }
        let count = try c.decodeIfPresent(Int.self, forKey: .repeatCount) ?? 1
        repeatCount = min(max(count, Self.repeatRange.lowerBound), Self.repeatRange.upperBound)
    }
}
