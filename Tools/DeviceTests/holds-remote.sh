#!/bin/zsh
# File: Tools/DeviceTests/holds-remote.sh
# Description: The remote's last-photo hold against a real camera phone (Design/Press-And-Hold.md): the UI test
#              HoldsThemesUserTests/testRemoteHoldOnLastPhotoOpensItsMenu on the remote, twice. Pass 1 with the camera
#              phone on "Save photos on: Camera phone" (-diagTransferSetting camera): the menu acts on the camera phone's
#              photo ("Last photo on the camera phone"). Pass 2 on "Remote" (-diagTransferSetting remote): the camera keeps
#              no copy, so the menu acts on the remote's own copy (Mac remote device run 2026-12-26: Flag went to an older
#              photo on the camera phone). Then the remote's app log must name the side each time ("hold.lastPhoto: menu
#              acts on …") and hold no delete line. The menu is closed without choosing anything. Takes 2 photos: one
#              kept on the camera phone, one saved on the remote. Any iPhone or iPad remote: JUSTSCOPE_TEST_REMOTE_ID=<id>.
#              Usage: run-all.sh --only "script:$PWD/Tools/DeviceTests/holds-remote.sh" (its settings backup puts both
#              phones back), or part of a run with both devices.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, device evidence)
# Created: 2026-12-26
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build10-verify):
#               the remote pins the bench's camera (TEST_RUNNER_LINK_PREFER_CAMERA) and the test fails if it drives another
#               (iPad Air run 2026-12-26: the shutter went to another worker's iPhone 13)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): SKIP in a camera-only run (DEVICE_CAMERA_ONLY=1)

source "${0:A:h}/lib.sh"
needs_remote holds-remote "the remote's last-photo hold (a UI test on the remote)"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "holds-remote: build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/holds-remote-build.txt" 2>&1 ||
  { result holds-remote FAIL "UI test build failed ($OUT/holds-remote-build.txt)"; exit 1; }
for dev in "$C" "$R"; do
  xcrun devicectl device install app --device "$dev" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
done
overall=0
for pass in "camera camera" "remote here"; do
  setting=${pass% *}; side=${pass#* }
  cam "Save photos on $setting (this launch only)" 6 -diagTransferSetting "$setting"
  since=$(date -u +%Y-%m-%dT%H:%M:%S)
  say "holds-remote: remote hold on the last photo, camera on $setting (menu must act: $side)"
  xcui_test "$R" "$OUT/ui-holds-remote-$side.xcresult" "$OUT/ui-holds-remote-$side.txt" \
    HoldsThemesUserTests/testRemoteHoldOnLastPhotoOpensItsMenu TEST_RUNNER_HOLD_SIDE=$side TEST_RUNNER_LINK_PREFER_CAMERA="$CAMERA_LINK_NAME"
  rc=$?
  pull "$R" Documents/Diagnostics/app-log.jsonl "$OUT/holds-remote-$side-app-log.jsonl"
  logs=$(python3 -I - "$OUT/holds-remote-$side-app-log.jsonl" "$since" "$side" <<'EOF'
import json, sys
path, since, side = sys.argv[1:4]
want = "menu acts on this device's copy" if side == "here" else "menu acts on the camera phone's newest photo"
acts, shown, deletes = 0, 0, []
try:
    for raw in open(path, encoding="utf-8"):
        try: l = json.loads(raw)
        except ValueError: continue
        ev = l.get("ev", "")
        if l.get("t", "") < since or "hold.lastPhoto" not in ev: continue
        acts += want in ev
        shown += "menu shown" in ev
        if "delete" in ev and "cancelled" not in ev: deletes.append(ev[:120])
except FileNotFoundError:
    print("FAIL log missing"); sys.exit(1)
ok = acts >= 1 and shown >= 1 and not deletes
print(f"{'PASS' if ok else 'FAIL'} '{want}' x{acts}, menu shown x{shown}, delete lines {len(deletes)}{': ' + deletes[0] if deletes else ''}")
sys.exit(0 if ok else 1)
EOF
)
  lrc=$?
  summary=$(grep -m1 "UISIM remote SUMMARY" "$OUT/ui-holds-remote-$side.txt" | sed 's/.*SUMMARY //')
  if [[ $rc -eq 0 && $lrc -eq 0 ]]; then
    result "holds-remote-$side" PASS "camera on $setting: ${summary:-UI test passed}; log $logs"
  else
    overall=1
    result "holds-remote-$side" FAIL "camera on $setting: UI test exit $rc (${summary:-no summary}); log $logs; FAIL steps: $(grep 'UISIM remote .* FAIL' "$OUT/ui-holds-remote-$side.txt" | head -3 | tr '\n' ' ') ($OUT/ui-holds-remote-$side.txt)"
  fi
done
launch "$C" camera -isRemoteMode NO
launch "$R" remote -isRemoteMode YES
exit $overall
