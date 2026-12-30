#!/bin/zsh
# File: Tools/DeviceTests/rawcapture.sh
# Description: RAW beyond Single 1x (J15 + E7, Design/RAW-And-High-Resolution.md) on the camera phone, in Scope (set for
#              each launch only with -scopeMode scope, never saved), RAW on for each launch only (-diagRaw YES):
#              1. Single at 1x: the photo carries a Bayer DNG of the expected size (EXPECT_RAW, default 4032x3024).
#              2. Single at 2x: the photo is the zoomed one, and its RAW is the whole sensor at 1x from a second capture,
#                 with the zoom put back to 2x afterwards.
#              3. Burst at 1x: every kept photo carries its DNG (or the plan says why not, e.g. a burst over 10 frames).
#              4. Stack: the combined photo plus a 16-bit TIFF item.
#              5. Gating: ProRAW and Full resolution not offered on this phone (the start lines say none / not offered).
#              Checked from the always-on log ([RAW_PLAN], [PHOTO_SAVED], [PHOTO_RESOLUTION]) by check-rawcapture-logs.py.
#              Its photos are test photos (TEST_ names, recorded for deletion by id); the user's settings are put back by
#              run-all.sh. Usage: DEVICE_CAMERA_ONLY=1 Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/rawcapture.sh"
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
# Created: 2026-12-30

source "${0:A:h}/lib.sh"
require_unlocked

EXPECT_RAW=${EXPECT_RAW:-4032x3024}
# Mounting mode found on (saved, so it survives launches) blocks every capture: ended for this part only, the way
# mounting_left_on does; run-all.sh puts the found settings back (mounting mode included) at the end of the run.
prefs "$C" "$OUT/rawcapture-start.plist" >/dev/null 2>&1
if [[ -n $(mounting_on "$OUT/rawcapture-start.plist") ]]; then
  say "rawcapture: mounting mode found on; ended for this part (the found state is put back by the restore)"
  launch "$C" camera -isRemoteMode NO -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
  sleep 10
fi
common=(-diagAutoShoot 1 -diagRaw YES -scopeMode scope)
s1=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam raw_single 25 $common -diagCaptureMode Single -diagZoom 1
s2=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam raw_zoomed 30 $common -diagCaptureMode Single -diagZoom 2
s3=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam raw_burst 75 $common -diagCaptureMode Burst -diagZoom 1
s4=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam raw_stack 75 $common -diagCaptureMode Stack -diagZoom 1
s5=$(date -u +%Y-%m-%dT%H:%M:%SZ)
# Back to a plain launch, so the phone is left with justScope open as the user opens it.
cam raw_plain 5
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/rawcapture-camera.jsonl"
python3 -I "$HERE/check-rawcapture-logs.py" "$OUT/rawcapture-camera.jsonl" --windows "$s1" "$s2" "$s3" "$s4" "$s5" \
  --expect-raw "$EXPECT_RAW" > "$OUT/rawcapture-check.txt"
rc=$?
summary=$(tail -1 "$OUT/rawcapture-check.txt")
if [[ $rc -eq 0 ]]; then
  result rawcapture PASS "$summary"
else
  result rawcapture FAIL "$summary ($(grep '^FAIL' "$OUT/rawcapture-check.txt" | head -3 | tr '\n' ' '); details $OUT/rawcapture-check.txt)"
fi
