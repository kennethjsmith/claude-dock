#!/bin/bash
# Build "Claude Dock.app" into build/. With --install, also copy it to ~/Applications and (re)start it.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP="build/Claude Dock.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/ClaudeDock "$APP/Contents/MacOS/ClaudeDock"
cp .build/release/claude-dock-hook "$APP/Contents/MacOS/claude-dock-hook"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature with a designated requirement that names only the bundle id, so macOS can keep
# the "control Terminal" permission across rebuilds instead of asking again each time.
codesign --force -s - "$APP/Contents/MacOS/claude-dock-hook"
codesign --force -s - -i com.ken.claude-dock -r='designated => identifier "com.ken.claude-dock"' "$APP"
echo "Built $APP"

if [ "${1:-}" = "--install" ]; then
    DEST="$HOME/Applications/Claude Dock.app"
    pkill -x ClaudeDock 2>/dev/null && sleep 0.5 || true
    rm -rf "$DEST"
    mkdir -p "$HOME/Applications"
    ditto "$APP" "$DEST"
    open "$DEST"
    echo "Installed and started $DEST"
fi
