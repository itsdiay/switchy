#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/macos-app"
BUILD_DIR="$APP_DIR/.build/release"
OUT_APP="$APP_DIR/CallDeck.app"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "macOS app build requires Darwin." >&2
  exit 1
fi

cd "$APP_DIR"
swift build -c release

rm -rf "$OUT_APP"
mkdir -p "$OUT_APP/Contents/MacOS" "$OUT_APP/Contents/Resources"
cp "$APP_DIR/Resources/Info.plist" "$OUT_APP/Contents/Info.plist"
cp "$BUILD_DIR/CallDeckMenuBar" "$OUT_APP/Contents/MacOS/CallDeckMenuBar"
cp "$BUILD_DIR/CallDeckWatcher" "$OUT_APP/Contents/MacOS/CallDeckWatcher"
cp "$BUILD_DIR/CallDeckAudio" "$OUT_APP/Contents/MacOS/CallDeckAudio"
chmod +x "$OUT_APP/Contents/MacOS/"*

echo "Built $OUT_APP"
