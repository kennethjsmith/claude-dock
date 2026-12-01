import Foundation

/// Looks at the end of a session transcript for "you rejected that" / "you pressed Esc", which no
/// hook reports. Used on one queue only.
enum TranscriptCheck {
    private static var cache: [String: (mtime: Date, result: Double?)] = [:]
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Unix time of the newest rejection/interrupt entry near the end of the transcript.
    static func lastInterrupt(path: String) -> Double? {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: path),
              let mtime = attrs[.modificationDate] as? Date,
              let size = (attrs[.size] as? NSNumber)?.uint64Value else { return nil }
        if let c = cache[path], c.mtime == mtime { return c.result }
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        let tail: UInt64 = 256 * 1024
        try? fh.seek(toOffset: size > tail ? size - tail : 0)
        let data = fh.readDataToEndOfFile()
        var result: Double?
        for line in data.split(separator: 0x0A).reversed() {
            guard let s = String(data: Data(line), encoding: .utf8) else { continue }
            // Match the raw JSON keys only; quoted copies of these strings (in tool calls or
            // messages) are escaped and won't match.
            let denial = s.contains("\"toolDenialKind\":\"")
            let interrupt = s.contains("\"type\":\"user\"") && s.contains("\"text\":\"[Request interrupted by user")
            guard denial || interrupt, let ts = timestamp(in: s) else { continue }
            result = ts
            break
        }
        cache[path] = (mtime, result)
        return result
    }

    private static func timestamp(in s: String) -> Double? {
        guard let r = s.range(of: "\"timestamp\":\"", options: .backwards) else { return nil }
        let rest = s[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return iso.date(from: String(rest[..<end]))?.timeIntervalSince1970
    }
}
