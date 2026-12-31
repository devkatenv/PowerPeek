#!/bin/bash
# Select the host's actual CPU, even if the shell itself is translated by Rosetta.
select_architecture() {
    local machine="${1:-}" arm64_capable="${2:-0}"
    case "$machine:$arm64_capable" in
        arm64:*|aarch64:*|x86_64:1) printf '%s\n' arm64 ;;
        x86_64:*) printf '%s\n' x86_64 ;;
        *) printf 'Unsupported Mac CPU architecture: %s\n' "$machine" >&2; return 1 ;;
    esac
}
