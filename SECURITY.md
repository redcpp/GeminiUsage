# Security & Privacy Policy

## Privacy Guarantees

**Gemini Usage** is designed from the ground up as a strictly local, personal macOS menu bar monitor:

- **Zero External Network Calls:** The application itself opens no network sockets and transmits zero telemetry, analytics, or crash reports.
- **Zero Credential Harvesting:** The application never reads Keychain items, browser cookies, or OAuth tokens. Quota snapshots are retrieved exclusively by invoking the user's own unmodified official `agy usage --json` CLI binary.
- **Read-Only Local File Access:** Local token and turn breakdowns are computed strictly in read-only mode from documented local `transcript.jsonl` files under `~/.gemini/antigravity/brain` and `~/.gemini/antigravity-cli/brain`. Conversation prompts and text contents are never stored, cached, or exported.
- **Path Masking:** Home directory prefixes are masked as `~` in UI displays, and release builds remap compiler source prefixes (`-file-prefix-map`) so build-host paths do not appear in compiled binaries.

## Supported Versions

| Version | Supported |
| :--- | :--- |
| `1.0.x` | Yes |

## Reporting a Vulnerability

If you discover a security or privacy issue, please open a private security advisory on GitHub rather than filing a public issue with sensitive details. Include reproduction steps and affected macOS version.
