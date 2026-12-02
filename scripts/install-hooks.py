#!/usr/bin/env python3
"""Add Claude Dock's status hooks to ~/.claude/settings.json (or take them out with --remove).

Every status hook is async, so it never slows Claude down; it just appends a line to
~/Library/Application Support/Claude Dock/events/. One more SessionStart hook (not async, a few
milliseconds) hands Claude a short note asking it to report its steps, but only while that option is
on in Claude Dock's menu; otherwise it prints nothing.

Before changing anything it copies settings.json to
~/.claude/settings.json.before-<change>-<date> (or into --backup-dir DIR).
Running it again is safe: it replaces its own entries and leaves every other hook alone.

    python3 scripts/install-hooks.py                 # install
    python3 scripts/install-hooks.py --remove        # uninstall
    python3 scripts/install-hooks.py --backup-dir ~/Backups
"""
import argparse
import datetime
import json
import os
import shutil

HOME = os.path.expanduser("~")
SETTINGS = os.path.join(HOME, ".claude", "settings.json")
HOOK = os.path.join(HOME, "Applications", "Claude Dock.app", "Contents", "MacOS", "claude-dock-hook")
COMMAND = '"$HOME/Applications/Claude Dock.app/Contents/MacOS/claude-dock-hook"'
MARK = "claude-dock-hook"
EVENTS = [
    "SessionStart", "UserPromptSubmit", "PreToolUse", "PermissionRequest", "PostToolUse",
    "PostToolUseFailure", "PermissionDenied", "Notification", "Elicitation", "ElicitationResult",
    "PreCompact", "Stop", "StopFailure", "SessionEnd",
]


def main() -> None:
    ap = argparse.ArgumentParser(description="Install or remove Claude Dock's Claude Code hooks.")
    ap.add_argument("--remove", action="store_true", help="take the hooks out again")
    ap.add_argument("--backup-dir", help="where to put the settings.json backup (default: next to it)")
    args = ap.parse_args()

    if not args.remove and not os.path.exists(HOOK):
        print(f"Note: {HOOK} isn't there yet. Run scripts/build.sh --install first,\n"
              "or Claude Code will report a failing hook until the app is installed.")

    if os.path.exists(SETTINGS):
        with open(SETTINGS) as f:
            data = json.load(f)
        stamp = datetime.date.today().strftime("%Y%m%d")
        change = "remove-claude-dock-hooks" if args.remove else "claude-dock-hooks"
        if args.backup_dir:
            folder = os.path.expanduser(args.backup_dir)
            os.makedirs(folder, exist_ok=True)
            backup = os.path.join(folder, f"claude-settings.json.before-{change}-{stamp}")
        else:
            backup = f"{SETTINGS}.before-{change}-{stamp}"
        if not os.path.exists(backup):
            shutil.copy2(SETTINGS, backup)
            print(f"Backed up settings to {backup}")
    elif args.remove:
        print(f"No {SETTINGS}, so there's nothing to remove.")
        return
    else:
        os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
        data = {}

    hooks = data.get("hooks", {})
    # Take out any earlier Claude Dock entries, keeping everything else exactly as it was.
    for event in list(hooks):
        groups = []
        for group in hooks[event]:
            kept = [h for h in group.get("hooks", []) if MARK not in h.get("command", "")]
            if kept:
                groups.append({**group, "hooks": kept})
        if groups:
            hooks[event] = groups
        else:
            del hooks[event]

    if not args.remove:
        for event in EVENTS:
            hooks.setdefault(event, []).append({"hooks": [{"type": "command", "command": COMMAND, "async": True}]})
        hooks["SessionStart"].append({"hooks": [{"type": "command", "command": COMMAND + " --context", "timeout": 5}]})

    if hooks:
        data["hooks"] = hooks
    else:
        data.pop("hooks", None)

    tmp = SETTINGS + ".claude-dock.tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp, SETTINGS)
    print(("Removed" if args.remove else "Installed") + f" Claude Dock hooks in {SETTINGS}")


if __name__ == "__main__":
    main()
