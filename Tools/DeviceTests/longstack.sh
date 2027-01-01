#!/bin/zsh
# File: Tools/DeviceTests/longstack.sh
# Description: Long astro stacks on the camera phone (build 5), daytime-safe (aim at anything; indoors the frames have
#              no stars, so they are lined up by picture). With the remote connected:
#              1. a 300-frame long stack started by -diagAutoShoot, stopped 20 s later by a second shutter press: the
#                 stop is logged as asked from the camera phone, what was combined is saved;
#              2. a 300-frame long stack with -diagFakeBattery 15 -diagStackBatteryStop 20: stops at once on the battery
#                 level, nothing saved.
#              Checks the camera's log: start lines, per-frame lines, the stop reasons, both self-checks PASS for run 1
#              (frames counted, brightness kept, the shutter stops it without a start question; the last also on run 2),
#              "stack saved (long" once with its setup record, no error-level long-stack line.
#              Expects the settings backup to have been taken (run-all.sh does it). Adds 1 photo to Photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
# Created: 2026-12-12
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): the saved photo's setup
#               record ("long stack SELF-CHECK PASS: setup record in the photo") is required
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): BLOCKED-HEAT instead of FAIL when the app stopped the stacks for heat (lib.sh heat_watch)
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
rem remote_for_longstack 4
cam longstack_stopped 45 -diagCaptureMode stack -diagStackFrames 300 -diagAutoShoot 2 -diagAutoShootEvery 20000
cam longstack_battery 15 -diagCaptureMode stack -diagStackFrames 300 -diagFakeBattery 15 -diagStackBatteryStop 20 -diagAutoShoot 1
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/longstack-camera.jsonl"
L=$(log_since "$OUT/longstack-camera.jsonl" "$START")
starts=$(echo "$L" | grep -c '"event":"long stack start: ')
frames=$(echo "$L" | grep -c '"event":"long stack frame ')
user=$(echo "$L" | grep -c 'long stack stopped: stopped from the camera phone')
battery=$(echo "$L" | grep -c 'long stack stopped: battery at 15% (stop at 20%)')
checks=$(echo "$L" | grep -c 'long stack SELF-CHECK PASS')
saved=$(echo "$L" | grep -c '"event":"stack saved (long')
bad=$(echo "$L" | grep -c 'long stack SELF-CHECK FAIL\|long stack failed\|"level":"error".*long stack')
echo "$L" | grep -o '"event":"long stack \(start\|stopped\|SELF-CHECK\)[^"]*' | sed 's/^"event":"/  /' | tee -a "$OUT/run.log"
# Build 5 (2026-12-14): the saved photo carries the setup record like every other photo (read back in the app).
record=$(echo "$L" | grep -c 'long stack SELF-CHECK PASS: setup record in the photo (mode LongStack')
note="$starts starts, $frames frame lines, stopped by the shutter $user, by the battery $battery, self-checks PASS $checks, saved $saved, setup records $record, failures $bad"
heat_watch "$OUT/longstack-camera.jsonl" "$START"
if [[ $starts -ge 2 && $frames -ge 5 && $user -ge 1 && $battery -ge 1 && $checks -ge 5 && $saved -eq 1 && $record -eq 1 && $bad -eq 0 ]]; then
  result longstack PASS "$note"
else
  result longstack FAIL "$note (log $OUT/longstack-camera.jsonl)"
fi
