#!/bin/zsh
# File: Tools/DeviceTests/loupe.sh
# Description: Movable loupe on the devices: the camera phone's own loupe script, the remote's loupe
#              script (the camera logs each crop), and a reconnect that must keep the remote's area
#              (remote-hold, camera relaunch, remote-restore). PASS when both scripts report PASS and the
#              camera's first crop after the reconnect is at the held area (0.300,0.700).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
cam camera_loupe_script 16 -diagLoupeTest YES -diagLoupeScript camera
cam camera_for_remote 6
rem remote_loupe_script 22 -diagLoupeTest YES -diagLoupeScript remote
rem remote_hold 12 -diagLoupeScript remote-hold
RECONNECT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam camera_relaunch_reconnect 18
rem remote_restore 12 -diagLoupeScript remote-restore
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/loupe-camera.jsonl"
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/loupe-remote.jsonl"
cpass=$(log_since "$OUT/loupe-camera.jsonl" "$START" | grep -c '"event":"loupe script (camera phone): PASS')
rpass=$(log_since "$OUT/loupe-remote.jsonl" "$START" | grep -c '"event":"loupe script (remote): PASS')
first=$(log_since "$OUT/loupe-camera.jsonl" "$RECONNECT" | grep -o '"event":"stream loupe crop: area [0-9.,]*' | head -1 | sed 's/.*area //')
note="camera script PASS x$cpass, remote script PASS x$rpass, first crop after reconnect at ${first:-none}"
if [[ $cpass -ge 1 && $rpass -ge 1 && $first == "0.300,0.700" ]]; then
  result loupe PASS "$note"
else
  result loupe FAIL "$note (expected both PASS and 0.300,0.700)"
fi
