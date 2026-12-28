import AppKit
import FocuseeCore

/// The pair of click-through overlays on one display. See `Crossfade` for how they work together.
@MainActor
final class DisplayOverlay: NSObject {
    private var front = DisplayOverlay.makeWindow()
    private var back = DisplayOverlay.makeWindow()
    private var fade = Crossfade()
    private var anchor: UInt32?
    private var link: CADisplayLink?
    private var startTime = 0.0
    private var duration = 0.0
    private var screen: NSScreen

    var windowIDs: [UInt32] { [front, back].filter { $0.windowNumber > 0 }.map { UInt32($0.windowNumber) } }

    /// True if the overlay should be showing but macOS is keeping it off this Space, as it does in full screen.
    func isKeptOut(of stack: [WindowInfo]) -> Bool {
        anchor != nil && fade.target > 0 && !stack.contains { $0.id == UInt32(max(front.windowNumber, 0)) }
    }

    init(screen: NSScreen) {
        self.screen = screen
        super.init()
        move(to: screen)
    }

    func move(to screen: NSScreen) {
        self.screen = screen
        for w in [front, back] where w.frame != screen.frame { w.setFrame(screen.frame, display: true) }
    }

    func close() {
        stop()
        front.close()
        back.close()
    }

    private static func makeWindow() -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.backgroundColor = .black
        w.isOpaque = false
        w.alphaValue = 0
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.animationBehavior = .none
        w.isExcludedFromWindowsMenu = true
        w.setAccessibilityElement(false)
        // On every Space and Stage Manager stage, hidden in Mission Control. Kept out of full screen Spaces,
        // where macOS puts it in front of the app instead of behind it.
        w.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .transient, .ignoresCycle, .fullScreenNone]
        return w
    }

    /// `stack` is the current window order including overlays; `own` holds every overlay's window number.
    func apply(_ plan: DisplayPlan, stack: [WindowInfo], own: Set<UInt32>, display: CGRect, duration: Double) {
        var moved = false
        if let next = plan.anchor {
            if next != anchor, fade.total > 0 {
                fade.swap()
                Swift.swap(&front, &back)
                front.alphaValue = 0
                moved = true
            }
            if moved || Planner.needsReorder(stack: stack, anchor: next, overlay: UInt32(max(front.windowNumber, 0)),
                                             ignoring: own, display: display) {
                front.order(.below, relativeTo: Int(next))
                // Never darken the active window: if macOS put the overlay in front, clear it and try again
                // on the next refresh.
                if Planner.isCovering(stack: WindowServer.normalWindows(), anchor: next, overlay: UInt32(front.windowNumber)) {
                    hide()
                    return
                }
            }
            anchor = next
        }
        if moved || plan.intensity != fade.target { animate(to: plan.intensity, duration: duration) }
    }

    private func animate(to target: Double, duration: Double) {
        fade.begin(target: target)
        self.duration = duration
        startTime = CACurrentMediaTime()
        guard duration > 0 else { finish(); return }
        if link == nil {
            let link = screen.displayLink(target: self, selector: #selector(step))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func step() {
        let progress = (CACurrentMediaTime() - startTime) / duration
        if progress >= 1 { finish() } else { fade.update(progress: progress); show() }
    }

    private func finish() {
        stop()
        fade.update(progress: 1)
        show()
        back.orderOut(nil)
        if fade.total == 0 { front.orderOut(nil) }
    }

    private func show() {
        // Darker first, so a frame drawn in between is never too bright.
        front.alphaValue = fade.front
        back.alphaValue = fade.back
    }

    private func hide() {
        stop()
        fade = Crossfade()
        anchor = nil
        show()
        front.orderOut(nil)
        back.orderOut(nil)
    }

    private func stop() { link?.invalidate(); link = nil }
}
