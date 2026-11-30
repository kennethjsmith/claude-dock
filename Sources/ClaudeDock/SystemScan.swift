import AppKit
import Darwin

enum ProcessScan {
    private static var isClaudeCache: [pid_t: Bool] = [:]

    /// The native installer runs Claude from ~/.local/share/claude/versions/<version>, so the
    /// kernel's short name is the version ("2.1.332"). Check the executable path instead.
    static func isClaude(_ pid: pid_t, comm: String) -> Bool {
        if comm == "claude" { return true }
        if let known = isClaudeCache[pid] { return known }
        var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        var result = false
        if proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 {
            let path = String(cString: buf)
            result = path.hasSuffix("/claude") || path.contains("/claude/versions/")
        }
        isClaudeCache[pid] = result
        return result
    }

    /// Terminal device ("/dev/ttys003") → pid, for every running `claude` that has a terminal.
    /// Call from one queue only.
    static func claudeTTYs() -> [String: pid_t] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return [:] }
        let stride = MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 32)
        size = procs.count * stride
        guard sysctl(&mib, 3, &procs, &size, nil, 0) == 0 else { return [:] }
        var out: [String: pid_t] = [:]
        var alive = Set<pid_t>()
        for p in procs.prefix(size / stride) {
            let tdev = p.kp_eproc.e_tdev
            guard tdev != -1 else { continue }
            alive.insert(p.kp_proc.p_pid)
            let comm = withUnsafeBytes(of: p.kp_proc.p_comm) { raw in
                String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
            }
            guard isClaude(p.kp_proc.p_pid, comm: comm), let n = devname(tdev, S_IFCHR) else { continue }
            let name = String(cString: n)
            guard name != "??", !name.isEmpty else { continue }
            let path = "/dev/" + name
            let pid = p.kp_proc.p_pid
            // If a claude runs another claude on the same terminal, the older one is the interactive one.
            if let existing = out[path], existing < pid { continue }
            out[path] = pid
        }
        isClaudeCache = isClaudeCache.filter { alive.contains($0.key) }
        return out
    }
}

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
