import AppKit
import CoreText
import SwiftUI

/// Renders text the way 2000-era skins did: a real font drawn with anti-aliasing off, then
/// scaled up with hard pixel edges. Results are cached; main thread only.
final class PixelFonts {
    static let shared = PixelFonts()
    /// Device pixels per point. Snapshot rendering overrides this to match its scale.
    var backing: CGFloat = NSScreen.screens.first?.backingScaleFactor ?? 2

    private var fonts: [String: CTFont] = [:]
    private var images: [String: CGImage] = [:]
    private var widths: [String: CGFloat] = [:]

    func font(_ name: String, _ size: CGFloat) -> CTFont {
        let key = "\(name)|\(size)"
        if let f = fonts[key] { return f }
        let f = CTFontCreateWithName(name as CFString, size, nil)
        fonts[key] = f
        return f
    }

    /// Height of one line in font pixels.
    func lineHeight(_ name: String, _ size: CGFloat) -> CGFloat {
        let f = font(name, size)
        return ceil(CTFontGetAscent(f) + CTFontGetDescent(f)) + 1
    }

    private func line(_ text: String, _ f: CTFont, _ color: NSColor) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: f, .foregroundColor: color]))
    }

    /// Width in font pixels.
    func width(_ text: String, _ name: String, _ size: CGFloat) -> CGFloat {
        let key = "\(name)|\(size)|\(text)"
        if let w = widths[key] { return w }
        let w = ceil(CGFloat(CTLineGetTypographicBounds(line(text, font(name, size), .white), nil, nil, nil)))
        if widths.count > 4000 { widths.removeAll() }
        widths[key] = w
        return w
    }

    /// Shorten with "…" so it fits in maxWidth font pixels.
    func fit(_ text: String, _ name: String, _ size: CGFloat, _ maxWidth: CGFloat) -> String {
        if width(text, name, size) <= maxWidth { return text }
        let chars = Array(text)
        var lo = 0, hi = chars.count
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            let candidate = String(chars[0..<mid]).trimmingCharacters(in: .whitespaces) + "…"
            if width(candidate, name, size) <= maxWidth { lo = mid } else { hi = mid - 1 }
        }
        return lo == 0 ? "…" : String(chars[0..<lo]).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// The text as a crisp image, already blown up to device pixels (px points per font pixel).
    func image(_ text: String, _ name: String, _ size: CGFloat, _ color: NSColor, px: CGFloat) -> CGImage? {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        let key = "\(name)|\(size)|\(px)|\(backing)|\(rgb.redComponent),\(rgb.greenComponent),\(rgb.blueComponent),\(rgb.alphaComponent)|\(text)"
        if let img = images[key] { return img }
        let f = font(name, size)
        let ln = line(text, f, rgb)
        let w = max(1, Int(width(text, name, size)) + 1)
        let h = max(1, Int(lineHeight(name, size)))
        let space = CGColorSpaceCreateDeviceRGB()
        guard let small = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        small.setShouldAntialias(false)
        small.setAllowsAntialiasing(false)
        small.setShouldSmoothFonts(false)
        small.setAllowsFontSmoothing(false)
        small.textPosition = CGPoint(x: 0, y: ceil(CTFontGetDescent(f)))
        CTLineDraw(ln, small)
        guard let smallImg = small.makeImage() else { return nil }
        let k = max(1, Int((backing * px).rounded()))
        guard let big = CGContext(data: nil, width: w * k, height: h * k, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        big.interpolationQuality = .none
        big.draw(smallImg, in: CGRect(x: 0, y: 0, width: w * k, height: h * k))
        let img = big.makeImage()
        if images.count > 1500 { images.removeAll() }
        images[key] = img
        return img
    }

    /// Each character's starting x (font pixels), for letter-by-letter animation.
    func offsets(_ text: String, _ name: String, _ size: CGFloat) -> [CGFloat] {
        let ln = line(text, font(name, size), .white)
        var out: [CGFloat] = []
        var i = text.startIndex
        while i < text.endIndex {
            let u = text.utf16.distance(from: text.startIndex, to: i)
            out.append(CTLineGetOffsetForStringIndex(ln, u, nil).rounded())
            i = text.index(after: i)
        }
        return out
    }
}

/// One line of pixel text. With `wave`, each letter bobs up and down in turn.
struct PixelLabel: View {
    let text: String
    let font: String
    let size: CGFloat
    let color: Color
    var px: CGFloat = 1
    var maxWidth: CGFloat?        // points
    var wave: Double?             // animation time; nil = still

    var body: some View {
        let pf = PixelFonts.shared
        let shown = maxWidth.map { pf.fit(text, font, size, $0 / px) } ?? text
        let h = pf.lineHeight(font, size) * px
        let w = (pf.width(shown, font, size) + 1) * px
        let ns = NSColor(color)
        if let t = wave {
            let chars = Array(shown)
            let xs = pf.offsets(shown, font, size)
            let amp: CGFloat = 2
            Canvas { ctx, _ in
                for (i, ch) in chars.enumerated() where !ch.isWhitespace {
                    guard let img = pf.image(String(ch), font, size, ns, px: px) else { continue }
                    let dy = (CGFloat(sin(t * 2.2 - Double(i) * 0.45)) * 1.6).rounded() * px
                    ctx.draw(Image(decorative: img, scale: pf.backing),
                             at: CGPoint(x: xs[i] * px, y: amp * px + dy), anchor: .topLeading)
                }
            }
            .frame(width: w, height: h + amp * 2 * px)
            .frame(width: w, height: h)
        } else if let img = pf.image(shown, font, size, ns, px: px) {
            Image(decorative: img, scale: pf.backing)
                .frame(width: w, height: h, alignment: .topLeading)
        }
    }
}

/// 7×7 pixel icons for the retro skins.
enum Sprite {
    static let play = ["#......", "###....", "#####..", "#######", "#####..", "###....", "#......"]
    static let pause = [".......", ".##.##.", ".##.##.", ".##.##.", ".##.##.", ".##.##.", "......."]
    static let check = [".......", "......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."]
    static let bang = ["..###..", "..###..", "..###..", "..###..", ".......", "..###..", "..###.."]
    static let question = [".#####.", "##...##", "....##.", "...##..", "...##..", ".......", "...##.."]
    static let cross = ["##...##", ".##.##.", "..###..", "...#...", "..###..", ".##.##.", "##...##"]
    static let plan = ["#######", ".......", "#####..", ".......", "######.", ".......", "####..."]
    static let menu = ["#######", ".......", ".......", "#######", ".......", ".......", "#######"]

    static func forStatus(_ s: Status) -> [String] {
        switch s {
        case .approval: return bang
        case .question: return question
        case .plan: return plan
        case .error: return cross
        case .done: return check
        case .working: return play
        case .idle: return pause
        }
    }
}

struct SpriteView: View {
    let rows: [String]
    let color: Color
    var px: CGFloat = 1

    var body: some View {
        Canvas { ctx, _ in
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() where ch == "#" {
                    ctx.fill(Path(CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px, height: px)), with: .color(color))
                }
            }
        }
        .frame(width: 7 * px, height: 7 * px)
    }
}

/// Raised (or sunken) 3D edge, the classic Windows-2000 bevel.
struct Bevel: View {
    let light: Color
    let dark: Color
    var width: CGFloat = 1
    var sunken = false

    var body: some View {
        Canvas { ctx, size in
            let tl = sunken ? dark : light
            let br = sunken ? light : dark
            ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: width)), with: .color(tl))
            ctx.fill(Path(CGRect(x: 0, y: 0, width: width, height: size.height)), with: .color(tl))
            ctx.fill(Path(CGRect(x: 0, y: size.height - width, width: size.width, height: width)), with: .color(br))
            ctx.fill(Path(CGRect(x: size.width - width, y: 0, width: width, height: size.height)), with: .color(br))
        }
        .allowsHitTesting(false)
    }
}

/// Horizontal grip lines like an old player's title bar.
struct Grip: View {
    let color: Color
    var px: CGFloat = 1

    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y + px <= size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: px)), with: .color(color))
                y += 2 * px
            }
        }
        .frame(height: 7 * px)
        .allowsHitTesting(false)
    }
}

/// Spectrum-analyzer bars. They dance while any session is working and rest flat otherwise.
struct Visualizer: View {
    let t: Double
    let active: Bool
    let colors: [Color]
    var px: CGFloat = 1

    var body: some View {
        Canvas { ctx, size in
            let barW = 3 * px, gap = px, seg = 2 * px
            let bars = Int((size.width + gap) / (barW + gap))
            let rows = max(1, Int(size.height / seg))
            for i in 0..<bars {
                let d = Double(i)
                let level: Double
                if active {
                    let a = 0.55 + 0.45 * sin(t * 3.1 + d * 0.7)
                    let b = 0.5 + 0.5 * sin(t * 1.7 + d * 1.9 + sin(t * 0.6))
                    level = min(1, a * b * 1.25 + 0.08)
                } else {
                    level = 0.04
                }
                let n = max(1, Int(level * Double(rows)))
                for r in 0..<n {
                    let c = colors.isEmpty ? Color.green : colors[min(colors.count - 1, r * colors.count / rows)]
                    ctx.fill(Path(CGRect(x: CGFloat(i) * (barW + gap), y: size.height - CGFloat(r + 1) * seg,
                                         width: barW, height: seg - px)), with: .color(c))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
