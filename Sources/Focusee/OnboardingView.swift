import SwiftUI

struct OnboardingView: View {
    @ObservedObject var store: SettingsStore
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("One window at a time").font(.title.bold())
                Text("Focusee is on. The window you’re using stays bright and everything behind it dims.")
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 10) {
                Label("Adjust it from the menu bar icon.", systemImage: "menubar.rectangle")
                Label("Turn it on or off with \(store.settings.shortcuts.toggle?.label ?? "a shortcut you choose").", systemImage: "keyboard")
                Label("Hold Fn to see everything for a moment.", systemImage: "hand.raised")
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    AccessibilityRow(store: store)
                    Text("Focusee uses this only to notice when the active window changes. It doesn’t read what you type or what’s in your windows, and nothing leaves your Mac.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .padding(6)
            }
            HStack {
                Spacer()
                Button(store.hasAccessibility ? "Done" : "Continue Without It", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 460)
    }
}
