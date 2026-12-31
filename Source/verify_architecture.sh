#!/bin/bash
# Apple's older lipo (notably Ventura CLT 14.x) treats every token after
# -verify_arch as an architecture flag, including a filename. Always supply
# the Mach-O file before the command, then the required architecture(s).
verify_binary_architectures() {
    local binary="$1"
    shift
    local actual
    xcrun lipo "$binary" -verify_arch "$@" || return 1
    actual="$(xcrun lipo "$binary" -archs)" || return 1
    printf 'Verified architecture(s): %s\n' "$actual"
}
