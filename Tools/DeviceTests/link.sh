#!/bin/zsh
# File: Tools/DeviceTests/link.sh
# Description: Link connection regression (build 4 Part 1): with the camera phone running, the remote is relaunched
#              N times (default 6) and given 40 s each; check-link-logs.py reads both logs: every launch must
#              connect, the median time from "starting to look" to CONNECTED must be within the target (5 s, the
#              operator's goal), and no "link self-check FAILED" line may appear (a simulator on the real link,
#              1aa6a43). It prints each launch's attempts, times and the network state, so the test also records
#              which case it measured (shared Wi-Fi, mixed, no network) and which link carried it.
#              Usage: link.sh [launches] [mc|nw]  (mc = MultipeerConnectivity, the default; nw = the Network.framework
#              peer-to-peer prototype, NWLink.swift; both phones get the same -diagLinkTransport)
#              No photos. Part 1 is not fixed yet (2026-12-11): until it is, a FAIL on the target is expected
#              and its numbers are the measurement.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
require_unlocked
N=${1:-6}
T=${2:-mc}

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam "camera_for_link_$T" 6 -diagLinkTransport "$T"
for i in $(seq 1 "$N"); do
  rem "remote_launch_${T}_$i" 40 -diagLinkTransport "$T"
done
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/link-$T-camera.jsonl"
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/link-$T-remote.jsonl"
python3 -I "$HERE/check-link-logs.py" "$OUT/link-$T-camera.jsonl" "$OUT/link-$T-remote.jsonl" --since "$since" --launches "$N" > "$OUT/link-$T-check.txt"
rc=$?
first=$(head -1 "$OUT/link-$T-check.txt")
if [[ $rc -eq 0 ]]; then result "link-$T" PASS "$first"; else result "link-$T" FAIL "$first (details $OUT/link-$T-check.txt)"; fi
