#!/bin/zsh
# File: Tools/DeviceTests/holds-themes.sh
# Description: Press-and-hold part 2 and themes on the camera phone (Design/Press-And-Hold.md, Design/Themes.md): the UI
#              tests in DigiScopeUITests/HoldsThemesUserTests.swift (hold on the picture → AE/AF lock, a tap ends it; hold
#              on ⋯ → Night on/off without opening the menu; hold on the last-photo slot → its menu, closed with Cancel;
#              themes when present), then the app log's hold.<name> and theme.* lines. Never deletes a photo.
#              Run inside the suite (its settings backup puts night mode and the theme back):
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/holds-themes.sh"
#              Written 2026-12-25 without devices: not yet run.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
# Created: 2026-12-25

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/holds-build.txt" 2>&1 || { result holds-themes FAIL "UI test build failed ($OUT/holds-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "UI tests: press and hold, themes (camera phone)"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$C" \
  -derivedDataPath "$UIDD" -resultBundlePath "$OUT/ui-holds.xcresult" test-without-building \
  -only-testing:DigiScopeUITests/HoldsThemesUserTests > "$OUT/ui-holds.txt" 2>&1
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/holds-app-log.jsonl"
python3 -I "$HERE/check-holds-themes-logs.py" "$OUT/holds-app-log.jsonl" "$since" > "$OUT/holds-logs.txt" 2>&1
logs=$?
passed=$(grep -c "Test Case .* passed" "$OUT/ui-holds.txt"); failed=$(grep -c "Test Case .* failed" "$OUT/ui-holds.txt")
if [[ $rc -eq 0 && $failed -eq 0 && $logs -eq 0 ]]; then
  result holds-themes PASS "$passed UI tests passed; $(tail -1 "$OUT/holds-logs.txt")"
else
  result holds-themes FAIL "UI test exit $rc, $passed passed, $failed failed; logs: $(tail -1 "$OUT/holds-logs.txt") ($OUT/ui-holds.txt)"
fi
launch "$C" camera -isRemoteMode NO
