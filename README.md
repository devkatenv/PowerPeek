# PowerPeek v4

A lightweight, read-only macOS menu bar utility for watching battery level, power flow, temperatures and system resource usage. Built in Swift/AppKit and C, with no third-party runtime dependencies.

## Features

- A live battery glyph with continuous fill and the same numeric percentage, based on the system's reported internal battery level.
- Live DC adapter input watts, reported adapter capacity, utilization, system load, signed battery charging/discharging power and cycle count.
- CPU and RAM usage, CPU/GPU/battery temperatures, thermal pressure and peak CPU temperature.
- Session power averages, ranges and energy (Wh), including separate adapter input statistics.
- Low-overhead native sampling: every 2 seconds with display awake, 30 seconds with display asleep, temperatures no more than every 5 seconds. Actual sleep is not monitored. Sleep and missing samples break the energy integration.
- No network, administrator service, kernel extension, battery controls or background subprocess polling.

## Compatibility

| | Intel MacBook (e.g. 2017 MacBook Pro A1708) | Apple Silicon MacBook (M1–M5 and newer) |
|---|---|---|
| Build target | x86_64, macOS 12+ | arm64, macOS 12+ |
| Battery % / cycles, CPU and RAM | System APIs | System APIs |
| Live adapter input | SMC PDTR; IORegistry fallback | IORegistry SystemPowerIn; SMC fallback |
| System load | SMC PSTR; IORegistry fallback | IORegistry SystemLoad; SMC fallback |

The deployment target is macOS Monterey 12.0 or later, including Ventura. The named hardware models are **targets, not an assertion of physical validation**. Apple does not guarantee the availability or meaning of private SMC/IORegistry sensors on every model and firmware version. When the live input is unavailable, a power-balance estimate may be shown with `~`, or `—` if there is insufficient information. The number in the adapter capacity row is **not** actual draw. Readings are on the Mac's DC side, not the AC wall outlet.

CPU usage (0–100%) is the busy fraction across all logical cores, from Mach host CPU counters over the refresh interval; the initial sample is unavailable. RAM is app + wired + compressed physical memory, excluding reclaimable cache and swap; it approximates Activity Monitor's Memory Used. Apple Silicon page size is detected rather than assumed.

## Build and install

1. Clone or download this repository and enter its root folder.
2. Make sure Apple's Command Line Tools are installed. If needed, run `xcode-select --install` and complete the macOS prompt. Full Xcode, Homebrew and CocoaPods are not required.
3. Quit any previously running PowerPeek versions.
4. Run:

```bash
bash "./Build PowerPeekv4.command" --install --launch
```

The script automatically detects the physical Mac CPU, even under Rosetta. It builds a native binary, performs tests, verifies the architecture and minimum deployment target, ad-hoc signs the app, verifies the signature, prints diagnostics and installs it to `~/Applications/PowerPeekv4.app`. No sudo or security-setting changes. Previous v4 app bundles are backed up before replacement. Locally built apps are not Apple-notarized; if macOS prompts you to approve opening your own build, use the ordinary macOS approval flow.

**Build only:** Double-click `Build PowerPeekv4.command`, or run it with no flags. The finished app is in the repository folder.

**Universal binary:** `bash "./Build PowerPeekv4.command" --universal` compiles and verifies both architectures. Requires a Mac toolchain with both targets available. Native mode is recommended unless you need to copy the very same binary between Macs.

**Diagnostics:** Run `bash "./Check PowerPeekv4.command"` or `~/Applications/PowerPeekv4.app/Contents/MacOS/PowerPeekv4 --check`. Send the resulting check report and build log when reporting a problem, after reviewing them. Do not commit local logs.

## How the power numbers work

- Live adapter input: `PowerTelemetryData.SystemPowerIn` (mW) or SMC `PDTR` (W).
- Battery power: signed battery current (mA) × battery voltage (mV) / 1,000,000; positive means charging.
- System load: `PowerTelemetryData.SystemLoad` (mW) or SMC `PSTR` (W).
- If only system load and battery power are known, approximate adapter input as their sum; if only adapter input and battery power are known, approximate system load as their difference. Estimates are explicitly marked; DC conversion losses and non-simultaneous sensor readings may cause differences.
- Adapter capacity: Apple's public external adapter details API (or registry AdapterDetails.Watts); not used to estimate real-time power.
- Session energy is an integration over valid monitored intervals, not a daily utility-meter reading. Adapter utilization may exceed 100% if the reported capacity or telemetry is inaccurate.
- Battery percentage: public IOKit power sources first, registry current/max ratio when necessary. The image and number use the same rounded value.

## Validation

The build script runs the portable C decoder/usage math tests, architecture and lipo regression tests, and native Swift self-tests. GitHub Actions is configured to compile and check both architectures on macOS hosts. Neither CI nor cross-compilation can validate physical sensors or UI rendering on every MacBook. On your Mac:
1. Compare the battery percentage and cycle count with macOS.
2. Plug/unplug the charger; inspect adapter input, capacity, and source.
3. Observe CPU/RAM alongside Activity Monitor, including a change in load.
4. Verify icon fill and numeric percentage change together, including dark/light menu bar.
5. Test sleep/wake and charge-limited idle operation.

## License

MIT. See [LICENSE](LICENSE).
