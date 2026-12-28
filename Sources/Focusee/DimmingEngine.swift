import AppKit
import FocuseeCore

/// Connects the tracker, the planner and the overlays. Knows nothing about menus or settings windows.
@MainActor
final class DimmingEngine {
    var onAccessibilityChange: ((Bool) -> Void)? {
        get { tracker.onAccessibilityChange }
        set { tracker.onAccessibilityChange = newValue }
    }

    /// Called when what the engine is doing may have changed.
    var onStatus: ((Plan.Reason, NSRunningApplication?) -> Void)?

    private let tracker = FocusTracker()
    private var settings = FocusSettings()
    private var isDark = false
    private var overlays: [CGDirectDisplayID: DisplayOverlay] = [:]
    private var displays: [CGDirectDisplayID: DisplayInfo] = [:]
    private var unsettledSince: Double?

    /// How long to wait for a newly active app to bring its window forward before acting on what's there.
    private static let settleTime = 0.3

    init() {
        tracker.onChange = { [weak self] unsettled in self?.refresh(); if unsettled { self?.refreshSoon() } }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        updateScreens()
    }

    func update(settings: FocusSettings, isDark: Bool) {
        self.settings = settings
        self.isDark = isDark
        tracker.setActive(settings.isEnabled)
        refresh()
    }

    @objc private func screensChanged() { updateScreens(); refresh(); refreshSoon() }

    private func updateScreens() {
        var seen: Set<CGDirectDisplayID> = []
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { continue }
            seen.insert(id)
            // The extra point covers rounding between the notch and the menu bar.
            displays[id] = DisplayInfo(id: id, frame: CGDisplayBounds(id),
                                       topInset: max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY) + 1)
            if let overlay = overlays[id] { overlay.move(to: screen) } else { overlays[id] = DisplayOverlay(screen: screen) }
        }
        for id in overlays.keys where !seen.contains(id) {
            overlays.removeValue(forKey: id)?.close()
            displays[id] = nil
        }
    }

    /// Notifications can arrive before the window server has finished restacking.
    private func refreshSoon() {
        for delay in [0.03, 0.1, 0.25] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.refresh() }
        }
    }

    func refresh() {
        let own = Set(overlays.values.flatMap(\.windowIDs))
        let stack = WindowServer.normalWindows()
        let front = NSWorkspace.shared.frontmostApplication
        let plan = Planner.plan(Snapshot(
            windows: stack.filter { !own.contains($0.id) },
            displays: Array(displays.values),
            frontmostPID: front?.processIdentifier, frontmostBundleID: front?.bundleIdentifier,
            isDark: isDark, isLifted: FocusTracker.isFnHeld), settings)

        if plan.isSettled {
            unsettledSince = nil
        } else {
            let now = CACurrentMediaTime()
            if unsettledSince == nil {
                unsettledSince = now
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleTime + 0.01) { [weak self] in self?.refresh() }
            }
            if now - unsettledSince! < Self.settleTime { return }
        }

        let keptOut = plan.reason == .dimming && overlays.values.allSatisfy { $0.isKeptOut(of: stack) }
        onStatus?(keptOut ? .fullScreen : plan.reason, front)
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : settings.fadeDuration
        for (id, overlay) in overlays {
            overlay.apply(plan.displays[id] ?? .clear, stack: stack, own: own, display: displays[id]?.frame ?? .null, duration: duration)
        }
    }
}
