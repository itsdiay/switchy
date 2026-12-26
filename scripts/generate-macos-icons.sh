#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC_PNG="$ROOT/macos-app/Resources/switchy-icon-1024.png"
SRC_SVG="$ROOT/macos-app/Resources/switchy-icon.svg"
ICONSET="$ROOT/macos-app/Resources/AppIcon.iconset"
OUT_ICNS="$ROOT/macos-app/Resources/AppIcon.icns"

if [ ! -f "$SRC_PNG" ] && [ ! -f "$SRC_SVG" ]; then
  echo "Switchy app icon source is missing." >&2
  exit 1
fi

rm -rf "$ICONSET"
mkdir -p "$ICONSET"

render() {
  local size="$1"
  local dest="$2"
  if [ -f "$SRC_PNG" ] && command -v sips >/dev/null 2>&1; then
    sips -z "$size" "$size" "$SRC_PNG" --out "$dest" >/dev/null
  elif command -v rsvg-convert >/dev/null 2>&1 && [ -f "$SRC_SVG" ]; then
    rsvg-convert -w "$size" -h "$size" -o "$dest" "$SRC_SVG"
  else
    echo "Need sips or rsvg-convert to render the Switchy app icon." >&2
    exit 1
  fi
}

render 16 "$ICONSET/icon_16x16.png"
render 32 "$ICONSET/icon_16x16@2x.png"
render 32 "$ICONSET/icon_32x32.png"
render 64 "$ICONSET/icon_32x32@2x.png"
render 128 "$ICONSET/icon_128x128.png"
render 256 "$ICONSET/icon_128x128@2x.png"
render 256 "$ICONSET/icon_256x256.png"
render 512 "$ICONSET/icon_256x256@2x.png"
render 512 "$ICONSET/icon_512x512.png"
render 1024 "$ICONSET/icon_512x512@2x.png"

if command -v iconutil >/dev/null 2>&1; then
  iconutil -c icns "$ICONSET" -o "$OUT_ICNS"
  echo "Wrote $OUT_ICNS"
else
  echo "Rendered AppIcon.iconset; iconutil is required to write AppIcon.icns."
fi
