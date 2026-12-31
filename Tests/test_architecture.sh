#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ../Source/architecture.sh
[[ "$(select_architecture arm64 1)" == arm64 ]]
[[ "$(select_architecture arm64 0)" == arm64 ]]
[[ "$(select_architecture x86_64 1)" == arm64 ]] # Apple Silicon under Rosetta
[[ "$(select_architecture x86_64 0)" == x86_64 ]]
[[ "$(select_architecture x86_64 '')" == x86_64 ]]
if select_architecture ppc 0 >/dev/null 2>&1; then
    echo "Unsupported architecture unexpectedly accepted" >&2
    exit 1
fi
echo "Architecture selection tests passed (Apple Silicon, Intel, translated shell)."
