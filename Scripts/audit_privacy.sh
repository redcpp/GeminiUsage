#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CURRENT_USER="$(id -un)"
FAILED=0

echo "==> Running Privacy, Secret & Hardcoded Path Audit..."

# 1. Scan repository text files (excluding .git, dist, .build)
SCAN_FILES=($(find "$PROJECT_DIR" \
  -not -path "*/.git/*" \
  -not -path "*/dist/*" \
  -not -path "*/.build/*" \
  -not -name "*.png" \
  -not -name "*.icns" \
  -type f))

for file in "${SCAN_FILES[@]}"; do
  rel="${file#$PROJECT_DIR/}"

  # Hardcoded macOS / Linux user home directories
  if grep -nE "(/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+)" "$file" >/dev/null 2>&1; then
    echo "FAIL [hardcoded home path] in $rel:" >&2
    grep -nE "(/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+)" "$file" >&2
    FAILED=1
  fi

  # Current local OS username leak check (case-insensitive word boundary)
  if [[ -n "$CURRENT_USER" ]] && grep -niw "$CURRENT_USER" "$file" >/dev/null 2>&1; then
    echo "FAIL [local username '$CURRENT_USER' found] in $rel:" >&2
    grep -niw "$CURRENT_USER" "$file" >&2
    FAILED=1
  fi

  # Common API key / OAuth secret patterns
  if grep -nE "(AIza[0-9A-Za-z_-]{30,}|ya29\.[0-9A-Za-z_-]+|ghp_[0-9A-Za-z]{30,}|gho_[0-9A-Za-z]{30,}|sk-[0-9A-Za-z]{20,})" "$file" >/dev/null 2>&1; then
    echo "FAIL [credential or secret token pattern] in $rel:" >&2
    grep -nE "(AIza[0-9A-Za-z_-]{30,}|ya29\.[0-9A-Za-z_-]+|ghp_[0-9A-Za-z]{30,}|gho_[0-9A-Za-z]{30,}|sk-[0-9A-Za-z]{20,})" "$file" >&2
    FAILED=1
  fi
done

# 2. If compiled binary exists in dist/, audit its Mach-O string table too
APP_BIN="$PROJECT_DIR/dist/Gemini Usage.app/Contents/MacOS/GeminiUsage"
if [[ -f "$APP_BIN" ]]; then
  echo "==> Auditing compiled Mach-O binary strings..."
  if strings "$APP_BIN" | grep -E "(/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+)" >/dev/null 2>&1; then
    echo "FAIL [hardcoded user path inside compiled binary]:" >&2
    strings "$APP_BIN" | grep -E "(/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+)" | head -n 10 >&2
    FAILED=1
  fi
  if [[ -n "$CURRENT_USER" ]] && strings "$APP_BIN" | grep -iw "$CURRENT_USER" >/dev/null 2>&1; then
    echo "FAIL [local username '$CURRENT_USER' inside compiled binary]:" >&2
    strings "$APP_BIN" | grep -iw "$CURRENT_USER" | head -n 10 >&2
    FAILED=1
  fi
fi

if [[ "$FAILED" -ne 0 ]]; then
  echo "==> Privacy audit FAILED." >&2
  exit 1
fi

echo "==> Privacy audit PASSED: zero personal identifiers, secrets, or absolute home paths."
