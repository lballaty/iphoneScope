#!/bin/zsh
# File: Tools/DeviceTests/af-hang.sh
# Description: Autofocus hang isolation on the camera phone (-diagAFHangTest, DigiScope/AFHangTest.swift):
#              AF centre 3 times each alone, with a zoom change, with a manual→auto exposure change and with
#              both; reports which variants hang (lock only through the 6 s / 12 s recovery, or never). About
#              3 min. Run inside run-all.sh (--only "afhang"), which backs up and restores the device settings.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
require_unlocked
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
rem remote_plain 5
cam af_hang_test 5 -diagAFHangTest YES
for i in {1..24}; do
  sleep 15
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/af-hang-camera.jsonl"
  log_since "$OUT/af-hang-camera.jsonl" "$since" | grep -q '"event":"af hang test: done' && break
done
summary=$(log_since "$OUT/af-hang-camera.jsonl" "$since" | grep -o '"event":"af hang test: summary[^"]*"' | tail -1)
log_since "$OUT/af-hang-camera.jsonl" "$since" | grep -o '"event":"af hang test: round[^"]*"' > "$OUT/af-hang-trials.txt"
if [[ -z $summary ]]; then
  result af-hang FAIL "no summary within 6 min"
elif grep -q "HUNG" "$OUT/af-hang-trials.txt"; then
  result af-hang FAIL "${summary#*summary: } (trials: $OUT/af-hang-trials.txt)"
else
  result af-hang PASS "${summary#*summary: }"
fi
