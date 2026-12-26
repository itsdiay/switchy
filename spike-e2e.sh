#!/bin/bash
defaults write com.apple.universalaccess reduceTransparency -bool false > /tmp/rt.txt 2>&1; sudo defaults write /Users/runner/Library/Preferences/com.apple.universalaccess reduceTransparency -bool false >> /tmp/rt.txt 2>&1; sudo chown runner /Users/runner/Library/Preferences/com.apple.universalaccess.plist; killall cfprefsd; sleep 1; echo "import AppKit; print(\"reduce\", NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)" > /tmp/r.swift; swift /tmp/r.swift >> /tmp/rt.txt 2>&1; system_profiler SPDisplaysDataType >> /tmp/rt.txt 2>&1
# runs on the mac runner
O=$PWD/e2e/w$(sw_vers -productVersion | cut -d. -f1); mkdir -p $O
S="$HOME/Library/Application Support/Switchy"; mkdir -p "$S"
echo '{"previewKeyStates":false,"browserApp":"TextEdit"}' > "$S/settings.json"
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
cp /tmp/rt.txt $O/
cat > core/fake-extension.mjs <<'A'
import WebSocket from "ws"; import { readFileSync } from "node:fs";
const token = readFileSync(process.env.HOME + "/Library/Application Support/Switchy/bridge.token", "utf8").trim();
const ws = new WebSocket("ws://127.0.0.1:17890");
ws.on("open", () => { ws.send(JSON.stringify({ v: 1, type: "hello", role: "extension", token }));
 ws.send(JSON.stringify({ v: 1, type: "meet.state", state: null, tabs: [
  { tabId: 1, app: "meet", title: "Meet - Design review", status: "lobby" }, { tabId: 2, app: "zoom", title: "Zoom", status: "idle" } ] })); });
ws.on("message", (d) => { const m = JSON.parse(d); if (m.type === "meet.command") console.log(JSON.stringify(m)); });
A
snap() { curl -s http://127.0.0.1:17890/v1/snapshot | python3 -c 'import json,sys; s=json.load(sys.stdin); print("'$1'", s["health"], s["detected"])' >> $O/health.txt 2>&1; }
front() { osascript -e 'tell application "System Events" to get name of first process whose frontmost is true' >> $O/front.txt 2>&1; }
snap start; open -a FaceTime; open -a TextEdit; sleep 5; snap facetime
defaults write com.switchy.menubar setupFinishedWith -array; killall SwitchyMenuBar; sleep 1; open "$HOME/Applications/Switchy.app"; shot d1-problems 6
(cd core && node fake-extension.mjs > $O/ext.txt 2>&1) & 
sleep 3; snap tabs; press status-toggle; shot d2-closed; press open-detected; shot d4-detected; /tmp/ax > $O/ax-detected.txt 2>&1; front; press tab-front-meet; sleep 3; front; shot d5-after-front
press detected-back; shot d6-back; press status-toggle; osascript -e "tell application \"System Events\" to set frontmost of process \"SwitchyMenuBar\" to true"; shot d3-open; killall FaceTime; sleep 3; pgrep -x FaceTime >> $O/health.txt; snap quit; open -a FaceTime; sleep 4; snap reopened; kill %1
tail -5 "$S/core.err.log" > $O/core.err.txt
for f in $O/*.png; do sips -Z 1600 $f >/dev/null; done; sw_vers > $O/os.txt
