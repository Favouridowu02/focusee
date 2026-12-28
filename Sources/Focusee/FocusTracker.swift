import AppKit
import ApplicationServices

/// Reports moments when the window order may have changed.
///
/// App switches and clicks arrive as events without any permission. Keyboard switches between windows of one
/// app only produce events with Accessibility access, so without it the window order is checked four times a second
/// while the Mac is in use.
@MainActor
final class FocusTracker {
    /// `unsettled` is true when macOS may still be moving windows, so it is worth looking again shortly.
    var onChange: ((_ unsettled: Bool) -> Void)?
    var onAccessibilityChange: ((Bool) -> Void)?

    private var monitors: [Any] = []
    private var timer: Timer?
    private var axObserver: AXObserver?
    private var axPID: pid_t = 0
    private var isTrusted = false
    private var isActive = false
    private var isAsleep = false
    private var lastFingerprint: [Int] = []
    private var lastFn = false
    private var ticks = 0

    private static let functionKey: CGKeyCode = 63
    static var isFnHeld: Bool { CGEventSource.keyState(.combinedSessionState, key: functionKey) }

    private static var hadRecentInput: Bool {
        LaunchOptions.assumesInput
            || CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 1
    }

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            center.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(slept), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(woke), name: name, object: nil)
        }
    }

    /// Everything except the app switch notifications stops while dimming is off.
    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        restart()
    }

    @objc private func workspaceChanged() {
        checkTrust()
        observeFrontmostApp()
        onChange?(true)
    }
    @objc private func slept() { isAsleep = true; restart() }
    @objc private func woke() { isAsleep = false; restart(); onChange?(true) }

    private func restart() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        timer?.invalidate()
        timer = nil
        isTrusted = AXIsProcessTrusted()
        observeFrontmostApp()
        guard isActive, !isAsleep else { return }

        monitor([.leftMouseDown, .leftMouseUp]) { [weak self] in self?.onChange?(true) }
        // Fn during a drag, and Fn on its own (macOS only delivers the latter with Accessibility access).
        monitor([.leftMouseDragged, .flagsChanged]) { [weak self] in self?.checkFn() }

        // With Accessibility this is only a safety net for apps that don't report window changes.
        let interval = isTrusted ? 2 : 0.25
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval / 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func monitor(_ mask: NSEvent.EventTypeMask, _ action: @escaping @MainActor () -> Void) {
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { _ in MainActor.assumeIsolated(action) }) {
            monitors.append(m)
        }
    }

    private func checkFn() {
        let held = Self.isFnHeld
        if held != lastFn { lastFn = held; onChange?(false) }
    }

    private func tick() {
        checkTrust()
        checkFn()
        // Asking the window server is the only real cost here, and windows rarely move unless someone
        // is using the Mac, so ask less often when there has been no input.
        ticks += 1
        guard isTrusted || ticks % 8 == 0 || Self.hadRecentInput else { return }
        let fingerprint = WindowServer.fingerprint()
        if fingerprint != lastFingerprint { lastFingerprint = fingerprint; onChange?(false) }
    }

    private func checkTrust() {
        let trusted = AXIsProcessTrusted()
        onAccessibilityChange?(trusted)
        if trusted != isTrusted { restart() }
    }

    private func observeFrontmostApp() {
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        let wanted = isActive && !isAsleep && isTrusted && front != getpid() ? front : 0
        guard wanted != axPID else { return }
        if let axObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(axObserver), .commonModes)
        }
        axObserver = nil
        axPID = wanted
        guard wanted != 0 else { return }

        let callback: AXObserverCallback = { _, _, _, context in
            guard let context else { return }
            let tracker = Unmanaged<FocusTracker>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { tracker.onChange?(true) }
        }
        var created: AXObserver?
        guard AXObserverCreate(wanted, callback, &created) == .success, let created else { axPID = 0; return }
        let element = AXUIElementCreateApplication(wanted)
        AXUIElementSetMessagingTimeout(element, 0.25) // don't hang on an unresponsive app
        let context = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification, kAXWindowCreatedNotification,
                     kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification] {
            AXObserverAddNotification(created, element, name as CFString, context)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        axObserver = created
    }
}
