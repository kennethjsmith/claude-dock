// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClaudeDock",
    platforms: [.macOS(.v14)],
    targets: [
        // Finds running claude processes and the terminals they're on. Shared by the app and the hook.
        .target(name: "ClaudeProcess", path: "Sources/ClaudeProcess"),
        // The sidebar app (menu-bar-less, lives on the left screen edge).
        .executableTarget(name: "ClaudeDock", dependencies: ["ClaudeProcess"], path: "Sources/ClaudeDock"),
        // Tiny helper Claude Code runs on each hook event; appends one line to the event log.
        .executableTarget(name: "claude-dock-hook", dependencies: ["ClaudeProcess"], path: "Sources/ClaudeDockHook"),
        // Swift Testing. Run with scripts/tests.sh (plain `swift test` needs Xcode for the macros).
        .testTarget(name: "ClaudeDockTests", dependencies: ["ClaudeDock", "claude-dock-hook", "ClaudeProcess"],
                    path: "Tests/ClaudeDockTests"),
    ]
)
