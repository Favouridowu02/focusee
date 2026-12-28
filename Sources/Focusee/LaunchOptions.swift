import Foundation

/// Development options.
///   --test-settings JSON   use these settings, save nothing, skip onboarding
///   --assume-input         behave as if someone is typing, for checks that switch windows from code
///   --variant A|B          interface to use
///   --exercise             version B: open and close the panel, then toggle dimming off and on
///   --render-ui DIR        write PNGs of the windows to DIR and quit
enum LaunchOptions {
    static func value(_ name: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    static let testSettings = value("--test-settings")
    static let assumesInput = CommandLine.arguments.contains("--assume-input")
    static let exercises = CommandLine.arguments.contains("--exercise")
    static let renderDirectory = value("--render-ui")
}
