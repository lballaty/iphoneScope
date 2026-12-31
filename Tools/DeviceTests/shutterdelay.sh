#!/bin/zsh
# File: Tools/DeviceTests/shutterdelay.sh
# Description: Shutter delay on the camera phone (release plan J2/J5, Design/Shutter-Delay.md): launches justScope with
#              -diagShutterDelayTest YES (DigiScope/ShutterDelayTest.swift: Single, timer off, RAW off, 5 presses each in
#              auto-quality, auto-fast, manual-quality and locked-quality, one every ~3 s once the previous photo is saved), waits for its
#              end, and check-shutterdelay-logs.py reads each photo's SHUTTER_TIMING line (press→asked, press→taken, the
#              frame's own time, press→saved) with the medians per group. Camera phone only (no remote).
#              The app's preferences are pulled before and after and compared (the test puts its settings back).
#              The user's settings are backed up from the found state first and put back after (settings test restore).
#              Adds 20 photos to Photos on the camera phone: listed in shutterdelay-check.txt for clean-up.
#              Usage: shutterdelay.sh [--no-install] [label]   (label names the result, e.g. "before" / "after")
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
# Created: 2026-12-30
export DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
INSTALL=1
if [[ ${1:-} == --no-install ]]; then INSTALL=0; shift; fi
LABEL=${1:-run}
require_unlocked

FOUND="$OUT/shutterdelay-prefs-before.plist"
prefs "$C" "$FOUND"
[[ $INSTALL == 1 ]] && install_app "$C" "$APP" camera
sleep 3
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
# The user's settings backed up from the found state (run-all.sh's way), put back after the test.
cam settings_backup 8 -diagSettingsTest backup -diagSettingsFoundState "$(base64 < "$FOUND")"
# Launch arguments for this launch only (the saved values are untouched): no pre-capture or high-speed burst, so a press
# is one camera photo; mounting mode off (the iPhone 12 was found with it on, 2026-12-30, and every press was refused).
cam "camera_shutterdelay_$LABEL" 5 -diagShutterDelayTest YES -preCaptureSeconds 0 -highSpeedBurst NO -mountingMode.on NO
done=0
for i in {1..36}; do
  sleep 10
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/shutterdelay-$LABEL-camera.jsonl"
  if log_since "$OUT/shutterdelay-$LABEL-camera.jsonl" "$since" | grep -q '"event":"shutter delay test: end'; then done=1; break; fi
done
# The user's settings and screen keys back as found, then open once more without test arguments, and leave it open in
# front (the phone must not auto-lock on the home screen).
cam settings_restore 10 -diagSettingsTest restore -diagPutBackKeys "$(putback_json "$FOUND")" -diagPutBackSetups "$(putback_setups_json "$FOUND")"
cam camera_plain 5
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/shutterdelay-$LABEL-restore.jsonl"
if log_since "$OUT/shutterdelay-$LABEL-restore.jsonl" "$since" | grep -q "settings test: restore – the user's settings are back"; then
  result "shutterdelay-$LABEL-restore" PASS "the user's settings are back"
else
  result "shutterdelay-$LABEL-restore" FAIL "no restore line"
fi
prefs "$C" "$OUT/shutterdelay-prefs-after.plist"
if [[ $done -ne 1 ]]; then
  result "shutterdelay-$LABEL" FAIL "no 'shutter delay test: end' within 6 min (log $OUT/shutterdelay-$LABEL-camera.jsonl)"
  exit 1
fi
python3 -I "$HERE/check-shutterdelay-logs.py" "$OUT/shutterdelay-$LABEL-camera.jsonl" --since "$since" > "$OUT/shutterdelay-$LABEL-check.txt"
rc=$?
# Preferences as found: every key's value the same before and after (keys the app rewrites on every launch excepted).
prefdiff=$(diff <(grep -vE '"(lastLaunch|launchCount|lastActive|diag[A-Za-z]*|NSWindow[^"]*)" =>' "$OUT/shutterdelay-prefs-before.plist.txt") \
                <(grep -vE '"(lastLaunch|launchCount|lastActive|diag[A-Za-z]*|NSWindow[^"]*)" =>' "$OUT/shutterdelay-prefs-after.plist.txt"))
if [[ -n $prefdiff ]]; then
  print -r -- "$prefdiff" > "$OUT/shutterdelay-$LABEL-prefs-diff.txt"
  echo "preferences changed by the run (see shutterdelay-$LABEL-prefs-diff.txt):" >> "$OUT/shutterdelay-$LABEL-check.txt"
  print -r -- "$prefdiff" >> "$OUT/shutterdelay-$LABEL-check.txt"
fi
first=$(head -1 "$OUT/shutterdelay-$LABEL-check.txt")
if [[ $rc -eq 0 ]]; then
  result "shutterdelay-$LABEL" PASS "$first${prefdiff:+ (preferences differ: see check file)}"
else
  result "shutterdelay-$LABEL" FAIL "$first (details $OUT/shutterdelay-$LABEL-check.txt)"
fi
