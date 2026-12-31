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
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 10 regression fixes): only the camera tests (-only-testing per test, testRemote… left to holds-remote.sh)
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession):
#               UI tests built once per run (ui_build); the session through xcui_test, which waits for the passcode
#               (ONE-SESSION.md); the test list from uisession.sh onesession_pairs
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               b13 layout fixes): every camera test reaches xcodebuild (the list was joined before the names were stripped)

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "build UI tests"
ui_build "$OUT/holds-build.txt" || { result holds-themes FAIL "UI test build failed ($OUT/holds-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%S)
# The camera phone's tests only: the class also holds the remote-role tests (testRemote…, run by holds-remote.sh on the
# remote). Build 10 regression (2026-12-26 23:03): the whole class ran here and testRemoteHoldOnLastPhotoOpensItsMenu
# failed on the camera phone. Read from the class, so a new camera test is included without editing this script.
# The camera tests of HoldsThemesUserTests (uisession.sh onesession_pairs: the same list the dry-run plan shows).
pairs=(${(f)"$(onesession_pairs holdsthemes camera)"})
tests=(${pairs#*=HoldsThemesUserTests/})
if [[ ${#tests} -eq 0 ]]; then
  result holds-themes FAIL "no camera tests found in DigiScopeUITests/HoldsThemesUserTests.swift"; exit 1
fi
say "UI tests: press and hold, themes (camera phone): ${(j:, :)tests}"
# One session for all of them (as before), now with the automation wait and retry of xcui_test (ONE-SESSION.md).
# (@): inside the quotes the list was joined before #*= ran, so only the first name lost its "ui-holds-…=" and the
# other three -only-testing names matched no test: 1 of 4 ran (build 13 device run 2026-12-31, holds-themes 0 of 4).
xcui_test "$C" "$OUT/ui-holds.xcresult" "$OUT/ui-holds.txt" "${(j: :)${(@)pairs#*=}}"
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/holds-app-log.jsonl"
python3 -I "$HERE/check-holds-themes-logs.py" "$OUT/holds-app-log.jsonl" "$since" > "$OUT/holds-logs.txt" 2>&1
logs=$?
passed=$(grep -c "Test Case .* passed" "$OUT/ui-holds.txt"); failed=$(grep -c "Test Case .* failed" "$OUT/ui-holds.txt")
if [[ $rc -eq 0 && $failed -eq 0 && $logs -eq 0 && $passed -eq ${#tests} ]]; then
  result holds-themes PASS "$passed of ${#tests} UI tests passed; $(tail -1 "$OUT/holds-logs.txt")"
else
  result holds-themes FAIL "UI test exit $rc, $passed of ${#tests} passed, $failed failed; logs: $(tail -1 "$OUT/holds-logs.txt") ($OUT/ui-holds.txt)"
fi
launch "$C" camera -isRemoteMode NO
