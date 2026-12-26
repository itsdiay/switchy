#!/bin/bash
defaults write com.apple.universalaccess reduceTransparency -bool false > /tmp/rt.txt 2>&1; sudo defaults write /Users/runner/Library/Preferences/com.apple.universalaccess reduceTransparency -bool false >> /tmp/rt.txt 2>&1; sudo chown runner /Users/runner/Library/Preferences/com.apple.universalaccess.plist; killall cfprefsd; sleep 1; echo "import AppKit; print(\"reduce\", NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)" > /tmp/r.swift; swift /tmp/r.swift >> /tmp/rt.txt 2>&1; system_profiler SPDisplaysDataType >> /tmp/rt.txt 2>&1
# runs on the mac runner
O=$PWD/e2e/w$(sw_vers -productVersion | cut -d. -f1); mkdir -p $O
S="$HOME/Library/Application Support/Switchy"; mkdir -p "$S"
echo '{"previewKeyStates":true,"previewScene":"meet-muted"}' > "$S/settings.json"
bash scripts/install-macos.sh > $O/install.log 2>&1 || tail -30 $O/install.log
cat > /tmp/wall.swift <<'A'
import AppKit
func make(_ p: String, _ cs: [NSColor]) { let i = NSImage(size: NSSize(width: 1024, height: 768)); i.lockFocus()
 NSGradient(colors: cs)!.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 768), angle: 35)
 for k in 0..<12 { NSColor.white.setFill(); NSRect(x: 420 + (k % 3) * 150, y: 80 + k * 55, width: 90, height: 14).fill() }
 i.unlockFocus(); try! NSBitmapImageRep(data: i.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: p)) }
make("/tmp/color.png", [.systemOrange, .systemPink, .systemBlue, .systemTeal]); make("/tmp/white.png", [.white, .white])
try! NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: CommandLine.arguments[1]), for: NSScreen.main!, options: [:])
A
swiftc -o /tmp/wall /tmp/wall.swift; /tmp/wall /tmp/color.png
cat > /tmp/ax.swift <<'A'
import ApplicationServices
import AppKit
let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.switchy.menubar")[0]
func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func walk(_ e: AXUIElement, _ d: Int) {
  let s = [kAXRoleAttribute, "AXIdentifier", kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute].map { get(e, $0).map { "\($0)" } ?? "" }
  print(String(repeating: " ", count: d) + s.joined(separator: " | "))
  if d < 14 { for c in (get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) } }
}
func press(_ e: AXUIElement, _ id: String, _ d: Int) -> Bool {
  if get(e, "AXIdentifier") as? String == id { print(id, AXUIElementPerformAction(e, kAXPressAction as CFString).rawValue); return true }
  return d < 14 && ((get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []).contains { press($0, id, d + 1) }
}
if CommandLine.arguments.count > 1 {
  let id = CommandLine.arguments[1]
  if !((get(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement]) ?? []).contains(where: { press($0, id, 0) }) { print(id, "not found") }
  exit(0)
}
for w in (get(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement]) ?? [] { walk(w, 0) }
A
swiftc -o /tmp/ax /tmp/ax.swift
cat > /tmp/click.swift <<'A'
import CoreGraphics
import Foundation
let p = CGPoint(x: Double(CommandLine.arguments[1])!, y: Double(CommandLine.arguments[2])!)
for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(80000) }
A
swiftc -o /tmp/click /tmp/click.swift
sleep 7
shot() { sleep ${2:-2}; screencapture -x $O/$1.png; }
press() { /tmp/ax "$1" >> $O/press.txt 2>&1; }
snap() { curl -s http://127.0.0.1:17890/v1/snapshot | python3 -c 'import json,sys; print("'$1'", json.load(sys.stdin)["health"])' >> $O/health.txt 2>&1; }
cp /tmp/rt.txt $O/; shot w1-welcome 0; /tmp/ax > $O/ax-welcome.txt 2>&1; snap welcome
ps -axo pid,ppid,command | grep -i -E "switchy|node " | grep -v grep > $O/ps.txt
sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "select service,client,auth_value from access where service like '%Accessib%' or service like '%Calen%'" > $O/tcc.txt 2>&1
press setup-primary; shot w2-access; press setup-primary; shot w3-access-wait 4; snap access
sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "select service,client,auth_value from access where service like '%Accessib%'" >> $O/tcc.txt 2>&1
W="$S/runtime/SwitchyWatcher"
sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "insert or replace into access(service,client,client_type,auth_value,auth_reason,auth_version) values('kTCCServiceAccessibility','$W',1,2,4,1)" >> $O/tcc.txt 2>&1
sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "select service,client,auth_value from access where service like '%Accessib%'" >> $O/tcc.txt 2>&1
shot w3b-granted 14; snap granted; cat "$S"/com.switchy.ax*.txt >> $O/health.txt 2>&1; launchctl list | grep -i switchy >> $O/health.txt
press setup-skip; shot w4-calendar; press setup-primary; shot w5-calendar-ask 4
log show --last 90s --predicate 'subsystem == "com.apple.TCC"' --style compact 2>/dev/null | grep -i -E "switchy|AttributionChain|node" | tail -80 > $O/tcclog.txt
osascript -e 'tell application "System Events" to get name of every process whose visible is true' > $O/procs.txt 2>&1
for p in UserNotificationCenter "Notification Center"; do osascript -e "tell application \"System Events\" to tell process \"$p\" to get name of every button of every window" >> $O/procs.txt 2>&1; osascript -e "tell application \"System Events\" to tell process \"$p\" to click button \"Allow Full Access\" of window 1" >> $O/procs.txt 2>&1; done
shot w6-calendar-after 5; snap calendar; press setup-skip; press setup-primary; shot w7-browser; press setup-primary; shot w8-browser-wait 6
osascript -e 'tell application "Google Chrome" to quit' >/dev/null 2>&1
osascript -e 'tell application "SwitchyMenuBar" to activate' >/dev/null 2>&1; press setup-skip; shot w9-deck; press setup-skip; shot w10-done; press setup-primary; sleep 1; shot w11-closed
open "$HOME/Applications/Switchy.app"; shot m1-main 4; /tmp/ax > $O/ax-main.txt 2>&1; press open-settings; shot m2-main-settings; press settings-back; sleep 1
/tmp/wall /tmp/white.png; shot m3-white 8
tail -5 "$S/core.err.log" > $O/core.err.txt
for f in $O/*.png; do sips -Z 1600 $f >/dev/null; done; sw_vers > $O/os.txt
