#!/bin/zsh
# File: Tools/DeviceTests/menus.sh
# Description: Menus and buttons with finger-length touches on the camera phone (operator 2026-12-19: "the buttons and
#              the menu items activating and deactivating are super unreliable"): the Settings button's quick choice
#              (every item, All settings…, pins; sample lists and the person's own), the ⋯ menu's night mode switch 12
#              times, Loupe / Peaking / Focus Auto-Manual 8 times each, night mode's screen and its way out, and
#              two-finger pinch. Passes when every test passes and the app's touch trace shows no CANCELLED touch.
#              Run inside the suite (its settings backup holds the user's lists and settings):
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/menus.sh"
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
# Created: 2026-12-19

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/menus-build.txt" 2>&1 || { result menus FAIL "UI test build failed ($OUT/menus-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "UI tests: menus and buttons on the camera phone"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$C" \
  -derivedDataPath "$UIDD" -resultBundlePath "$OUT/ui-menus.xcresult" test-without-building \
  -only-testing:DigiScopeUITests/QuickSettingsUserTests -only-testing:DigiScopeUITests/MenuReliabilityTests \
  -only-testing:DigiScopeUITests/PinchUserTests/testTwoFingerPinchZoomsInAndOut > "$OUT/ui-menus.txt" 2>&1
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/menus-app-log.jsonl"
counts=$(python3 -I -c 'import json,sys
c=t=0
for l in open(sys.argv[1],encoding="utf-8"):
    try: x=json.loads(l)
    except ValueError: continue
    e=x.get("ev","")
    if x.get("t","")>=sys.argv[2] and e.startswith(("touch trace: tap","touch trace: drag")): t+=1; c+="CANCELLED" in e
print(t, c)' "$OUT/menus-app-log.jsonl" "$since" 2>/dev/null)
touches=${counts% *}; cancelled=${counts#* }
passed=$(grep -c "Test Case .* passed" "$OUT/ui-menus.txt"); failed=$(grep -c "Test Case .* failed" "$OUT/ui-menus.txt")
if [[ $rc -eq 0 && $failed -eq 0 && $cancelled == 0 && ${touches:-0} -gt 0 ]]; then
  result menus PASS "$passed UI tests passed; $touches touches, none cancelled"
else
  result menus FAIL "UI test exit $rc, $passed passed, $failed failed; $touches touches, $cancelled cancelled ($OUT/ui-menus.txt)"
fi
launch "$C" camera -isRemoteMode NO
