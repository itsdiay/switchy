#!/bin/bash
. ./lib.sh variants
for v in "plain:AXIsProcessTrusted()" "false:AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary)" "nil:AXIsProcessTrustedWithOptions(nil)" "preflight:CGPreflightPostEventAccess()" "true:AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)"; do
  n=Probe_${v%%:*}
  printf 'import ApplicationServices\nimport Foundation\nprint(%s)\nfflush(stdout)\nsleep(4)\n' "${v#*:}" > /tmp/$n.swift; swiftc -o /tmp/$n /tmp/$n.swift
  launchctl submit -l $n -o /tmp/$n.out -- /tmp/$n; sleep 3
  echo "$n | says $(cat /tmp/$n.out) | row $(rows $n) | process $(pgrep -x universalAccessAuthWarn | wc -l | xargs) | windows $(/tmp/wins)"; shot $n
  launchctl remove $n; killall universalAccessAuthWarn 2>/dev/null; sleep 1
done
