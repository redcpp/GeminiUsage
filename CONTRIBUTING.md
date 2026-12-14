# Contributing to Gemini Usage

Thank you for your interest in improving **Gemini Usage**!

## Core Architectural Principles

Every contribution must uphold three non-negotiable rules:

1. **Strict Compliance with Google Terms of Service:**
   - **Never** extract, read, copy, or reuse OAuth credentials, cookies, or Keychain secrets.
   - **Never** probe undocumented localhost sockets, ports, or private RPC methods.
   - Always rely strictly on the unmodified official `agy usage --json` subcommand and read-only local `.jsonl` conversation logs.
2. **100% Local & Zero Telemetry:**
   - Do not introduce external network requests, analytics SDKs, crash telemetry, or third-party Swift package dependencies.
3. **Lightweight Toolchain Compatibility:**
   - The project compiles cleanly with either full **Xcode** or macOS **Command Line Tools** (`xcode-select --install`). Avoid external Swift macro plugins not shipped in Command Line Tools.

## Development Workflow

```zsh
# Build native .app bundle into ./dist/Gemini Usage.app
make build

# Run headless smoke test
make test

# Run automated privacy, secret, and path leak audit
make audit

# Build Universal (arm64 + x86_64) release archive
make release
```

## Pull Request Checklist

- [ ] `make test` succeeds cleanly with zero compiler warnings.
- [ ] `make audit` passes with zero hardcoded user paths or personal identifiers.
- [ ] UI changes preserve native macOS dark HUD vibrancy, `0.5pt` Retina hairlines, and compact menu bar proportions.
