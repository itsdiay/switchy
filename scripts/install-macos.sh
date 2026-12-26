#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "install-macos.sh must be run on macOS." >&2
  exit 1
fi

bash "$ROOT/scripts/build.sh"

SUPPORT="$HOME/Library/Application Support/Switchy"
RUNTIME="$SUPPORT/runtime"
PLUGIN_DST="$HOME/Library/Application Support/com.elgato.StreamDeck/Plugins/com.switchy.controls.sdPlugin"
APP_DST="$HOME/Applications/Switchy.app"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.switchy.core.plist"
NODE_BIN="$(command -v node)"

mkdir -p "$SUPPORT" "$RUNTIME" "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$RUNTIME/core" "$RUNTIME/protocol" "$SUPPORT/extension"
mkdir -p "$RUNTIME/core"
cp -R "$ROOT/core/dist/." "$RUNTIME/core/"
# Replace via rename so a running helper keeps its old inode; overwriting in place
# makes macOS kill later launches with "Code Signature Invalid".
cp "$ROOT/macos-app/Switchy.app/Contents/MacOS/SwitchyWatcher" "$RUNTIME/SwitchyWatcher.new"
mv -f "$RUNTIME/SwitchyWatcher.new" "$RUNTIME/SwitchyWatcher"
cp "$ROOT/macos-app/Switchy.app/Contents/MacOS/SwitchyAudio" "$RUNTIME/SwitchyAudio.new"
mv -f "$RUNTIME/SwitchyAudio.new" "$RUNTIME/SwitchyAudio"
cp -R "$ROOT/extension" "$SUPPORT/extension"

cat > "$SUPPORT/runtime.json" <<EOF
{
  "watcherPath": "$RUNTIME/SwitchyWatcher",
  "audioHelperPath": "$RUNTIME/SwitchyAudio",
  "nodePath": "$NODE_BIN",
  "extensionPath": "$SUPPORT/extension",
  "port": 17890
}
EOF

rm -rf "$PLUGIN_DST"
mkdir -p "$(dirname "$PLUGIN_DST")"
cp -R "$ROOT/streamdeck-plugin/com.switchy.controls.sdPlugin" "$PLUGIN_DST"

rm -rf "$APP_DST"
cp -R "$ROOT/macos-app/Switchy.app" "$APP_DST"

# Make Finder, Spotlight, and Raycast pick up the bundled AppIcon.icns.
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
"$LSREGISTER" -u "$ROOT/macos-app/Switchy.app" >/dev/null 2>&1 || true
touch "$APP_DST" "$APP_DST/Contents/Info.plist" "$APP_DST/Contents/Resources/AppIcon.icns"
"$LSREGISTER" -f "$APP_DST" >/dev/null 2>&1 || true

cat > "$LAUNCH_AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.switchy.core</string>
  <key>ProgramArguments</key>
  <array>
    <string>$NODE_BIN</string>
    <string>$RUNTIME/core/index.js</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>$SUPPORT/core.log</string>
  <key>StandardErrorPath</key>
  <string>$SUPPORT/core.err.log</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>SWITCHY_WATCHER</key>
    <string>$RUNTIME/SwitchyWatcher</string>
    <key>SWITCHY_AUDIO</key>
    <string>$RUNTIME/SwitchyAudio</string>
  </dict>
</dict>
</plist>
EOF

launchctl unload "$LAUNCH_AGENT" >/dev/null 2>&1 || true
launchctl load "$LAUNCH_AGENT"
open "$APP_DST"

cat <<EOF

Switchy is installed locally.

Next steps on this Mac:
1. Switchy opens a Setup Checklist. Follow the live rows for Accessibility,
   Full Disk Access, the Dia extension, and Stream Deck.
2. Load unpacked extension from: $SUPPORT/extension
3. Reopen Switchy from Spotlight or Finder anytime to bring the window back.

Daemon log: $SUPPORT/core.log
EOF
