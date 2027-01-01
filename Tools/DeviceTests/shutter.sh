#!/bin/zsh
# File: Tools/DeviceTests/shutter.sh
# Description: The fast-shutter sweep, both ways (lead ADDITION 2026-12-11 21:30, build 3 fast shooting):
#              from the remote (-diagRemoteControlsTest YES -diagShutterTest YES) and from the camera
#              phone's own shutter (-diagCameraControlsTest YES -diagShutterTest YES). Each presses the
#              shutter as fast as the button allows: Single ×8, Burst ×2, Single + RAW at 1× ×4, haze changed
#              between two shots, and a 3-shot Repeat with its timelapse. Then check-shutter-logs.py counts
#              the camera's lines (pressed, ignored with reason, saved, RAW, order, press→sensor time).
#              Adds about 2 × 23 photos and 2 timelapses to Photos on the camera phone: listed in
#              shutter-*-check.txt for the operator's clean-up.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): known pre-capture and
#               high-speed burst on every sweep; pre-capture sweeps both ways (adds 2 × 8 photos and their live frames)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: each remote sweep gives a SKIP result line
source "${0:A:h}/lib.sh"
require_unlocked

wait_result() {
  local dev=$1 name=$2 phone=$3 since=$4 i
  for i in {1..40}; do
    sleep 15
    pull "$dev" Documents/Diagnostics/log.jsonl "$OUT/$name.jsonl"
    if log_since "$OUT/$name.jsonl" "$since" | grep -q "\"event\":\"controls test ($phone): RESULT"; then return 0; fi
  done
  return 1
}

# wait_timelapse <since> <file>: the Repeat step's timelapse is written after the run, and can land after
# the sweep's RESULT line (worker-logging's run 2026-12-11 23:03): wait for its line (60 s at most), then
# leave the camera's log in <file>.
wait_timelapse() {
  local since=$1 file=$2 i
  for i in {1..12}; do
    pull "$C" Documents/Diagnostics/log.jsonl "$file"
    log_since "$file" "$since" | grep -q '"event":"timelapse \(saved\|save failed\|failed\)' && return 0
    sleep 5
  done
  say "no timelapse line within 60 s after the sweep"
}

# sweep <camera|remote> [give-up|precapture]: the sweep driven from that phone; "give-up" launches the camera
# phone with -diagGiveUpCapture 3 and runs only the 8-press step (one photo lost, the rest saved);
# "precapture" launches it with pre-capture 1 s and runs only the 8-press step (every press taken, each
# live frame saved once). Every sweep launches the camera phone with a known pre-capture and high-speed burst
# (launch arguments: for that launch only, the user's saved values untouched): the Astro device run
# (2026-12-14) inherited the user's "Action" configuration from the controls test (7 of 8 presses refused).
sweep() {
  local which=$1 mode=${2:-} since summary rc first tag camargs=(-preCaptureSeconds 0 -highSpeedBurst NO) driveargs=()
  tag="shutter-$which${mode:+-$mode}"
  if [[ $mode == give-up ]]; then camargs+=(-diagGiveUpCapture 3); driveargs=(-diagShutterGiveUp YES); fi
  if [[ $mode == precapture ]]; then camargs=(-preCaptureSeconds 1 -highSpeedBurst NO); driveargs=(-diagShutterPreCapture YES); fi
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [[ $which == remote ]]; then
    cam camera_plain 6 "${camargs[@]}"
    rem "${tag}_test" 5 -diagRemoteControlsTest YES -diagShutterTest YES "${driveargs[@]}"
    wait_result "$R" "$tag-remote" remote "$since" || { result "$tag" FAIL "no RESULT within 10 min"; return; }
    if [[ -z $mode ]]; then wait_timelapse "$since" "$OUT/$tag-camera.jsonl"; else pull "$C" Documents/Diagnostics/log.jsonl "$OUT/$tag-camera.jsonl"; fi
    summary=$(log_since "$OUT/$tag-remote.jsonl" "$since" | grep -o '"event":"controls test (remote): summary[^"]*"' | tail -1)
    python3 -I "$HERE/check-shutter-logs.py" "$OUT/$tag-camera.jsonl" "$OUT/$tag-remote.jsonl" --since "$since" > "$OUT/$tag-check.txt"
  else
    [[ ${DEVICE_CAMERA_ONLY:-0} == 1 ]] || rem remote_plain 5
    cam "${tag}_test" 5 -diagCameraControlsTest YES -diagShutterTest YES "${driveargs[@]}" "${camargs[@]}"
    wait_result "$C" "$tag-camera" "camera phone" "$since" || { result "$tag" FAIL "no RESULT within 10 min"; return; }
    [[ -z $mode ]] && wait_timelapse "$since" "$OUT/$tag-camera.jsonl"
    summary=$(log_since "$OUT/$tag-camera.jsonl" "$since" | grep -o '"event":"controls test (camera phone): summary[^"]*"' | tail -1)
    python3 -I "$HERE/check-shutter-logs.py" "$OUT/$tag-camera.jsonl" --since "$since" > "$OUT/$tag-check.txt"
  fi
  rc=$?
  first=$(head -1 "$OUT/$tag-check.txt")
  if [[ $rc -eq 0 ]]; then
    result "$tag" PASS "${summary#*summary: }; logs: $first"
  else
    result "$tag" FAIL "${summary#*summary: }; logs: $first (details $OUT/$tag-check.txt)"
  fi
}

# SHUTTER_SWEEPS="camera camera-precapture" runs only those sweeps (build 13 leftovers: the iPad's UI automation would
# not start, so camera-only reruns); DEVICE_CAMERA_ONLY=1 leaves the remote untouched and skips the remote sweeps.
for s in ${=SHUTTER_SWEEPS:-camera remote camera-give-up remote-give-up camera-precapture remote-precapture}; do
  if [[ ${DEVICE_CAMERA_ONLY:-0} == 1 && $s == remote* ]]; then say "shutter: $s skipped (DEVICE_CAMERA_ONLY=1)"; remote_half_skip "shutter-$s" "the sweep driven from the remote"; continue; fi
  sweep ${s%%-*} ${${s#*-}:#$s}
done
# The last sweeps' camera launches carried test arguments: open it once more without them.
cam camera_plain 5
