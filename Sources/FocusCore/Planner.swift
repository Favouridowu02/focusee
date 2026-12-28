import CoreGraphics

/// A window as reported by the window server. Frames use global top-left coordinates.
public struct WindowInfo: Equatable, Sendable {
    public var id: UInt32
    public var pid: Int32
    public var frame: CGRect
    public init(id: UInt32, pid: Int32, frame: CGRect) { self.id = id; self.pid = pid; self.frame = frame }

    /// Tooltips, status bubbles and similar helpers are too small to be the window someone works in.
    var isSubstantial: Bool { frame.width >= 100 && frame.height >= 60 }
}

public struct DisplayInfo: Equatable, Sendable {
    public var id: UInt32
    public var frame: CGRect
    /// Height of the menu bar or camera housing. Full screen windows start below it on Macs with a notch.
    public var topInset: CGFloat
    public init(id: UInt32, frame: CGRect, topInset: CGFloat = 0) { self.id = id; self.frame = frame; self.topInset = topInset }

    /// True if full-width windows cover the display from the menu bar down, alone or stacked. Some apps,
    /// Chrome for one, split a full screen window into separate tab strip, toolbar and page windows.
    func isFilled(by windows: [CGRect]) -> Bool {
        var covered = frame.minY + topInset
        for w in windows.sorted(by: { $0.minY < $1.minY }) where w.minX <= frame.minX && w.maxX >= frame.maxX {
            if w.minY > covered + 1 { return false }
            covered = max(covered, w.maxY)
        }
        return covered >= frame.maxY
    }
}

public struct Snapshot: Sendable {
    /// Visible normal-level windows, front to back, without our own overlays.
    public var windows: [WindowInfo]
    public var displays: [DisplayInfo]
    public var frontmostPID: Int32?
    public var frontmostBundleID: String?
    public var isDark: Bool
    public var isLifted: Bool
    public init(windows: [WindowInfo], displays: [DisplayInfo], frontmostPID: Int32?, frontmostBundleID: String?,
                isDark: Bool = false, isLifted: Bool = false) {
        self.windows = windows; self.displays = displays; self.frontmostPID = frontmostPID
        self.frontmostBundleID = frontmostBundleID; self.isDark = isDark; self.isLifted = isLifted
    }
}

public struct DisplayPlan: Equatable, Sendable {
    /// The overlay goes directly beneath this window. Nil means "leave it where it is and fade out".
    public var anchor: UInt32?
    public var intensity: Double
    public init(anchor: UInt32?, intensity: Double) { self.anchor = anchor; self.intensity = intensity }
    public static let clear = DisplayPlan(anchor: nil, intensity: 0)
}

public struct Plan: Equatable, Sendable {
    public enum Reason: String, Sendable { case off, lifted, excluded, desktop, noWindow, fullScreen, dimming }
    public var reason: Reason
    /// False while an app switch looks unfinished: the app is active but its window is not in front yet.
    public var isSettled: Bool
    public var displays: [UInt32: DisplayPlan]
}

public enum Planner {
    static let finder = "com.apple.finder"

    public static func plan(_ s: Snapshot, _ settings: FocusSettings) -> Plan {
        func clear(_ reason: Plan.Reason, settled: Bool = true) -> Plan {
            Plan(reason: reason, isSettled: settled,
                 displays: Dictionary(uniqueKeysWithValues: s.displays.map { ($0.id, .clear) }))
        }
        guard settings.isEnabled else { return clear(.off) }
        if s.isLifted { return clear(.lifted) }
        if let id = s.frontmostBundleID, settings.excludedApps.contains(where: { $0.bundleID == id }) {
            return clear(.excluded)
        }

        let front = s.windows.firstIndex(where: \.isSubstantial)
        let focused = s.windows.firstIndex { $0.pid == s.frontmostPID && $0.isSubstantial }
        let isFinder = s.frontmostBundleID == finder
        guard let focused else {
            return isFinder ? clear(.desktop) : clear(.noWindow, settled: false)
        }
        let inFront = focused == front
        // Clicking the desktop activates Finder without raising its windows.
        if isFinder && !inFront { return clear(.desktop, settled: false) }

        let intensity = settings.intensity(dark: s.isDark)
        let active = anchorIndex(from: focused, in: s.windows)
        let activeDisplay = display(of: s.windows[active], in: s.displays)
        var result: [UInt32: DisplayPlan] = [:]
        for d in s.displays {
            var anchor: Int? = active
            if settings.displayMode == .perDisplay && d.id != activeDisplay {
                anchor = s.windows.firstIndex { $0.isSubstantial && display(of: $0, in: s.displays) == d.id }
                    .map { anchorIndex(from: $0, in: s.windows) }
            }
            // A window filling the display (full screen) leaves nothing to dim.
            if let anchor, !d.isFilled(by: run(from: anchor, in: s.windows)) {
                result[d.id] = DisplayPlan(anchor: s.windows[anchor].id, intensity: intensity)
            } else {
                result[d.id] = .clear
            }
        }
        let nothingToDim = result.values.allSatisfy { $0.anchor == nil }
        return Plan(reason: nothingToDim ? .fullScreen : .dimming, isSettled: inFront, displays: result)
    }

    /// Frames of the window and the ones from the same app stacked directly around it.
    static func run(from index: Int, in windows: [WindowInfo]) -> [CGRect] {
        let pid = windows[index].pid
        let above = windows[..<index].reversed().prefix { $0.pid == pid }
        let below = windows[index...].prefix { $0.pid == pid }
        return (above + below).map(\.frame)
    }

    /// Sheets are separate windows in front of their parent; dim beneath the parent, not between the two.
    /// Recognised by shape: same app, next in the stack, inside the parent and horizontally centred on it.
    static func anchorIndex(from index: Int, in windows: [WindowInfo]) -> Int {
        let w = windows[index]
        guard let next = windows[(index + 1)...].firstIndex(where: { $0.isSubstantial }) else { return index }
        let p = windows[next]
        let isSheet = p.pid == w.pid && p.frame != w.frame && p.frame.contains(w.frame)
            && abs(p.frame.midX - w.frame.midX) <= 2
        return isSheet ? next : index
    }

    static func display(of w: WindowInfo, in displays: [DisplayInfo]) -> UInt32? {
        func area(_ d: DisplayInfo) -> CGFloat {
            let r = d.frame.intersection(w.frame)
            return r.isNull ? 0 : r.width * r.height
        }
        guard let best = displays.max(by: { area($0) < area($1) }), area(best) > 0 else { return nil }
        return best.id
    }

    /// True if the overlay would darken the very window it is meant to leave bright.
    public static func isCovering(stack: [WindowInfo], anchor: UInt32, overlay: UInt32) -> Bool {
        guard let o = stack.firstIndex(where: { $0.id == overlay }) else { return false }
        guard let a = stack.firstIndex(where: { $0.id == anchor }) else { return true }
        return o < a
    }

    /// True if the overlay is missing, above its anchor, or has another app's window slipped in between.
    /// `stack` is front to back and includes the overlays.
    public static func needsReorder(stack: [WindowInfo], anchor: UInt32, overlay: UInt32, ignoring own: Set<UInt32>,
                                    display: CGRect) -> Bool {
        guard let a = stack.firstIndex(where: { $0.id == anchor }) else { return false }
        guard let o = stack.firstIndex(where: { $0.id == overlay }), o > a else { return true }
        return stack[(a + 1)..<o].contains { !own.contains($0.id) && $0.frame.intersects(display) }
    }
}
