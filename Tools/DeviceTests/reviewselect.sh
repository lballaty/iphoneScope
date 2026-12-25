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

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "reviewselect: build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/reviewselect-build.txt" 2>&1 ||
  { result reviewselect FAIL "UI test build failed ($OUT/reviewselect-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "reviewselect: UI tests (select, filter, delete two test photos)"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$C" \
  -derivedDataPath "$UIDD" -resultBundlePath "$OUT/ui-reviewselect.xcresult" test-without-building \
  -only-testing:DigiScopeUITests/ReviewSelectDeviceTests > "$OUT/ui-reviewselect.txt" 2>&1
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
if [[ $rc -eq 0 && $failed -eq 0 && $skipped -eq 0 && $passed -eq 2 && $logs == PASS* ]]; then
  result reviewselect PASS "2 UI tests passed (select, filter, delete two); log: ${logs#PASS }"
else
  why=$(grep -m2 -o "error: .*" "$OUT/ui-reviewselect.txt" | cut -c1-200 | tr '\n' ' ')
  result reviewselect FAIL "exit $rc, $passed passed, $failed failed, $skipped skipped; log: $logs; $why ($OUT/ui-reviewselect.txt)"
fi
launch "$C" camera -isRemoteMode NO
