import AppKit
import FocuseeCore
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: FocusSettings { didSet { if settings != oldValue { count(since: oldValue); save(); onChange?() } } }
    @Published private(set) var pausedUntil: Date?
    @Published private(set) var reason = Plan.Reason.off
    @Published private(set) var frontApp: (id: String, name: String)?
    @Published private(set) var otherDimmer: String?
    @Published private(set) var isDark = false
    @Published private(set) var hasAccessibility = AXIsProcessTrusted()
    @Published private(set) var failedShortcuts: Set<ShortcutAction> = []
    @Published private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var loginError: String?
    var onChange: (() -> Void)?
    /// Set while a shortcut is being recorded, so existing shortcuts can be typed.
    var onRecording: ((Bool) -> Void)?

    private static let key = "settings"
    private static let onboardedKey = "hasOnboarded"
    private let persists = LaunchOptions.testSettings == nil && LaunchOptions.renderDirectory == nil

    init() {
        let data = LaunchOptions.testSettings.map { Data($0.utf8) }
            ?? (persists ? UserDefaults.standard.data(forKey: Self.key) : nil)
        settings = data.flatMap { try? JSONDecoder().decode(FocusSettings.self, from: $0) } ?? FocusSettings()
    }

    private func save() {
        guard persists, let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    var needsOnboarding: Bool { persists && !UserDefaults.standard.bool(forKey: Self.onboardedKey) }
    func finishOnboarding() { if persists { UserDefaults.standard.set(true, forKey: Self.onboardedKey) } }

    /// Intensity for the current appearance.
    var intensity: Double {
        get { settings.intensity(dark: isDark) }
        set { settings.setIntensity(newValue, dark: isDark) }
    }

    func update(isDark: Bool) { if self.isDark != isDark { self.isDark = isDark; onChange?() } }
    func update(hasAccessibility: Bool) { if self.hasAccessibility != hasAccessibility { self.hasAccessibility = hasAccessibility } }
    func update(failedShortcuts: Set<ShortcutAction>) { self.failedShortcuts = failedShortcuts }

    func perform(_ action: ShortcutAction) {
        switch action {
        case .toggle: settings.isEnabled.toggle()
        case .increase, .decrease: settings.stepIntensity(up: action == .increase, dark: isDark)
        }
    }

    func isExcluded(_ bundleID: String) -> Bool { settings.excludedApps.contains { $0.bundleID == bundleID } }
    func setExcluded(_ excluded: Bool, bundleID: String, name: String) {
        settings.excludedApps.removeAll { $0.bundleID == bundleID }
        if excluded {
            settings.excludedApps.append(ExcludedApp(bundleID: bundleID, name: name))
            settings.excludedApps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    func chooseExcludedApps() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier else { continue }
            setExcluded(true, bundleID: id, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
        }
    }

    // MARK: Pausing and status

    private var pauseTimer: Timer?
    var isDimmingWanted: Bool { settings.isEnabled && pausedUntil == nil }
    /// Settings as the engine should apply them.
    var effectiveSettings: FocusSettings { var s = settings; s.isEnabled = isDimmingWanted; return s }

    func pause(minutes: Double) {
        let end = Date(timeIntervalSinceNow: minutes * 60)
        usage.record(.paused)
        pausedUntil = end
        pauseTimer?.invalidate()
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.resume() } }
        RunLoop.main.add(timer, forMode: .common)
        pauseTimer = timer
        onChange?()
    }

    func resume() {
        pauseTimer?.invalidate()
        pauseTimer = nil
        guard pausedUntil != nil else { return }
        pausedUntil = nil
        onChange?()
    }

    /// The main switch: turns dimming on from any state, or off.
    func setDimming(_ on: Bool) {
        if on { resume() }
        settings.isEnabled = on
    }

    var status: Status { Status(reason: reason, app: frontApp?.name, pausedUntil: pausedUntil, otherDimmer: otherDimmer) }

    func update(reason: Plan.Reason, app: NSRunningApplication?) {
        if self.reason != reason { self.reason = reason }
        let next = app?.bundleIdentifier.map { ($0, app?.localizedName ?? $0) }
        if frontApp?.id != next?.0 { frontApp = next }
        let other = NSRunningApplication.runningApplications(withBundleIdentifier: "com.pointum.hazeover").first?.localizedName
        if otherDimmer != other { otherDimmer = other }
    }

    // MARK: A/B test counts

    private static let usageKey = "usage"
    private var usageTimer: Timer?
    private(set) var usage = UsageStats() {
        didSet {
            guard Variant.isTest, persists, let data = try? JSONEncoder().encode(usage) else { return }
            UserDefaults.standard.set(data, forKey: Self.usageKey)
        }
    }

    func startCounting() {
        guard Variant.isTest, persists else { return }
        if let data = UserDefaults.standard.data(forKey: Self.usageKey), let saved = try? JSONDecoder().decode(UsageStats.self, from: data) { usage = saved }
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                // Only count minutes when someone is at the Mac.
                guard let self, CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 60 else { return }
                self.usage.addMinute(on: self.isDimmingWanted)
            }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        usageTimer = timer
    }

    func count(_ event: UsageStats.Event) { usage.record(event) }

    private var lastStrengthChange = Date.distantPast
    private func count(since old: FocusSettings) {
        if old.isEnabled != settings.isEnabled { usage.record(settings.isEnabled ? .turnedOn : .turnedOff) }
        if settings.excludedApps.count > old.excludedApps.count { usage.record(.appExcluded) }
        if old.lightIntensity != settings.lightIntensity || old.darkIntensity != settings.darkIntensity {
            // One drag of the slider is one change.
            if Date().timeIntervalSince(lastStrengthChange) > 2 { usage.record(.strengthChanged) }
            lastStrengthChange = Date()
        }
    }

    func copyResults() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(usage.report(version: Variant.current.rawValue), forType: .string)
        let alert = NSAlert()
        alert.messageText = "Test results copied"
        alert.informativeText = "Paste them into a message and answer the three questions at the end. They contain only counts, not which apps you use."
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    func setLaunchesAtLogin(_ on: Bool) {
        loginError = nil
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() } catch {
            loginError = error.localizedDescription
        }
        refreshLoginStatus()
    }
    func refreshLoginStatus() {
        let status = SMAppService.mainApp.status
        launchesAtLogin = status == .enabled
        if status == .requiresApproval { loginError = "Allow Focusee in System Settings › General › Login Items." }
    }

    /// Shows the system prompt the first time, and opens the right settings page.
    func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        update(hasAccessibility: AXIsProcessTrustedWithOptions([key: true] as CFDictionary))
        if !hasAccessibility, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
