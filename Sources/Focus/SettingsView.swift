import FocusCore
import SwiftUI
import UniformTypeIdentifiers

enum SettingsTab: String, CaseIterable { case general, shortcuts, apps }

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @State var tab = SettingsTab.general

    var body: some View {
        TabView(selection: $tab) {
            general.tabItem { Label("General", systemImage: "slider.horizontal.3") }.tag(SettingsTab.general)
            shortcuts.tabItem { Label("Shortcuts", systemImage: "keyboard") }.tag(SettingsTab.shortcuts)
            apps.tabItem { Label("Apps", systemImage: "macwindow.badge.plus") }.tag(SettingsTab.apps)
        }
        .frame(width: 480, height: 500)
    }

    private var general: some View {
        Form {
            Section {
                Toggle("Dim background windows", isOn: $store.settings.isEnabled)
                percent("Light Mode", $store.settings.lightIntensity)
                percent("Dark Mode", $store.settings.darkIntensity)
                LabeledContent("Fade") {
                    HStack {
                        Slider(value: $store.settings.fadeDuration, in: FocusSettings.fadeRange).labelsHidden()
                            .accessibilityLabel("Fade duration")
                        Text(store.settings.fadeDuration == 0 ? "None" : String(format: "%.2f s", store.settings.fadeDuration))
                            .monospacedDigit().frame(width: 48, alignment: .trailing)
                    }
                }
            } footer: {
                Text("Hold Fn to lift dimming for a moment, for example while dragging between windows.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker("With several displays", selection: $store.settings.displayMode) {
                    Text("Keep only the active window bright").tag(DisplayMode.activeWindow)
                    Text("Keep one window bright on each display").tag(DisplayMode.perDisplay)
                }
                Toggle("Open at login", isOn: Binding(get: { store.launchesAtLogin }, set: store.setLaunchesAtLogin))
                if let error = store.loginError { Text(error).font(.callout).foregroundStyle(.red) }
            }
            Section {
                AccessibilityRow(store: store)
            }
        }
        .formStyle(.grouped)
    }

    private func percent(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: 0...1).labelsHidden().accessibilityLabel("\(title) dimming")
                Text(value.wrappedValue, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit().frame(width: 48, alignment: .trailing)
            }
        }
    }

    private var shortcuts: some View {
        Form {
            Section {
                recorder("Turn dimming on or off", .toggle)
                recorder("Dim more", .increase)
                recorder("Dim less", .decrease)
            } footer: {
                Text("Click a shortcut, then press the new keys. Press Delete to remove it or Esc to cancel.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func recorder(_ title: String, _ action: ShortcutAction) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) {
                ShortcutRecorder(name: title, shortcut: store.settings.shortcuts[action], onRecording: { store.onRecording?($0) }) {
                    store.settings.shortcuts.assign($0, to: action)
                }
            }
            if store.failedShortcuts.contains(action) {
                Text("Another app is using this shortcut.").font(.callout).foregroundStyle(.red)
            }
        }
    }

    private var apps: some View {
        Form {
            Section {
                ForEach(store.settings.excludedApps) { app in
                    HStack {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20)
                        }
                        Text(app.name)
                        Spacer()
                        Button("Remove") { store.setExcluded(false, bundleID: app.bundleID, name: app.name) }
                            .accessibilityLabel("Remove \(app.name)")
                    }
                }
                Button("Add App…", action: addApp)
            } header: {
                Text("Don’t dim while using")
            } footer: {
                Text("Good for video, design and presentation apps.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier else { continue }
            store.setExcluded(true, bundleID: id, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
        }
    }
}

struct AccessibilityRow: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Accessibility access (optional)")
                Text(store.hasAccessibility
                     ? "On. Focus reacts instantly when you switch windows."
                     : "Off. Focus still works, but switching between two windows of the same app can take a moment to show, and it uses slightly more energy.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if store.hasAccessibility {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
            } else {
                Button("Allow…") { store.requestAccessibility() }
            }
        }
    }
}
