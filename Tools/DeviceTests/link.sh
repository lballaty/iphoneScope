#!/bin/zsh
# File: Tools/DeviceTests/link.sh
# Description: Link connection regression (build 4 Part 1): with the camera phone running, the remote is relaunched
#              N times (default 6) and given 40 s each; check-link-logs.py reads both logs: every launch must
#              connect, the median time from "starting to look" to CONNECTED must be within the target (5 s, the
#              operator's goal), and no "link self-check FAILED" line may appear (a simulator on the real link,
#              1aa6a43). It prints each launch's attempts, times and the network state, so the test also records
#              which case it measured (shared Wi-Fi, mixed, no network). Usage: link.sh [launches]
#              No photos. Part 1 is not fixed yet (2026-12-11): until it is, a FAIL on the target is expected
#              and its numbers are the measurement.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
require_unlocked
N=${1:-6}

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam camera_for_link 6
for i in $(seq 1 "$N"); do
  rem "remote_launch_$i" 40
done
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/link-camera.jsonl"
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/link-remote.jsonl"
python3 -I "$HERE/check-link-logs.py" "$OUT/link-camera.jsonl" "$OUT/link-remote.jsonl" --since "$since" --launches "$N" > "$OUT/link-check.txt"
rc=$?
first=$(head -1 "$OUT/link-check.txt")
if [[ $rc -eq 0 ]]; then result link PASS "$first"; else result link FAIL "$first (details $OUT/link-check.txt)"; fi
