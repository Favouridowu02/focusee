// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Focusee",
    platforms: [.macOS(.v14)],
    targets: [
        // Decides what gets dimmed. No AppKit, so it can be tested without a screen.
        .target(name: "FocuseeCore"),
        .executableTarget(name: "Focusee", dependencies: ["FocuseeCore"]),
        // Development only: test windows and a checker used by scripts/verify.sh.
        .executableTarget(name: "TestWindows"),
        .executableTarget(name: "Probe"),
        .testTarget(name: "FocuseeCoreTests", dependencies: ["FocuseeCore"]),
    ]
)
