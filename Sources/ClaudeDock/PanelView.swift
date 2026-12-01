import AppKit
import SwiftUI

/// Snapshot rendering can't draw live blur, so it relies on the skin's gradient alone.
enum RenderEnv { static var snapshot = false }

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

func pixelSpec(_ style: TextStyle) -> (String, CGFloat) {
    if case .pixel(let name, let size) = style { return (name, size) }
    return ("Geneva", 9)
}

func systemFont(_ style: TextStyle, _ fs: CGFloat) -> Font {
    if case .system(let size, let weight, let design) = style { return .system(size: size * fs, weight: weight, design: design) }
    return .system(size: 12 * fs)
}

/// Text in whichever style the skin uses. `wave` makes the letters ripple.
struct SkinText: View {
    let text: String
    let style: TextStyle
    let color: Color
    let m: Metrics
    var maxWidth: CGFloat?
    var wave: Double?

    var body: some View {
        switch style {
        case .pixel(let name, let size):
            PixelLabel(text: text, font: name, size: size, color: color, px: m.px, maxWidth: maxWidth, wave: wave)
        case .system(let size, _, _):
            if let t = wave {
                let maxChars = Int((maxWidth ?? 220) / (size * m.fs * 0.62))
                let shown = text.count > maxChars ? String(text.prefix(max(1, maxChars - 1))) + "…" : text
                HStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { i, ch in
                        Text(String(ch)).font(systemFont(style, m.fs)).foregroundStyle(color)
                            .offset(y: CGFloat(sin(t * 2.2 - Double(i) * 0.45)) * 2 * m.fs)
                    }
                }
                .fixedSize()
            } else {
                Text(text).font(systemFont(style, m.fs)).foregroundStyle(color).lineLimit(1).truncationMode(.tail)
            }
        }
    }
}

struct Stripes: View {
    let color: Color
    var px: CGFloat = 1

    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: px)), with: .color(color))
                y += 2 * px
            }
        }
        .allowsHitTesting(false)
    }
}

struct FrameBackground: View {
    let skin: Skin
    let m: Metrics

    var body: some View {
        ZStack {
            if skin.material && !RenderEnv.snapshot { VisualEffect() }
            LinearGradient(colors: [skin.frameTop, skin.frameBottom], startPoint: .top, endPoint: .bottom)
            if skin.pinstripe, let c = skin.stripes { Stripes(color: c.opacity(0.16), px: m.px) }
            if m.retro {
                Bevel(light: skin.bevelLight, dark: skin.bevelDark, width: m.px)
            } else {
                RoundedRectangle(cornerRadius: skin.cornerRadius, style: .continuous).strokeBorder(skin.border, lineWidth: 1)
            }
        }
    }
}

/// Retro: a little sprite glyph. Modern: SF Symbols, with a spinning arc while working.
struct StatusIcon: View {
    let status: Status
    let color: Color
    let t: Double
    let m: Metrics

    var body: some View {
        if m.retro {
            let blink = status == .working && sin(t * 4) < -0.4
            SpriteView(rows: Sprite.forStatus(status), color: color.opacity(blink ? 0.35 : 1), px: m.px)
        } else if status == .working {
            Circle().trim(from: 0, to: 0.7)
                .stroke(color, style: StrokeStyle(lineWidth: 2.2 * m.fs, lineCap: .round))
                .rotationEffect(.radians(t * 4.5))
                .frame(width: 15 * m.fs, height: 15 * m.fs)
                .frame(width: 22 * m.fs)
        } else {
            Image(systemName: symbol).font(.system(size: 16 * m.fs, weight: .semibold)).foregroundStyle(color)
                .frame(width: 22 * m.fs)
        }
    }

    private var symbol: String {
        switch status {
        case .approval: return "hand.raised.fill"
        case .question: return "questionmark.bubble.fill"
        case .plan: return "list.bullet.clipboard.fill"
        case .error: return "exclamationmark.triangle.fill"
        case .done: return "checkmark.circle.fill"
        case .working: return "circle"
        case .idle: return "circle.dashed"
        }
    }
}

func subText(_ s: Session) -> String {
    s.detail.isEmpty ? s.status.label : s.detail
}

func pulse(_ t: Double, _ s: Session) -> Double {
    0.5 + 0.5 * sin(t * 2.0 + Double(s.number) * 0.9)
}

// MARK: Rows

struct RetroRow: View {
    let s: Session
    let skin: Skin
    let m: Metrics
    let t: Double
    let now: Date
    let hovered: Bool

    var body: some View {
        let px = m.px
        let c = skin.status.color(s.status)
        let (nf, ns) = pixelSpec(skin.nameStyle)
        let (sf, ss) = pixelSpec(skin.subStyle)
        let pf = PixelFonts.shared
        let time = s.sinceKnown ? Fmt.clock(now.timeIntervalSince(s.since)) : ""
        let inner = m.width - 2 * m.pad - 8 * px - 12 * px
        let nameMax = inner - (pf.width(time, nf, ns) + 6) * px
        let showTag = s.status != .idle
        let tagW = showTag ? (pf.width(s.status.tag, sf, ss) + 5) * px : 0

        HStack(spacing: 5 * px) {
            StatusIcon(status: s.status, color: c, t: t, m: m)
            VStack(alignment: .leading, spacing: 2 * px) {
                HStack(spacing: 0) {
                    PixelLabel(text: "\(s.number). \(s.name)", font: nf, size: ns, color: s.needsYou ? c : skin.text,
                               px: px, maxWidth: nameMax, wave: s.needsYou && skin.wave ? t : nil)
                    Spacer(minLength: 4 * px)
                    PixelLabel(text: time, font: nf, size: ns, color: skin.timeText, px: px)
                }
                HStack(spacing: 4 * px) {
                    if showTag { PixelLabel(text: s.status.tag, font: sf, size: ss, color: c, px: px) }
                    PixelLabel(text: subText(s), font: sf, size: ss, color: skin.subText, px: px, maxWidth: inner - tagW)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 4 * px)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background(c))
    }

    @ViewBuilder private func background(_ c: Color) -> some View {
        ZStack {
            if s.isViewed { skin.viewedBG } else if hovered { skin.hoverBG }
            if s.needsYou { c.opacity(0.10 + 0.16 * pulse(t, s)) }
        }
    }
}

struct ModernRow: View {
    let s: Session
    let skin: Skin
    let m: Metrics
    let t: Double
    let now: Date
    let hovered: Bool

    var body: some View {
        let fs = m.fs
        let c = skin.status.color(s.status)
        let p = pulse(t, s)
        let shape = RoundedRectangle(cornerRadius: 9 * fs, style: .continuous)
        let sway: CGFloat = s.needsYou ? CGFloat(sin(t * 1.6 + Double(s.number))) * 2.5 * fs : 0

        HStack(spacing: 10 * fs) {
            StatusIcon(status: s.status, color: c, t: t, m: m)
            VStack(alignment: .leading, spacing: 3 * fs) {
                HStack(spacing: 6 * fs) {
                    SkinText(text: s.name, style: skin.nameStyle, color: skin.text, m: m,
                             maxWidth: m.width - 130 * fs, wave: s.needsYou && skin.wave ? t : nil)
                    Spacer(minLength: 4)
                    Text(s.sinceKnown ? Fmt.short(now.timeIntervalSince(s.since)) : "")
                        .font(.system(size: 11 * fs, weight: .medium).monospacedDigit())
                        .foregroundStyle(skin.timeText)
                }
                HStack(spacing: 5 * fs) {
                    if s.status != .idle && s.status != .working {
                        Text(s.status.label.uppercased())
                            .font(.system(size: 9 * fs, weight: .bold)).foregroundStyle(c).fixedSize()
                    }
                    Text(subText(s)).font(systemFont(skin.subStyle, fs)).foregroundStyle(skin.subText)
                        .lineLimit(1).truncationMode(.tail)
                }
            }
        }
        .padding(.horizontal, 10 * fs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(s.needsYou ? c.opacity(0.08 + 0.10 * p) : s.isViewed ? skin.viewedBG : hovered ? skin.hoverBG : .clear))
        .overlay(shape.strokeBorder(c.opacity(s.needsYou ? 0.35 + 0.4 * p : 0), lineWidth: 1.2))
        .shadow(color: skin.glow && s.needsYou ? c.opacity(0.2 + 0.35 * p) : .clear, radius: 8)
        .offset(x: sway)
    }
}

// MARK: Panel

struct PanelBody: View {
    let sessions: [Session]
    let skin: Skin
    let m: Metrics
    let t: Double
    let now: Date
    var hoveredID: String?
    var blocked = false
    var onMenu: () -> Void = {}
    var onAllow: () -> Void = {}

    private var working: Int { sessions.filter { $0.status == .working }.count }
    private var needs: Int { sessions.filter { $0.needsYou }.count }

    var body: some View {
        VStack(spacing: 0) {
            titleBar.frame(height: m.titleH)
            list
            footer.frame(height: m.footerH)
        }
        .padding(m.pad)
        .frame(width: m.width, height: m.height(rows: sessions.count), alignment: .top)
        .background(FrameBackground(skin: skin, m: m))
        .clipShape(RoundedRectangle(cornerRadius: skin.cornerRadius, style: .continuous))
    }

    @ViewBuilder private var titleBar: some View {
        let px = m.px
        if m.retro {
            let (tf, ts) = pixelSpec(skin.titleStyle)
            HStack(spacing: 4 * px) {
                Button(action: onMenu) {
                    SpriteView(rows: Sprite.menu, color: skin.titleText, px: px).padding(2 * px).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Grip(color: skin.stripes ?? .gray, px: px)
                PixelLabel(text: "CLAUDE DOCK", font: tf, size: ts, color: skin.titleText, px: px)
                Grip(color: skin.stripes ?? .gray, px: px)
                PixelLabel(text: "\(sessions.count)", font: tf, size: ts, color: skin.titleText, px: px)
            }
            .padding(.horizontal, 2 * px)
            .padding(.bottom, 2 * px)
        } else {
            HStack(spacing: 8 * m.fs) {
                Text("Claude").font(systemFont(skin.titleStyle, m.fs)).foregroundStyle(skin.titleText)
                if needs > 0 {
                    Text("\(needs)")
                        .font(.system(size: 10 * m.fs, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6 * m.fs).padding(.vertical, 1)
                        .background(Capsule().fill(skin.status.approval))
                }
                Spacer()
                Button(action: onMenu) {
                    Image(systemName: "ellipsis.circle").font(.system(size: 14 * m.fs)).foregroundStyle(skin.titleText)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6 * m.fs)
        }
    }

    private var list: some View {
        VStack(spacing: m.rowGap) {
            if sessions.isEmpty {
                SkinText(text: "No Claude sessions running", style: skin.subStyle, color: skin.subText, m: m)
                    .frame(maxWidth: .infinity, minHeight: m.rowH, maxHeight: m.rowH)
            }
            ForEach(sessions) { s in
                Group {
                    if m.retro {
                        RetroRow(s: s, skin: skin, m: m, t: t, now: now, hovered: hoveredID == s.id)
                    } else {
                        ModernRow(s: s, skin: skin, m: m, t: t, now: now, hovered: hoveredID == s.id)
                    }
                }
                .frame(height: m.rowH)
            }
        }
        .padding(.vertical, m.listInset)
        .padding(.horizontal, m.retro ? m.px : 0)
        .frame(maxWidth: .infinity)
        .background {
            if m.retro {
                ZStack {
                    skin.listBG
                    Bevel(light: skin.bevelLight, dark: skin.bevelDark, width: m.px, sunken: true)
                }
            }
        }
    }

    @ViewBuilder private var footer: some View {
        let px = m.px
        if m.retro {
            let (sf, ss) = pixelSpec(skin.subStyle)
            HStack(spacing: 4 * px) {
                ZStack {
                    skin.listBG
                    Visualizer(t: t, active: working > 0, colors: skin.visColors, px: px).padding(3 * px)
                    Bevel(light: skin.bevelLight, dark: skin.bevelDark, width: px, sunken: true)
                }
                .frame(width: 84 * px)
                ZStack(alignment: .trailing) {
                    skin.listBG
                    if blocked {
                        Button(action: onAllow) {
                            PixelLabel(text: "ALLOW TERMINAL ACCESS ›", font: sf, size: ss, color: skin.status.approval, px: px)
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 5 * px)
                    } else {
                        PixelLabel(text: "\(working) RUN   \(needs) NEED YOU", font: sf, size: ss,
                                   color: needs > 0 ? skin.status.approval : skin.text, px: px)
                            .padding(.trailing, 5 * px)
                    }
                    Bevel(light: skin.bevelLight, dark: skin.bevelDark, width: px, sunken: true)
                }
            }
            .padding(.top, 3 * px)
        } else {
            HStack(spacing: 6) {
                if blocked {
                    Button(action: onAllow) {
                        Label("Allow Terminal access", systemImage: "lock.open")
                            .font(.system(size: 11 * m.fs, weight: .semibold))
                            .foregroundStyle(skin.status.approval)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(summary).font(.system(size: 11 * m.fs, weight: .medium)).foregroundStyle(skin.subText)
                }
                Spacer()
            }
            .padding(.horizontal, 8 * m.fs)
        }
    }

    private var summary: String {
        if needs > 0 { return "\(needs) need\(needs == 1 ? "s" : "") you · \(working) working" }
        if working > 0 { return "\(working) working" }
        return sessions.isEmpty ? "" : "All quiet"
    }
}

// MARK: Peek tabs

struct PeekTab: View {
    let s: Session
    let skin: Skin
    let m: Metrics
    let t: Double
    var closeAlpha: Double = 0
    var overClose = false

    var body: some View {
        tab.overlay(alignment: .trailing) {
            if closeAlpha > 0 {
                CloseButton(skin: skin, m: m, hot: overClose)
                    .frame(width: m.peekClose)
                    .opacity(closeAlpha)
            }
        }
    }

    @ViewBuilder private var tab: some View {
        let c = skin.status.color(s.status)
        let p = pulse(t, s)
        if m.retro {
            let px = m.px
            let (nf, ns) = pixelSpec(skin.nameStyle)
            let (sf, ss) = pixelSpec(skin.subStyle)
            let inner = m.peekW - m.peekSway - 26 * px
            let tagW = (PixelFonts.shared.width(s.status.tag, sf, ss) + 5) * px
            ZStack {
                FrameBackground(skin: skin, m: m)
                HStack(spacing: 5 * px) {
                    StatusIcon(status: s.status, color: c, t: t, m: m)
                    VStack(alignment: .leading, spacing: 2 * px) {
                        PixelLabel(text: s.name, font: nf, size: ns, color: c, px: px, maxWidth: inner, wave: skin.wave ? t : nil)
                        HStack(spacing: 4 * px) {
                            PixelLabel(text: s.status.tag, font: sf, size: ss, color: c, px: px)
                            PixelLabel(text: subText(s), font: sf, size: ss, color: skin.subText, px: px, maxWidth: inner - tagW)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, m.peekSway + 4 * px)
                .padding(.trailing, 4 * px)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ZStack { skin.listBG; c.opacity(0.10 + 0.16 * p) })
                .overlay(Bevel(light: skin.bevelLight, dark: skin.bevelDark, width: px, sunken: true))
                .padding(3 * px)
            }
        } else {
            let fs = m.fs
            let shape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
                                               bottomTrailingRadius: 12 * fs, topTrailingRadius: 12 * fs, style: .continuous)
            HStack(spacing: 10 * fs) {
                StatusIcon(status: s.status, color: c, t: t, m: m)
                VStack(alignment: .leading, spacing: 3 * fs) {
                    SkinText(text: s.name, style: skin.nameStyle, color: skin.text, m: m,
                             maxWidth: m.peekW - m.peekSway - 60 * fs, wave: skin.wave ? t : nil)
                    HStack(spacing: 5 * fs) {
                        Text(s.status.label.uppercased()).font(.system(size: 9 * fs, weight: .bold)).foregroundStyle(c).fixedSize()
                        Text(subText(s)).font(systemFont(skin.subStyle, fs)).foregroundStyle(skin.subText)
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, m.peekSway + 10 * fs)
            .padding(.trailing, 10 * fs)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    if skin.material && !RenderEnv.snapshot { VisualEffect() }
                    LinearGradient(colors: [skin.frameTop, skin.frameBottom], startPoint: .top, endPoint: .bottom)
                    c.opacity(0.10 + 0.10 * p)
                }
                .clipShape(shape)
            }
            .overlay(shape.stroke(c.opacity(0.45 + 0.45 * p), lineWidth: 1.5))
            .shadow(color: skin.glow ? c.opacity(0.3 + 0.4 * p) : .black.opacity(0.3), radius: skin.glow ? 10 : 4)
        }
    }
}

/// The × on a hovered peek tab: a beveled pixel button on retro skins, a small round one on modern.
struct CloseButton: View {
    let skin: Skin
    let m: Metrics
    let hot: Bool

    var body: some View {
        if m.retro {
            let px = m.px
            ZStack {
                (hot ? skin.frameTop : skin.frameBottom)
                SpriteView(rows: Sprite.cross, color: skin.titleText, px: px)
            }
            .frame(width: 11 * px, height: 11 * px)
            .overlay(Bevel(light: skin.bevelLight, dark: skin.bevelDark, width: px))
        } else {
            let fs = m.fs
            ZStack {
                Circle().fill(skin.frameBottom)
                Circle().fill(skin.text.opacity(hot ? 0.28 : 0.12))
                Circle().strokeBorder(skin.text.opacity(hot ? 0.6 : 0.3), lineWidth: 1)
                Image(systemName: "xmark").font(.system(size: 9 * fs, weight: .bold)).foregroundStyle(skin.text)
            }
            .frame(width: 22 * fs, height: 22 * fs)
        }
    }
}

struct PeekStack: View {
    let items: [Session]
    let skin: Skin
    let m: Metrics
    let t: Double
    var motion = PeekMotion()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { s in
                PeekTab(s: s, skin: skin, m: m, t: t, closeAlpha: motion.closeAlpha(s.id, t),
                        overClose: motion.hoverID == s.id && motion.overClose)
                    .frame(width: m.peekW, height: m.peekH)
                    .offset(x: x(s))
                    .opacity(motion.opacity(s.id, t))
                    // Each slot includes the gap below it; a dismissed tab's slot shrinks away.
                    .frame(height: (m.peekH + m.peekGap) * motion.heightFactor(s.id, t), alignment: .top)
            }
        }
        .padding(.top, m.peekPad)
        .padding(.bottom, m.peekPad - m.peekGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Each tab slowly breathes in and out of the screen edge, a little out of step with the others,
    /// except while it's under the mouse or being swiped.
    private func x(_ s: Session) -> CGFloat {
        let v = 0.5 + 0.5 * sin(t * 1.3 + Double(s.number) * 1.1)
        let x = -m.peekSway * CGFloat(v) * motion.swayWeight(s.id, t) + motion.offset(s.id, t, width: m.peekW)
        return m.retro ? (x / m.px).rounded() * m.px : x
    }
}

// MARK: Live hosts

struct PanelHost: View {
    @ObservedObject var store: SessionStore
    @ObservedObject var prefs: Prefs
    @ObservedObject var ui: DockUIState
    let onMenu: () -> Void
    let onAllow: () -> Void

    var body: some View {
        let skin = prefs.skin
        let m = Metrics(skin: skin, large: prefs.large)
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !ui.panelVisible)) { tl in
            PanelBody(sessions: Array(store.sessions.prefix(ui.maxRows)), skin: skin, m: m,
                      t: tl.date.timeIntervalSinceReferenceDate, now: tl.date, hoveredID: ui.hoveredID,
                      blocked: store.automationBlocked, onMenu: onMenu, onAllow: onAllow)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct PeekHost: View {
    @ObservedObject var store: SessionStore
    @ObservedObject var prefs: Prefs
    @ObservedObject var ui: DockUIState

    var body: some View {
        let skin = prefs.skin
        let m = Metrics(skin: skin, large: prefs.large)
        TimelineView(.animation(minimumInterval: ui.motion.fast ? 1.0 / 60 : 1.0 / 24, paused: !ui.peekVisible)) { tl in
            PeekStack(items: store.peekSessions, skin: skin, m: m, t: tl.date.timeIntervalSinceReferenceDate,
                      motion: ui.motion)
        }
    }
}
