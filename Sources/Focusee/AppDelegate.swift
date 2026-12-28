import AppKit
import FocuseeCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: SettingsStore!
    private var engine: DimmingEngine!
    private var hotkeys: HotkeyCenter!
    private var menu: StatusControl!
    private let hud = MessageHUD()
    private var windows: [String: NSWindow] = [:]
    private var appearanceObservation: NSKeyValueObservation?
    private var registered: Shortcuts?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = SettingsStore()
        if let dir = LaunchOptions.renderDirectory { render(to: URL(fileURLWithPath: dir)); return }
        // A second copy would fight this one over the window order.
        if let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        if LaunchOptions.testSettings == nil { Variant.quitOtherCopies() }
        NSApp.mainMenu = Self.mainMenu()
        engine = DimmingEngine()
        hotkeys = HotkeyCenter()
        store.startCounting()
        let openSettings = { [weak self] in self?.store.count(.settingsOpened); self?.showSettings() ?? () }
        switch Variant.current {
        case .a:
            menu = StatusMenu(store: store, openSettings: openSettings)
            hotkeys.onPress = { [weak self] in self?.store.perform($0) }
        case .b:
            menu = StatusPanel(store: store, refresh: { [weak self] in self?.engine.refresh() }, openSettings: openSettings)
            hotkeys.onPress = { [weak self] in self?.performWithMessage($0) }
        }
        engine.onStatus = { [weak self] in self?.store.update(reason: $0, app: $1) }
        engine.onAccessibilityChange = { [weak self] in self?.store.update(hasAccessibility: $0) }
        store.onChange = { [weak self] in self?.settingsChanged() }
        store.onRecording = { [weak self] recording in self?.setRecording(recording) }
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] app, _ in
            MainActor.assumeIsolated {
                self?.store.update(isDark: app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
            }
        }
        settingsChanged()
        if store.needsOnboarding { showOnboarding() }
        if LaunchOptions.exercises, let panel = menu as? StatusPanel {
            for (delay, step) in [(2.0, { panel.toggle() }), (3.5, { panel.toggle() }),
                                  (4.5, { self.performWithMessage(.toggle) }), (7.0, { self.performWithMessage(.toggle) })] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: { step() })
            }
        }
    }

    /// Opening the app again while it runs shows settings, in case the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if LaunchOptions.testSettings == nil { showSettings() }
        return false
    }

    private func settingsChanged() {
        engine.update(settings: store.effectiveSettings, isDark: store.isDark)
        menu.updateIcon()
        if registered != store.settings.shortcuts {
            registered = store.settings.shortcuts
            store.update(failedShortcuts: hotkeys.register(registered))
        }
    }

    /// Version B: a shortcut always shows what it did, and changing the strength turns dimming on.
    private func performWithMessage(_ action: ShortcutAction) {
        switch action {
        case .toggle:
            store.setDimming(!store.isDimmingWanted)
        case .increase, .decrease:
            if !store.isDimmingWanted { store.setDimming(true) }
            store.perform(action)
        }
        if store.isDimmingWanted {
            let percent = store.intensity.formatted(.percent.precision(.fractionLength(0)))
            hud.show(action == .toggle ? "Dimming on" : "Strength \(percent)", level: store.intensity)
        } else {
            hud.show("Dimming off", level: nil)
        }
    }

    private func setRecording(_ recording: Bool) {
        if recording { _ = hotkeys.register(nil) } else { registered = nil; settingsChanged() }
    }

    private func showSettings() {
        store.refreshLoginStatus()
        if Variant.current == .a {
            show("settings", title: "Focusee Settings") { SettingsView(store: store) }
        } else {
            present(windows["settings"] ?? PreferencesPage.makeWindow(store: store) { [weak self] in self?.showOnboarding() }, id: "settings")
        }
    }

    private func showOnboarding() {
        show("onboarding", title: "Welcome to Focusee") {
            let done = { [weak self] in
                self?.store.finishOnboarding()
                self?.windows.removeValue(forKey: "onboarding")?.close()
                // Show where Focusee lives, since it has no Dock icon.
                (self?.menu as? StatusPanel)?.open()
            }
            if Variant.current == .a { OnboardingView(store: store, done: done) } else { WelcomeView(store: store, done: done) }
        }
    }

    private func show<V: View>(_ id: String, title: String, @ViewBuilder content: () -> V) {
        present(windows[id] ?? Self.makeWindow(title: title, content: content()), id: id)
    }

    private func present(_ window: NSWindow, id: String) {
        windows[id] = window
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private static func makeWindow<V: View>(title: String, content: V) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        return window
    }

    /// Never visible for a menu bar app, but it makes ⌘W and ⌘Q work in our windows.
    private static func mainMenu() -> NSMenu {
        let items = NSMenu()
        items.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        items.addItem(withTitle: "Quit Focusee", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = items
        main.addItem(item)
        return main
    }

    private func render(to directory: URL) {
        store.update(reason: .dimming, app: NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
        store.setExcluded(true, bundleID: "com.apple.QuickTimePlayerX", name: "QuickTime Player")
        let pages: [(String, NSWindow)] = SettingsTab.allCases.map {
            ("settings-\($0.rawValue)", Self.makeWindow(title: "", content: SettingsView(store: store, tab: $0)))
        } + [("onboarding", Self.makeWindow(title: "", content: OnboardingView(store: store) {})),
             ("welcome-1", Self.makeWindow(title: "", content: WelcomeView(store: store) {})),
             ("welcome-2", Self.makeWindow(title: "", content: WelcomeView(store: store, step: 2) {})),
        ] + PreferencesPage.allCases.map { ("preferences-\($0.rawValue.lowercased())", PreferencesPage.makeWindow(store: store, page: $0) {}) } + [
             ("panel", Self.makeWindow(title: "", content: PanelView(store: store, openSettings: {}, close: {}).environment(\.controlActiveState, .key))),
             ("message", Self.makeWindow(title: "", content: MessageView(text: "Strength 50%", level: 0.5).padding(20)))]
        for (_, window) in pages { window.setFrameOrigin(NSPoint(x: -5000, y: -5000)); window.orderBack(nil) }
        // Each window becomes key for a moment, so its controls are drawn in their active colours.
        NSApp.activate(ignoringOtherApps: true)
        for (i, page) in pages.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + Double(i) * 0.4) { page.1.makeKeyAndOrderFront(nil) }
        }
        for (i, (name, window)) in pages.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1 + Double(i) * 0.4) {
                guard let view = window.contentView?.superview, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent("\(name).png"))
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4 + Double(pages.count) * 0.4) { NSApp.terminate(nil) }
    }
}
