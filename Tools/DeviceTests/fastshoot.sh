#!/bin/zsh
# File: Tools/DeviceTests/fastshoot.sh
# Description: Build 4 fast-shooting test on the camera phone (in-app, -diagFastShootTest): burst sizes and
#              keep limits with clamping, Fast shutter, each slowest-auto-shutter choice read back from the
#              camera, the ready-made "Action" configuration, put back as found. With "count" (default) it
#              also takes one burst 5 keep 2 and 4 fast Single presses: 6 photos in Photos on the camera
#              phone, listed in fastshoot-check.txt for the operator's clean-up. Usage: fastshoot.sh [sweep|count]
#              Needs lib.sh and config.local.sh (see README). check-fastshoot-logs.py reads the camera log.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
require_unlocked
PHASE=${1:-count}

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
rem remote_plain 5
cam "camera_fastshoot_$PHASE" 5 -diagFastShootTest "$PHASE"
done=0
for i in {1..24}; do
  sleep 10
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/fastshoot-camera.jsonl"
  if log_since "$OUT/fastshoot-camera.jsonl" "$since" | grep -q '"event":"fastshoot test: end'; then done=1; break; fi
done
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/fastshoot-remote.jsonl"
if [[ $done -ne 1 ]]; then
  result "fastshoot-$PHASE" FAIL "no 'fastshoot test: end' within 4 min (log $OUT/fastshoot-camera.jsonl)"
  exit 1
fi
python3 -I "$HERE/check-fastshoot-logs.py" "$OUT/fastshoot-camera.jsonl" --since "$since" --phase "$PHASE" > "$OUT/fastshoot-check.txt"
rc=$?
first=$(head -1 "$OUT/fastshoot-check.txt")
if [[ $rc -eq 0 ]]; then result "fastshoot-$PHASE" PASS "$first"; else result "fastshoot-$PHASE" FAIL "$first (details $OUT/fastshoot-check.txt)"; fi
