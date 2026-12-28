// Test fixture: an app with two overlapping windows, controlled by distributed notifications.
import Cocoa

final class Fixture: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []
    var current = 1
    let name = Bundle.main.bundleIdentifier ?? "test"
    lazy var toolbar: NSWindow = {
        let t = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        t.isReleasedWhenClosed = false
        t.collectionBehavior = .fullScreenAuxiliary
        return t
    }()
    lazy var sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 260, height: 140), styleMask: .titled, backing: .buffered, defer: false)

    func applicationDidFinishLaunching(_ n: Notification) {
        let offset: CGFloat = name.hasSuffix("B") ? 160 : 0
        for i in 0..<2 {
            let w = NSWindow(contentRect: NSRect(x: 250 + offset + CGFloat(i) * 80, y: 250 + CGFloat(i) * 60, width: 420, height: 300),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.collectionBehavior = .fullScreenPrimary
            w.title = "\(name) \(i + 1)"
            w.makeKeyAndOrderFront(nil)
            windows.append(w)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(command),
            name: .init("focus.test.\(name)"), object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc func command(_ n: Notification) {
        let w = windows[current]
        switch n.object as? String {
        case "swap": current = 1 - current; windows[current].makeKeyAndOrderFront(nil)
        case "sheet": w.beginSheet(sheet)
        case "endSheet": w.endSheet(sheet); sheet.orderOut(nil)
        case "minimize": w.miniaturize(nil)
        case "restore": w.deminiaturize(nil); w.makeKeyAndOrderFront(nil)
        case "fullScreen":
            // Leave nothing on the desktop, so switching back to the app returns to its full screen Space.
            if w.styleMask.contains(.fullScreen) { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.windows[1 - self.current].orderBack(nil) } }
            else { windows[1 - current].orderOut(nil) }
            w.toggleFullScreen(nil)
        case "toolbar": // like Chrome, put part of a full screen window in a window of its own
            let f = w.frame
            toolbar.setFrame(NSRect(x: f.minX, y: f.maxY - 80, width: f.width, height: 80), display: true)
            w.addChildWindow(toolbar, ordered: .above)
        case "removeToolbar": w.removeChildWindow(toolbar); toolbar.orderOut(nil)
        case "closeAll": windows.forEach { $0.close() }
        case "reset":
            if let s = w.attachedSheet { w.endSheet(s); s.orderOut(nil) }
            for w in windows {
                if w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil) }
                if w.isMiniaturized { w.deminiaturize(nil) }
                w.orderFront(nil)
            }
            windows[current].makeKeyAndOrderFront(nil)
        case "openAll": windows.forEach { $0.makeKeyAndOrderFront(nil) }
        default: break
        }
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let d = Fixture()
app.delegate = d
app.run()
