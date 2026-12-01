#!/bin/bash
# Run the tests (Swift Testing). Extra arguments go to `swift test`, e.g. scripts/tests.sh --filter Peek
#
# With only the Command Line Tools installed (no Xcode), `swift test` can't find Swift Testing's
# macro plugin, which sits in a "testing" subfolder the compiler doesn't search. Point it there.
set -euo pipefail
cd "$(dirname "$0")/.."
DEV="$(xcode-select -p)"
args=()
for dir in "$DEV/usr/lib/swift/host/plugins/testing" \
           "$DEV/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins/testing"; do
    if [ -d "$dir" ]; then
        args+=(-Xswiftc -plugin-path -Xswiftc "$dir")
        break
    fi
done
exec swift test ${args[@]+"${args[@]}"} "$@"
