#!/bin/zsh
# File: Tools/DeviceTests/settings.sh
# Description: Every camera setting survives a relaunch and an app update (reinstall), for both test
#              sets (A and B). Uses the app's -diagSettingsTest steps; the user's settings must have
#              been backed up first (run-all.sh does it) and are restored by run-all.sh. Moved from the
#              lead's /tmp/digiscope-settings-test.sh (2026-12-10).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f; moved by worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-10
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a3417d015d3a76998, regression 2): settings-tap-settled says when no exposure tap was logged
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): no remote launch in a camera-only run (DEVICE_CAMERA_ONLY=1 launched the config's remote and
#               stopped the part when it was unavailable, 2027-01-01 12:43)
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
if [[ ${DEVICE_CAMERA_ONLY:-0} == 1 ]]; then say "settings: remote skipped (DEVICE_CAMERA_ONLY=1)"; else rem remote_for_settings 4; fi
cam setA 16 -diagSettingsTest setA
cam checkA_relaunch 10 -diagSettingsTest check
say "update (reinstall)"; xcrun devicectl device install app --device "$C" "$APP" >/dev/null 2>&1
cam checkA_after_update 10 -diagSettingsTest check
cam setB 24 -diagSettingsTest setB
cam checkB_relaunch 10 -diagSettingsTest check
say "update (reinstall)"; xcrun devicectl device install app --device "$C" "$APP" >/dev/null 2>&1
cam checkB_after_update 10 -diagSettingsTest check

# Diagnostics launch switches are not the user's settings (main 22b383d; worker-fieldlink 2026-12-11 22:21:
# -diagRaw YES was saved as "RAW on"). With the user's settings from set B (RAW off, mode Stack), a launch
# with -diagRaw YES -diagCaptureMode burst, then a plain relaunch: the saved RAW and mode are unchanged.
saved_raw_mode() { python3 -I - "$1" <<'EOF'
import json, plistlib, sys
with open(sys.argv[1], "rb") as f:
    s = json.loads(plistlib.load(f)["cameraSettings"])
print(f"RAW {'on' if s.get('raw') else 'off'}, mode {s.get('captureMode')}")
EOF
}
prefs "$C" "$OUT/diag-switch-before.plist"
before=$(saved_raw_mode "$OUT/diag-switch-before.plist")
DIAG_START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam diag_switches 8 -diagRaw YES -diagCaptureMode burst
cam diag_switches_plain_relaunch 6
prefs "$C" "$OUT/diag-switch-after.plist"
after=$(saved_raw_mode "$OUT/diag-switch-after.plist")
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/settings-camera.jsonl"
said=$(log_since "$OUT/settings-camera.jsonl" "$DIAG_START" | grep -o '"event":"\(RAW on\|mode Burst\) (diagnostics; [^"]*"' | sort -u | tr '\n' ' ')
if [[ -n $before && $before == $after && $said == *"is what gets saved"* && $said == *"mode Burst"* && $said == *"RAW on"* ]]; then
  result settings-diag-switches PASS "saved before and after a -diagRaw YES -diagCaptureMode burst launch: $after; log: $said"
else
  result settings-diag-switches FAIL "saved before: ${before:-unreadable}; after: ${after:-unreadable}; log: ${said:-no 'is what gets saved' lines}"
fi
L=$(log_since "$OUT/settings-camera.jsonl" "$START")
echo "$L" | grep -o '"event":"settings test: [^"]*"' | grep 'check done\|FAIL' >> "$OUT/run.log"
checks=$(echo "$L" | grep -c '"event":"settings test: check done')
fails=$(echo "$L" | grep -o '"event":"settings test: FAIL[^"]*"' | sort -u)
if [[ $checks -eq 4 && -z $fails ]]; then
  result settings PASS "4 checks (A and B, relaunch and update), no FAIL"
else
  result settings FAIL "$checks of 4 checks ran; FAILs: ${fails:-none} (AF-centre focus in a dark scene is a known environmental failure)"
fi
# A tap's one-off exposure ends locked, so the first save after an exposure tap must say "locked": a save of the
# unlocked moment in between is lost-lock-on-close waiting to happen (2026-12-16, set B after the update).
transient=$(echo "$L" | python3 -I -c '
import json, sys
waiting, bad, taps = False, 0, 0
for line in sys.stdin:
    try: e = json.loads(line).get("event", "")
    except ValueError: continue
    if "exposure set there" in e: waiting, taps = True, taps + 1
    elif waiting and e.startswith("settings saved: "):
        waiting = False
        if "exposure auto," in e and "exposure auto, locked" not in e: bad += 1
print(taps, bad)')
read taps bad <<< "$transient"
if [[ ${taps:-0} -ge 1 && ${bad:-1} -eq 0 ]]; then
  result settings-tap-settled PASS "$taps exposure taps; every first save after one has the exposure locked"
elif [[ ${taps:-0} -eq 0 ]]; then
  # No "exposure set there" line since the test started: the taps did not happen or a tap branch does not log it
  # (regression 2, 2026-12-31: the Scope-at-infinity branch logged only its message; ScopeModeCheck now scans for it).
  result settings-tap-settled FAIL "0 exposure taps logged (no 'exposure set there' line since $START; $(echo "$L" | grep -c 'SCOPE_FOCUS_TAP') Scope-at-infinity taps) (log $OUT/settings-camera.jsonl)"
else
  result settings-tap-settled FAIL "${taps:-0} exposure taps, ${bad:-?} saved the unlocked moment before the lock (log $OUT/settings-camera.jsonl)"
fi
