# PowerPeek build instructions for coding assistants

This is a native macOS utility (Swift/AppKit plus a small C bridge). Use the existing build script; do not substitute Swift Package Manager, Homebrew, a different OS, or a privileged process.

- Inspect the README and source. The supported deployment target is macOS 12.0+, with native x86_64 and arm64 builds.
- On macOS check `xcode-select -p` and `xcrun --sdk macosx --find swiftc`. If Command Line Tools are missing, ask the user to run `xcode-select --install` and finish installation. Do not install anything else.
- From repository root: `bash "./Build PowerPeekv4.command" --install`. Build-only: omit --install. If the user requested launch, ensure older PowerPeek versions are quit and add --launch or use `open "$HOME/Applications/PowerPeekv4.app"`.
- If asked for a universal bundle use --universal, otherwise let the script select architecture. Do not use Rosetta for normal launches.
- Verify the build exit status, signature, architecture, and native self-test outputs. Run `bash "./Check PowerPeekv4.command"` for hardware diagnostics. Do not claim an AppleSmartBattery/SMC value works until checked on physical hardware.
- Do not bypass Gatekeeper, use sudo, change battery settings, or write to SMC. Missing telemetry must be shown unavailable; do not turn charger capacity into live input. Preserve labels on estimates.
- For failures inspect PowerPeekv4-build.log and report actual errors. Tests of portable logic can run on Linux, but macOS builds must be performed with the Apple SDK.
- Do not commit local builds, check reports, build logs, credentials or personal data.
