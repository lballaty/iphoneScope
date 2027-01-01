#!/bin/zsh
# File: Tools/DeviceTests/bracketing.sh
# Description: Build 13 device test of exposure bracketing and Spot metering on the camera phone (Design/Bracketing.md,
#              Design/Metering.md). Installs the build under test, records the app's preferences and the test-photo record,
#              runs the in-app test (-diagBracketTest YES, BracketTest.swift): a 3-photo bracket at 1 EV whose EXIF exposures
#              must lie 0, -1 and +1 EV from the metered one; Spot's point of interest at each quarter and the exposure
#              following the spot (bright spot exposed less, when the scene has the contrast); one spot-metered photo.
#              check-bracketing-logs.py reads the log. Then the preferences are compared with the found ones (metering,
#              bracket, mode, exposure must be as found), and only the photos this run took (the new ids in the test-photo
#              record; never another test's, never the operator's) are offered for deletion; iOS asks a person to confirm,
#              so an unattended run leaves them on record and says how to delete them later:
#                Tools/DeviceTests/bracketing.sh delete <ids file>
#              justScope is left open in front (a phone left on the home screen auto-locks). Camera phone only.
#              Needs lib.sh and config.local.sh (see README).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
# Created: 2026-12-30
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): its own found/after files, never run-all's found-camera.plist (focusbracket.sh overwrote it)
export DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
PHASE=${1:-run}

# delete <ids file>: only those photos (a person taps Delete on the phone within 60 s).
delete_ids() {
  local file=$1 ids since line
  ids=$(paste -sd, "$file")
  [[ -z $ids ]] && { result bracketing-delete SKIP "no photo ids in $file"; return 0; }
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cam bracketing_delete_photos 60 -diagDeleteTestPhotoIDs "$ids"
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/bracketing-delete.jsonl"
  line=$(log_since "$OUT/bracketing-delete.jsonl" "$since" | grep -o '"event":"test photos \(deleted\|not deleted\)[^"]*"' | tail -1)
  if [[ $line == *"test photos deleted"* ]]; then result bracketing-delete PASS "${line#*: }"
  else result bracketing-delete SKIP "${line:-no answer}: iOS asks a person to confirm; delete later with: Tools/DeviceTests/bracketing.sh delete $file"; fi
  cam camera_plain 3
}

if [[ $PHASE == delete ]]; then
  delete_ids "${2:?usage: bracketing.sh delete <ids file>}"
  exit 0
fi

if [[ ! -d $APP ]]; then
  say "build (Release) at $(git -C "$HERE/../.." log --oneline -1)"
  xcodebuild -project "$HERE/../../DigiScope.xcodeproj" -scheme DigiScope -configuration Release \
    -destination generic/platform=iOS -derivedDataPath "$DERIVED_DATA" build > "$OUT/build.log" 2>&1 \
    || { say "STOP: build failed ($OUT/build.log)"; exit 2; }
fi
install_app "$C" "$APP" camera
sleep 4
prefs "$C" "$OUT/bracketing-found-camera.plist"
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/ids-before.txt" || : > "$OUT/ids-before.txt"

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam camera_bracket_test 5 -diagBracketTest YES
done=0
for i in {1..30}; do
  sleep 8
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/bracketing-camera.jsonl" || continue
  if log_since "$OUT/bracketing-camera.jsonl" "$since" | grep -q '"event":"bracket test: end'; then done=1; break; fi
done
if [[ $done -ne 1 ]]; then
  result bracketing FAIL "no 'bracket test: end' within 4 min (log $OUT/bracketing-camera.jsonl)"
else
  python3 -I "$HERE/check-bracketing-logs.py" "$OUT/bracketing-camera.jsonl" --since "$since" > "$OUT/bracketing-check.txt"
  rc=$?
  first=$(head -1 "$OUT/bracketing-check.txt")
  if [[ $rc -eq 0 ]]; then result bracketing PASS "$first"; else result bracketing FAIL "$first (details $OUT/bracketing-check.txt)"; fi
fi

# Settings as found: the camera settings of both modes (metering, bracket, mode, exposure) and the zebra level.
cam camera_plain 5
prefs "$C" "$OUT/bracketing-after-camera.plist"
python3 -I - "$OUT/bracketing-found-camera.plist" "$OUT/bracketing-after-camera.plist" > "$OUT/bracketing-settings.txt" <<'EOF'
import json, plistlib, sys
def load(p):
    with open(p, "rb") as f:
        return plistlib.load(f)
a, b = load(sys.argv[1]), load(sys.argv[2])
fields = ["metering", "bracketShots", "bracketStepThirds", "captureMode", "manualDuration", "manualISO", "exposureBias"]
bad = []
for key in ("cameraSettings", "cameraSettings.noScope"):
    fa = json.loads(a[key]) if key in a else {}
    fb = json.loads(b[key]) if key in b else {}
    for k in fields:
        if fa.get(k) != fb.get(k):
            bad.append(f"{key}.{k}: found {fa.get(k)!r}, now {fb.get(k)!r}")
for k in ("zebraLevel", "exposureWarnings", "reviewBlinkBlown", "mountingMode.on"):
    if a.get(k) != b.get(k):
        bad.append(f"{k}: found {a.get(k)!r}, now {b.get(k)!r}")
added = sorted(set(b) - set(a))
print(("settings as found" if not bad else "settings CHANGED: " + "; ".join(bad))
      + (f" (keys added by the run: {', '.join(added)})" if added else ""))
sys.exit(1 if bad else 0)
EOF
if [[ $? -eq 0 ]]; then result bracketing-settings PASS "$(head -1 "$OUT/bracketing-settings.txt")"
else result bracketing-settings FAIL "$(head -1 "$OUT/bracketing-settings.txt")"; fi

# Only the photos this run took: the ids added to the test-photo record since the start.
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/ids-after.txt" || : > "$OUT/ids-after.txt"
grep -vxF -f "$OUT/ids-before.txt" "$OUT/ids-after.txt" > "$OUT/bracketing-photo-ids.txt" 2>/dev/null || true
[[ -s $OUT/ids-before.txt ]] || cp "$OUT/ids-after.txt" "$OUT/bracketing-photo-ids.txt"
n=$(grep -c . "$OUT/bracketing-photo-ids.txt" 2>/dev/null)
n=${n:-0}
if [[ $n -eq 4 ]]; then result bracketing-photos PASS "4 photos taken by this run (3 bracket + 1 spot), ids in $OUT/bracketing-photo-ids.txt"
else result bracketing-photos FAIL "$n photos recorded by this run, expected 4 (ids in $OUT/bracketing-photo-ids.txt)"; fi
delete_ids "$OUT/bracketing-photo-ids.txt"
say "bracketing done: results in $OUT/results.txt"
