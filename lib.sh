O=$PWD/e2e/$1-$(sw_vers -productVersion | cut -d. -f1); mkdir -p $O; S="$HOME/Library/Application Support/Switchy"; W="$S/runtime/SwitchyWatcher"
DB="/Library/Application Support/com.apple.TCC/TCC.db"
cat > /tmp/wins.swift <<'B'
import CoreGraphics
import Foundation
let w = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
print(w.filter { ($0["kCGWindowOwnerName"] as? String)?.contains("AuthWarn") == true }.map { "\($0["kCGWindowName"] ?? "?") \(($0["kCGWindowBounds"] as! [String: Any])["Height"]!)" })
B
swiftc -o /tmp/wins /tmp/wins.swift
rows() { sudo sqlite3 "$DB" "select client,auth_value from access where service='kTCCServiceAccessibility' and client like '%$1%'" | sed 's/.*\///' | tr '\n' ' '; }
shot() { screencapture -x $O/$1.png; sips -Z 1400 $O/$1.png >/dev/null; }
health() { curl -s http://127.0.0.1:17890/v1/snapshot | python3 -c 'import json,sys; print(json.load(sys.stdin)["health"]["accessibility"])' 2>/dev/null; }
