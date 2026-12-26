#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "install-macos.sh must be run on macOS." >&2
  exit 1
fi

bash "$ROOT/scripts/build.sh"

SUPPORT="$HOME/Library/Application Support/CallDeck"
RUNTIME="$SUPPORT/runtime"
PLUGIN_DST="$HOME/Library/Application Support/com.elgato.StreamDeck/Plugins/com.calldeck.controls.sdPlugin"
APP_DST="$HOME/Applications/CallDeck.app"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.calldeck.core.plist"
NODE_BIN="$(command -v node)"

mkdir -p "$SUPPORT" "$RUNTIME" "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$RUNTIME/core" "$RUNTIME/protocol"
mkdir -p "$RUNTIME/core"
cp -R "$ROOT/core/dist/." "$RUNTIME/core/"
cp "$ROOT/macos-app/CallDeck.app/Contents/MacOS/CallDeckWatcher" "$RUNTIME/CallDeckWatcher"
cp "$ROOT/macos-app/CallDeck.app/Contents/MacOS/CallDeckAudio" "$RUNTIME/CallDeckAudio"

cat > "$SUPPORT/runtime.json" <<EOF
{
  "watcherPath": "$RUNTIME/CallDeckWatcher",
  "audioHelperPath": "$RUNTIME/CallDeckAudio",
  "port": 17890
}
EOF

rm -rf "$PLUGIN_DST"
mkdir -p "$(dirname "$PLUGIN_DST")"
cp -R "$ROOT/streamdeck-plugin/com.calldeck.controls.sdPlugin" "$PLUGIN_DST"

rm -rf "$APP_DST"
cp -R "$ROOT/macos-app/CallDeck.app" "$APP_DST"

cat > "$LAUNCH_AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.calldeck.core</string>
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
    <key>CALLDECK_WATCHER</key>
    <string>$RUNTIME/CallDeckWatcher</string>
    <key>CALLDECK_AUDIO</key>
    <string>$RUNTIME/CallDeckAudio</string>
  </dict>
</dict>
</plist>
EOF

launchctl unload "$LAUNCH_AGENT" >/dev/null 2>&1 || true
launchctl load "$LAUNCH_AGENT"
open "$APP_DST"

cat <<EOF

CallDeck is installed locally.

Next steps on this Mac:
1. Grant Accessibility to CallDeckWatcher and CallDeck.app
   System Settings → Privacy & Security → Accessibility
2. Grant Full Disk Access to node (or Terminal) so CallDeck can read Calendar.sqlitedb
3. In Dia, open chrome://extensions or dia://extensions, enable Developer Mode,
   and Load unpacked: $ROOT/extension
4. Restart Stream Deck if the CallDeck plugin does not appear, then add:
   Mute Mic, Smart Call, Camera
5. Confirm the menu bar icon is visible and the popover shows integration health

Daemon log: $SUPPORT/core.log
EOF
