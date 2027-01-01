#!/bin/zsh
# File: Tools/DeviceTests/dark.sh
# Description: Dark frames for Stack on the camera phone (build 5), with the remote connected. The camera runs
#              -diagDarkTest YES: manual 1/30 s ISO 400 for this launch, Stack mode, dark frames as the room is
#              (refused when the room is lit: "too bright"), then accepted anyway (test only), then a Stack that
#              must use them, then the dark frames put back as found. Checks the camera's log: a refusal or a PASS
#              on the first try, "dark frames kept", "stack: dark frames subtracted" with its self-check PASS, the
#              stack saved, "dark test done", and no error-level dark line.
#              Expects the settings backup to have been taken (run-all.sh does it). Adds 1 photo to Photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
# Created: 2026-12-11
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): BLOCKED-HEAT instead of FAIL when the app held the Stack back for heat (lib.sh heat_watch)
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
rem remote_for_dark 4
cam dark_test 60 -diagDarkTest YES
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/dark-camera.jsonl"
L=$(log_since "$OUT/dark-camera.jsonl" "$START")
first=$(echo "$L" | grep -c 'dark SELF-CHECK FAIL: too bright\|dark SELF-CHECK PASS: average')
kept=$(echo "$L" | grep -c '"event":"dark frames kept: ')
used=$(echo "$L" | grep -c 'stack: dark frames subtracted (.*dark SELF-CHECK PASS')
saved=$(echo "$L" | grep -c '"event":"stack saved')
done_=$(echo "$L" | grep -c '"event":"dark test done: ')
bad=$(echo "$L" | grep -c 'dark frames failed\|dark frames not kept\|dark SELF-CHECK FAIL: first\|SELF-CHECK FAIL: first frame')
echo "$L" | grep -o '"event":"\(dark\|stack: \)[^"]*' | sed 's/^"event":"/  /' | tee -a "$OUT/run.log"
note="first try judged $first, kept $kept, used by the stack $used, stack saved $saved, put back $done_, failures $bad"
heat_watch "$OUT/dark-camera.jsonl" "$START"
if [[ $first -ge 1 && $kept -ge 1 && $used -ge 1 && $saved -ge 1 && $done_ -ge 1 && $bad -eq 0 ]]; then
  result dark PASS "$note"
else
  result dark FAIL "$note (log $OUT/dark-camera.jsonl)"
fi
