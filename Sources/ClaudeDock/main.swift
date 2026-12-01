import AppKit
import ServiceManagement

let arguments = CommandLine.arguments

if let i = arguments.firstIndex(of: "--snapshot"), i + 1 < arguments.count {
    MainActor.assumeIsolated { DevModes.snapshot(dir: arguments[i + 1], large: arguments.contains("--large")) }
    exit(0)
}
if let i = arguments.firstIndex(of: "--focus"), i + 1 < arguments.count {
    TerminalBridge().focus(tty: arguments[i + 1])
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    exit(0)
}
if arguments.contains("--swipe-test") {
    MainActor.assumeIsolated {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        DevModes.swipeTest()
    }
    exit(0)
}
if arguments.contains("--unregister-login-item") {   // used by Uninstall.command
    try? SMAppService.mainApp.unregister()
    exit(0)
}
if let i = arguments.firstIndex(of: "--dump") {
    let secs = i + 1 < arguments.count ? Double(arguments[i + 1]) ?? 5 : 5
    MainActor.assumeIsolated { DevModes.dump(seconds: secs) }
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: SessionStore?
    private var controller: DockController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        EventLog.cleanup()
        let store = SessionStore()
        let controller = DockController(store: store, prefs: Prefs.shared)
        store.onCue = { cue in
            Sounds.play(cue == .needsYou ? Prefs.shared.askSound : Prefs.shared.finishSound)
        }
        store.start()
        controller.start()
        self.store = store
        self.controller = controller
        LoginItem.enableOnFirstRun()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
