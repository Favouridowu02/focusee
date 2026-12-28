import Foundation

/// What Focusee is doing right now, in words. Used by the panel in version B.
public struct Status: Equatable, Sendable {
    public var title: String
    public var detail: String
    public var isDimming: Bool

    public init(reason: Plan.Reason, app: String?, pausedUntil: Date?, otherDimmer: String?) {
        let app = app ?? "this app"
        isDimming = false
        if let pausedUntil {
            title = "Paused"
            detail = "Dimming comes back at \(pausedUntil.formatted(date: .omitted, time: .shortened))."
            return
        }
        switch reason {
        case .off: (title, detail) = ("Dimming is off", "All your windows look normal.")
        case .lifted: (title, detail) = ("Showing everything", "Let go of Fn to dim again.")
        case .excluded: (title, detail) = ("Not dimming for \(app)", "You turned it off for this app.")
        case .desktop: (title, detail) = ("Showing your desktop", "Click a window to start dimming.")
        case .noWindow: (title, detail) = ("Nothing to dim", "\(app) has no open windows.")
        case .fullScreen: (title, detail) = ("Nothing to dim in full screen", "Dimming comes back on your desktop.")
        case .dimming:
            (title, detail) = ("Keeping \(app) bright", "Everything behind it is darker.")
            isDimming = true
        }
        if let otherDimmer, reason != .off {
            detail = "\(otherDimmer) is dimming your screen too. Quit it to avoid double dimming."
        }
    }
}
