import SwiftUI

/// Version B's welcome: pick a strength while watching it on the real screen, then a few things to know.
struct WelcomeView: View {
    @ObservedObject var store: SettingsStore
    @State var step = 1
    let done: () -> Void

    init(store: SettingsStore, step: Int = 1, done: @escaping () -> Void) {
        self.store = store
        self.done = done
        _step = State(initialValue: step)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if step == 1 { strength } else { tips }
            HStack {
                Text("Step \(step) of 2").font(.callout).foregroundStyle(.secondary)
                Spacer()
                if step == 2 { Button("Back") { step = 1 } }
                Button(step == 1 ? "Continue" : "Show Me the Icon") { step == 1 ? step = 2 : done() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.large)
        .padding(26)
        .frame(width: 480, height: 440, alignment: .top)
    }

    @ViewBuilder private var strength: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How dark should everything else get?").font(.title.bold())
            Text(store.reason == .fullScreen
                 ? "You’re in full screen, where there’s nothing to dim. Leave full screen to see each choice on your own windows."
                 : "The window you’re using stays bright. Look behind this one as you try each choice.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        StrengthControl(store: store, pictureScale: 2)
        Spacer(minLength: 0)
    }

    @ViewBuilder private var tips: some View {
        Text("Three things to know").font(.title.bold())
        VStack(alignment: .leading, spacing: 12) {
            tip(Image(nsImage: StatusMenu.icon(on: true)), "Focusee lives at the top of your screen", "Click this icon to adjust, pause or stop dimming.")
            if let shortcut = store.settings.shortcuts.toggle {
                tip(Image(systemName: "keyboard"), "Turn it on or off from the keyboard", "Press \(shortcut.spelledOut).")
            }
            tip(Image(systemName: "eye"), "Hold Fn to see everything", "Let go to dim again. Useful when you drag between windows.")
        }
        Toggle("Open Focusee when I log in to my Mac", isOn: Binding(get: { store.launchesAtLogin }, set: store.setLaunchesAtLogin))
        FasterSwitchingRow(store: store)
        Spacer(minLength: 0)
    }

    private func tip(_ image: Image, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            image.renderingMode(.template).frame(width: 24, height: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
