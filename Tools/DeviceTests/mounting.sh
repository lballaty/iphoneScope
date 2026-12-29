#!/bin/zsh
# File: Tools/DeviceTests/mounting.sh
# Description: Mounting mode on the camera phone (Design/Mounting-Mode.md), two phases judged from the always-on log by
#              check-mounting-logs.py:
#                selftest  -diagMountingTest YES (MountingSelfTest.swift): test settings, mounting on (camera read back at
#                          zoom 1×, lens at ∞), every capture path tried (on-screen shutter, side button, remote, timer,
#                          Steady, video, Repeat, Siri/Shortcuts, motion trigger, Burst, Stack, Lucky, long stack, dark
#                          frames): each blocked and logged, no photo taken; camera commands refused; off: the test
#                          settings restored; the phone's own settings put back;
#                touch     MountingUITests: random taps, swipes, holds and pinches on the mounting screen change nothing
#                          and take nothing; a short tap on Done does not leave; holding Done does.
#              Camera phone only (DEVICE_CAMERA_ONLY=1 is fine; an iPad is never a camera). Takes no photos. The settings
#              the self-test changes are put back by the app itself, and run-all.sh's put-back covers them too.
#              About 4 minutes. Results: "mounting-selftest|touch PASS|FAIL …".
#              Usage: Tools/DeviceTests/mounting.sh   (also: run-all.sh --only mounting). Needs "Enable UI Automation".
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
# Created: 2026-12-26
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession):
#               UI tests built once per run (ui_build); xcui_test waits for the passcode (ONE-SESSION.md)
source "${0:A:h}/lib.sh"
require_unlocked
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"

judge() {  # judge <phase> <since>
  local name=$1 since=$2 rc line
  if ! pull "$C" Documents/Diagnostics/log.jsonl "$OUT/mounting-$name.jsonl"; then
    result "mounting-$name" FAIL "log not copied"; return
  fi
  python3 -I "$HERE/check-mounting-logs.py" "$OUT/mounting-$name.jsonl" --since "$since" --phase "$name" > "$OUT/mounting-$name-check.txt"
  rc=$?
  line=$(head -1 "$OUT/mounting-$name-check.txt")
  if [[ $rc -eq 0 ]]; then result "mounting-$name" PASS "${line#*: }"
  else result "mounting-$name" FAIL "${line#*: } (details $OUT/mounting-$name-check.txt)"; fi
}

# Phase 1: the in-app self-test (starts 4 s after the camera runs; about 50 s).
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam mounting_selftest 80 -diagMountingTest YES
judge selftest "$since"

# Phase 2: by hand, through the UI (the UI tests' build, as layoutmatrix.sh).
say "mounting: build UI tests"
if ui_build "$OUT/mounting-uitests-build.txt"; then
  xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  xcui_test "$C" "$OUT/mounting-touch.xcresult" "$OUT/mounting-touch.txt" "MountingUITests/testMountingScreenIgnoresTouches"
  grep "UISIM Mounting" "$OUT/mounting-touch.txt" | sed 's/^/  /' | tee -a "$OUT/run.log"
  if grep -q "UISIM Mounting .* FAIL" "$OUT/mounting-touch.txt" || ! grep -q "UISIM Mounting hold Done PASS" "$OUT/mounting-touch.txt"; then
    result mounting-touch FAIL "$(grep -m1 'UISIM Mounting .* FAIL' "$OUT/mounting-touch.txt" || echo 'UI test did not finish') ($OUT/mounting-touch.txt)"
  else
    judge touch "$since"
  fi
else
  result mounting-touch FAIL "UI test build failed ($OUT/mounting-uitests-build.txt)"
fi
