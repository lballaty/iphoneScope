#!/bin/zsh
# File: Tools/DeviceTests/phonehold.sh
# Description: The phone hold on the camera phone (Design/Phone-Hold.md): a Single photo in Scope and in No scope with
#              each fake hold (-diagFakeHold 0, 90, 180, 270; the mode set for each launch only with -scopeMode, never
#              saved), then No scope held "top to the left" with pre-capture on (-preCaptureSeconds 1: photos made from the
#              live picture follow the hold too, audit defect 1). Checked from the always-on log by
#              check-phonehold-logs.py: the press's [PHONE_HOLD] line names the fake hold and the mode, and every saved
#              photo's [PHOTO_ORIENTATION] line (read from the bytes handed to Photos) is landscape for 0 and 180 and
#              portrait for 90 and 270, the camera photo's EXIF orientation 1 / 6 / 3 / 8. Its photos are test photos (TEST_
#              names, recorded for deletion by id); the user's settings are put back by run-all.sh.
#              Usage: DEVICE_CAMERA_ONLY=1 Tools/DeviceTests/run-all.sh --only phonehold
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3)
# Created: 2026-12-31

source "${0:A:h}/lib.sh"
require_unlocked

# Mounting mode found on blocks every capture: ended for this part only (run-all.sh puts the found state back).
prefs "$C" "$OUT/phonehold-start.plist" >/dev/null 2>&1
if [[ -n $(mounting_on "$OUT/phonehold-start.plist") ]]; then
  say "phonehold: mounting mode found on; ended for this part (the found state is put back by the restore)"
  launch "$C" camera -isRemoteMode NO -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
  sleep 10
fi
windows=()
labels=()
for mode in scope noScope; do
  for hold in 0 90 180 270; do
    windows+=($(date -u +%Y-%m-%dT%H:%M:%SZ))
    labels+=("${mode}:${hold}:single")   # braces: zsh reads "$mode:h" as a modifier
    cam "hold_${mode}_${hold}" 22 -diagAutoShoot 1 -diagCaptureMode Single -diagZoom 1 -scopeMode $mode -diagFakeHold $hold
  done
done
windows+=($(date -u +%Y-%m-%dT%H:%M:%SZ))
labels+=("noScope:0:precapture")
cam hold_noScope_0_precapture 30 -diagAutoShoot 1 -diagCaptureMode Single -diagZoom 1 -scopeMode noScope -diagFakeHold 0 \
  -preCaptureSeconds 1
windows+=($(date -u +%Y-%m-%dT%H:%M:%SZ))
# Back to a plain launch, so the phone is left with justScope open as the user opens it.
cam hold_plain 5
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/phonehold-camera.jsonl"
# Kept, so the check can be run again on the pulled log without the phone.
print -r -- "--windows $windows --labels $labels" > "$OUT/phonehold-windows.txt"
python3 -I "$HERE/check-phonehold-logs.py" "$OUT/phonehold-camera.jsonl" --windows $windows --labels $labels > "$OUT/phonehold-check.txt"
rc=$?
summary=$(tail -1 "$OUT/phonehold-check.txt")
if [[ $rc -eq 0 ]]; then
  result phonehold PASS "$summary"
else
  result phonehold FAIL "$summary ($(grep '^FAIL' "$OUT/phonehold-check.txt" | head -3 | tr '\n' ' '); details $OUT/phonehold-check.txt)"
fi
