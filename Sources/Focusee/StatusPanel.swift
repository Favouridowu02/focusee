import AppKit
import FocuseeCore
import SwiftUI

/// Version B's menu bar item. It opens a panel that never takes focus from the app in use, so the dimming
/// behind that app stays visible and changes live while the strength is adjusted.
@MainActor
final class StatusPanel: NSObject, StatusControl {
    private final class Panel: NSPanel {
        var onCancel: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { onCancel?() }
    }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let store: SettingsStore
    private let refresh: () -> Void
    private let panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private var outsideClicks: Any?
    private var closedAt = 0.0

    init(store: SettingsStore, refresh: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.store = store
        self.refresh = refresh
        super.init()
        let content = NSHostingView(rootView: PanelView(store: store,
            openSettings: { [weak self] in self?.close(); openSettings() }, close: { [weak self] in self?.close() }))
        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.masksToBounds = true
        content.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: background.topAnchor), content.bottomAnchor.constraint(equalTo: background.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: background.leadingAnchor), content.trailingAnchor.constraint(equalTo: background.trailingAnchor),
        ])
        panel.contentView = background
        panel.level = .popUpMenu // above the normal level, so it is never mistaken for the active window
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.onCancel = { [weak self] in self?.close() }
        item.button?.target = self
        item.button?.action = #selector(toggle)
        NotificationCenter.default.addObserver(self, selector: #selector(close), name: NSWindow.didResignKeyNotification, object: panel)
        updateIcon()
    }

    func updateIcon() {
        let on = store.isDimmingWanted
        item.button?.image = StatusMenu.icon(on: on)
        item.button?.setAccessibilityLabel(on ? "Focusee, dimming on" : "Focusee, dimming off")
    }

    /// Clicking the icon while the panel is open first closes it as an outside click; don't reopen it then.
    @objc func toggle() {
        if panel.isVisible { close() } else if CACurrentMediaTime() - closedAt > 0.3 { open() }
    }

    func open() {
        guard !panel.isVisible else { return }
        guard let button = item.button, let buttonWindow = button.window, let content = panel.contentView else { return }
        refresh()
        store.count(.controlsOpened)
        content.layoutSubtreeIfNeeded()
        let size = content.fittingSize
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = (buttonWindow.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let x = min(max(anchor.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
        panel.setFrame(NSRect(x: x, y: min(anchor.minY, screen.maxY) - size.height - 6, width: size.width, height: size.height), display: true)
        panel.makeKeyAndOrderFront(nil)
        button.highlight(true)
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    @objc private func close() {
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        if panel.isVisible { closedAt = CACurrentMediaTime() }
        panel.orderOut(nil)
        item.button?.highlight(false)
    }
}

struct PanelView: View {
    @ObservedObject var store: SettingsStore
    let openSettings: () -> Void
    let close: () -> Void

    private var isOn: Bool { store.isDimmingWanted }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.status.title).font(.headline).lineLimit(2)
                    Text(store.status.detail).font(.callout).foregroundStyle(.secondary)
                }
                // Room for two lines each, so the panel doesn't change size as the state changes.
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .topLeading)
                Toggle("Dimming", isOn: Binding(get: { isOn }, set: store.setDimming)).toggleStyle(.switch).labelsHidden()
            }
            StrengthControl(store: store).disabled(!isOn).opacity(isOn ? 1 : 0.5)
            Divider()
            if let app = store.frontApp, app.id != Bundle.main.bundleIdentifier {
                Toggle("Don’t dim while I use \(app.name)", isOn: Binding(
                    get: { store.isExcluded(app.id) }, set: { store.setExcluded($0, bundleID: app.id, name: app.name) }))
                    .lineLimit(1)
            }
            HStack {
                Text("Pause for")
                Spacer()
                if store.pausedUntil != nil {
                    Button("Resume Now") { store.resume() }
                } else {
                    Button("15 min") { store.pause(minutes: 15) }
                    Button("1 hour") { store.pause(minutes: 60) }
                }
            }
            .disabled(!store.settings.isEnabled)
            Divider()
            HStack {
                Button(action: openSettings) { Label("Settings", systemImage: "gearshape") }
                Spacer()
                if Variant.isTest { Button("Copy Test Results") { close(); store.copyResults() }.buttonStyle(.borderless) }
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.borderless)
            }
        }
        .padding(16)
        .frame(width: 310)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Three named strengths and a slider for anything in between.
struct StrengthControl: View {
    @ObservedObject var store: SettingsStore
    var pictureScale = 1.0

    var body: some View {
        VStack(spacing: 8) {
            StrengthChoices(store: store, pictureScale: pictureScale)
            HStack {
                Slider(value: $store.intensity, in: 0...1).labelsHidden().accessibilityLabel("Dimming strength")
                Text(store.intensity, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    .foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
            }
        }
    }
}

struct StrengthChoices: View {
    @ObservedObject var store: SettingsStore
    var pictureScale = 1.0

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Strength.allCases, id: \.self) { strength in
                PictureChoice(title: strength.rawValue, isSelected: strength.matches(store.settings)) { strength.apply(to: store) } picture: {
                    DesktopPicture(dimming: strength.preview, scale: pictureScale)
                }
            }
        }
    }
}

enum Strength: String, CaseIterable {
    case gentle = "Gentle", medium = "Medium", strong = "Strong"

    private var light: Double { switch self { case .gentle: 0.2; case .medium: 0.35; case .strong: 0.65 } }
    /// Dark windows need more to look equally dimmed.
    private var dark: Double { light + 0.15 }

    @MainActor func apply(to store: SettingsStore) {
        var s = store.settings
        s.lightIntensity = light
        s.darkIntensity = dark
        store.settings = s
    }
    func matches(_ s: FocusSettings) -> Bool { abs(s.lightIntensity - light) < 0.005 && abs(s.darkIntensity - dark) < 0.005 }

    var preview: Double { light + 0.05 }
}
