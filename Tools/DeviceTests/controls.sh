#!/bin/zsh
# File: Tools/DeviceTests/controls.sh
# Description: The in-app all-controls test, both ways: driven from the remote (-diagRemoteControlsTest)
#              and from the camera phone's own controls (-diagCameraControlsTest). Each sweep calls the
#              closures the on-screen controls hold and checks the camera's own readback, what the screen
#              shows (≤1 s) and that both phones' logs carry the step. Waits for each sweep's "RESULT"
#              line, then cross-checks the two logs with check-controls-logs.py. Takes 4 photos (timer and
#              Steady steps, each way). Needs no UI automation on the devices.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run (DEVICE_CAMERA_ONLY=1; gate 3 launched the remote
#               here): the remote sweep is SKIP, the camera sweep runs alone and its logs are checked without the remote's
source "${0:A:h}/lib.sh"
require_unlocked

# wait_result <device> <log name> <phone label> <since>: polls the device log for the sweep's RESULT line.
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
  local which=$1 since summary
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [[ $which == remote ]] && camera_only; then
    remote_half_skip controls-remote "the sweep driven from the remote"
    remote_half_skip layout-remote "the layout check of the remote-driven sweep"
    return
  fi
  if [[ $which == camera ]] && camera_only; then
    # The camera phone's own sweep needs no remote (ControlsTest.swift); its log is checked without the remote's lines.
    cam camera_controls_test 5 -diagCameraControlsTest YES
    wait_result "$C" controls-camera-camera "camera phone" "$since" || { result controls-camera FAIL "no RESULT within 10 min"; return; }
    summary=$(log_since "$OUT/controls-camera-camera.jsonl" "$since" | grep -o '"event":"controls test (camera phone): summary[^"]*"' | tail -1)
    python3 -I "$HERE/check-controls-logs.py" "$OUT/controls-camera-camera.jsonl" --no-remote --since "$since" > "$OUT/controls-camera-check.txt"
    local crc=$?
    if [[ $crc -eq 0 ]]; then result controls-camera PASS "${summary#*summary: }; logs: $(head -1 "$OUT/controls-camera-check.txt")"
    else result controls-camera FAIL "${summary#*summary: }; logs: $(head -1 "$OUT/controls-camera-check.txt") (details $OUT/controls-camera-check.txt)"; fi
    python3 -I "$HERE/check-layout-logs.py" "$OUT/controls-camera-camera.jsonl" --since "$since" > "$OUT/layout-camera-check.txt"
    if [[ $? -eq 0 ]]; then result layout-camera PASS "$(head -1 "$OUT/layout-camera-check.txt") (camera phone only: $CAMERA_ONLY_WHY)"
    else result layout-camera FAIL "$(head -1 "$OUT/layout-camera-check.txt") (details $OUT/layout-camera-check.txt)"; fi
    return
  fi
  if [[ $which == remote ]]; then
    cam camera_plain 6
    rem remote_controls_test 5 -diagRemoteControlsTest YES
    wait_result "$R" controls-remote-remote remote "$since" || { result controls-remote FAIL "no RESULT within 10 min"; return; }
    pull "$C" Documents/Diagnostics/log.jsonl "$OUT/controls-remote-camera.jsonl"
    summary=$(log_since "$OUT/controls-remote-remote.jsonl" "$since" | grep -o '"event":"controls test (remote): summary[^"]*"' | tail -1)
    python3 -I "$HERE/check-controls-logs.py" "$OUT/controls-remote-camera.jsonl" "$OUT/controls-remote-remote.jsonl" --since "$since" > "$OUT/controls-remote-check.txt"
  else
    rem remote_plain 5
    cam camera_controls_test 5 -diagCameraControlsTest YES
    wait_result "$C" controls-camera-camera "camera phone" "$since" || { result controls-camera FAIL "no RESULT within 10 min"; return; }
    pull "$R" Documents/Diagnostics/log.jsonl "$OUT/controls-camera-remote.jsonl"
    summary=$(log_since "$OUT/controls-camera-camera.jsonl" "$since" | grep -o '"event":"controls test (camera phone): summary[^"]*"' | tail -1)
    python3 -I "$HERE/check-controls-logs.py" "$OUT/controls-camera-camera.jsonl" "$OUT/controls-camera-remote.jsonl" --since "$since" > "$OUT/controls-camera-check.txt"
  fi
  local rc=$? first
  first=$(head -1 "$OUT/controls-$which-check.txt")
  if [[ $rc -eq 0 ]]; then
    result "controls-$which" PASS "${summary#*summary: }; logs: $first"
  else
    result "controls-$which" FAIL "${summary#*summary: }; logs: $first (details $OUT/controls-$which-check.txt)"
  fi
  # Layout and loupe rules from the always-on log lines (photo one size on every tab, loupe aim kept,
  # box inside the photo, taps outside the photo ignored): check-layout-logs.py.
  python3 -I "$HERE/check-layout-logs.py" "$OUT/controls-$which-camera.jsonl" "$OUT/controls-$which-remote.jsonl" \
    --since "$since" > "$OUT/layout-$which-check.txt"
  if [[ $? -eq 0 ]]; then
    result "layout-$which" PASS "$(head -1 "$OUT/layout-$which-check.txt")"
  else
    result "layout-$which" FAIL "$(head -1 "$OUT/layout-$which-check.txt") (details $OUT/layout-$which-check.txt)"
  fi
}

sweep remote
sweep camera
