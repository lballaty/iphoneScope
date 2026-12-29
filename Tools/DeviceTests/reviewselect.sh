#!/bin/zsh
# File: Tools/DeviceTests/reviewselect.sh
# Description: Review multi-select and filter on the camera phone (Design/Review-Select-And-Filter.md), with the UI tests
#              in DigiScopeUITests/ReviewSelectDeviceTests.swift: long-press select, Select all/none, the select bar,
#              Search and filter → "Filtered: X of Y" → ✕; then delete several: two photos taken by the test itself are
#              selected and deleted through the app's and the system's confirmations (nothing is deleted unless exactly
#              those two arrived). Then the app log must hold the select-mode and "select: delete done, 2 moved to
#              Recently Deleted" lines. Camera phone only (DEVICE_CAMERA_ONLY=1 runs it too).
#              Usage: run-all.sh part "reviewselect", or alone: Tools/DeviceTests/reviewselect.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9)
# Created: 2026-12-25
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 10 regression fixes): the expected number of passes is counted from the test class, not fixed at 2
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession):
#               UI tests built once per run (ui_build); xcui_test waits for the passcode (ONE-SESSION.md)

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "reviewselect: build UI tests"
ui_build "$OUT/reviewselect-build.txt" ||
  { result reviewselect FAIL "UI test build failed ($OUT/reviewselect-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "reviewselect: UI tests (select, filter, delete two test photos)"
xcui_test "$C" "$OUT/ui-reviewselect.xcresult" "$OUT/ui-reviewselect.txt" ReviewSelectDeviceTests
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/reviewselect-app-log.jsonl"
python3 -I - "$OUT/reviewselect-app-log.jsonl" "$since" > "$OUT/reviewselect-logs.txt" <<'EOF'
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
need = {"select mode off": any("select mode off" in e for e in evs),
        "delete done for 2": any(e.startswith("review: select: delete done, 2 moved to Recently Deleted") for e in evs)}
missing = [k for k, ok in need.items() if not ok]
print("PASS select-mode and delete lines logged" if not missing else "FAIL missing log lines: " + ", ".join(missing))
EOF
passed=$(grep -c "Test Case .*ReviewSelectDeviceTests.* passed" "$OUT/ui-reviewselect.txt")
failed=$(grep -c "Test Case .*ReviewSelectDeviceTests.* failed" "$OUT/ui-reviewselect.txt")
skipped=$(grep -c "Test Case .*ReviewSelectDeviceTests.* skipped" "$OUT/ui-reviewselect.txt")
logs=$(tail -1 "$OUT/reviewselect-logs.txt")
# The class's test count, read from its source (build 10 added testSwipeBetweenPhotos; a fixed "2" turned 3 passes
# into a FAIL, regression 2026-12-26 23:03). Zero found is a FAIL of its own (the class moved or was renamed).
want=$(grep -cE '^[[:space:]]*func test[A-Za-z0-9_]*\(' "$HERE/../../DigiScopeUITests/ReviewSelectDeviceTests.swift" 2>/dev/null)
if [[ ${want:-0} -eq 0 ]]; then
  result reviewselect FAIL "no test functions found in DigiScopeUITests/ReviewSelectDeviceTests.swift"
elif [[ $rc -eq 0 && $failed -eq 0 && $skipped -eq 0 && $passed -eq $want && $logs == PASS* ]]; then
  result reviewselect PASS "$passed of $want UI tests passed (select, filter, swipe, delete two); log: ${logs#PASS }"
else
  why=$(grep -m2 -o "error: .*" "$OUT/ui-reviewselect.txt" | cut -c1-200 | tr '\n' ' ')
  result reviewselect FAIL "exit $rc, $passed of $want passed, $failed failed, $skipped skipped; log: $logs; $why ($OUT/ui-reviewselect.txt)"
fi
launch "$C" camera -isRemoteMode NO
