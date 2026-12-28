import AppKit
import FocuseeCore

/// The menu bar item: a menu in version A, a panel in version B.
@MainActor
protocol StatusControl: AnyObject { func updateIcon() }

@MainActor
final class StatusMenu: NSObject, NSMenuDelegate, StatusControl {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let store: SettingsStore
    private let openSettings: () -> Void
    private let toggleItem = NSMenuItem()
    private let excludeItem = NSMenuItem()
    private let slider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let valueLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "")
    private var frontApp: (id: String, name: String)?

    init(store: SettingsStore, openSettings: @escaping () -> Void) {
        self.store = store
        self.openSettings = openSettings
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        for (menuItem, action) in [(toggleItem, #selector(toggle)), (excludeItem, #selector(toggleExcluded))] {
            menuItem.target = self
            menuItem.action = action
        }
        let sliderItem = NSMenuItem()
        sliderItem.view = makeSliderView()
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.items = [toggleItem, sliderItem, .separator(), excludeItem, .separator(), settings,
                      NSMenuItem(title: "Quit Focusee", action: #selector(NSApplication.terminate), keyEquivalent: "q")]
        if Variant.isTest {
            let results = NSMenuItem(title: "Copy Test Results", action: #selector(copyResults), keyEquivalent: "")
            results.target = self
            menu.insertItem(results, at: menu.items.count - 1)
        }
        item.menu = menu
        updateIcon()
    }

    func updateIcon() {
        let on = store.settings.isEnabled
        item.button?.image = Self.icon(on: on)
        item.button?.setAccessibilityLabel(on ? "Focusee, dimming on" : "Focusee, dimming off")
    }

    func menuWillOpen(_ menu: NSMenu) { store.count(.controlsOpened) }
    @objc private func copyResults() { store.copyResults() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        toggleItem.title = store.settings.isEnabled ? "Turn Dimming Off" : "Turn Dimming On"
        toggleItem.toolTip = store.settings.shortcuts.toggle?.label
        titleLabel.stringValue = store.isDark ? "Dimming in Dark Mode" : "Dimming in Light Mode"
        slider.doubleValue = store.intensity
        slider.isEnabled = store.settings.isEnabled
        updateValue()

        let app = NSWorkspace.shared.frontmostApplication
        frontApp = app?.bundleIdentifier.map { ($0, app?.localizedName ?? $0) }
        excludeItem.isHidden = frontApp == nil || frontApp?.id == Bundle.main.bundleIdentifier
        excludeItem.title = "Don’t Dim While Using \(frontApp?.name ?? "")"
        excludeItem.state = frontApp.map { store.isExcluded($0.id) } == true ? .on : .off
    }

    private func makeSliderView() -> NSView {
        slider.target = self
        slider.action = #selector(slid)
        slider.isContinuous = true
        slider.setAccessibilityLabel("Dimming intensity")
        for label in [titleLabel, valueLabel] {
            label.font = .menuFont(ofSize: NSFont.smallSystemFontSize)
            label.textColor = .secondaryLabelColor
        }
        valueLabel.alignment = .right
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 48))
        titleLabel.frame = NSRect(x: 14, y: 28, width: 160, height: 16)
        valueLabel.frame = NSRect(x: 176, y: 28, width: 50, height: 16)
        slider.frame = NSRect(x: 14, y: 4, width: 212, height: 22)
        [titleLabel, valueLabel, slider].forEach(view.addSubview)
        return view
    }

    private func updateValue() { valueLabel.stringValue = slider.doubleValue.formatted(.percent.precision(.fractionLength(0))) }

    @objc private func slid() { store.intensity = slider.doubleValue; updateValue() }
    @objc private func toggle() { store.settings.isEnabled.toggle() }
    @objc private func showSettings() { openSettings() }
    @objc private func toggleExcluded() {
        if let app = frontApp { store.setExcluded(!store.isExcluded(app.id), bundleID: app.id, name: app.name) }
    }

    /// A bright window in front of a shaded one; both are outlines when off.
    static func icon(on: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let back = NSBezierPath(roundedRect: NSRect(x: 6.5, y: 6.5, width: 10, height: 8), xRadius: 2, yRadius: 2)
            let front = NSRect(x: 1.5, y: 3.5, width: 10, height: 8)
            back.lineWidth = 1.2
            on ? back.fill() : back.stroke()
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(roundedRect: front.insetBy(dx: -1.4, dy: -1.4), xRadius: 3, yRadius: 3).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            let path = NSBezierPath(roundedRect: front, xRadius: 2, yRadius: 2)
            path.lineWidth = 1.2
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
