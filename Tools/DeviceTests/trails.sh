#!/bin/zsh
# File: Tools/DeviceTests/trails.sh
# Description: Star trails (build 5), daytime-safe: a 4-photo Repeat run every 3 s with Star trails and Timelapse on
#              (-diagRepeatTrails YES), started by -diagAutoShoot, with the remote connected. Checks the camera's log:
#              trails on, each photo added, the self-check PASS, "star trails saved (4 photos)", the timelapse (of the
#              trail building) saved, no star-trails error. Expects the settings backup to have been taken (run-all.sh
#              does it). Adds 4 photos, 1 trail photo and 1 timelapse to Photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
# Created: 2026-12-12
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
rem remote_for_trails 4
cam repeat_trails 45 -diagCaptureMode single -diagRepeatEvery 3 -diagRepeatCount 4 -diagRepeatTimelapse YES -diagRepeatBattery 0 -diagRepeatTrails YES -diagAutoShoot 1
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/trails-camera.jsonl"
L=$(log_since "$OUT/trails-camera.jsonl" "$START")
on=$(echo "$L" | grep -c '"event":"star trails on for this run')
check=$(echo "$L" | grep -c 'star trails SELF-CHECK PASS')
saved=$(echo "$L" | grep -c '"event":"star trails saved (4 photos)')
lapse=$(echo "$L" | grep -c '"event":"timelapse saved')
bad=$(echo "$L" | grep -c 'star trails SELF-CHECK FAIL\|star trails save failed\|star trails: nothing to save\|star trails: .*not added')
echo "$L" | grep -o '"event":"star trails[^"]*' | sed 's/^"event":"/  /' | tee -a "$OUT/run.log"
note="on $on, self-check PASS $check, trail saved $saved, timelapse saved $lapse, failures $bad"
if [[ $on -ge 1 && $check -ge 1 && $saved -ge 1 && $lapse -ge 1 && $bad -eq 0 ]]; then
  result trails PASS "$note"
else
  result trails FAIL "$note (log $OUT/trails-camera.jsonl)"
fi
