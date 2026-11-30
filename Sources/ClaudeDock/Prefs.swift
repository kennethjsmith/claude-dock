import AppKit
import ServiceManagement

@MainActor
final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let defaults = UserDefaults.standard

    @Published var skinID: String { didSet { defaults.set(skinID, forKey: "skin") } }
    @Published var large: Bool { didSet { defaults.set(large, forKey: "large") } }
    @Published var peek: Bool { didSet { defaults.set(peek, forKey: "peek") } }

    private init() {
        skinID = defaults.string(forKey: "skin") ?? Skin.ampClassic.id
        large = defaults.bool(forKey: "large")
        peek = defaults.object(forKey: "peek") as? Bool ?? true
    }

    var skin: Skin { Skin.byID(skinID) }
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Claude Dock: login item change failed: \(error)")
        }
    }

    /// Turn "open at login" on the first time the installed app runs.
    static func enableOnFirstRun() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let key = "loginItemOffered"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        set(true)
    }
}
