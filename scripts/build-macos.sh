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

cd "$APP_DIR"
swift build -c release

rm -rf "$OUT_APP"
mkdir -p "$OUT_APP/Contents/MacOS" "$OUT_APP/Contents/Resources"
cp "$APP_DIR/Resources/Info.plist" "$OUT_APP/Contents/Info.plist"
cp -R "$APP_DIR/Resources/Design" "$OUT_APP/Contents/Resources/Design"
cp -R "$APP_DIR/Resources/Keys" "$OUT_APP/Contents/Resources/Keys"
cp "$APP_DIR/Resources/Switchy.icns" "$OUT_APP/Contents/Resources/Switchy.icns"
cp "$BUILD_DIR/SwitchyMenuBar" "$OUT_APP/Contents/MacOS/SwitchyMenuBar"
cp "$BUILD_DIR/SwitchyWatcher" "$OUT_APP/Contents/MacOS/SwitchyWatcher"
cp "$BUILD_DIR/SwitchyAudio" "$OUT_APP/Contents/MacOS/SwitchyAudio"
chmod +x "$OUT_APP/Contents/MacOS/"*

echo "Built $OUT_APP"
