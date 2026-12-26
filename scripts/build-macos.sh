#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/macos-app"
BUILD_DIR="$APP_DIR/.build/release"
OUT_APP="$APP_DIR/Switchy.app"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "macOS app build requires Darwin." >&2
  exit 1
fi

bash "$ROOT/scripts/generate-macos-icons.sh"

cd "$APP_DIR"
swift build -c release

rm -rf "$OUT_APP"
mkdir -p "$OUT_APP/Contents/MacOS" "$OUT_APP/Contents/Resources"
cp "$APP_DIR/Resources/Info.plist" "$OUT_APP/Contents/Info.plist"
cp "$BUILD_DIR/SwitchyMenuBar" "$OUT_APP/Contents/MacOS/SwitchyMenuBar"
cp "$BUILD_DIR/SwitchyWatcher" "$OUT_APP/Contents/MacOS/SwitchyWatcher"
cp "$BUILD_DIR/SwitchyAudio" "$OUT_APP/Contents/MacOS/SwitchyAudio"
cp "$APP_DIR/Resources/AppIcon.icns" "$OUT_APP/Contents/Resources/AppIcon.icns"
cp "$APP_DIR/Resources/MenuBarTemplate.png" "$OUT_APP/Contents/Resources/MenuBarTemplate.png"
cp "$APP_DIR/Resources/MenuBarTemplate@2x.png" "$OUT_APP/Contents/Resources/MenuBarTemplate@2x.png"
cp "$APP_DIR/Resources/switchy-icon-1024.png" "$OUT_APP/Contents/Resources/switchy-icon-1024.png"
mkdir -p "$OUT_APP/Contents/Resources/extension"
cp -R "$ROOT/extension/." "$OUT_APP/Contents/Resources/extension/"
chmod +x "$OUT_APP/Contents/MacOS/"*

echo "Built $OUT_APP"
