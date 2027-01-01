#!/bin/zsh
# File: Tools/DeviceTests/livelong.sh
# Description: Watch a long exposure build up (J18, Design/Live-Long-Exposure.md) on the camera phone alone
#              (DEVICE_CAMERA_ONLY: no remote needed). Saved mounting mode found on is ended for the run and put back after;
#              the user's settings are backed up first and restored at the end, and the app's preferences file is compared
#              before and after (differences reported; the part FAILs on one). Two launches, judged from the camera's log:
#              1. a Long exposure of 6 s at ISO 100 (6 frames at the phone's longest shutter, Design/Slow-Shutter.md),
#                 fired by -diagAutoShoot: [LIVE_COMPOSITE] start (Long exposure, blend mean), at least 3 refresh lines with
#                 every gap ≥ 0.98 s and their render times, the end line, both self-checks PASS (cadence; preview mean =
#                 the result's mean), the [SLOW_SHUTTER] long exposure line and "stack saved (long";
#              2. a 50-frame long stack with -diagStopAndKeepAfter 6: "stop and keep asked", the stack stops for that
#                 reason, what was combined is saved, the cadence self-check PASSes.
#              Adds 2 photos to Photos, recorded by id in test mode (Documents/Diagnostics/test-photo-ids.txt). They are
#              not deleted here: iOS asks for a tap to delete (run-all.sh --delete-test-photos, or delete them by hand);
#              the script lists them.
#              Usage: [LIVELONG_INSTALL=1] Tools/DeviceTests/livelong.sh (config.local.sh names the camera phone; the build in DERIVED_DATA,
#              Release, must be installed first, e.g. by run-all.sh or `xcrun devicectl device install app`).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18)
# Created: 2026-12-30
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes): the suite's settings backup made again after this part's restore
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-aba36dea75a6f7f1f): livelong-longexposure-frames (each frame is the photo itself); the error check counts "long stack SELF-CHECK FAIL" and NO PHOTO; in the suite the user's settings are put back first
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate2): capture verdicts BLOCKED-HEAT instead of FAIL when the app stopped the long exposure for heat (gate 2027-01-01: "long stack stopped: phone too hot (thermal critical); taken 0"; lib.sh heat_watch); settings as found still FAIL
DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
mkdir -p "$OUT"
require_unlocked
now() { date -u +%Y-%m-%dT%H:%M:%S; }
# LIVELONG_INSTALL=1: install the Release build from DERIVED_DATA first (while this run holds the device's lock).
if [[ ${LIVELONG_INSTALL:-0} == 1 ]]; then
  [[ -d $APP ]] || { say "STOP: no build at $APP"; exit 2; }
  install_app "$C" "$APP" camera
  sleep 6
fi

suite_user_settings_first livelong
prefs "$C" "$OUT/livelong-prefs-before.plist"
# Mounting mode on as found (the iPhone 12, 2026-12-30): off for the run (it blocks every capture), back on after.
found_mounting=$(mounting_on "$OUT/livelong-prefs-before.plist")
mounting_by=$(python3 -I -c 'import plistlib,sys; print(plistlib.load(open(sys.argv[1],"rb")).get("mountingMode.by",""))' "$OUT/livelong-prefs-before.plist" 2>/dev/null)
if [[ -n $found_mounting ]]; then
  say "mounting mode found on (by $mounting_by): off for the run"
  launch "$C" camera -isRemoteMode NO -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
  sleep 10
fi
cam settings_backup 10 -diagSettingsTest backup
T1=$(now); cam long_exposure 45 -diagManualShutter 6 -diagManualISO 100 -diagCaptureMode single -diagAutoShoot 1
T2=$(now); cam stop_and_keep 45 -diagCaptureMode stack -diagStackFrames 50 -diagStopAndKeepAfter 6 -diagAutoShoot 1
T3=$(now)
cam settings_restore 12 -diagSettingsTest restore
# Inside run-all.sh the restore used up the suite's backup: made again (as found now) for the suite's final restore
# (build 13 camera-only run 2026-12-31: the same pattern in suggestions.sh left the UI tests' camera settings behind).
[[ -n $DEVICE_SUITE ]] && cam settings_backup_for_suite 8 -diagSettingsTest backup
if [[ -n $found_mounting ]]; then
  say "mounting mode back on (by $mounting_by), as found"
  launch "$C" camera -isRemoteMode NO -diagPutBackKeys "{\"present\":{\"mountingMode.on\":true,\"mountingMode.by\":\"$mounting_by\"},\"absent\":[]}"
  sleep 10
fi
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/livelong-camera.jsonl"
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/livelong-test-photo-ids.txt"
# Leave justScope open in front (the phone auto-locks on the home screen), without test arguments.
xcrun devicectl device process launch --device "$C" --terminate-existing "$B" >/dev/null 2>&1 || say "final launch failed"
sleep 6
prefs "$C" "$OUT/livelong-prefs-after.plist"

python3 -I - "$OUT/livelong-camera.jsonl" "$T1" "$T2" "$T3" > "$OUT/livelong-verdicts.txt" <<'EOF'
import json, re, sys
path, t1, t2, t3 = sys.argv[1:]
rows = []
for line in open(path, encoding="utf-8"):
    try: j = json.loads(line)
    except ValueError: continue
    rows.append((j.get("time", ""), j.get("event", ""), j.get("level", "")))
def ev(a, b): return [e for t, e, _ in rows if a <= t < b]
def say(name, ok, note): print(name, "PASS" if ok else "FAIL", note)

def composite(name, w, kind, min_refresh):
    start = [e for e in w if e.startswith("[LIVE_COMPOSITE] start: " + kind)]
    refresh = [e for e in w if e.startswith("[LIVE_COMPOSITE] refresh ") and "FAILED" not in e]
    gaps = [float(m.group(1)) for m in (re.search(r"gap ([0-9.]+) s", e) for e in refresh) if m]
    renders = [float(m.group(1)) for m in (re.search(r"render ([0-9.]+) ms", e) for e in refresh) if m]
    end = [e for e in w if e.startswith("[LIVE_COMPOSITE] end: ")]
    cadence = [e for e in w if "[LIVE_COMPOSITE] SELF-CHECK" in e and "refreshes closer" in e]
    say(f"livelong-{name}-start", bool(start), start[0][:160] if start else "no start line")
    say(f"livelong-{name}-refresh", len(refresh) >= min_refresh and all(g >= 0.98 for g in gaps),
        f"{len(refresh)} refreshes, gaps {gaps}, render ms {renders}" + (f"; last: {refresh[-1][:200]}" if refresh else ""))
    say(f"livelong-{name}-cadence", bool(cadence) and all("PASS" in e for e in cadence), (cadence[-1][:160] if cadence else "no cadence self-check")
        + (f"; {end[-1][:200]}" if end else "; no end line"))

w1 = ev(t1, t2)
composite("longexposure", w1, "Long exposure", 3)
# Every Long exposure frame (a slow still) is the photo itself (build 13 iPhone 12 run 2026-12-31: kept as a bracket
# part after the bracketing merge, so 6 frames were taken and none combined).
asks1 = [e for e in w1 if e.startswith("[SLOW_SHUTTER] capture") and " asks " in e]
parts1 = [e for e in w1 if e.startswith("[PHOTO_PART] capture") and "kept as the photo" in e]
none1 = [e for e in w1 if "NO PHOTO" in e]
say("livelong-longexposure-frames", len(asks1) >= 3 and len(parts1) >= len(asks1) and not none1,
    f"{len(parts1)} kept-as-the-photo lines for {len(asks1)} frames asked, {len(none1)} no-photo lines" + (f"; {none1[0][:200]}" if none1 else ""))
mean = [e for e in w1 if "[LIVE_COMPOSITE] SELF-CHECK" in e and "preview mean" in e]
say("livelong-longexposure-preview-mean", bool(mean) and all("PASS" in e for e in mean), mean[-1][:200] if mean else "no preview-mean self-check")
slow = [e for e in w1 if e.startswith("[SLOW_SHUTTER]") and "Long exposure" in e]
saved1 = [e for e in w1 if e.startswith("stack saved (long")]
say("livelong-longexposure-saved", bool(slow) and len(saved1) == 1, f"{slow[0][:160] if slow else 'no [SLOW_SHUTTER] Long exposure line'}; saved {len(saved1)}")

w2 = ev(t2, t3)
composite("stopandkeep", w2, "long stack", 2)
asked = [e for e in w2 if e.startswith("[LIVE_COMPOSITE] stop and keep asked")]
stopped = [e for e in w2 if e.startswith("long stack stopped: stop and keep from the test")]
saved2 = [e for e in w2 if e.startswith("stack saved (long")]
say("livelong-stopandkeep-saved", bool(asked) and bool(stopped) and len(saved2) == 1,
    f"{asked[0][:140] if asked else 'not asked'}; {stopped[0][:160] if stopped else 'no stop line'}; saved {len(saved2)}")
bad = [e for t, e, lvl in rows if t1 <= t < t3 and (("LIVE_COMPOSITE" in e and ("FAIL" in e or "FAILED" in e)) or "long stack failed" in e
                                                    or e.startswith("long stack SELF-CHECK FAIL") or "NO PHOTO" in e)]
say("livelong-errors", not bad, f"{len(bad)} failure lines" + (f": {bad[0][:200]}" if bad else ""))
EOF
heat_watch "$OUT/livelong-camera.jsonl" "$T1"
cat "$OUT/livelong-verdicts.txt" | while read -r name verdict note; do result "$name" "$verdict" "$note"; done
heat_unwatch

# Settings as found: the preferences before and after, without the test's own diagnostics keys.
python3 -I - "$OUT/livelong-prefs-before.plist" "$OUT/livelong-prefs-after.plist" > "$OUT/livelong-prefs-diff.txt" <<'EOF'
import plistlib, sys
def load(p):
    try:
        with open(p, "rb") as f: return plistlib.load(f)
    except Exception as e: return {"<unreadable>": str(e)}
a, b = load(sys.argv[1]), load(sys.argv[2])
volatile = lambda k: k.startswith("diag") or k in ("settingsTestBackup", "lastLaunch", "launchCount") or k.startswith("NS") or k.startswith("Apple")
diff = [k for k in sorted(set(a) | set(b)) if not volatile(k) and a.get(k) != b.get(k)]
print("same" if not diff else "differs: " + ", ".join(diff))
EOF
pd=$(cat "$OUT/livelong-prefs-diff.txt")
if [[ $pd == same ]]; then result livelong-settings-as-found PASS "preferences the same before and after (mounting mode ${found_mounting:+back on}${found_mounting:-was off})"
else result livelong-settings-as-found FAIL "$pd (files $OUT/livelong-prefs-*.plist)"; fi
# The photos this run added (by id, from test mode's record); left for deletion with a tap.
if [[ -s "$OUT/livelong-test-photo-ids.txt" ]]; then
  say "test photos recorded on the camera phone (delete with run-all.sh --delete-test-photos; iOS asks for a tap):"
  tail -n 2 "$OUT/livelong-test-photo-ids.txt" | tee -a "$OUT/run.log"
fi
say "livelong done: $OUT/results.txt"
