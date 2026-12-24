# Changelog

All notable changes to **Gemini Usage** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.2] - 2026-12-24

### Changed
- Changed the default menu bar sub-label to lowercase `agy` for better visual balance under the menu bar gauge (keeping `AGY`, `A`, `a`, `Gem`, and `Week / 5h` selectable).
- Updated README menu bar preview asset to showcase the `agy` default label.

## [1.0.1] - 2026-12-24

### Changed
- Changed the default menu bar sub-label from `A` to `AGY` (Antigravity), while keeping `agy`, `A`, `a`, `Gem`, and `Week / 5h` selectable.
- Updated README menu bar preview asset to showcase the new `AGY` default label.

### Fixed
- Added an explicit initializer to `HeaderIconButton` in `PopoverContentView.swift` for Swift 6.3+ source compatibility.

## [1.0.0] - 2026-12-13

### Added
- Native macOS menu bar utility (`LSUIElement`, zero Dock clutter, zero external Swift dependencies) built with Swift, SwiftUI, and AppKit for macOS 14+.
- Real-time quota monitoring for **Weekly** (`7d`) and **Session** (`5h`) rolling limits via the unmodified official `agy usage --json` CLI command (`0` token consumption, zero OAuth token extraction).
- Retina menu bar battery gauge with dynamic health colors (Emerald, Amber, Coral Red), **sweet-spot linear time-pacing tick marker**, customizable sub-labels (`A`, `a`, `agy`, `Gem`, `Week / 5h`), Ring and Compact display styles, and Dual (`5h + Week`) side-by-side mode.
- Dark vibrant macOS HUD popover featuring `All models` (Weekly) and `Session` (`5h`) quota cards with reset countdowns and window pacing ticks.
- Read-only local transcript telemetry card (`Local Activity`) aggregating 5-hour and 7-day turns and active tokens across **Antigravity Desktop** (`~/.gemini/antigravity/brain`) and **`agy` CLI** (`~/.gemini/antigravity-cli/brain`), including a proportional model-family bar (`Carbon`, `Neon`, `Hydrogen`) and a 7-day spark chart.
- Built-in **Keep Mac Awake** (`caffeinate -di`) toggle for unattended agent workflows, **Launch at Login** (`SMAppService`), custom `agy` binary picker, and `% Used` / `% Left` toggle.
- Reproducible CLI build system (`Scripts/build_app.sh`, `Scripts/package_release.sh`, `Scripts/audit_privacy.sh`) supporting both full Xcode and lightweight Command Line Tools, Universal (`arm64` + `x86_64`) binaries, and automated privacy/path audits.
