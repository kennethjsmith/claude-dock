import AppKit

/// The sounds Claude Dock can play: macOS's alert sounds, plus any sound files you put in
/// ~/Library/Sounds (they show up in the menu by file name).
enum Sounds {
    static let systemFolder = URL(fileURLWithPath: "/System/Library/Sounds", isDirectory: true)
    static let userFolder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Sounds", isDirectory: true)
    static let fileTypes: Set<String> = ["aiff", "aif", "aifc", "wav", "caf", "mp3", "m4a"]

    @MainActor private static var playing: NSSound?

    /// Sound names (file names without the extension) in a folder, sorted.
    static func names(in folder: URL) -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let names = files.filter { fileTypes.contains($0.pathExtension.lowercased()) }
            .map { $0.deletingPathExtension().lastPathComponent }
        return Array(Set(names)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func file(named name: String, in folders: [URL] = [userFolder, systemFolder]) -> URL? {
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            if let f = files.first(where: {
                $0.deletingPathExtension().lastPathComponent == name && fileTypes.contains($0.pathExtension.lowercased())
            }) {
                return f
            }
        }
        return nil
    }

    /// Plays a sound by name; "" (Off) or a name that's gone plays nothing.
    @MainActor static func play(_ name: String) {
        guard !name.isEmpty else { return }
        let sound = file(named: name).flatMap { NSSound(contentsOf: $0, byReference: true) } ?? NSSound(named: name)
        playing?.stop()
        playing = sound
        sound?.play()
    }

    /// Opens ~/Library/Sounds in Finder (making it first if need be), for adding your own sounds.
    static func revealUserFolder() {
        try? FileManager.default.createDirectory(at: userFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(userFolder)
    }
}
