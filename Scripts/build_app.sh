#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="Gemini Usage"
EXEC_NAME="GeminiUsage"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
BUILD_TMP="$(mktemp -d "${TMPDIR:-/tmp}/gemini-usage-build.XXXXXX")"
MODULE_CACHE="${GEMINI_USAGE_MODULE_CACHE:-${TMPDIR:-/tmp}/gemini-usage-module-cache}"
ICONSET_DIR="$BUILD_TMP/AppIcon.iconset"

UNIVERSAL=0
INSTALL_APP=0

for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=1 ;;
    --install)   INSTALL_APP=1 ;;
    -h|--help)
      echo "Usage: ./Scripts/build_app.sh [--universal] [--install]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

cleanup() {
  rm -rf "$BUILD_TMP"
}
trap cleanup EXIT

mkdir -p "$DIST_DIR" "$MODULE_CACHE" "$ICONSET_DIR"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

HOST_ARCH="$(uname -m)"

echo "==> [1/4] Generating AppIcon.icns..."
swiftc -O \
  -target "${HOST_ARCH}-apple-macosx14.0" \
  -module-cache-path "$MODULE_CACHE" \
  -file-prefix-map "$PROJECT_DIR=." \
  "$PROJECT_DIR/Scripts/generate_icon.swift" \
  -o "$BUILD_TMP/icon-gen"

"$BUILD_TMP/icon-gen" "$ICONSET_DIR" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

SWIFT_SOURCES=($(find "$PROJECT_DIR/Sources/GeminiUsage" -name "*.swift" | sort))

compile_arch() {
  local arch="$1"
  local out_bin="$2"
  swiftc -parse-as-library -O \
    -target "${arch}-apple-macosx14.0" \
    -module-cache-path "$MODULE_CACHE" \
    -file-prefix-map "$PROJECT_DIR=." \
    -Xcc "-ffile-prefix-map=$PROJECT_DIR=." \
    "${SWIFT_SOURCES[@]}" \
    -o "$out_bin"
  strip -x "$out_bin" 2>/dev/null || true
}

if [[ "$UNIVERSAL" -eq 1 ]]; then
  echo "==> [2/4] Compiling Universal binary (arm64 + x86_64, macOS 14+)..."
  compile_arch "arm64" "$BUILD_TMP/${EXEC_NAME}-arm64"
  compile_arch "x86_64" "$BUILD_TMP/${EXEC_NAME}-x86_64"
  lipo -create \
    "$BUILD_TMP/${EXEC_NAME}-arm64" \
    "$BUILD_TMP/${EXEC_NAME}-x86_64" \
    -output "$APP_BUNDLE/Contents/MacOS/$EXEC_NAME"
else
  echo "==> [2/4] Compiling native binary (${HOST_ARCH}, macOS 14+)..."
  compile_arch "$HOST_ARCH" "$APP_BUNDLE/Contents/MacOS/$EXEC_NAME"
fi

echo "==> [3/4] Packaging Info.plist & ad-hoc code signing..."
cp "$PROJECT_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
chmod +x "$APP_BUNDLE/Contents/MacOS/$EXEC_NAME"
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> [4/4] Build complete: $APP_BUNDLE"

if [[ "$INSTALL_APP" -eq 1 ]]; then
  echo "==> Installing to /Applications/$APP_NAME.app..."
  ditto "$APP_BUNDLE" "/Applications/$APP_NAME.app"
  echo "==> Installed /Applications/$APP_NAME.app"
fi
