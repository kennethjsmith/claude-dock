// claude-dock-hook: Claude Code runs this (async) on hook events. It reads the event JSON on
// stdin, boils it down to a short summary, and appends one line to
// ~/Library/Application Support/Claude Dock/events/<session_id>.jsonl.
// It must never get in Claude's way, so every failure path just exits 0.
import Darwin
import Foundation

func clip(_ s: String, _ n: Int) -> String {
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.count > n ? String(t.prefix(n)) + "…" : t
}

func oneLine(_ s: String, _ n: Int) -> String {
    let parts = s.split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
    return clip(parts.joined(separator: " ⏎ "), n)
}

/// A one-line description of what a tool call is doing, e.g. "npm test" or "README.md".
func summarize(_ tool: String, _ input: [String: Any]?) -> String {
    let i = input ?? [:]
    func s(_ k: String) -> String? {
        guard let v = i[k] as? String, !v.isEmpty else { return nil }
        return v
    }
    switch tool {
    case "Bash", "PowerShell":
        return oneLine(s("command") ?? s("description") ?? "", 140)
    case "Read", "Write", "Edit", "MultiEdit", "NotebookEdit":
        return (s("file_path") ?? s("notebook_path")).map { ($0 as NSString).lastPathComponent } ?? ""
    case "Grep", "Glob":
        return oneLine(s("pattern") ?? "", 100)
    case "WebFetch":
        return s("url").flatMap { URL(string: $0)?.host } ?? ""
    case "WebSearch":
        return oneLine(s("query") ?? "", 100)
    case "Agent", "Task":
        return oneLine(s("description") ?? s("prompt") ?? "", 100)
    case "AskUserQuestion":
        if let qs = i["questions"] as? [[String: Any]], let q = qs.first?["question"] as? String {
            return oneLine(q, 160)
        }
        return oneLine(s("question") ?? "", 160)
    case "Skill":
        return s("skill") ?? s("command") ?? ""
    default:
        for k in ["file_path", "path", "url", "query", "command", "description", "name"] {
            if let v = s(k) { return oneLine(v, 100) }
        }
        return ""
    }
}

func procInfo(_ pid: pid_t) -> (ppid: pid_t, tdev: dev_t, comm: String)? {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
    let comm = withUnsafeBytes(of: info.kp_proc.p_comm) { raw in
        String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
    return (info.kp_eproc.e_ppid, info.kp_eproc.e_tdev, comm)
}

/// The native install runs from ~/.local/share/claude/versions/<version>, so the kernel's short
/// name is the version number. Check the executable path too.
func isClaude(_ pid: pid_t, _ comm: String) -> Bool {
    if comm == "claude" { return true }
    var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
    guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return false }
    let path = String(cString: buf)
    return path.hasSuffix("/claude") || path.contains("/claude/versions/")
}

/// Hooks run in their own session with no terminal, so walk up to the claude process and
/// borrow its terminal (e.g. /dev/ttys003). That is how the app matches events to Terminal tabs.
func findTerminal() -> (tty: String?, claudePID: pid_t?) {
    var pid = getppid()
    var tty: String?
    var claude: pid_t?
    for _ in 0..<12 {
        guard pid > 1, let p = procInfo(pid) else { break }
        if claude == nil && isClaude(pid, p.comm) { claude = pid }
        if tty == nil && p.tdev != -1, let name = devname(p.tdev, S_IFCHR) {
            let n = String(cString: name)
            if n != "??" && !n.isEmpty { tty = "/dev/" + n }
        }
        if tty != nil && claude != nil { break }
        pid = p.ppid
    }
    return (tty, claude)
}

let data = FileHandle.standardInput.readDataToEndOfFile()
guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { exit(0) }

var out: [String: Any] = ["ts": Date().timeIntervalSince1970]
let sid = (obj["session_id"] as? String) ?? "unknown"
out["session_id"] = sid
out["event"] = obj["hook_event_name"] as? String ?? ""
for k in ["cwd", "transcript_path", "notification_type", "tool_name", "tool_use_id", "source", "agent_type"] {
    if let v = obj[k] as? String, !v.isEmpty { out[k] = v }
}
if let v = obj["session_title"] as? String, !v.isEmpty { out["session_title"] = oneLine(v, 120) }
if obj["agent_id"] != nil { out["subagent"] = true }
if let v = obj["is_interrupt"] as? Bool { out["is_interrupt"] = v }
if let v = obj["message"] as? String { out["message"] = oneLine(v, 200) }
if let v = obj["title"] as? String { out["title"] = oneLine(v, 120) }
if let v = obj["reason"] as? String { out["reason"] = oneLine(v, 160) }
if let v = obj["error"] as? String { out["error"] = oneLine(v, 200) }
if let v = obj["error_details"] as? String { out["error_details"] = oneLine(v, 200) }
if let v = obj["prompt"] as? String { out["prompt"] = oneLine(v, 160) }
if let v = obj["last_assistant_message"] as? String { out["last_message"] = clip(v, 1200) }
if let tool = obj["tool_name"] as? String { out["detail"] = summarize(tool, obj["tool_input"] as? [String: Any]) }

let term = findTerminal()
if let t = term.tty { out["tty"] = t }
if let p = term.claudePID { out["claude_pid"] = Int(p) }

guard var line = try? JSONSerialization.data(withJSONObject: out) else { exit(0) }
line.append(0x0A)

let dir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Claude Dock/events", isDirectory: true)
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let safe = String(sid.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" ? Character($0) : "_" })
let path = dir.appendingPathComponent(safe + ".jsonl").path
let fd = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
if fd >= 0 {
    // One write() of a short line with O_APPEND, so concurrent hooks don't interleave.
    _ = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    close(fd)
}
exit(0)
