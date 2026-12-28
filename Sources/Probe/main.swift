// Checks a running Focusee from the outside, using the window server's own window order and opacity.
// Usage: Probe main|excluded <TestA.app> <TestB.app>. Set ONLY to part of a group name to run just that.
// Expects Focusee to run at 50% with a 0.25 s fade.
import Cocoa

let target = 0.5
struct Win { let id: Int, pid: pid_t, owner: String, alpha: Double, size: CGSize }
func windows() -> [Win] {
    let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as! [[String: Any]]
    return l.filter { $0["kCGWindowLayer"] as? Int == 0 && $0["kCGWindowOwnerName"] as? String != "HazeOver" && $0["kCGWindowOwnerPID"] as? pid_t != ignored }.map {
        Win(id: $0["kCGWindowNumber"] as! Int, pid: $0["kCGWindowOwnerPID"] as! pid_t, owner: $0["kCGWindowOwnerName"] as? String ?? "?",
            alpha: $0["kCGWindowAlpha"] as? Double ?? 1, size: CGRect(dictionaryRepresentation: $0["kCGWindowBounds"] as! NSDictionary)!.size)
    }
}
func pid(_ bundle: String) -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?.processIdentifier }
func spin(_ s: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: s)) }

_ = NSApplication.shared
let args = CommandLine.arguments
/// FOCUS_ID checks a differently named copy, ignoring a regular one that is also running.
let focusID = ProcessInfo.processInfo.environment["FOCUS_ID"] ?? "com.indiehacked.focusee"
let ignored = focusID == "com.indiehacked.focusee" ? nil : pid("com.indiehacked.focusee")
guard let focus = pid(focusID) else { print("Focusee is not running"); exit(2) }
let urls = [URL(fileURLWithPath: args[2]), URL(fileURLWithPath: args[3])]
let ids = urls.map { Bundle(url: $0)!.bundleIdentifier! }
let original = NSWorkspace.shared.frontmostApplication?.bundleURL
var failures = 0, interruptions = 0

func open(_ url: URL) {
    let c = NSWorkspace.OpenConfiguration(); c.activates = true
    NSWorkspace.shared.openApplication(at: url, configuration: c) { _, _ in }
}
func send(_ app: Int, _ command: String) {
    DistributedNotificationCenter.default().postNotificationName(.init("focus.test.\(ids[app])"), object: command, userInfo: nil, deliverImmediately: true)
}
var lines: [String] = []
func result(_ name: String, _ ok: Bool, _ detail: String = "") {
    if !ok { failures += 1 }
    lines.append("\(ok ? "PASS" : "FAIL") \(name) \(detail)")
}
func secondsSinceInput() -> Double { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }
/// Runs related checks while nobody is using the Mac; starts over if someone does. Gives up after two tries.
func group(_ name: String, _ body: () -> Void) {
    if let only = ProcessInfo.processInfo.environment["ONLY"], !name.contains(only) { return }
    for _ in 0..<2 {
        guard waitForQuiet() else { break }
        let start = CACurrentMediaTime(), before = failures
        lines = []
        for i in 0..<2 { send(i, "reset"); open(urls[i]); spin(0.6) }
        body()
        if CGDisplayIsAsleep(CGMainDisplayID()) == 0 && secondsSinceInput() > CACurrentMediaTime() - start { lines.forEach { print($0) }; return }
        failures = before
    }
    interruptions += 1
    print("UNTESTED \(name): the Mac was in use or its display was off")
}
/// Combined darkness of our overlays.
func darkness(_ ws: [Win]) -> Double { 1 - ws.filter { $0.pid == focus }.reduce(1) { $0 * (1 - $1.alpha) } }
/// The first `bright` windows belong to `app`, and a fully faded in overlay comes right after them.
func isDimmed(_ app: pid_t, bright: Int = 1) -> Bool {
    let ws = windows()
    guard ws.count > bright, ws.prefix(bright).allSatisfy({ $0.pid == app }) else { return false }
    return ws[bright].pid == focus && abs(ws[bright].alpha - target) < 0.01 && abs(darkness(ws) - target) < 0.01
}
@discardableResult
func wait(_ limit: Double, _ condition: () -> Bool) -> Double? {
    let start = CACurrentMediaTime()
    while CACurrentMediaTime() - start < limit {
        if condition() { return (CACurrentMediaTime() - start) * 1000 }
        spin(0.003)
    }
    return nil
}
func ms(_ v: Double?) -> String { v.map { String(format: "%.0f ms", $0) } ?? "timed out" }

/// Waits up to a minute in total for nobody to be using the Mac, so checks don't take focus from them.
var patience = 60.0
func waitForQuiet() -> Bool {
    while secondsSinceInput() < 4 || CGDisplayIsAsleep(CGMainDisplayID()) != 0 {
        if patience <= 0 { return false }
        spin(0.25); patience -= 0.25
    }
    return true
}
guard waitForQuiet() else { print("UNTESTED everything: the Mac was in use or its display was off"); exit(3) }
for u in urls { open(u); wait(10) { pid(Bundle(url: u)!.bundleIdentifier!) != nil }; spin(1) }
let pids = ids.map { pid($0)! }

if args[1] == "excluded" {
  group("excluded apps") {
    open(urls[0]); result("excluded app is not dimmed", wait(1.5) { windows().first?.pid == pids[0] && darkness(windows()) == 0 } != nil)
    open(urls[1]); result("dimming returns for other apps", wait(1.5) { isDimmed(pids[1]) } != nil)
  }
} else {
  group("switching") {
    // Time until the new overlay is under the new window, whatever its opacity.
    func placed(_ app: pid_t, not old: Int?) -> Bool {
        let ws = windows(); return ws.count > 1 && ws[0].pid == app && ws[0].id != old && ws[1].pid == focus
    }
    for (name, step) in [("app switch", { (i: Int) in open(urls[i % 2]) }), ("same-app switch", { _ in send(1, "swap") })] {
        var times: [Double?] = [], faded = 0
        for i in 0..<8 {
            let old = windows().first?.id
            step(i)
            let app = name == "app switch" ? pids[i % 2] : pids[1]
            // Skip the wait for the app itself: start timing when its window is in front.
            wait(1) { let w = windows().first; return w?.pid == app && w?.id != old }
            times.append(wait(1) { placed(app, not: old) })
            if wait(1, { isDimmed(app) }) != nil { faded += 1 }
        }
        let ok = times.compactMap { $0 }.sorted()
        result(name, ok.count == 8 && faded == 8, ok.isEmpty ? "" : "median \(ms(ok[ok.count / 2])), worst \(ms(ok.last))")
    }

  }
  group("rapid switching") {
    // Rapid switching: sample as fast as possible and look for flashes.
    var lowest = 1.0, highest = 0.0, samples = 0
    for i in 0..<36 {
        i % 3 == 2 ? send(i / 3 % 2, "swap") : open(urls[i % 2])
        let until = CACurrentMediaTime() + [0.05, 0.09, 0.16][i % 3]
        while CACurrentMediaTime() < until {
            let d = darkness(windows()); lowest = min(lowest, d); highest = max(highest, d); samples += 1
            spin(0.001)
        }
    }
    result("rapid switching has no flicker", lowest > target - 0.03 && highest < target + 0.03,
           String(format: "background darkness %.3f to %.3f, wanted %.2f, %d samples", lowest, highest, target, samples))
    open(urls[0])
    result("correct after rapid switching", wait(1.5) { isDimmed(pids[0]) } != nil)

  }
  group("window changes") {
    open(urls[0]); wait(1.5) { isDimmed(pids[0]) }
    send(0, "sheet"); result("sheet keeps its parent bright", wait(2) { isDimmed(pids[0], bright: 2) } != nil)
    send(0, "endSheet"); result("sheet closed", wait(2) { isDimmed(pids[0]) } != nil)

    let front = windows().first?.id
    send(0, "minimize"); result("minimised: next window is bright", wait(3) { windows().first?.id != front && isDimmed(pids[0]) } != nil)
    send(0, "restore"); result("restored", wait(3) { windows().first?.id == front && isDimmed(pids[0]) } != nil)

    send(0, "closeAll"); result("no windows left: dimming clears", wait(2) { darkness(windows()) == 0 } != nil)
    send(0, "openAll"); result("windows reopened", wait(2) { isDimmed(pids[0]) } != nil)

  }
  group("full screen") {
    open(urls[0]); wait(1.5) { isDimmed(pids[0]) }
    let screen = NSScreen.main!.frame.size
    send(0, "fullScreen")
    let entered = wait(4) { windows().contains { $0.pid == pids[0] && $0.size.width == screen.width && $0.size.height > screen.height - 60 } }; spin(0.8)
    result("full screen is not dimmed", entered != nil && darkness(windows()) == 0)
    func inFullScreen() -> Bool { windows().contains { $0.pid == pids[0] && $0.size.width == screen.width } }
    func covering() -> Bool { // any visible overlay in front of the full screen window
        guard inFullScreen() else { return false }
        for w in windows() { if w.pid == focus && w.alpha > 0 && w.size.width > 10 { return true }; if w.pid == pids[0] { return false } }
        return false
    }
    send(0, "toolbar"); spin(0.8)
    result("full screen in several windows is not dimmed", windows().filter { $0.pid == pids[0] }.count > 1 && darkness(windows()) == 0)
    send(0, "removeToolbar"); spin(0.3)
    open(urls[1]); spin(1.8)
    let left = !inFullScreen()
    open(urls[0])
    var covered = 0, looks = 0
    let until = CACurrentMediaTime() + 2.5
    while CACurrentMediaTime() < until { looks += 1; if covering() { covered += 1 }; spin(0.01) }
    result("never covers a full screen app when returning to it", left && inFullScreen() && covered == 0, "left and returned: \(left && inFullScreen()), \(covered) of \(looks) samples")
    send(0, "fullScreen"); spin(1)
    result("dimming returns after full screen", wait(3) { isDimmed(pids[0]) } != nil)

  }
  group("Mission Control, desktop and clicks") {
    let missionControl = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
    open(missionControl); spin(1.2)
    let shown = windows().filter { $0.pid == focus && $0.alpha > 0 && $0.size.width > 10 }.count // shrunk to a point when hidden
    result("overlay hidden in Mission Control", shown == 0, "\(shown) visible")
    open(missionControl); spin(1); open(urls[0])
    result("dimming returns after Mission Control", wait(2) { isDimmed(pids[0]) } != nil)

    // Focusee must still pick the desktop up when Finder has no windows in front.
    open(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")); spin(0.8)
    let finder = pid("com.apple.finder")!
    if windows().contains(where: { $0.pid == finder && $0.size.width >= 100 }) { lines.append("SKIP desktop: Finder has windows open") }
    else { result("desktop is not dimmed", wait(1) { darkness(windows()) == 0 } != nil) }
    open(urls[1]); spin(0.8)

    let hit = NSWindow.windowNumber(at: NSPoint(x: 1000, y: 700), belowWindowWithWindowNumber: 0)
    result("clicks pass through", hit != 0 && windows().first { $0.id == hit }?.pid != focus)
  }
}
if let original { open(original); spin(0.4) }
exit(failures > 0 ? 1 : interruptions > 0 ? 3 : 0)
