import SwiftUI

extension Color {
    init(hex: String, alpha: Double = 1) {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let v = UInt32(h, radix: 16) ?? 0
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Family { case retro, modern }

enum TextStyle {
    /// A real font drawn without anti-aliasing and blown up pixel-for-pixel (the 2000s look).
    case pixel(String, CGFloat)
    case system(CGFloat, Font.Weight, Font.Design)
}

struct StatusColors {
    var approval, question, plan, error, done, working, idle: Color

    func color(_ s: Status) -> Color {
        switch s {
        case .approval: return approval
        case .question: return question
        case .plan: return plan
        case .error: return error
        case .done: return done
        case .working: return working
        case .idle: return idle
        }
    }
}

/// Everything a skin controls. Retro skins draw beveled frames, LCD lists and pixel text;
/// modern ones draw rounded glass/solid panels with system fonts.
struct Skin: Identifiable {
    let id: String
    let name: String
    let family: Family

    var frameTop: Color
    var frameBottom: Color
    var material = false             // macOS frosted glass behind the panel
    var cornerRadius: CGFloat = 0
    var border: Color = .clear
    var bevelLight: Color = .clear
    var bevelDark: Color = .clear
    var stripes: Color?              // title-bar grip lines / pinstripes
    var pinstripe = false            // translucent-plastic stripes across the whole frame
    var titleText: Color
    var titleStyle: TextStyle

    var listBG: Color
    var text: Color
    var subText: Color
    var timeText: Color
    var nameStyle: TextStyle
    var subStyle: TextStyle
    var viewedBG: Color
    var hoverBG: Color
    var status: StatusColors
    var visColors: [Color] = []      // spectrum bar colors, bottom to top
    var glow = false
    var wave = false                 // names of rows that need you ripple letter by letter

    static let all: [Skin] = [ampClassic, chrome, bondi, glass, midnight, daylight, neon]

    static func byID(_ id: String) -> Skin { all.first { $0.id == id } ?? ampClassic }

    // MARK: Retro

    static let ampClassic = Skin(
        id: "amp-classic", name: "Amp Classic", family: .retro,
        frameTop: Color(hex: "3A3A58"), frameBottom: Color(hex: "1F1F33"),
        bevelLight: Color(hex: "7474A0"), bevelDark: Color(hex: "08080F"),
        stripes: Color(hex: "9A9AC0"),
        titleText: Color(hex: "E8E8F4"), titleStyle: .pixel("Silom", 9),
        listBG: .black,
        text: Color(hex: "00E600"), subText: Color(hex: "00A400"), timeText: Color(hex: "00E600"),
        nameStyle: .pixel("Tahoma", 10), subStyle: .pixel("Geneva", 9),
        viewedBG: Color(hex: "0000C6"), hoverBG: Color(hex: "1C1C66"),
        status: StatusColors(approval: Color(hex: "FF5A36"), question: Color(hex: "FFD43A"),
                             plan: Color(hex: "5AC8FF"), error: Color(hex: "FF3C3C"),
                             done: .white, working: Color(hex: "00E600"), idle: Color(hex: "3E8A3E")),
        visColors: [Color(hex: "00C000"), Color(hex: "7CE000"), Color(hex: "E8E000"), Color(hex: "FF8A00"), Color(hex: "FF2A00")],
        wave: true)

    static let chrome = Skin(
        id: "y2k-chrome", name: "Y2K Chrome", family: .retro,
        frameTop: Color(hex: "F4F6F9"), frameBottom: Color(hex: "9AA3AF"),
        bevelLight: .white, bevelDark: Color(hex: "4E5763"),
        stripes: Color(hex: "6E7986"),
        titleText: Color(hex: "1A2840"), titleStyle: .pixel("Silom", 9),
        listBG: Color(hex: "0A1A2C"),
        text: Color(hex: "9BDCFF"), subText: Color(hex: "4F94BF"), timeText: Color(hex: "9BDCFF"),
        nameStyle: .pixel("Verdana", 10), subStyle: .pixel("Geneva", 9),
        viewedBG: Color(hex: "1F4C7C"), hoverBG: Color(hex: "142F4D"),
        status: StatusColors(approval: Color(hex: "FF6B5B"), question: Color(hex: "FFD866"),
                             plan: Color(hex: "C39BFF"), error: Color(hex: "FF6B5B"),
                             done: .white, working: Color(hex: "9BDCFF"), idle: Color(hex: "3D6A8C")),
        visColors: [Color(hex: "1E6FD9"), Color(hex: "3FA0FF"), Color(hex: "7FD0FF"), Color(hex: "CFF0FF"), .white],
        wave: true)

    static let bondi = Skin(
        id: "bondi", name: "Bondi Blue", family: .retro,
        frameTop: Color(hex: "52CDD6", alpha: 0.93), frameBottom: Color(hex: "158595", alpha: 0.93),
        bevelLight: Color(hex: "C4F6F9"), bevelDark: Color(hex: "0A4A54"),
        stripes: Color(hex: "E6FCFD"), pinstripe: true,
        titleText: .white, titleStyle: .pixel("Silom", 9),
        listBG: Color(hex: "E9FAFB"),
        text: Color(hex: "05434B"), subText: Color(hex: "2F7F89"), timeText: Color(hex: "05434B"),
        nameStyle: .pixel("Lucida Grande", 10), subStyle: .pixel("Geneva", 9),
        viewedBG: Color(hex: "B2EAEF"), hoverBG: Color(hex: "D2F4F6"),
        status: StatusColors(approval: Color(hex: "E2352B"), question: Color(hex: "C97C00"),
                             plan: Color(hex: "6B4DD9"), error: Color(hex: "E2352B"),
                             done: Color(hex: "05434B"), working: Color(hex: "0A8F9C"), idle: Color(hex: "86B9BF")),
        visColors: [Color(hex: "0A8F9C"), Color(hex: "1FB3BF"), Color(hex: "57D3DC"), Color(hex: "A6ECF0"), Color(hex: "FF8A3D")],
        wave: true)

    // MARK: Modern

    static let glass = Skin(
        id: "glass", name: "Glass", family: .modern,
        frameTop: Color(hex: "1C1C22", alpha: 0.55), frameBottom: Color(hex: "121216", alpha: 0.65),
        material: true, cornerRadius: 14, border: Color.white.opacity(0.14),
        titleText: Color.white.opacity(0.86), titleStyle: .system(12, .semibold, .default),
        listBG: .clear,
        text: Color.white.opacity(0.94), subText: Color.white.opacity(0.62), timeText: Color.white.opacity(0.5),
        nameStyle: .system(13, .medium, .default), subStyle: .system(11, .regular, .default),
        viewedBG: Color.white.opacity(0.11), hoverBG: Color.white.opacity(0.07),
        status: StatusColors(approval: Color(hex: "FF6961"), question: Color(hex: "FFD60A"),
                             plan: Color(hex: "BF5AF2"), error: Color(hex: "FF453A"),
                             done: Color(hex: "32D74B"), working: Color(hex: "64D2FF"), idle: Color(hex: "8E8E93")),
        glow: true)

    static let midnight = Skin(
        id: "midnight", name: "Midnight", family: .modern,
        frameTop: Color(hex: "151B28"), frameBottom: Color(hex: "0B0F17"),
        cornerRadius: 12, border: Color(hex: "2A3346"),
        titleText: Color(hex: "C9D3E6"), titleStyle: .system(12, .semibold, .rounded),
        listBG: .clear,
        text: Color(hex: "E8EDF7"), subText: Color(hex: "8792A8"), timeText: Color(hex: "6F7A90"),
        nameStyle: .system(13, .semibold, .rounded), subStyle: .system(11, .regular, .rounded),
        viewedBG: Color(hex: "1F2839"), hoverBG: Color(hex: "182030"),
        status: StatusColors(approval: Color(hex: "FF7A59"), question: Color(hex: "FFC857"),
                             plan: Color(hex: "A78BFA"), error: Color(hex: "F87171"),
                             done: Color(hex: "4ADE80"), working: Color(hex: "60A5FA"), idle: Color(hex: "5B6478")))

    static let daylight = Skin(
        id: "daylight", name: "Daylight", family: .modern,
        frameTop: Color(hex: "FBFBF9"), frameBottom: Color(hex: "F0F0EC"),
        cornerRadius: 12, border: Color(hex: "D8D8D2"),
        titleText: Color(hex: "3A3A3C"), titleStyle: .system(12, .semibold, .default),
        listBG: .clear,
        text: Color(hex: "1D1D1F"), subText: Color(hex: "6E6E73"), timeText: Color(hex: "8E8E93"),
        nameStyle: .system(13, .medium, .default), subStyle: .system(11, .regular, .default),
        viewedBG: Color(hex: "E6E6E0"), hoverBG: Color(hex: "EEEEEA"),
        status: StatusColors(approval: Color(hex: "E5372B"), question: Color(hex: "D97A00"),
                             plan: Color(hex: "9B4DCA"), error: Color(hex: "E5372B"),
                             done: Color(hex: "1F9D45"), working: Color(hex: "0A6CFF"), idle: Color(hex: "AEAEB2")))

    static let neon = Skin(
        id: "neon", name: "Neon", family: .modern,
        frameTop: Color(hex: "0E0718"), frameBottom: Color(hex: "05020A"),
        cornerRadius: 10, border: Color(hex: "FF2E88", alpha: 0.55),
        titleText: Color(hex: "FF7AC6"), titleStyle: .system(12, .bold, .monospaced),
        listBG: .clear,
        text: Color(hex: "F7E9FF"), subText: Color(hex: "B08AD6"), timeText: Color(hex: "7DF9FF"),
        nameStyle: .system(12.5, .semibold, .monospaced), subStyle: .system(10.5, .regular, .monospaced),
        viewedBG: Color(hex: "2A1240"), hoverBG: Color(hex: "1B0B2B"),
        status: StatusColors(approval: Color(hex: "FF2E88"), question: Color(hex: "FFE45E"),
                             plan: Color(hex: "B967FF"), error: Color(hex: "FF2E88"),
                             done: Color(hex: "39FF88"), working: Color(hex: "00F0FF"), idle: Color(hex: "5E4A7A")),
        glow: true, wave: true)
}

/// All sizes in points, derived from the skin family and the Large setting. The controller uses the
/// same numbers to work out which row the mouse is over, so views must stick to them exactly.
struct Metrics {
    let retro: Bool
    let px: CGFloat   // retro: points per pixel
    let fs: CGFloat   // modern: font/size scale

    init(skin: Skin, large: Bool) {
        retro = skin.family == .retro
        px = retro && large ? 2 : 1
        fs = large ? 1.3 : 1
    }

    var width: CGFloat { retro ? 300 * px : 320 * fs }
    var pad: CGFloat { retro ? 4 * px : 8 * fs }
    var titleH: CGFloat { retro ? 16 * px : 30 * fs }
    var listInset: CGFloat { retro ? 2 * px : 0 }
    var rowH: CGFloat { retro ? 30 * px : 46 * fs }
    var rowGap: CGFloat { retro ? 0 : 2 * fs }
    var footerH: CGFloat { retro ? 22 * px : 26 * fs }
    var listTop: CGFloat { pad + titleH + listInset }

    func height(rows: Int) -> CGFloat {
        let n = CGFloat(max(rows, 1))
        return pad * 2 + titleH + listInset * 2 + n * rowH + (n - 1) * rowGap + footerH
    }

    func maxRows(fitting h: CGFloat) -> Int {
        let fixed = pad * 2 + titleH + listInset * 2 + footerH
        // The small nudge keeps an exact fit from rounding down a row (Large sizes aren't whole numbers).
        return max(1, Int((h - fixed + rowGap) / (rowH + rowGap) + 0.001))
    }

    func rowIndex(atY y: CGFloat) -> Int? {
        let r = y - listTop
        guard r >= 0 else { return nil }
        return Int(r / (rowH + rowGap))
    }

    // Peek tabs (shown at the edge while the panel is hidden)
    var peekW: CGFloat { retro ? 250 * px : 280 * fs }
    var peekH: CGFloat { retro ? 30 * px : 46 * fs }
    var peekGap: CGFloat { retro ? 4 * px : 6 * fs }
    var peekPad: CGFloat { 10 }       // room for glow above/below/right
    var peekSway: CGFloat { retro ? 10 * px : 12 * fs }
    var peekClose: CGFloat { retro ? 20 * px : 36 * fs }   // the × at the right end of a hovered tab
}
