import Foundation

/// Counts for the A/B test. Kept on this Mac; a tester decides whether to copy and send them.
public struct UsageStats: Codable, Equatable, Sendable {
    public enum Event: String, Codable, CaseIterable, Sendable {
        case turnedOff, turnedOn, paused, strengthChanged, controlsOpened, settingsOpened, appExcluded

        var label: String {
            switch self {
            case .turnedOff: "Turned dimming off"
            case .turnedOn: "Turned dimming on"
            case .paused: "Paused"
            case .strengthChanged: "Changed the strength"
            case .controlsOpened: "Opened the menu"
            case .settingsOpened: "Opened settings"
            case .appExcluded: "Excluded an app"
            }
        }
    }
    public struct Day: Codable, Equatable, Sendable {
        public var minutesOn = 0
        public var minutesOff = 0
        public var events: [String: Int] = [:]
        public init() {}
    }

    /// Keyed by date, like "2026-12-28".
    public private(set) var days: [String: Day] = [:]
    public init() {}

    private static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    public mutating func record(_ event: Event, on date: Date = Date()) {
        days[Self.key(date), default: Day()].events[event.rawValue, default: 0] += 1
    }

    public mutating func addMinute(on isOn: Bool, date: Date = Date()) {
        if isOn { days[Self.key(date), default: Day()].minutesOn += 1 } else { days[Self.key(date), default: Day()].minutesOff += 1 }
    }

    /// Share of the time the Mac was in use with dimming on, the main number for the test.
    public var shareOn: Double? {
        let on = days.values.reduce(0) { $0 + $1.minutesOn }, off = days.values.reduce(0) { $0 + $1.minutesOff }
        return on + off == 0 ? nil : Double(on) / Double(on + off)
    }

    private var minutes: Int { days.values.reduce(0) { $0 + $1.minutesOn + $1.minutesOff } }

    public func report(version: String) -> String {
        var lines = ["Focusee test results, version \(version)", "Days used: \(days.count)",
                     "Kept dimming on: \(shareOn.map { "\(Int(($0 * 100).rounded()))% of \(minutes) minutes" } ?? "no data yet")"]
        for event in Event.allCases {
            lines.append("\(event.label): \(days.values.reduce(0) { $0 + ($1.events[event.rawValue] ?? 0) })")
        }
        lines.append("")
        lines += ["How easy was it to use, from 1 to 5?", "Did anything confuse you?", "Would you keep using it?"]
        return lines.joined(separator: "\n")
    }
}
