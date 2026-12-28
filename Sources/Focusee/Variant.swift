import AppKit

/// Interfaces for the A/B test. B, with the control panel, on-screen messages and guided welcome, is the one
/// normal builds use. A is the original from version 1.0.
enum Variant: String {
    case a = "A", b = "B"

    /// Set by scripts/ab.sh. Missing in a normal build, which counts nothing.
    private static let tested = (Bundle.main.object(forInfoDictionaryKey: "FocusVariant") as? String).flatMap(Variant.init)
    static let current = LaunchOptions.value("--variant").flatMap(Variant.init) ?? tested ?? .b
    static let isTest = tested != nil

    /// Opening one version closes the others, so two copies never dim the screen at once.
    @MainActor static func quitOtherCopies() {
        let mine = Bundle.main.bundleIdentifier
        for id in ["com.indiehacked.focusee", "com.indiehacked.focusee.a", "com.indiehacked.focusee.b"] where id != mine {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.terminate() }
        }
    }
}
