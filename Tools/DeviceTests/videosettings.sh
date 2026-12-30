#!/bin/zsh
# File: Tools/DeviceTests/videosettings.sh
# Description: Video settings device test (Design/Video-Settings.md) on the camera phone alone. The app runs
#              -diagVideoSettingsTest YES: the Photo / Video switch to Video, 5 s at 1080p 30 fps without sound, 5 s at
#              720p at the fastest rate offered up to 60 fps with sound (when the microphone is already allowed), each
#              file's size, frame rate and sound track read back from the file, then the settings and mode put back.
#              This script snapshots the app's preferences before and after and diffs the video keys (videoSettings,
#              lastPhotoMode, stabilizeVideo), checks the app's "videosettings test:" lines, and lists the two clips' Photos
#              ids for clean-up (only the ids this run added to the test record; run-all.sh --delete-test-photos removes
#              exactly those, with iOS's confirmation). Leaves justScope open in front.
#              Usage: [VS_INSTALL=1] Tools/DeviceTests/videosettings.sh   (needs lib.sh and config.local.sh, see README;
#              VS_INSTALL=1 installs the Release build from DERIVED_DATA first)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
# Created: 2026-12-30
# Camera phone only: lib.sh then locks and checks only it.
DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
# VS_INSTALL=1: install the build under test first (run alone; run-all.sh installs it itself).
[[ ${VS_INSTALL:-0} == 1 ]] && install_app "$C" "$APP" camera

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
prefs "$C" "$OUT/videosettings-prefs-before.plist"
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/videosettings-ids-before.txt"
cam videosettings_test 5 -diagVideoSettingsTest YES
done=0
for i in {1..18}; do
  sleep 10
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/videosettings-camera.jsonl"
  if log_since "$OUT/videosettings-camera.jsonl" "$since" | grep -q '"event":"videosettings test: end'; then done=1; break; fi
done
L=$(log_since "$OUT/videosettings-camera.jsonl" "$since")
echo "$L" | grep -o '"event":"\(videosettings test\|video format \[VIDEO_FORMAT\]\|file \[VIDEO_FILE\]\|recording finished\|video audio\)[^"]*' \
  | sed 's/^"event":"/  /' | tee "$OUT/videosettings-lines.txt" | tee -a "$OUT/run.log"
# VS_SCREENS=1: screenshots of the Photo / Video switch, Shoot → More… and the Video settings sheet in English and Czech
# (launch arguments only last for that launch; -diagCaptureMode keeps the person's saved mode), for the 320 x 693 pt check.
if [[ ${VS_SCREENS:-0} == 1 ]]; then
  mkdir -p "$OUT/screens"
  for lang in en cs; do
    for set in "more|-diagShowMoreCard YES" "sheet|-diagShowVideoSettings YES"; do
      name=${set%%|*}; args=(${(s: :)${set#*|}})
      cam "videosettings_screen_${lang}_$name" 8 -AppleLanguages "($lang)" -panelTab Shoot -diagCaptureMode video "${args[@]}"
      xcrun devicectl device capture screenshot --device "$C" --destination "$OUT/screens/video-$lang-$name.png" --timeout 30 >/dev/null 2>&1 \
        && say "screenshot video-$lang-$name" || say "screenshot video-$lang-$name FAILED"
    done
  done
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/videosettings-camera.jsonl"
fi
prefs "$C" "$OUT/videosettings-prefs-after.plist"
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/videosettings-ids-after.txt"
# Leave justScope in front (the phone must not auto-lock on the home screen).
xcrun devicectl device process launch --device "$C" "$B" > /dev/null 2>&1

# Settings as found: the video keys before and after.
diffs=$(python3 -I - "$OUT/videosettings-prefs-before.plist" "$OUT/videosettings-prefs-after.plist" <<'EOF'
import plistlib, sys
keys = ["videoSettings", "lastPhotoMode", "stabilizeVideo", "captureMode"]
def load(p):
    try:
        with open(p, "rb") as f: return plistlib.load(f)
    except Exception: return {}
a, b = load(sys.argv[1]), load(sys.argv[2])
import json
def value(v):
    # Stored JSON (videoSettings) is compared by content: its key order differs between writes.
    if isinstance(v, bytes):
        try: return json.loads(v)
        except ValueError: return v
    return v
out = []
for k in keys:
    if value(a.get(k)) != value(b.get(k)):
        # CHANGED: a value the phone had is different now (a FAIL); created: absent before (reported only).
        kind = "created" if k not in a else "CHANGED"
        out.append(f"{kind} {k}: {'absent' if k not in a else a[k]!r} -> {'absent' if k not in b else b[k]!r}")
print("; ".join(out))
EOF
)
# The clips this run added to the test record.
new_ids=$(comm -13 <(sort -u "$OUT/videosettings-ids-before.txt" 2>/dev/null) <(sort -u "$OUT/videosettings-ids-after.txt" 2>/dev/null))
echo "$new_ids" > "$OUT/videosettings-clips.txt"
clips=$(grep -c . "$OUT/videosettings-clips.txt")
pass=$(echo "$L" | grep -c '"event":"videosettings test: PASS')
fail=$(echo "$L" | grep -c '"event":"videosettings test: FAIL')
pending=$(echo "$L" | grep -c '"event":"videosettings test: PENDING')
note="$pass passed, $fail failed, $pending pending; clips on the test record $clips (ids $OUT/videosettings-clips.txt)"
[[ -n $diffs ]] && note="$note; preferences changed: $diffs"
if [[ $done -ne 1 ]]; then
  result videosettings FAIL "no 'videosettings test: end' within 3 min; $note (log $OUT/videosettings-camera.jsonl)"; exit 1
fi
# A key the run created (absent before) is reported, not failed: the app now remembers its video settings.
if [[ $fail -eq 0 && $pass -ge 8 && $diffs != *CHANGED* ]]; then
  result videosettings PASS "$note"
else
  result videosettings FAIL "$note (lines $OUT/videosettings-lines.txt)"; exit 1
fi
