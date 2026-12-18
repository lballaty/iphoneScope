#!/bin/zsh
# File: Tools/DeviceTests/pinch.sh
# Description: Pinch on the live picture (operator 2026-12-18), on the camera phone: the on-screen test
#              PinchUserTests spreads two fingers on the picture and then pinches them; the app log must show a
#              two-finger zoom up and then down ("touch: two-finger pinch zoom a → b (camera phone)"). Three-finger
#              focus cannot be made by XCUITest: checked by hand (manual playbook) and on the Mac (PinchMappingCheck).
#              The suite's settings backup puts the zoom back afterwards.
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/pinch.sh"
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-18)
# Created: 2026-12-18

source "${0:A:h}/lib.sh"
require_unlocked
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/pinch-build.txt" 2>&1 || { result pinch FAIL "UI test build failed ($OUT/pinch-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
say "UI test pinch"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$C" \
  -derivedDataPath "$UIDD" -resultBundlePath "$OUT/ui-pinch.xcresult" test-without-building \
  -only-testing:DigiScopeUITests/PinchUserTests/testTwoFingerPinchZoomsInAndOut > "$OUT/ui-pinch.txt" 2>&1
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/pinch-camera-app-log.jsonl"
lines=$(python3 -I -c 'import json,sys
since=sys.argv[1]
for line in open(sys.argv[2], encoding="utf-8"):
    try: x=json.loads(line)
    except ValueError: continue
    if x.get("t","") >= since and x.get("ev","").startswith("touch: two-finger pinch"): print(x["ev"])' "$since" "$OUT/pinch-camera-app-log.jsonl")
print -r -- "$lines" > "$OUT/pinch-lines.txt"
# Two zoom lines: the first goes up, the second down.
verdict=$(python3 -I -c 'import re,sys
v=[tuple(map(float,m.groups())) for m in (re.search(r"zoom ([0-9.]+) → ([0-9.]+)", l) for l in sys.stdin) if m]
ok=len(v)>=2 and v[0][1]>v[0][0]*1.3 and v[1][1]<v[1][0]
print(("PASS" if ok else "FAIL")+" "+"; ".join(f"{a:.2f}→{b:.2f}" for a,b in v))' < "$OUT/pinch-lines.txt")
if [[ $rc -eq 0 && $verdict == PASS* ]]; then
  result pinch PASS "two-finger pinch zoomed in and out (${verdict#PASS })"
else
  result pinch FAIL "UI test exit $rc$(grep -q 'enabling automation mode' "$OUT/ui-pinch.txt" && print ' (UI automation would not start)'); zoom lines: ${verdict#* }"
fi
launch "$C" camera -isRemoteMode NO
