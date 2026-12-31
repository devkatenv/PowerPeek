#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ../Source/verify_architecture.sh
# Model the Ventura lipo argument parsing shown in the user's build log.
# This is a command-order regression test, not a real Mach-O inspection.
xcrun() {
    [[ "$1" == lipo ]] || return 9
    shift
    [[ "$1" == "/path with spaces/PowerPeekv4" ]] || return 8
    shift
    case "$1" in
        -verify_arch)
            shift
            [[ "$*" == "$EXPECTED_ARCHS" ]] || return 7 ;;
        -archs)
            [[ $# == 1 ]] || return 6
            printf '%s\n' "$EXPECTED_ARCHS" ;;
        *) return 5 ;;
    esac
}
EXPECTED_ARCHS=x86_64
verify_binary_architectures '/path with spaces/PowerPeekv4' x86_64
EXPECTED_ARCHS=arm64
verify_binary_architectures '/path with spaces/PowerPeekv4' arm64
EXPECTED_ARCHS="arm64 x86_64"
verify_binary_architectures '/path with spaces/PowerPeekv4' arm64 x86_64
if verify_binary_architectures '/path with spaces/PowerPeekv4' arm64 >/dev/null; then
    echo "Unexpected architecture verification success" >&2
    exit 1
fi
echo "Ventura lipo argument-order regression tests passed."
