import AppKit
import SwiftUI

/// `ClaudeDock --snapshot <dir> [--large]` renders every skin (panel + peek tabs) with sample
/// sessions to PNGs, so looks can be checked without touching the real screen.
/// `ClaudeDock --dump [seconds]` prints what the live detection sees, once a second.
@MainActor
enum DevModes {
    static func snapshot(dir: String, large: Bool) {
        RenderEnv.snapshot = true
        PixelFonts.shared.backing = 2
        let now = Date()
        func ago(_ s: Double) -> Date { now.addingTimeInterval(-s) }
        let sessions = [
            Session(tty: "/dev/ttys000", number: 1, name: "Fix flaky login test", status: .working,
                    detail: "Bash: swift build -c release", since: ago(42), needsYou: false, isViewed: false, hooked: true),
            Session(tty: "/dev/ttys003", number: 2, name: "api-server", status: .approval,
                    detail: "Bash: rm -rf out/cache", since: ago(185), needsYou: true, isViewed: false, hooked: true),
            Session(tty: "/dev/ttys004", number: 3, name: "Write release notes for v2.3", status: .done,
                    detail: "The release notes are in CHANGELOG.md, ready for review.", since: ago(727), needsYou: true, isViewed: false, hooked: true),
            Session(tty: "/dev/ttys010", number: 4, name: "docs-site", status: .question,
                    detail: "Which page should the new guide link from?", since: ago(64), needsYou: true, isViewed: false, hooked: true),
            Session(tty: "/dev/ttys014", number: 5, name: "dotfiles", status: .done,
                    detail: "Symlinks updated; nothing else changed.", since: ago(3795), needsYou: false, isViewed: false, hooked: true),
            Session(tty: "/dev/ttys008", number: 6, name: "data-pipeline", status: .error,
                    detail: "rate limit: Too many requests", since: ago(20), needsYou: true, isViewed: false, hooked: true),
            Session(tty: "/dev/ttys005", number: 7, name: "Migrate config loading to TOML", status: .plan,
                    detail: "Plan ready for your review", since: ago(300), needsYou: true, isViewed: false, hooked: true),
            Session(tty: "/dev/ttys006", number: 8, name: "Refactor the billing module", status: .working,
                    detail: "Thinking…", since: ago(8), needsYou: false, isViewed: true, hooked: true),
        ]
        let peekItems = sessions.filter { $0.needsYou && !$0.isViewed }
            .sorted { ($0.status.priority, $0.since) < ($1.status.priority, $1.since) }
        let out = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        for skin in Skin.all {
            let m = Metrics(skin: skin, large: large)
            let peekH = CGFloat(peekItems.count) * m.peekH + CGFloat(peekItems.count - 1) * m.peekGap + m.peekPad * 2
            let view = HStack(alignment: .top, spacing: 40) {
                PanelBody(sessions: sessions, skin: skin, m: m, t: 0.9, now: now, hoveredID: sessions[4].id)
                PeekStack(items: peekItems, skin: skin, m: m, t: 0.9)
                    .frame(width: m.peekW + m.peekPad, height: peekH)
            }
            .padding(30)
            .background(LinearGradient(colors: [Color(hex: "2B4C7E"), Color(hex: "6B8FC4")], startPoint: .topLeading, endPoint: .bottomTrailing))
            let r = ImageRenderer(content: view)
            r.scale = 2
            guard let cg = r.cgImage,
                  let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { continue }
            let file = out.appendingPathComponent("\(skin.id)\(large ? "-large" : "").png")
            try? png.write(to: file)
            print(file.path)
        }
    }

    static func dump(seconds: Double) {
        let store = SessionStore()
        store.start()
        let end = Date().addingTimeInterval(seconds)
        var n = 0
        while Date() < end {
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            n += 1
            print("— tick \(n)")
            for s in store.sessions {
                let flags = (s.needsYou ? " NEEDS-YOU" : "") + (s.isViewed ? " viewed" : "") + (s.hooked ? " hooked" : "")
                print("  \(s.number). [\(s.status.rawValue)]\(flags) \(s.name) — \(s.detail.prefix(70)) (\(Fmt.short(Date().timeIntervalSince(s.since))))")
            }
            if store.automationBlocked { print("  ! Terminal automation not allowed") }
        }
    }
}
