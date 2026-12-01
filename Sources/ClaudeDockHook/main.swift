// claude-dock-hook: Claude Code runs this (async) on hook events. It reads the event JSON on
// stdin, boils it down to a short summary (HookLine), and appends one line to
// ~/Library/Application Support/Claude Dock/events/<session_id>.jsonl.
// It must never get in Claude's way, so every failure path just exits 0.
import ClaudeProcess
import Darwin
import Foundation

let input = FileHandle.standardInput.readDataToEndOfFile()
guard let event = (try? JSONSerialization.jsonObject(with: input)) as? [String: Any] else { exit(0) }

let term = ClaudeProcess.claudeAbove(getppid())
let summary = HookLine.make(event, ts: Date().timeIntervalSince1970, tty: term.tty, claudePID: term.claude)
guard var line = try? JSONSerialization.data(withJSONObject: summary) else { exit(0) }
line.append(0x0A)

let dir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Claude Dock/events", isDirectory: true)
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let file = dir.appendingPathComponent(HookLine.fileName(summary["session_id"] as? String ?? "unknown")).path
let fd = open(file, O_WRONLY | O_APPEND | O_CREAT, 0o644)
if fd >= 0 {
    // One write() of a short line with O_APPEND, so concurrent hooks don't interleave.
    _ = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    close(fd)
}
exit(0)
