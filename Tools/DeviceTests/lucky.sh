#!/bin/zsh
# File: Tools/DeviceTests/lucky.sh
# Description: Lucky mode on the camera phone (build 5): a Moon run (200 frames) and a planet run (400 frames)
#              from the live stream, started by -diagAutoShoot, with the remote connected. Point the scope or
#              phone at anything bright (indoors is fine: the pipeline is tested, not the sky).
#              Checks the camera's log for each run: "lucky frames:" (frame rate reached, frames scored, skipped
#              while scoring, unusable), both self-checks PASS (frames handled, brightness kept), "lucky combined"
#              and "lucky saved", and no "SELF-CHECK FAIL" or "lucky failed". Prints the frame-rate lines: they
#              are the measurement of how many usable frames the video stream gives on this phone.
#              Expects the settings backup to have been taken (run-all.sh does it). Adds 2 photos to Photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
rem remote_for_lucky 4
cam lucky_moon 40 -diagCaptureMode lucky -diagLuckyTarget moon -diagAutoShoot 1
cam lucky_planet 55 -diagCaptureMode lucky -diagLuckyTarget planet -diagAutoShoot 1
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/lucky-camera.jsonl"
L=$(log_since "$OUT/lucky-camera.jsonl" "$START")
runs=$(echo "$L" | grep -c '"event":"lucky frames: ')
handled=$(echo "$L" | grep -c 'lucky SELF-CHECK PASS: [0-9]* frames handled')
bright=$(echo "$L" | grep -c 'lucky SELF-CHECK PASS: brightness kept')
combined=$(echo "$L" | grep -c '"event":"lucky combined: ')
saved=$(echo "$L" | grep -c '"event":"lucky saved ')
bad=$(echo "$L" | grep -c 'lucky SELF-CHECK FAIL\|"event":"lucky failed')
echo "$L" | grep -o '"event":"lucky frames: [^"]*' | sed 's/^"event":"/  /' | tee -a "$OUT/run.log"
note="$runs runs, $handled frames-handled PASS, $bright brightness PASS, $combined combined, $saved saved, $bad failures"
if [[ $runs -ge 2 && $handled -ge 2 && $bright -ge 2 && $saved -ge 2 && $bad -eq 0 ]]; then
  result lucky PASS "$note"
else
  result lucky FAIL "$note (expected 2 runs, both self-checks PASS twice, 2 saved, 0 failures; log $OUT/lucky-camera.jsonl)"
fi
