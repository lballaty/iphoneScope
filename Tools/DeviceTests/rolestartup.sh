#!/bin/zsh
# File: Tools/DeviceTests/rolestartup.sh
# Description: The role switch and "When justScope starts" on the camera phone (iPhone only), with the UI tests in
#              DigiScopeUITests/RoleStartupDeviceTests.swift: ⋯ top level camera ↔ remote, the remote's waiting-screen way
#              back, Ask each time / Use my default (Remote, Camera) / Use the last one, and choosing the default in
#              Settings. The app log must hold the [STARTUP_ROLE] line of each start and a [STARTUP_CHOSEN] line for the
#              start screen. Camera phone only; runs inside run-all.sh's settings backup and restore.
#              Usage: run-all.sh part "rolestartup", or alone: Tools/DeviceTests/rolestartup.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 10 final pass)
# Created: 2026-12-27

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "rolestartup: build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/rolestartup-build.txt" 2>&1 ||
  { result rolestartup FAIL "UI test build failed ($OUT/rolestartup-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "rolestartup: UI tests (role switch both ways, start-up procedures, default chosen in Settings)"
xcui_test "$C" "$OUT/ui-rolestartup.xcresult" "$OUT/ui-rolestartup.txt" RoleStartupDeviceTests
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/rolestartup-app-log.jsonl"
logs=$(python3 -I - "$OUT/rolestartup-app-log.jsonl" "$since" <<'EOF'
import json, sys
path, since = sys.argv[1:3]
evs = []
try:
    for raw in open(path, encoding="utf-8"):
        try: l = json.loads(raw)
        except ValueError: continue
        if l.get("t", "") >= since: evs.append(l.get("ev", ""))
except FileNotFoundError:
    print("FAIL app log not copied"); sys.exit(0)
starts = sum("[STARTUP_ROLE]" in e for e in evs)
chosen = sum("[STARTUP_CHOSEN]" in e for e in evs)
print(("PASS" if starts >= 8 and chosen >= 2 else "FAIL") + f" {starts} start-up lines, {chosen} start-screen choices logged")
EOF
)
passed=$(grep -c "Test Case .*RoleStartupDeviceTests.* passed" "$OUT/ui-rolestartup.txt")
failed=$(grep -c "Test Case .*RoleStartupDeviceTests.* failed" "$OUT/ui-rolestartup.txt")
want=$(grep -cE '^[[:space:]]*func test[A-Za-z0-9_]*\(' "$HERE/../../DigiScopeUITests/RoleStartupDeviceTests.swift" 2>/dev/null)
if [[ $rc -eq 0 && $failed -eq 0 && $passed -eq ${want:-0} && ${want:-0} -gt 0 && $logs == PASS* ]]; then
  result rolestartup PASS "$passed of $want UI tests passed (role switch both ways, ask/default/last, default chosen in Settings); log: ${logs#PASS }"
else
  why=$(grep -m2 -o "error: .*" "$OUT/ui-rolestartup.txt" | cut -c1-200 | tr '\n' ' ')
  result rolestartup FAIL "exit $rc, $passed of ${want:-?} passed, $failed failed; log: $logs; $why ($OUT/ui-rolestartup.txt)"
fi
launch "$C" camera -isRemoteMode NO
