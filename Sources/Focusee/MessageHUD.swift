import AppKit
import SwiftUI

/// Version B's brief on-screen confirmation, so dimming never changes without the user knowing why.
@MainActor
final class MessageHUD {
    private lazy var window: NSPanel = {
        let w = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        w.level = .statusBar
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        return w
    }()
    private var hide: DispatchWorkItem?

    func show(_ text: String, level: Double?) {
        let view = NSHostingView(rootView: MessageView(text: text, level: level))
        let size = view.fittingSize
        window.contentView = view
        let screen = NSScreen.main?.visibleFrame ?? .zero
        window.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.minY + 80, width: size.width, height: size.height), display: true)
        window.alphaValue = 1
        window.orderFrontRegardless()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])

        hide?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; self.window.animator().alphaValue = 0 }) {
                MainActor.assumeIsolated { if self.window.alphaValue == 0 { self.window.orderOut(nil) } }
            }
        }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }
}

struct MessageView: View {
    let text: String
    let level: Double?

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 9) {
                Image(nsImage: StatusMenu.icon(on: level != nil))
                Text(text).font(.title3.weight(.semibold)).monospacedDigit()
            }
            if let level {
                Capsule().fill(.white.opacity(0.25)).frame(width: 150, height: 5)
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 150 * level, height: 5) }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22).padding(.vertical, 15)
        .background(RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.82)))
        .fixedSize()
    }
}
