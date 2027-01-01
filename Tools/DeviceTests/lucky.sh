#!/bin/zsh
# File: Tools/DeviceTests/lucky.sh
# Description: Lucky mode on the camera phone (build 5): a Moon run (200 frames) and a planet run (400 frames)
#              from the live stream, started by -diagAutoShoot, with the remote connected. Both draw a wandering test
#              disc into every frame (-diagLuckyTestDisc YES), so the whole path runs in any light, a dark room included
#              (device slot 2026-12-12 02:14: without it every frame was refused as "no bright object" and nothing
#              was combined). A third run on the real scene (no disc) is reported for the frame-rate record only.
#              Checks the camera's log for each run: "lucky frames:" (frame rate reached, frames scored, skipped
#              while scoring, unusable), both self-checks PASS (frames handled, brightness kept), "lucky combined"
#              and "lucky saved", and no "SELF-CHECK FAIL" or "lucky failed". Prints the frame-rate lines: they
#              are the measurement of how many usable frames the video stream gives on this phone.
#              Expects the settings backup to have been taken (run-all.sh does it). Adds 2 photos to Photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
# Created: 2026-12-11
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): each saved Lucky photo
#               must carry its setup record ("lucky SELF-CHECK PASS: setup record in the photo")
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): BLOCKED-HEAT instead of FAIL when the app held a run back for heat (lib.sh heat_watch)
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
rem remote_for_lucky 4
cam lucky_moon 40 -diagCaptureMode lucky -diagLuckyTarget moon -diagLuckyTestDisc YES -diagAutoShoot 1
cam lucky_planet 55 -diagCaptureMode lucky -diagLuckyTarget planet -diagLuckyTestDisc YES -diagAutoShoot 1
SCENE=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam lucky_real_scene 30 -diagCaptureMode lucky -diagLuckyTarget moon -diagAutoShoot 1
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/lucky-camera.jsonl"
L=$(log_since "$OUT/lucky-camera.jsonl" "$START" | awk -v t="$SCENE" -F'"time":"' '{ split($2, a, "\""); if (a[1] < t) print }')
SCENE_L=$(log_since "$OUT/lucky-camera.jsonl" "$SCENE")
echo "$SCENE_L" | grep -o '"event":"lucky frames: [^"]*' | sed 's/^"event":"/  real scene (information): /' | tee -a "$OUT/run.log"
runs=$(echo "$L" | grep -c '"event":"lucky frames: ')
handled=$(echo "$L" | grep -c 'lucky SELF-CHECK PASS: [0-9]* frames handled')
bright=$(echo "$L" | grep -c 'lucky SELF-CHECK PASS: brightness kept')
combined=$(echo "$L" | grep -c '"event":"lucky combined: ')
saved=$(echo "$L" | grep -c '"event":"lucky saved ')
bad=$(echo "$L" | grep -c 'lucky SELF-CHECK FAIL\|"event":"lucky failed')
# Build 5 (2026-12-14): the saved photo carries the setup record like every other photo (read back in the app).
record=$(echo "$L" | grep -c 'lucky SELF-CHECK PASS: setup record in the photo (mode Lucky')
echo "$L" | grep -o '"event":"lucky frames: [^"]*' | sed 's/^"event":"/  /' | tee -a "$OUT/run.log"
note="$runs runs, $handled frames-handled PASS, $bright brightness PASS, $combined combined, $saved saved, $record setup records, $bad failures"
heat_watch "$OUT/lucky-camera.jsonl" "$START"
if [[ $runs -ge 2 && $handled -ge 2 && $bright -ge 2 && $saved -ge 2 && $record -ge 2 && $bad -eq 0 ]]; then
  result lucky PASS "$note"
else
  result lucky FAIL "$note (expected 2 runs, both self-checks PASS twice, 2 saved with their setup record, 0 failures; log $OUT/lucky-camera.jsonl)"
fi
