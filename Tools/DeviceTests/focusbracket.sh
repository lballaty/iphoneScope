#!/bin/zsh
# File: Tools/DeviceTests/focusbracket.sh
# Description: Build 13 device test of the focus bracket (E14, Design/Focus-Bracketing.md) and Merge bracket (E3,
#              Design/Merge-Exposures.md) on the camera phone. Installs the build under test, records the app's
#              preferences and the test-photo record, runs the in-app test (-diagFocusBracketTest YES,
#              FocusBracketTest.swift): a focus bracket of 3 in Scope (lens positions as asked, near to far), one in No
#              scope (as asked, or the logged fallback to one photo where the virtual camera refuses a lens position),
#              the focus put back after each, and a 3-photo exposure bracket with Merge on (merged photo saved with its
#              time and memory, or a refusal said). check-focusbracket-logs.py reads the log. Then the preferences are
#              compared with the found ones (bracket, focus bracket, merge, mode, Scope mode, mounting mode), and only
#              the photos this run took (new ids in the test-photo record) are offered for deletion; iOS asks a person to
#              confirm, so an unattended run leaves them on record and says how to delete them later:
#                Tools/DeviceTests/focusbracket.sh delete <ids file>
#              Mounting mode found on (the shared iPhone 12, 2026-12-30) is turned off by the test for its run and on
#              again after. justScope is left open in front. Camera phone only. Needs lib.sh and config.local.sh.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14)
# Created: 2026-12-31
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): its own found/after files (focusbracket-found-camera.plist): run inside run-all it wrote
#               run-all's found-camera.plist mid-run, with the suite's settings backup in it (gate 2027-01-01 found-state FAIL);
#               the capture verdict BLOCKED-HEAT instead of FAIL when the app held a capture for heat (lib.sh heat_watch)
export DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
PHASE=${1:-run}

# delete <ids file>: only those photos (a person taps Delete on the phone within 60 s).
delete_ids() {
  local file=$1 ids since line
  ids=$(paste -sd, "$file")
  [[ -z $ids ]] && { result focusbracket-delete SKIP "no photo ids in $file"; return 0; }
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cam focusbracket_delete_photos 60 -diagDeleteTestPhotoIDs "$ids"
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/focusbracket-delete.jsonl"
  line=$(log_since "$OUT/focusbracket-delete.jsonl" "$since" | grep -o '"event":"test photos \(deleted\|not deleted\)[^"]*"' | tail -1)
  if [[ $line == *"test photos deleted"* ]]; then result focusbracket-delete PASS "${line#*: }"
  else result focusbracket-delete SKIP "${line:-no answer}: iOS asks a person to confirm; delete later with: Tools/DeviceTests/focusbracket.sh delete $file"; fi
  cam camera_plain 3
}

if [[ $PHASE == delete ]]; then
  delete_ids "${2:?usage: focusbracket.sh delete <ids file>}"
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
prefs "$C" "$OUT/focusbracket-found-camera.plist"
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/ids-before.txt" || : > "$OUT/ids-before.txt"

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam camera_focusbracket_test 5 -diagFocusBracketTest YES
done=0
for i in {1..45}; do
  sleep 8
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/focusbracket-camera.jsonl" || continue
  if log_since "$OUT/focusbracket-camera.jsonl" "$since" | grep -q '"event":"focus bracket test: end'; then done=1; break; fi
done
[[ -f "$OUT/focusbracket-camera.jsonl" ]] && heat_watch "$OUT/focusbracket-camera.jsonl" "$since"
if [[ $done -ne 1 ]]; then
  result focusbracket FAIL "no 'focus bracket test: end' within 6 min (log $OUT/focusbracket-camera.jsonl)"
else
  python3 -I "$HERE/check-focusbracket-logs.py" "$OUT/focusbracket-camera.jsonl" --since "$since" > "$OUT/focusbracket-check.txt"
  rc=$?
  first=$(head -1 "$OUT/focusbracket-check.txt")
  if [[ $rc -eq 0 ]]; then result focusbracket PASS "$first"; else result focusbracket FAIL "$first (details $OUT/focusbracket-check.txt)"; fi
fi
heat_unwatch

# Settings as found: both modes' camera settings (bracket, focus bracket, merge, mode, exposure), Scope mode, mounting mode.
# Keys the run created (No scope's settings on a phone never put in No scope, scopeMode; first device run 2026-12-31) are
# removed by the put-back launch (-diagPutBackKeys "found").
cam camera_putback 6 -diagPutBackKeys "$(putback_json "$OUT/focusbracket-found-camera.plist")"
prefs "$C" "$OUT/focusbracket-after-camera.plist"
python3 -I - "$OUT/focusbracket-found-camera.plist" "$OUT/focusbracket-after-camera.plist" > "$OUT/focusbracket-settings.txt" <<'EOF'
import json, plistlib, sys
def load(p):
    with open(p, "rb") as f:
        return plistlib.load(f)
a, b = load(sys.argv[1]), load(sys.argv[2])
fields = ["bracketShots", "bracketStepThirds", "bracketMerge", "focusBracketShots", "captureMode", "manualDuration",
          "manualISO", "exposureBias", "focusMode", "lensPosition"]
bad = []
for key in ("cameraSettings", "cameraSettings.noScope"):
    fa = json.loads(a[key]) if key in a else {}
    fb = json.loads(b[key]) if key in b else {}
    for k in fields:
        if fa.get(k) != fb.get(k):
            bad.append(f"{key}.{k}: found {fa.get(k)!r}, now {fb.get(k)!r}")
for k in ("scopeMode", "mountingMode.on"):
    if a.get(k) != b.get(k):
        bad.append(f"{k}: found {a.get(k)!r}, now {b.get(k)!r}")
added = sorted(set(b) - set(a))
print(("settings as found" if not bad else "settings CHANGED: " + "; ".join(bad))
      + (f" (keys added by the run: {', '.join(added)})" if added else ""))
sys.exit(1 if bad else 0)
EOF
if [[ $? -eq 0 ]]; then result focusbracket-settings PASS "$(head -1 "$OUT/focusbracket-settings.txt")"
else result focusbracket-settings FAIL "$(head -1 "$OUT/focusbracket-settings.txt")"; fi

# Only the photos this run took: the ids added to the test-photo record since the start (7 to 10: Scope 3, No scope 3
# or 1 on a fallback, the bracket's 3, the merged photo unless refused).
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/ids-after.txt" || : > "$OUT/ids-after.txt"
grep -vxF -f "$OUT/ids-before.txt" "$OUT/ids-after.txt" > "$OUT/focusbracket-photo-ids.txt" 2>/dev/null || true
[[ -s $OUT/ids-before.txt ]] || cp "$OUT/ids-after.txt" "$OUT/focusbracket-photo-ids.txt"
n=$(grep -c . "$OUT/focusbracket-photo-ids.txt" 2>/dev/null)
n=${n:-0}
if (( n >= 7 && n <= 10 )); then result focusbracket-photos PASS "$n photos taken by this run, ids in $OUT/focusbracket-photo-ids.txt"
else result focusbracket-photos FAIL "$n photos recorded by this run, expected 7 to 10 (ids in $OUT/focusbracket-photo-ids.txt)"; fi
mounting_left_on focusbracket
delete_ids "$OUT/focusbracket-photo-ids.txt"
say "focusbracket done: results in $OUT/results.txt"
