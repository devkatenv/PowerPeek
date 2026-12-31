#!/bin/bash
set -euo pipefail
cd "$(cd "$(dirname "$0")" && pwd)"
if [[ "$(uname -s)" != Darwin ]]; then echo "Run on macOS." >&2; exit 1; fi
app="$PWD/PowerPeekv4.app"
if [[ ! -d "$app" ]]; then
    app="$HOME/Applications/PowerPeekv4.app"
fi
if [[ ! -d "$app" ]]; then
    app="/Applications/PowerPeekv4.app"
fi
if [[ ! -d "$app" ]]; then echo "PowerPeekv4.app not found next to this script or in ~/Applications or /Applications." >&2; exit 1; fi
bin="$app/Contents/MacOS/PowerPeekv4"
file "$bin"
codesign --verify --strict "$app"
"$bin" --check | tee "$PWD/PowerPeekv4-check-$(uname -m).txt"
