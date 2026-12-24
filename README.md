<div align="center">
  <img src="docs/assets/app-icon.png" width="108" height="108" alt="Gemini Usage Icon" />
  <h1>Gemini Usage</h1>
  <p><strong>Native macOS menu bar monitor for Google Antigravity &amp; Gemini plan quotas</strong></p>
  <p>
    <img src="https://img.shields.io/badge/platform-macOS%2014%2B-111111?style=flat-square&logo=apple" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/swift-5.10%2B%20%7C%206.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" />
    <img src="https://img.shields.io/badge/dependencies-zero-30D158?style=flat-square" alt="Zero Dependencies" />
    <img src="https://img.shields.io/badge/privacy-100%25%20local-38BDF8?style=flat-square" alt="100% Local" />
    <img src="https://img.shields.io/badge/license-MIT-A855F7?style=flat-square" alt="MIT License" />
  </p>
</div>

---

**Gemini Usage** is a lightweight, zero-dependency native macOS status bar utility (`LSUIElement`, no Dock icon) that gives you glanceable visibility into your **5-hour session** and **weekly** Google Antigravity / Gemini usage limits—complete with a **sweet-spot time-pacing marker** right in the menu bar and a dark vibrant macOS HUD popover.

<div align="center">
  <p><img src="docs/assets/menubar-preview.png" width="320" alt="Menu Bar Gauge States with Sweet-Spot Marker" /></p>
  <p><img src="docs/assets/popover-preview.png" width="320" alt="Gemini Usage Dark HUD Popover" /></p>
</div>

## Highlights

- **Glanceable Menu Bar Gauge + Sweet-Spot Marker:** Displays a Retina battery progress gauge above a clean Regular-weight identifier (`AGY`, `agy`, `A`, `a`, `Gem`, or `Week / 5h`) with a high-contrast vertical **sweet-spot pacing bar** showing exactly how much quota corresponds to elapsed time in the active window—no click needed.
- **Multiple Menu Bar Styles:** Switch in one click between **Battery + Label**, **Battery + Percentage**, **Ring Gauge + Percentage**, **Compact Text**, or **Dual (`5h + Week`)** side-by-side gauges.
- **Unified Desktop + `agy` CLI Quota:** Tracks your real account quota across both **Antigravity Desktop / IDE** and **`agy` CLI** terminal workflows, with dynamic health colors (Emerald `<60%`, Amber `60–84%`, Coral Red `≥85%` or over-pace) and exact reset countdowns.
- **Local Read-Only Model & Daily Telemetry:** Aggregates 5-hour and 7-day turns and active tokens across **Carbon**, **Neon**, and **Hydrogen** model families with a proportional multi-segment bar, Desktop vs. CLI turn split, and a 7-day spark chart.
- **Keep Mac Awake (`caffeinate`) & Launch at Login:** Built-in coffee-cup toggle prevents macOS idle sleep during long multi-agent runs, paired with native `SMAppService` login-item registration.

## Privacy & Terms of Service Compliance

Unlike third-party tools that extract internal OAuth tokens from the macOS Keychain or probe undocumented localhost ports (which violates Section 6 of the Antigravity Terms of Service), **Gemini Usage** uses **100% documented, official local interfaces**:

1. **Official Unmodified CLI Subcommand (`agy usage --json`):** Executes your installed `agy` CLI binary at gentle, debounced intervals (`0` token cost) to read official `remaining_fraction` and `reset_time` buckets.
2. **Read-Only Local Transcripts:** Computes model-family token breakdowns locally from `~/.gemini/antigravity/brain/*/.system_generated/logs/transcript.jsonl` and `~/.gemini/antigravity-cli/brain/*/.system_generated/logs/transcript.jsonl` without modifying files or storing prompt contents.
3. **Zero External Network Calls:** No analytics, no remote servers, no third-party Swift packages, and no telemetry ever leave your Mac.

## Requirements

- **macOS 14.0 (Sonoma)** or later (Apple Silicon & Intel supported)
- **[Antigravity CLI (`agy`)](https://antigravity.google/docs/cli/reference)** installed and signed in (`agy login`), typically at `~/.local/bin/agy` or `/opt/homebrew/bin/agy`
- **To build from source:** Apple Command Line Tools (`xcode-select --install`) — *full 15 GB Xcode installation is NOT required*

## Installation

### Option 1 — Download Prebuilt Release

1. Download `GeminiUsage-v1.0.1-macos-universal.zip` from [**Releases**](https://github.com/redcpp/GeminiUsage/releases/latest).
2. Unzip and move **`Gemini Usage.app`** to `/Applications`.
3. If macOS Gatekeeper prompts on first open (ad-hoc signed open-source build), remove quarantine once and launch:
   ```zsh
   xattr -dr com.apple.quarantine "/Applications/Gemini Usage.app"
   open "/Applications/Gemini Usage.app"
   ```

### Option 2 — Build & Install from Source (10 Seconds)

```zsh
git clone https://github.com/redcpp/GeminiUsage.git
cd GeminiUsage

# Build native .app and copy directly to /Applications/Gemini Usage.app
make install
open "/Applications/Gemini Usage.app"
```

To build a **Universal (`arm64` + `x86_64`)** distributable `.zip` with SHA-256 checksum and run the automated privacy audit:

```zsh
make release
```

## Project Structure

```text
GeminiUsage/
├── Info.plist                     # LSUIElement menu bar bundle configuration
├── Makefile                       # build, install, test, assets, audit, release
├── Package.swift                  # SwiftPM manifest (zero external dependencies)
├── Scripts/
│   ├── audit_privacy.sh           # Scans source, git history & Mach-O strings for leaks
│   ├── build_app.sh               # Native / Universal compiler + ICNS packager + codesign
│   ├── generate_icon.swift        # Pure CoreGraphics vector AppIcon (.icns) generator
│   └── package_release.sh         # Builds release ZIP + SHA-256 checksum
└── Sources/GeminiUsage/
    ├── GeminiUsageApp.swift       # Accessory app delegate & headless test/asset runner
    ├── Models/
    │   └── UsageModels.swift      # Codable schemas, pacing math & user preferences
    ├── Services/
    │   ├── AgyQuotaService.swift  # Non-deadlocking `agy usage --json` runner & disk cache
    │   ├── KeepAwakeManager.swift # `caffeinate -di` & SMAppService Launch at Login
    │   ├── LocalTranscriptScanner.swift # Read-only JSONL mtime-cached scanner
    │   └── UsageStore.swift       # MainActor state store & smart debounced refresh loop
    ├── MenuBar/
    │   ├── StatusBarController.swift    # NSStatusItem & downward dark-vibrancy NSPopover
    │   └── StatusIconRenderer.swift     # Retina battery, sweet-spot tick & ring renderer
    └── Views/
        ├── LocalTelemetryCardView.swift # Multi-segment model bar & 7-day spark chart
        ├── PopoverContentView.swift     # Dark HUD header, quick menu & card stack
        ├── QuotaCardView.swift          # Weekly / 5h quota cards with pacing ticks
        └── SettingsInlineView.swift     # Compact inline preferences & `agy` path picker
```

## Configuration & Shortcuts

- **Click the status bar icon:** Opens the dark vibrant HUD popover directly beneath the menu bar.
- **Click `Gemini Usage ⌄`:** Quick menu to switch the tracked menu bar metric (`Weekly`, `Session 5h`, `Auto Highest %`, or `Dual 5h + Week`), change the sub-label (`AGY`, `agy`, `A`, `a`, `Gem`, `Week / 5h`), or toggle `% Used` vs. `% Left`.
- **Right-click the status bar icon:** Context menu for instant refresh (`⌘R`), Keep Mac Awake, or Quit (`⌘Q`).
- **Custom `agy` path:** If `agy` is installed outside standard `PATH` locations, open **Preferences (`⚙`) → `Locate…`** to pick the binary in Finder.

## License

Released under the [MIT License](./LICENSE).
