// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClaudeDock",
    platforms: [.macOS(.v14)],
    targets: [
        // The sidebar app (menu-bar-less, lives on the left screen edge).
        .executableTarget(name: "ClaudeDock", path: "Sources/ClaudeDock"),
        // Tiny helper Claude Code runs on each hook event; appends one line to the event log.
        .executableTarget(name: "claude-dock-hook", path: "Sources/ClaudeDockHook"),
    ]
)
