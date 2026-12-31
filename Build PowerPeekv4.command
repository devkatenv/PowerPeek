#!/bin/bash
set -Eeuo pipefail
cd "$(cd "$(dirname "$0")" && pwd)"
root="$PWD"
if [[ "$(uname -s)" != Darwin ]]; then
    echo "PowerPeekv4 must be built on macOS with Apple's Command Line Tools." >&2
    exit 1
fi

log="$root/PowerPeekv4-build.log"
exec > >(tee "$log") 2>&1
trap 'code=$?; echo; echo "BUILD FAILED (exit $code, line $LINENO): $BASH_COMMAND"; echo "Please send this log: $log"; exit "$code"' ERR

mode=native
install=0
launch=0
for arg in "$@"; do
    case "$arg" in
        --native) mode=native ;;
        --universal) mode=universal ;;
        --install) install=1 ;;
        --launch) launch=1 ;;
        *) echo "Usage: $0 [--native|--universal] [--install] [--launch]" >&2; exit 2 ;;
    esac
done
source "$root/Source/architecture.sh"
source "$root/Source/verify_architecture.sh"
arm64_capable="$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null || true)"
native="$(select_architecture "$(uname -m)" "$arm64_capable")"
if [[ "$mode" == universal ]]; then
    cpus=(arm64 x86_64)
else
    cpus=("$native")
fi
echo "PowerPeekv4 version 4.0 — native-aware builder"
echo "Host CPU: $native | Build mode: $mode | Requested architecture(s): ${cpus[*]}"
sw_vers
if ! xcode-select -p >/dev/null 2>&1; then
    echo "Install Apple's Command Line Tools: xcode-select --install"
    echo "When installation finishes, run this script again."
    exit 1
fi
if ! xcrun --sdk macosx --find swiftc >/dev/null 2>&1; then
    echo "Apple Swift compiler not found. Install or update Command Line Tools."
    exit 1
fi
sdk="$(xcrun --sdk macosx --show-sdk-path)"
echo "SDK: $sdk"
xcrun --sdk macosx swiftc --version
# Stage compilation and signing outside iCloud Drive or other synced folders.
work="$(mktemp -d "${TMPDIR:-/tmp}/powerpeek-build.XXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/PowerPeekv4.app"
bin="$app/Contents/MacOS/PowerPeekv4"
mkdir -p "$app/Contents/MacOS"
cp "$root/Source/Info.plist" "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
bash "$root/Tests/test_architecture.sh"
bash "$root/Tests/test_lipo_order.sh"
xcrun --sdk macosx clang -target "$native-apple-macosx12.0" -isysroot "$sdk" \
    -std=c11 -Wall -Wextra -Werror "$root/Tests/test_smc_decode.c" -o "$work/test_smc_decode"
/usr/bin/arch "-$native" "$work/test_smc_decode"
xcrun --sdk macosx clang -target "$native-apple-macosx12.0" -isysroot "$sdk" \
    -std=c11 -Wall -Wextra -Werror "$root/Tests/test_usage_math.c" -o "$work/test_usage_math"
/usr/bin/arch "-$native" "$work/test_usage_math"
slices=()
for cpu in "${cpus[@]}"; do
    target="$cpu-apple-macosx12.0"
    echo "Compiling $cpu (macOS 12.0+)..."
    xcrun --sdk macosx clang -target "$target" -isysroot "$sdk" -O2 -std=c11 -Wall -Wextra \
        -c "$root/Source/sensors.c" -o "$work/sensors-$cpu.o"
    xcrun --sdk macosx clang -target "$target" -isysroot "$sdk" -O2 -std=c11 -Wall -Wextra \
        -c "$root/Source/usage.c" -o "$work/usage-$cpu.o"
    xcrun --sdk macosx swiftc -target "$target" -sdk "$sdk" -swift-version 5 -O \
        -import-objc-header "$root/Source/sensors.h" -module-cache-path "$work/cache-$cpu" \
        "$root/Source/PowerPeek.swift" "$work/sensors-$cpu.o" "$work/usage-$cpu.o" \
        -framework AppKit -framework IOKit -framework CoreFoundation -o "$work/PowerPeekv4-$cpu"
    slices+=("$work/PowerPeekv4-$cpu")
done
if [[ "$mode" == universal ]]; then
    xcrun lipo "${slices[@]}" -create -output "$bin"
else
    # No cross-compilation and no lipo merge for the normal native build.
    cp "${slices[0]}" "$bin"
fi
chmod +x "$bin"
verify_binary_architectures "$bin" "${cpus[@]}"
for cpu in "${cpus[@]}"; do
    minimum="$(xcrun otool -arch "$cpu" -l "$bin" | awk '/LC_BUILD_VERSION/{found=1;next} found && /minos/ && !printed{print $2;printed=1}')"
    if [[ "$minimum" != 12 && "$minimum" != 12.0 && "$minimum" != 12.0.0 ]]; then
        echo "Unexpected deployment target for $cpu: ${minimum:-missing}" >&2
        exit 1
    fi
    echo "$cpu minimum macOS: $minimum"
done
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
/usr/bin/arch "-$native" "$bin" --self-test
echo "Collecting live hardware readings from this Mac..."
/usr/bin/arch "-$native" "$bin" --check | tee "$work/PowerPeekv4-check.txt"
if [[ -e "$root/PowerPeekv4.app" ]]; then
    backup="$root/PowerPeekv4-previous-$(date +%Y%m%d-%H%M%S).app"
    mv "$root/PowerPeekv4.app" "$backup"
    echo "Previous app retained at $backup"
fi
mv "$app" "$root/PowerPeekv4.app"
cp "$work/PowerPeekv4-check.txt" "$root/PowerPeekv4-check.txt"
echo
echo "SUCCESS — $mode build for ${cpus[*]}; signed and native logic tested."
echo "App: $root/PowerPeekv4.app"
echo "Hardware check: $root/PowerPeekv4-check.txt"
echo "Build log: $log"
destination="$root/PowerPeekv4.app"
if [[ "$install" == 1 ]]; then
    mkdir -p "$HOME/Applications"
    destination="$HOME/Applications/PowerPeekv4.app"
    staged="$HOME/Applications/.PowerPeekv4-install-$$.app"
    # Copy/verify the bundle before touching any installed version.
    /usr/bin/ditto "$root/PowerPeekv4.app" "$staged"
    codesign --verify --strict "$staged"
    if [[ -e "$destination" ]]; then
        backup="$HOME/Applications/PowerPeekv4-previous-$(date +%Y%m%d-%H%M%S)-$$.app"
        mv "$destination" "$backup"
        echo "Previous installed app retained at $backup"
    fi
    mv "$staged" "$destination"
    echo "Installed: $destination"
fi
echo "Quit older PowerPeek versions first; then open this app."
if [[ "$launch" == 1 ]]; then
    open "$destination"
fi
