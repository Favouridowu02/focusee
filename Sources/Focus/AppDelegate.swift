import AppKit
import FocusCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: SettingsStore!
    private var engine: DimmingEngine!
    private var hotkeys: HotkeyCenter!
    private var menu: StatusMenu!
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
        NSApp.mainMenu = Self.mainMenu()
        engine = DimmingEngine()
        hotkeys = HotkeyCenter()
        menu = StatusMenu(store: store) { [weak self] in self?.showSettings() }

        hotkeys.onPress = { [weak self] in self?.store.perform($0) }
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
    }

    /// Opening the app again while it runs shows settings, in case the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if LaunchOptions.testSettings == nil { showSettings() }
        return false
    }

    private func settingsChanged() {
        engine.update(settings: store.settings, isDark: store.isDark)
        menu.updateIcon()
        if registered != store.settings.shortcuts {
            registered = store.settings.shortcuts
            store.update(failedShortcuts: hotkeys.register(registered))
        }
    }

    private func setRecording(_ recording: Bool) {
        if recording { _ = hotkeys.register(nil) } else { registered = nil; settingsChanged() }
    }

    private func showSettings() {
        store.refreshLoginStatus()
        show("settings", title: "Focus Settings") { SettingsView(store: store) }
    }

    private func showOnboarding() {
        show("onboarding", title: "Welcome to Focus") {
            OnboardingView(store: store) { [weak self] in
                self?.store.finishOnboarding()
                self?.windows["onboarding"]?.close()
            }
        }
    }

    private func show<V: View>(_ id: String, title: String, @ViewBuilder content: () -> V) {
        let window = windows[id] ?? Self.makeWindow(title: title, content: content())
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
        items.addItem(withTitle: "Quit Focus", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = items
        main.addItem(item)
        return main
    }

    private func render(to directory: URL) {
        store.setExcluded(true, bundleID: "com.apple.QuickTimePlayerX", name: "QuickTime Player")
        let pages: [(String, NSWindow)] = SettingsTab.allCases.map {
            ("settings-\($0.rawValue)", Self.makeWindow(title: "", content: SettingsView(store: store, tab: $0)))
        } + [("onboarding", Self.makeWindow(title: "", content: OnboardingView(store: store) {}))]
        for (_, window) in pages { window.setFrameOrigin(NSPoint(x: -5000, y: -5000)); window.orderBack(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            for (name, window) in pages {
                guard let view = window.contentView?.superview, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent("\(name).png"))
            }
            NSApp.terminate(nil)
        }
    }
}
