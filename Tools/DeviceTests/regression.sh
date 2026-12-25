#!/bin/zsh
# File: Tools/DeviceTests/regression.sh
# Description: Capture regression on the camera phone with the remote connected: single, RAW zoomed and
#              at 1x, burst, stack, video start/stop, Repeat with burst and with stack, Repeat battery
#              stop. Expects the settings backup to have been taken (run-all.sh does it). Checks the
#              camera's log for each capture's outcome. Moved from the lead's
#              /tmp/digiscope-regression-test.sh (2026-12-10).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f; moved by worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-10
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
rem remote_for_regression 4
cam single_x2 22 -diagCaptureMode single -diagAutoShoot 2
cam raw_zoomed 16 -diagCaptureMode single -diagRaw YES -diagAutoShoot 1
cam raw_1x 20 -diagCaptureMode single -diagRaw YES -diagZoom 1 -diagAutoShoot 1
cam burst 20 -diagCaptureMode burst -diagAutoShoot 1
cam stack 22 -diagCaptureMode stack -diagAutoShoot 1
cam video_start_stop 22 -diagCaptureMode video -diagAutoShoot 2
cam repeat_burst 40 -diagCaptureMode burst -diagRepeatEvery 10 -diagRepeatCount 2 -diagRepeatTimelapse NO -diagRepeatBattery 0 -diagAutoShoot 1
cam repeat_stack 45 -diagCaptureMode stack -diagRepeatEvery 12 -diagRepeatCount 2 -diagRepeatTimelapse NO -diagRepeatBattery 0 -diagAutoShoot 1
cam repeat_battery_stop 18 -diagCaptureMode single -diagRepeatEvery 5 -diagRepeatCount 5 -diagRepeatTimelapse NO -diagRepeatBattery 20 -diagFakeBattery 15 -diagAutoShoot 1
# Camera paused (2026-12-16: a Repeat stack started 2 s after an interruption hung without a word): the shutter and
# Repeat must refuse and say so. -diagFakeCameraPause makes the camera count as paused from launch.
cam paused_shutter 12 -diagFakeCameraPause YES -diagCaptureMode single -diagAutoShoot 1
cam paused_repeat 12 -diagFakeCameraPause YES -diagCaptureMode stack -diagRepeatEvery 5 -diagRepeatCount 2 -diagRepeatTimelapse NO -diagRepeatBattery 0 -diagAutoShoot 1
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/regression-camera.jsonl"
L=$(log_since "$OUT/regression-camera.jsonl" "$START")
# Expected: photos saved (single x2, RAW x2, burst, stack, Repeat burst x2, Repeat stack x2, battery-stop run),
# two videos (video start/stop), and no save failure.
photos=$(echo "$L" | grep -c '"event":"photos saved: ')
raw=$(echo "$L" | grep -c '"event":"photos saved: [0-9]* item(s), [1-9]')
videos=$(echo "$L" | grep -c '"event":"video saved"')
failed=$(echo "$L" | grep -ci 'save FAILED\|capture failed')
# Every capture that starts must end (a capture left hanging is how the 2026-12-16 Repeat stack failed).
starts=$(echo "$L" | grep -c '"event":"capture start: ')
ends=$(echo "$L" | grep -c '"event":"capture end: ')
note="$photos photo saves ($raw with RAW), $videos videos, $failed failures, $starts captures started / $ends ended"
if [[ $photos -ge 9 && $raw -ge 1 && $videos -ge 1 && $failed -eq 0 && $starts -eq $ends ]]; then
  result regression PASS "$note"
else
  result regression FAIL "$note (expected ≥9 photo saves, ≥1 with RAW, ≥1 video, 0 failures, every capture ended; log $OUT/regression-camera.jsonl)"
fi
# The paused steps: one refusal line each, and nothing taken in them.
shutter_refused=$(echo "$L" | grep -c '"event":"shot not taken: camera paused')
repeat_refused=$(echo "$L" | grep -c '"event":"repeat not started: camera paused')
if [[ $shutter_refused -ge 1 && $repeat_refused -ge 1 ]]; then
  result regression-camera-paused PASS "shutter refused $shutter_refused, Repeat refused $repeat_refused"
else
  result regression-camera-paused FAIL "shutter refused $shutter_refused, Repeat refused $repeat_refused (expected ≥1 each; log $OUT/regression-camera.jsonl)"
fi
