# Claude Dock

A hidden sidebar on the left edge of the screen for your Claude Code sessions in macOS Terminal.
Touch the left edge with the mouse and it slides out, like the Dock: one row per session, showing what
it's doing and for how long. Click a row to jump to that Terminal tab. Right-click a row for more.

When a session needs you, a small tab for it **peeks out of the left edge and slowly undulates
until you deal with it**. It never times out. Approvals and questions stay out until they're answered.
"Done" and "error" go away once you've looked at that tab. To avoid screen burn-in, the peek tabs
keep moving: they breathe in and out of the edge, and the whole strip drifts slowly up and down.

<p>
  <img src="docs/glass.jpg" alt="Glass skin: the panel and the peek tabs" width="100%">
</p>
<p>
  <img src="docs/midnight.jpg" alt="Midnight skin" width="32%">
  <img src="docs/daylight.jpg" alt="Daylight skin" width="32%">
  <img src="docs/neon.jpg" alt="Neon skin" width="32%">
</p>

| Status | Meaning | Stays flagged until |
|---|---|---|
| **Needs approval** | A permission dialog is waiting (shows the tool and command) | You approve or reject it |
| **Question** | Claude asked you something (AskUserQuestion, or an MCP tool asking for input) | You answer it |
| **Plan to review** | Claude finished a plan and wants a go-ahead | You respond |
| **Error** | The turn died on an API error (rate limit, auth, server) | You look at the tab |
| **Done** | Claude finished; shows the first line of its last message | You look at the tab |
| Working | Shows the current tool, e.g. `Bash: npm test` | (not flagged) |
| Idle | Nothing going on | (not flagged) |

**Dismissing without going to Terminal:** push a peek tab back into the edge. Drag it left with the
mouse, or swipe left with two fingers on a trackpad. You can also click the **×** that appears when you
hover over a tab, or right-click it. A short or sideways-only pull springs back. A dismissed "done" or
"error" counts as seen. A dismissed approval, question or plan stops peeking but stays flagged in the
panel until you answer it, and the next thing that needs you peeks out again. If you dismiss something
by mistake, right-click and choose **Bring back**. **Dismiss all** is in the same menu.

**Sounds:** a sound plays when a turn finishes (or fails) and another when Claude needs you, at most one
a second. Pick them, or turn them off, under **Sound when Claude finishes** and **Sound when Claude needs
you**; choosing one plays it. The list has macOS's alert sounds plus any sound file you put in
`~/Library/Sounds` (.aiff, .wav, .mp3, .m4a); **Add your own…** opens that folder.

Right-click the panel (or use the ≡ / ⋯ button) for **Skin**, **Large size**, **Peek out when Claude needs you**,
the two sounds, **Open at login**, and **Quit**.

Skins: retro **Amp Classic**, **Y2K Chrome**, **Bondi Blue** (beveled frames, LCD lists, pixel fonts, a
spectrum visualizer that dances while anything is working); modern **Glass**, **Midnight**, **Daylight**,
**Neon**.

## Install

You need macOS 14 or newer, the Xcode Command Line Tools (for Swift 5.9 or newer; `git` needs them too),
and Claude Code running in **Terminal.app**.

```sh
git clone https://github.com/kennethjsmith/claude-dock.git
```

Then double-click **`Install.command`** in the `claude-dock` folder (or run `./Install.command`). It:

1. builds `Claude Dock.app` from source and copies it to `~/Applications`,
2. adds its hooks to `~/.claude/settings.json` (after copying that file to
   `settings.json.before-claude-dock-hooks-<date>` next to it),
3. starts it, and turns on Open at login.

The first time, macOS asks whether Claude Dock may control Terminal: click **OK**. It needs that to read
the tab titles and to switch tabs (if you refuse, the panel shows an "Allow Terminal access" button that
takes you to the setting). Claude sessions that are already open start reporting the next time they do
something.

**Update:** `git pull`, then double-click `Install.command` again.
**Remove:** double-click `Uninstall.command`. It takes the hooks out, deletes the app, its login item,
its settings and its event files, and resets the Terminal permission.

Installing by hand instead:

```sh
scripts/build.sh --install                 # build, copy to ~/Applications, start
python3 scripts/install-hooks.py           # add the hooks (--backup-dir DIR to keep the backup elsewhere)
python3 scripts/install-hooks.py --remove  # take them out
```

Building locally means there's no download quarantine and no Gatekeeper prompt. The app is signed ad hoc
with a designated requirement of just its bundle id, so the Terminal permission survives rebuilds.

## Privacy

Nothing leaves your Mac. Each hook event appends one line to
`~/Library/Application Support/Claude Dock/events/<session>.jsonl`: the event type, the tool and a short
summary of its input (a Bash command, a file name, a search pattern), the start of your prompt, and the
start of Claude's last message. The app deletes files older than three days.

## How it knows

Three sources, merged once a second (`SessionStore.swift`):

1. **Hooks** (`claude-dock-hook`, all `async` so they never slow Claude down). This is the only way to
   tell an approval from a question from "done", and it carries the details (tool, command, Claude's last
   message, error type). Hooks have no terminal of their own, so the hook walks up the process tree to the
   `claude` process and records its tty, which is how events get matched to Terminal tabs.
2. **Terminal tab titles**, read with raw Apple Events (`TerminalBridge.swift`). Claude Code puts ✳ in the
   title when idle *and while a permission dialog is up*, and a spinner (◐ ◑) while working. So "approval
   pending, then the title spins again" means you approved it. This also covers sessions that started
   before the hooks were installed.
3. **The transcript tail**, for the two things no hook reports: you rejected a permission
   (`"toolDenialKind"`) or pressed Esc (`[Request interrupted by user`).

Without the hooks (for example where managed settings don't allow them) it still lists every session and
shows working and done from the tab titles, but can't tell an approval from a question.

Running `claude` processes come from `sysctl` (`Sources/ClaudeProcess`, shared by the app and the hook).
The native installer's process is named after its version, e.g. `2.1.332`, so it's matched by its path
`~/.local/share/claude/versions/`. What's been checked is remembered per process id *and* name: a claude
started in a new tab is briefly the shell that's about to become it, under the same id.

Why raw Apple Events and not AppleScript: `NSAppleScript` off the main thread spins the main run loop
from the wrong thread (timers fired on a background thread and crashed), and the per-tab AppleScript
took ~750 ms. Five bulk `get` events take ~40 ms on a background queue.

## Limitations

- Terminal.app only. Sessions in other terminal apps are listed but can't be focused, and get no
  title-based status.
- It reads Claude Code's tab-title glyphs and transcript markers, which aren't a public interface, so a
  Claude Code update can break part of the detection.
- Approval detection has been checked with simulated hook events more than with real prompts.

## Development

```sh
swift build
scripts/tests.sh                             # the tests (Swift Testing); extra arguments go to swift test
scripts/tests.sh --filter SessionStore
.build/debug/ClaudeDock --dump 5             # print what detection sees, once a second
.build/debug/ClaudeDock --snapshot <dir>     # render every skin (panel + peek tabs) to PNGs
.build/debug/ClaudeDock --snapshot <dir> --large
.build/debug/ClaudeDock --focus /dev/ttys003 # bring that tab forward
.build/debug/ClaudeDock --swipe-test         # its own dock: fakes drags, swipes and × clicks on
                                             # whatever starts peeking, prints what's left each time
```

`scripts/tests.sh` exists because with only the Command Line Tools installed (no Xcode), plain
`swift test` can't find Swift Testing's macro plugin; the script points the compiler at it. The tests
cover the hook's summaries, the event state machine, how hooks, tab titles and transcripts merge into
one status (including what's flagged, what peeks and what makes a sound), dismissing and bringing back,
tab-title parsing, text formatting, the peek tabs' animation and gestures, panel and peek layout, process
detection, and `install-hooks.py` (run against a throwaway home folder).

## Files

- `Sources/ClaudeProcess/`: finding claude processes and their terminals (used by the app and the hook)
- `Sources/ClaudeDockHook/`: the hook (`HookLine.swift`: stdin JSON → one summarized line)
- `Sources/ClaudeDock/EventLog.swift`: reads event files; per-session state machine
- `Sources/ClaudeDock/TranscriptCheck.swift`: spots rejections and Esc in the transcript
- `Sources/ClaudeDock/TerminalBridge.swift`: Apple Events to Terminal
- `Sources/ClaudeDock/SessionStore.swift`: merges it all; attention/seen logic; sound cues
- `Sources/ClaudeDock/DockController.swift`: windows, edge reveal, peek strip, clicks, swipes, menu
- `Sources/ClaudeDock/PeekMotion.swift`: peek tab animation timing, gesture thresholds and layout
- `Sources/ClaudeDock/Sounds.swift`: the sound list and playback
- `Sources/ClaudeDock/PanelView.swift`, `Pixel.swift`, `Skins.swift`: the looks
- `Tests/ClaudeDockTests/`: the tests
- `scripts/build.sh`, `scripts/tests.sh`, `scripts/install-hooks.py`, `Install.command`, `Uninstall.command`

## Later

Other screen edges · loading classic `.wsz` skin files (their playlist-window bitmaps and colors map onto
this panel) · a global hotkey · focusing sessions in other terminal apps.

## License

MIT, see [LICENSE](LICENSE). This is a personal project, not affiliated with or endorsed by Anthropic.
"Claude" and "Claude Code" are trademarks of Anthropic.
