import Carbon.HIToolbox
import FocuseeCore
import SwiftUI

struct ShortcutRecorder: View {
    let name: String
    let shortcut: Shortcut?
    let onRecording: (Bool) -> Void
    let onChange: (Shortcut?) -> Void
    @State private var monitor: Any?

    var body: some View {
        Button { monitor == nil ? start() : stop() } label: {
            Text(monitor != nil ? "Press keys…" : shortcut?.label ?? "None").frame(minWidth: 90)
        }
        .accessibilityLabel(name)
        .accessibilityValue(shortcut?.label ?? "None")
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        onRecording(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event)
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        onRecording(false)
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        let code = Int(event.keyCode)
        if flags.isEmpty && code == kVK_Escape { stop(); return }
        if flags.isEmpty && (code == kVK_Delete || code == kVK_ForwardDelete) { onChange(nil); stop(); return }
        // A plain letter would be swallowed everywhere, so require a real modifier or a function key.
        guard !flags.isDisjoint(with: [.control, .option, .command]) || Self.functionKeys[code] != nil else { NSSound.beep(); return }
        onChange(Shortcut(keyCode: UInt32(code), modifiers: Self.carbon(flags), label: Self.label(event, flags)))
        stop()
    }

    private static func carbon(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var m = 0
        if flags.contains(.control) { m |= controlKey }
        if flags.contains(.option) { m |= optionKey }
        if flags.contains(.shift) { m |= shiftKey }
        if flags.contains(.command) { m |= cmdKey }
        return UInt32(m)
    }

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]
    private static let namedKeys: [Int: String] = [
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_Space: "Space", kVK_Return: "↩",
        kVK_Tab: "⇥", kVK_Escape: "⎋", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Home: "↖", kVK_End: "↘",
        kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_ANSI_KeypadEnter: "⌤",
    ]

    private static func label(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> String {
        let code = Int(event.keyCode)
        let key = namedKeys[code] ?? functionKeys[code] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "Key \(code)"
        return [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { flags.contains($0.0) }.map(\.1).joined() + key
    }
}
