#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/Gemini Usage.app"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PROJECT_DIR/Info.plist")"
ARCHIVE_NAME="GeminiUsage-v${VERSION}-macos-universal.zip"
ARCHIVE_PATH="$DIST_DIR/$ARCHIVE_NAME"
CHECKSUM_PATH="${ARCHIVE_PATH}.sha256"

echo "==> Building Universal Release v${VERSION}..."
if ! zsh "$SCRIPT_DIR/build_app.sh" --universal; then
  echo "==> Universal cross-compile unavailable on this SDK; falling back to native release build..."
  ARCH="$(uname -m)"
  ARCHIVE_NAME="GeminiUsage-v${VERSION}-macos-${ARCH}.zip"
  ARCHIVE_PATH="$DIST_DIR/$ARCHIVE_NAME"
  CHECKSUM_PATH="${ARCHIVE_PATH}.sha256"
  zsh "$SCRIPT_DIR/build_app.sh"
fi

echo "==> Verifying code signature & privacy audit..."
codesign --verify --deep --strict "$APP_BUNDLE"
zsh "$SCRIPT_DIR/audit_privacy.sh"

echo "==> Creating distributable release archive..."
rm -f "$ARCHIVE_PATH" "$CHECKSUM_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ARCHIVE_PATH"
(cd "$DIST_DIR" && shasum -a 256 "$ARCHIVE_NAME" > "${ARCHIVE_NAME}.sha256")

echo "==> Release v${VERSION} packaged:"
echo "    Archive:  $ARCHIVE_PATH"
echo "    SHA-256:  $(cat "$CHECKSUM_PATH")"
