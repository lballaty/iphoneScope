#!/bin/zsh
# File: Tools/DeviceTests/overlays.sh
# Description: What is drawn over the photo (operator 2026-12-11 23:34–23:36: "minimize notifications overlapping
#              the photo itself"), driven from each phone. The camera phone runs with the simulated warnings (heat,
#              battery 15%, storage 300 MB, a failed save, and worker-logging's dark / slow-view picture checks on a
#              build that has them); the in-app overlay walk (-diagLayoutOnly) sets Haze Low (Enhanced button
#              shown), makes a message, then walks every tab, the More… card, edge taps, the loupe and full screen
#              (with a message over the photo). check-layout-logs.py then requires, from the always-on log lines:
#              every warning and the Enhanced button reported by name, no "overlay ERROR" (nothing the user did
#              not open covers 5% or more of the photo), no layout or loupe ERROR, one photo size per screen.
#              Adds one photo (the failed save is simulated, so nothing reaches Photos). Settings are put back by
#              run-all.sh's restore.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
require_unlocked

FAKES=(-diagFakeThermal serious -diagFakeBattery 15 -diagFakeStorageMB 300 -diagFakeSaveFailure YES -diagAutoShoot 1)
EXPECT="warning thermal,warning battery,warning storage,warning save,Enhanced chip,message,loupe box"

wait_result() {
  local dev=$1 name=$2 phone=$3 since=$4 i
  for i in {1..40}; do
    sleep 15
    pull "$dev" Documents/Diagnostics/log.jsonl "$OUT/$name.jsonl"
    if log_since "$OUT/$name.jsonl" "$since" | grep -q "\"event\":\"controls test ($phone): RESULT"; then return 0; fi
  done
  return 1
}

sweep() {
  local which=$1 since summary rc
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [[ $which == remote ]]; then
    cam camera_with_warnings 12 "${FAKES[@]}"
    rem overlays_remote 5 -diagRemoteControlsTest YES -diagLayoutOnly YES
    wait_result "$R" overlays-remote-remote remote "$since" || { result overlays-remote FAIL "no RESULT within 10 min"; return; }
    pull "$C" Documents/Diagnostics/log.jsonl "$OUT/overlays-remote-camera.jsonl"
    summary=$(log_since "$OUT/overlays-remote-remote.jsonl" "$since" | grep -o '"event":"controls test (remote): summary[^"]*"' | tail -1)
    # The remote's own screen is what is checked (its log); the camera's log for its own lines.
    python3 -I "$HERE/check-layout-logs.py" "$OUT/overlays-remote-remote.jsonl" --since "$since" --expect "$EXPECT" > "$OUT/overlays-remote-check.txt"
  else
    rem remote_plain 5
    cam overlays_camera 5 -diagCameraControlsTest YES -diagLayoutOnly YES "${FAKES[@]}"
    wait_result "$C" overlays-camera-camera "camera phone" "$since" || { result overlays-camera FAIL "no RESULT within 10 min"; return; }
    summary=$(log_since "$OUT/overlays-camera-camera.jsonl" "$since" | grep -o '"event":"controls test (camera phone): summary[^"]*"' | tail -1)
    python3 -I "$HERE/check-layout-logs.py" "$OUT/overlays-camera-camera.jsonl" --since "$since" --expect "$EXPECT" > "$OUT/overlays-camera-check.txt"
  fi
  rc=$?
  if [[ $rc -eq 0 ]]; then
    result "overlays-$which" PASS "${summary#*summary: }; $(head -1 "$OUT/overlays-$which-check.txt")"
  else
    result "overlays-$which" FAIL "${summary#*summary: }; $(head -1 "$OUT/overlays-$which-check.txt") (details $OUT/overlays-$which-check.txt)"
  fi
}

sweep camera
sweep remote
# Open both once more without the simulated warnings.
cam camera_plain 5
rem remote_plain 5
