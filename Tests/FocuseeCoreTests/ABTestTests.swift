import CoreGraphics
import Foundation
import Testing
@testable import FocuseeCore

@Suite struct StatusTests {
    private func status(_ r: Plan.Reason, paused: Date? = nil, other: String? = nil) -> Status {
        Status(reason: r, app: "Notes", pausedUntil: paused, otherDimmer: other)
    }
    @Test func explainsEachState() {
        #expect(status(.dimming).title == "Keeping Notes bright" && status(.dimming).isDimming)
        for r in [Plan.Reason.off, .lifted, .excluded, .desktop, .noWindow, .fullScreen] { #expect(!status(r).isDimming) }
        #expect(status(.off, paused: Date()).title == "Paused")
    }
    @Test func shortcutsAreSpelledOut() {
        #expect(Shortcuts().toggle?.spelledOut == "Control + Option + Command + F")
        #expect(Shortcuts().increase?.spelledOut == "Control + Option + Command + Up Arrow")
        #expect(Shortcut(keyCode: 96, modifiers: 0, label: "F5").spelledOut == "F5")
        #expect(Shortcut(keyCode: 49, modifiers: 0x0200 | 0x0100, label: "⇧⌘Space").spelledOut == "Shift + Command + Space")
    }
    @Test func fadeSpeedsRoundToTheNearestName() {
        #expect(FadeSpeed(duration: 0) == .instant && FadeSpeed(duration: 0.25) == .smooth && FadeSpeed(duration: 1.5) == .slow)
        for s in FadeSpeed.allCases { #expect(FadeSpeed(duration: s.duration) == s) }
    }
    @Test func mentionsAnotherDimmerOnlyWhenOn() {
        #expect(status(.dimming, other: "HazeOver").detail.contains("HazeOver"))
        #expect(!status(.off, other: "HazeOver").detail.contains("HazeOver"))
    }
    @Test func fullScreenHasItsOwnReason() {
        let d = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1000, height: 800))
        let side = DisplayInfo(id: 2, frame: CGRect(x: 1000, y: 0, width: 1000, height: 800))
        let w = WindowInfo(id: 1, pid: 1, frame: d.frame)
        func reason(_ displays: [DisplayInfo]) -> Plan.Reason {
            Planner.plan(Snapshot(windows: [w], displays: displays, frontmostPID: 1, frontmostBundleID: "a"), FocusSettings()).reason
        }
        #expect(reason([d]) == .fullScreen && reason([d, side]) == .dimming)
    }
}

@Suite struct UsageStatsTests {
    @Test func countsAndReports() throws {
        var s = UsageStats()
        #expect(s.shareOn == nil)
        for _ in 0..<3 { s.addMinute(on: true) }
        s.addMinute(on: false)
        s.record(.paused); s.record(.paused, on: Date(timeIntervalSinceNow: -86_400 * 2))
        #expect(s.shareOn == 0.75 && s.days.count == 2)
        let r = s.report(version: "B")
        #expect(r.contains("version B") && r.contains("75% of 4 minutes") && r.contains("Paused: 2") && r.contains("Turned dimming off: 0"))
        #expect(try JSONDecoder().decode(UsageStats.self, from: JSONEncoder().encode(s)) == s)
    }
}
