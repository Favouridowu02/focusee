import FocuseeCore
import SwiftUI

/// Version B's settings: pictures where a choice is visual, and a sentence for anything that isn't obvious.
enum PreferencesPage: String, CaseIterable {
    case dimming = "Dimming", screens = "Screens", keyboard = "Keyboard", apps = "Apps", general = "General"

    var symbol: String {
        switch self { case .dimming: "circle.lefthalf.filled"; case .screens: "display.2"; case .keyboard: "keyboard"; case .apps: "square.grid.2x2"; case .general: "gearshape" }
    }

    @MainActor @ViewBuilder func view(store: SettingsStore, showWelcome: @escaping () -> Void) -> some View {
        Group {
            switch self {
            case .dimming: DimmingPage(store: store)
            case .screens: ScreensPage(store: store)
            case .keyboard: KeyboardPage(store: store)
            case .apps: AppsPage(store: store)
            case .general: GeneralPage(store: store, showWelcome: showWelcome)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The standard macOS settings layout, with a toolbar button for each page.
    @MainActor static func makeWindow(store: SettingsStore, page: PreferencesPage = .dimming, showWelcome: @escaping () -> Void) -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        for p in allCases {
            let controller = NSHostingController(rootView: p.view(store: store, showWelcome: showWelcome))
            controller.sizingOptions = .preferredContentSize
            controller.title = p.rawValue
            let item = NSTabViewItem(viewController: controller)
            item.label = p.rawValue
            item.image = NSImage(systemSymbolName: p.symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        tabs.selectedTabViewItemIndex = allCases.firstIndex(of: page)!
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        return window
    }
}

private struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

private struct DimmingPage: View {
    @ObservedObject var store: SettingsStore
    private var isOn: Bool { store.isDimmingWanted }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { isOn }, set: store.setDimming)) {
                    Text("Dim everything behind the window I’m using")
                    if store.pausedUntil != nil { Text(store.status.detail) }
                }
            }
            Section {
                StrengthChoices(store: store, pictureScale: 1.6)
                strength("When my Mac is in Light Mode", $store.settings.lightIntensity, inUse: !store.isDark)
                strength("When my Mac is in Dark Mode", $store.settings.darkIntensity, inUse: store.isDark)
            } header: {
                Text("How dark should everything else get?")
            } footer: {
                Note("Pick one, or drag the sliders to set your own. 0% is no dimming and 100% is black.")
            }
            .disabled(!isOn)
            Section {
                Picker("When I switch windows, the change is", selection: Binding(
                    get: { FadeSpeed(duration: store.settings.fadeDuration) }, set: { store.settings.fadeDuration = $0.duration })) {
                    ForEach(FadeSpeed.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
            }
            .disabled(!isOn)
        }
    }

    private func strength(_ title: String, _ value: Binding<Double>, inUse: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(title)
                if inUse {
                    Text("In use now").font(.caption.weight(.medium)).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                }
                Spacer()
                Text(value.wrappedValue, format: .percent.precision(.fractionLength(0))).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: 0...1).labelsHidden().accessibilityLabel(title)
        }
    }
}

private struct ScreensPage: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: 10) {
                    display("Only the window I’m using", .activeWindow)
                    display("One window on each screen", .perDisplay)
                }
            } header: {
                Text("When you use more than one screen, what stays bright?")
            } footer: {
                if NSScreen.screens.count < 2 { Note("You’re using one screen now, so this won’t change anything until you connect another.") }
            }
        }
    }

    private func display(_ title: String, _ mode: DisplayMode) -> some View {
        PictureChoice(title: title, isSelected: store.settings.displayMode == mode) { store.settings.displayMode = mode } picture: {
            HStack(spacing: 6) {
                DesktopPicture(dimming: 0.5, scale: 1.2)
                DesktopPicture(dimming: 0.5, scale: 1.2, windows: mode == .perDisplay ? .both : .dimmedOnly)
            }
        }
    }
}

private struct KeyboardPage: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                row("Turn dimming on or off", .toggle)
                row("Make it darker", .increase)
                row("Make it lighter", .decrease)
            } header: {
                Text("Shortcuts that work in any app")
            } footer: {
                Note("To change one, click it and press the keys you want. Press Delete to remove it, or Esc to keep it.")
            }
            Section {
                LabeledContent {
                    Text("Hold Fn").foregroundStyle(.secondary)
                } label: {
                    Text("See everything for a moment")
                    Text("Dimming comes back when you let go. Useful when you drag something between windows.")
                }
            }
        }
    }

    private func row(_ title: String, _ action: ShortcutAction) -> some View {
        LabeledContent {
            ShortcutRecorder(name: title, shortcut: store.settings.shortcuts[action], onRecording: { store.onRecording?($0) }) {
                store.settings.shortcuts.assign($0, to: action)
            }
        } label: {
            Text(title)
            if store.failedShortcuts.contains(action) {
                Text("Another app already uses these keys. Choose different ones.").foregroundStyle(.red)
            } else {
                Text(store.settings.shortcuts[action]?.spelledOut ?? "No shortcut")
            }
        }
    }
}

private struct AppsPage: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                if store.settings.excludedApps.isEmpty {
                    Text("No apps yet. Focusee dims for every app.").foregroundStyle(.secondary)
                }
                ForEach(store.settings.excludedApps) { app in
                    HStack {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
                        }
                        Text(app.name)
                        Spacer()
                        Button("Remove") { store.setExcluded(false, bundleID: app.bundleID, name: app.name) }
                            .accessibilityLabel("Remove \(app.name)")
                    }
                }
                Button("Add an App…") { store.chooseExcludedApps() }
            } header: {
                Text("Don’t dim while I use these apps")
            } footer: {
                Note("Useful for video, design or presentations, when you want to see your whole screen. Dimming comes back when you switch to another app.")
            }
        }
    }
}

private struct GeneralPage: View {
    @ObservedObject var store: SettingsStore
    let showWelcome: () -> Void

    var body: some View {
        Form {
            Section {
                Toggle("Open Focusee when I log in to my Mac", isOn: Binding(get: { store.launchesAtLogin }, set: store.setLaunchesAtLogin))
                if let error = store.loginError { Text(error).font(.callout).foregroundStyle(.red) }
            }
            Section { FasterSwitchingRow(store: store) }
            Section {
                LabeledContent {
                    Button("Show Welcome", action: showWelcome)
                } label: {
                    Text("New to Focusee?")
                    Text("See the welcome steps again. Your settings stay as they are.")
                }
            }
        }
    }
}

/// The Accessibility permission, described by what it does for the person rather than by its system name.
struct FasterSwitchingRow: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Switch faster between windows of the same app")
                Text(store.hasAccessibility
                     ? "On. Focusee follows you as soon as you switch."
                     : "Optional. Without it, dimming follows about a quarter of a second later. macOS will ask you to allow Accessibility. Focusee only uses it to notice which window you’re using, never what you type.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if store.hasAccessibility {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
            } else {
                Button("Turn On…") { store.requestAccessibility() }
            }
        }
    }
}
