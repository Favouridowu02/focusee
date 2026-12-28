import AppKit
import FocusCore
import ServiceManagement

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: FocusSettings { didSet { if settings != oldValue { save(); onChange?() } } }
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
        if status == .requiresApproval { loginError = "Allow Focus in System Settings › General › Login Items." }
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
