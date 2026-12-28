import Foundation

public enum DisplayMode: String, Codable, CaseIterable, Sendable {
    /// Only the active window stays bright; every other display dims completely.
    case activeWindow
    /// The front window on each display stays bright.
    case perDisplay
}

public struct ExcludedApp: Codable, Equatable, Identifiable, Sendable {
    public var bundleID: String
    public var name: String
    public var id: String { bundleID }
    public init(bundleID: String, name: String) { self.bundleID = bundleID; self.name = name }
}

public struct Shortcut: Codable, Equatable, Sendable {
    public var keyCode: UInt32
    /// Carbon modifier mask.
    public var modifiers: UInt32
    /// What to show in settings, for example "⌃⌥⌘F".
    public var label: String
    public init(keyCode: UInt32, modifiers: UInt32, label: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.label = label
    }
    public func sameKeys(as other: Shortcut) -> Bool { keyCode == other.keyCode && modifiers == other.modifiers }
}

extension Shortcut {
    /// "Control + Option + Command + F", for people who don't know the symbols.
    public var spelledOut: String {
        let names: [(UInt32, Character, String)] = [(0x1000, "⌃", "Control"), (0x0800, "⌥", "Option"), (0x0200, "⇧", "Shift"), (0x0100, "⌘", "Command")]
        let keys = ["↑": "Up Arrow", "↓": "Down Arrow", "←": "Left Arrow", "→": "Right Arrow", "↩": "Return", "⇥": "Tab", "⎋": "Esc",
                    "⌫": "Delete", "⌦": "Forward Delete", "↖": "Home", "↘": "End", "⇞": "Page Up", "⇟": "Page Down", "⌤": "Enter"]
        let used = names.filter { modifiers & $0.0 != 0 }
        let key = String(label.drop { c in used.contains { $0.1 == c } })
        return (used.map(\.2) + [keys[key] ?? key]).joined(separator: " + ")
    }
}

/// Named speeds for the change between windows.
public enum FadeSpeed: String, CaseIterable, Sendable {
    case instant = "Instant", quick = "Quick", smooth = "Smooth", slow = "Slow"
    public var duration: Double { switch self { case .instant: 0; case .quick: 0.12; case .smooth: 0.25; case .slow: 0.6 } }
    public init(duration: Double) {
        self = Self.allCases.min { abs($0.duration - duration) < abs($1.duration - duration) }!
    }
}

public enum ShortcutAction: UInt32, CaseIterable, Sendable { case toggle = 1, increase, decrease }

public struct Shortcuts: Codable, Equatable, Sendable {
    private static let controlOptionCommand: UInt32 = 0x1000 | 0x0800 | 0x0100
    public var toggle: Shortcut? = Shortcut(keyCode: 3, modifiers: controlOptionCommand, label: "⌃⌥⌘F")
    public var increase: Shortcut? = Shortcut(keyCode: 126, modifiers: controlOptionCommand, label: "⌃⌥⌘↑")
    public var decrease: Shortcut? = Shortcut(keyCode: 125, modifiers: controlOptionCommand, label: "⌃⌥⌘↓")
    public init() {}

    public subscript(action: ShortcutAction) -> Shortcut? {
        get { switch action { case .toggle: toggle; case .increase: increase; case .decrease: decrease } }
        set { switch action { case .toggle: toggle = newValue; case .increase: increase = newValue; case .decrease: decrease = newValue } }
    }

    /// Assigns a shortcut and clears it from any other action that used the same keys.
    public mutating func assign(_ shortcut: Shortcut?, to action: ShortcutAction) {
        if let shortcut {
            for other in ShortcutAction.allCases where other != action && self[other]?.sameKeys(as: shortcut) == true {
                self[other] = nil
            }
        }
        self[action] = shortcut
    }
}

public struct FocusSettings: Codable, Equatable, Sendable {
    public static let fadeRange = 0.0...1.5
    public static let intensityStep = 0.1

    public var isEnabled = true
    public var lightIntensity = 0.35
    public var darkIntensity = 0.5
    public var fadeDuration = 0.25
    public var displayMode = DisplayMode.activeWindow
    public var excludedApps: [ExcludedApp] = []
    public var shortcuts = Shortcuts()

    public init() {}

    /// Missing keys fall back to defaults, so settings survive app updates.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FocusSettings()
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled
        lightIntensity = Self.clamp(try c.decodeIfPresent(Double.self, forKey: .lightIntensity) ?? d.lightIntensity)
        darkIntensity = Self.clamp(try c.decodeIfPresent(Double.self, forKey: .darkIntensity) ?? d.darkIntensity)
        let fade = try c.decodeIfPresent(Double.self, forKey: .fadeDuration) ?? d.fadeDuration
        fadeDuration = min(max(fade, Self.fadeRange.lowerBound), Self.fadeRange.upperBound)
        displayMode = try c.decodeIfPresent(DisplayMode.self, forKey: .displayMode) ?? d.displayMode
        excludedApps = try c.decodeIfPresent([ExcludedApp].self, forKey: .excludedApps) ?? d.excludedApps
        shortcuts = try c.decodeIfPresent(Shortcuts.self, forKey: .shortcuts) ?? d.shortcuts
    }

    static func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }

    public func intensity(dark: Bool) -> Double { dark ? darkIntensity : lightIntensity }

    public mutating func setIntensity(_ value: Double, dark: Bool) {
        if dark { darkIntensity = Self.clamp(value) } else { lightIntensity = Self.clamp(value) }
    }

    /// Steps to the next multiple of 10%.
    public mutating func stepIntensity(up: Bool, dark: Bool) {
        let steps = (intensity(dark: dark) / Self.intensityStep * 1000).rounded() / 1000
        let next = up ? steps.rounded(.down) + 1 : steps.rounded(.up) - 1
        setIntensity(next * Self.intensityStep, dark: dark)
    }
}
