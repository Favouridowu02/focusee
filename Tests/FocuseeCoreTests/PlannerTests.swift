import CoreGraphics
import Foundation
import Testing
@testable import FocuseeCore

private let main = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1500, height: 1000))
private let side = DisplayInfo(id: 2, frame: CGRect(x: 1500, y: 0, width: 1000, height: 1000))

private func win(_ id: UInt32, pid: Int32, x: CGFloat = 100, y: CGFloat = 100, w: CGFloat = 600, h: CGFloat = 400) -> WindowInfo {
    WindowInfo(id: id, pid: pid, frame: CGRect(x: x, y: y, width: w, height: h))
}
private func snap(_ windows: [WindowInfo], front: Int32?, bundle: String = "app", displays: [DisplayInfo] = [main],
                  dark: Bool = false, lifted: Bool = false) -> Snapshot {
    Snapshot(windows: windows, displays: displays, frontmostPID: front, frontmostBundleID: bundle, isDark: dark, isLifted: lifted)
}
private func settings(_ change: (inout FocusSettings) -> Void = { _ in }) -> FocusSettings {
    var s = FocusSettings(); s.lightIntensity = 0.3; s.darkIntensity = 0.6; change(&s); return s
}

@Suite struct PlannerTests {
    @Test func dimsBeneathFrontWindowOfActiveApp() {
        let p = Planner.plan(snap([win(1, pid: 10), win(2, pid: 10), win(3, pid: 20)], front: 10), settings())
        #expect(p.displays == [1: DisplayPlan(anchor: 1, intensity: 0.3)])
        #expect(p.reason == .dimming && p.isSettled)
    }
    @Test func usesDarkIntensity() {
        #expect(Planner.plan(snap([win(1, pid: 10)], front: 10, dark: true), settings()).displays[1]?.intensity == 0.6)
    }
    @Test func clearWhenOffLiftedOrExcluded() {
        let w = [win(1, pid: 10)]
        let excluded = settings { $0.excludedApps = [ExcludedApp(bundleID: "app", name: "App")] }
        let off = Planner.plan(snap(w, front: 10), settings { $0.isEnabled = false })
        let lifted = Planner.plan(snap(w, front: 10, lifted: true), settings())
        let ex = Planner.plan(snap(w, front: 10), excluded)
        #expect([off.reason, lifted.reason, ex.reason] == [.off, .lifted, .excluded])
        for p in [off, lifted, ex] { #expect(p.displays == [1: .clear] && p.isSettled) }
        #expect(Planner.plan(snap(w, front: 10, bundle: "other"), excluded).reason == .dimming)
    }
    @Test func desktopIsNotDimmed() {
        let none = Planner.plan(snap([win(1, pid: 10)], front: 5, bundle: "com.apple.finder"), settings())
        let behind = Planner.plan(snap([win(1, pid: 10), win(2, pid: 5)], front: 5, bundle: "com.apple.finder"), settings())
        #expect(none.reason == .desktop && behind.reason == .desktop)
        #expect(none.displays == [1: .clear] && behind.displays == [1: .clear])
        #expect(Planner.plan(snap([win(2, pid: 5), win(1, pid: 10)], front: 5, bundle: "com.apple.finder"), settings()).reason == .dimming)
    }
    @Test func unfinishedSwitchIsUnsettled() {
        let noWindow = Planner.plan(snap([win(1, pid: 10)], front: 20), settings())
        #expect(noWindow.reason == .noWindow && !noWindow.isSettled)
        #expect(!Planner.plan(snap([win(1, pid: 10), win(2, pid: 20)], front: 20), settings()).isSettled)
    }
    @Test func smallHelperWindowsAreIgnored() {
        let p = Planner.plan(snap([win(9, pid: 10, w: 300, h: 24), win(1, pid: 10)], front: 10), settings())
        #expect(p.displays[1]?.anchor == 1 && p.isSettled)
    }
    @Test func sheetKeepsItsParentBright() {
        let parent = win(1, pid: 10, x: 100, w: 800, h: 600)
        #expect(Planner.plan(snap([win(2, pid: 10, x: 300, w: 400, h: 200), parent], front: 10), settings()).displays[1]?.anchor == 1)
        // Off centre, or from another app: just an overlapping window.
        #expect(Planner.plan(snap([win(2, pid: 10, x: 150, w: 400, h: 200), parent], front: 10), settings()).displays[1]?.anchor == 2)
        #expect(Planner.plan(snap([win(2, pid: 20, x: 300, w: 400, h: 200), parent], front: 20), settings()).displays[1]?.anchor == 2)
    }
    @Test func fullScreenWindowNeedsNoDimming() {
        let full = WindowInfo(id: 1, pid: 10, frame: main.frame)
        let p = Planner.plan(snap([full], front: 10, displays: [main, side]), settings())
        #expect(p.displays == [1: .clear, 2: DisplayPlan(anchor: 1, intensity: 0.3)])
    }
    @Test func fullScreenBelowTheNotchNeedsNoDimming() {
        // Frames measured on a 14-inch MacBook Pro.
        let notched = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), topInset: 34)
        let full = win(1, pid: 10, x: 0, y: 33, w: 1512, h: 949), half = win(1, pid: 10, x: 0, y: 33, w: 754, h: 949)
        #expect(Planner.plan(snap([full], front: 10, displays: [notched]), settings()).displays[1] == .clear)
        #expect(Planner.plan(snap([half], front: 10, displays: [notched]), settings()).displays[1]?.intensity == 0.3)
    }
    @Test func fullScreenSplitIntoSeveralWindowsNeedsNoDimming() {
        // Chrome in full screen: tab strip, toolbar, a container for both, and the page.
        let notched = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), topInset: 34)
        let chrome = [win(107, pid: 10, x: 0, y: 33, w: 1512, h: 41), win(106, pid: 10, x: 0, y: 74, w: 1512, h: 81),
                      win(110, pid: 10, x: 0, y: 33, w: 1512, h: 158), win(105, pid: 10, x: 0, y: 155, w: 1512, h: 827)]
        #expect(Planner.plan(snap(chrome, front: 10, displays: [notched]), settings()).displays[1] == .clear)
        // Without the page there is something left to dim.
        #expect(Planner.plan(snap(Array(chrome.dropLast()), front: 10, displays: [notched]), settings()).displays[1] != .clear)
    }
    @Test func overlayInFrontOfItsWindowIsNoticed() {
        let a = win(1, pid: 10), o = win(50, pid: 99)
        #expect(Planner.isCovering(stack: [o, a], anchor: 1, overlay: 50))
        #expect(Planner.isCovering(stack: [o], anchor: 1, overlay: 50))
        #expect(!Planner.isCovering(stack: [a, o], anchor: 1, overlay: 50))
        #expect(!Planner.isCovering(stack: [a], anchor: 1, overlay: 50))
    }
    @Test func activeWindowModeDimsOtherDisplaysFully() {
        let p = Planner.plan(snap([win(1, pid: 10), win(2, pid: 20, x: 1600)], front: 10, displays: [main, side]), settings())
        #expect(p.displays[1]?.anchor == 1 && p.displays[2]?.anchor == 1)
    }
    @Test func perDisplayModeKeepsEachFrontWindow() {
        let s = settings { $0.displayMode = .perDisplay }
        let w = [win(1, pid: 10), win(2, pid: 20, x: 1600), win(3, pid: 30, x: 1700)]
        let p = Planner.plan(snap(w, front: 10, displays: [main, side]), s)
        #expect(p.displays[1]?.anchor == 1 && p.displays[2]?.anchor == 2)
        #expect(Planner.plan(snap([win(1, pid: 10)], front: 10, displays: [main, side]), s).displays[2] == .clear)
    }
    @Test func spanningWindowBelongsToLargerShare() {
        #expect(Planner.display(of: win(1, pid: 1, x: 1400, w: 600), in: [main, side]) == 2)
        #expect(Planner.display(of: win(1, pid: 1, x: 5000), in: [main, side]) == nil)
    }
    @Test func reorderOnlyWhenStackIsWrong() {
        func check(_ ids: [WindowInfo]) -> Bool {
            Planner.needsReorder(stack: ids, anchor: 1, overlay: 50, ignoring: [50, 51], display: main.frame)
        }
        let a = win(1, pid: 10), o = win(50, pid: 99), other = win(51, pid: 99), b = win(2, pid: 20)
        #expect(!check([a, o, b]))
        #expect(!check([a, other, o, b]))
        #expect(check([a, b, o]))
        #expect(check([o, a, b]))
        #expect(check([a, b]))
        #expect(!check([a, win(3, pid: 20, x: 1600), o]))
        #expect(!check([b, o]))
    }
}

@Suite struct CrossfadeTests {
    @Test func backgroundStaysSteadyDuringSwitch() {
        var f = Crossfade()
        f.begin(target: 0.5); f.update(progress: 1)
        f.swap(); f.begin(target: 0.5)
        for i in 0...20 { f.update(progress: Double(i) / 20); #expect(abs(f.total - 0.5) < 1e-9) }
        #expect(f.front == 0.5 && f.back == 0)
    }
    @Test func rapidSwitchesNeverFlash() {
        var f = Crossfade()
        f.begin(target: 0.7); f.update(progress: 1)
        for _ in 0..<50 { f.swap(); f.begin(target: 0.7); f.update(progress: 0.3); #expect(abs(f.total - 0.7) < 1e-9) }
    }
    @Test func opaqueAndClearAreSafe() {
        var f = Crossfade()
        f.begin(target: 1); f.update(progress: 0.5); f.update(progress: 1)
        #expect(f.total == 1)
        f.swap(); f.begin(target: 0); f.update(progress: 0.5)
        #expect(f.front == 0 && abs(f.back - 0.5) < 1e-9)
        f.update(progress: 1); #expect(f.total == 0)
    }
}

@Suite struct SettingsTests {
    @Test func missingKeysUseDefaultsAndValuesAreClamped() throws {
        let s = try JSONDecoder().decode(FocusSettings.self, from: Data(#"{"lightIntensity": 7, "fadeDuration": -1}"#.utf8))
        #expect(s.lightIntensity == 1 && s.fadeDuration == 0 && s.darkIntensity == FocusSettings().darkIntensity)
        #expect(s.shortcuts == Shortcuts())
    }
    @Test func clearedShortcutStaysCleared() throws {
        var s = FocusSettings(); s.shortcuts.toggle = nil
        #expect(try JSONDecoder().decode(FocusSettings.self, from: JSONEncoder().encode(s)) == s)
    }
    @Test func reusingKeysClearsTheOldAction() {
        var s = Shortcuts(); s.assign(s.toggle, to: .increase)
        #expect(s.toggle == nil && s.increase?.keyCode == 3)
    }
    @Test func steppingLandsOnTensAndStops() {
        var s = FocusSettings(); s.lightIntensity = 0.35
        s.stepIntensity(up: true, dark: false); #expect(abs(s.lightIntensity - 0.4) < 1e-9)
        s.stepIntensity(up: true, dark: false); #expect(abs(s.lightIntensity - 0.5) < 1e-9)
        for _ in 0..<9 { s.stepIntensity(up: true, dark: false) }
        #expect(s.lightIntensity == 1)
        for _ in 0..<15 { s.stepIntensity(up: false, dark: false) }
        #expect(s.lightIntensity == 0)
    }
}
