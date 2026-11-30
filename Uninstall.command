#!/bin/bash
# Double-click to remove Claude Dock: its hooks, the app, its login item, settings and event files.
# A log is kept in ~/Library/Logs/Claude Dock install.log.
cd "$(dirname "$0")" || exit 1
LOG="$HOME/Library/Logs/Claude Dock install.log"
APP="$HOME/Applications/Claude Dock.app"
ID="com.ken.claude-dock"
mkdir -p "$(dirname "$LOG")"
read -r -p "Remove Claude Dock and its Claude Code hooks? [y/N] " answer
case "$answer" in [yY]*) ;; *) echo "Nothing changed."; exit 0 ;; esac
{
    echo "== Claude Dock uninstall, $(date)"
    python3 scripts/install-hooks.py --remove
    pkill -x ClaudeDock 2>/dev/null && sleep 0.5
    [ -x "$APP/Contents/MacOS/ClaudeDock" ] && "$APP/Contents/MacOS/ClaudeDock" --unregister-login-item
    rm -rf "$APP" "$HOME/Library/Application Support/Claude Dock"
    defaults delete "$ID" 2>/dev/null
    tccutil reset AppleEvents "$ID" >/dev/null 2>&1
    echo "Removed Claude Dock."
} 2>&1 | tee -a "$LOG"
