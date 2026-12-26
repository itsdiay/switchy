#!/bin/bash
# runs on the mac runner
O=$PWD/e2e; mkdir -p $O
S="$HOME/Library/Application Support/Switchy"; mkdir -p "$S"
echo '{"previewKeyStates":true,"previewScene":"meet-muted"}' > "$S/settings.json"
bash scripts/install-macos.sh > $O/install.log 2>&1 || tail -30 $O/install.log
sleep 6
osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to click button 1 of window 1' 2>&1 | head -2
sleep 1; screencapture -x $O/1-bar.png
osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to click menu bar item 1 of menu bar 2' 2>&1 | head -2
sleep 2; screencapture -x $O/2-open.png
cat > /tmp/ax.applescript <<'A'
on run argv
tell application "System Events" to tell process "SwitchyMenuBar"
  set out to ""
  repeat with w in windows
    set out to out & "W " & (size of w as text) & linefeed
    repeat with e in (entire contents of w)
      try
        set i to value of attribute "AXIdentifier" of e
        set out to out & i & " | " & (role of e) & " | " & (description of e) & linefeed
        if (count of argv) > 0 and i is item 1 of argv then
          perform action "AXPress" of e
          return "pressed " & i
        end if
      end try
    end repeat
  end repeat
  return out
end tell
end run
A
osascript /tmp/ax.applescript > $O/ax-main.txt 2>&1
osascript /tmp/ax.applescript open-settings; sleep 2; screencapture -x $O/3-settings.png
osascript /tmp/ax.applescript > $O/ax-settings.txt 2>&1
osascript /tmp/ax.applescript test-incoming; sleep 1; cat "$S/settings.json" > $O/s-testing.json
screencapture -x $O/4-incoming.png
osascript -e 'tell application "System Events" to key code 53'; sleep 1
osascript -e 'tell application "Finder" to activate' ; sleep 2
screencapture -x $O/5-closed.png; cat "$S/settings.json" > $O/s-closed.json
tail -5 "$S/core.err.log" > $O/core.err.txt
for f in $O/*.png; do sips -Z 1600 $f >/dev/null; done; sw_vers > $O/os.txt; rm -f $O/install.log
