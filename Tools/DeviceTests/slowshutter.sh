#!/bin/zsh
# File: Tools/DeviceTests/slowshutter.sh
# Description: Slow shutter with a smooth live view (J3, Design/Slow-Shutter.md) and ISO Auto (J14) on the camera phone
#              alone (DEVICE_CAMERA_ONLY: no remote needed). The user's settings are backed up first and put back at the
#              end, and the app's preferences file is compared before and after (differences reported, the part FAILs on
#              one). Three launches, each judged from the camera's test log (log.jsonl):
#              1. manual 1/4 s ISO 100, two Single photos 25 s apart: the live view runs at 1/15 s ISO 375 ([SLOW_SHUTTER]
#                 live view line), each press asks a bracketed 1/4 s still, the delivered photo's EXIF exposure keeps
#                 1/4 s ("kept"), and the live picture keeps arriving at 10 fps or more before and after the second photo
#                 (the load lines' "live picture N fps", every 10 s; a line within 2 s after a press is not judged);
#              2. the same at 1 s ISO 50 (live view 1/15 s ISO 750);
#              3. ISO Auto at 1/500 s for 25 s: the loop starts and logs its choices ([AUTO_ISO], only when ISO changes).
#              Adds 4 photos to Photos (test photos of whatever the camera sees; not deleted).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
# Created: 2026-12-30
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes): the suite's settings backup made again after this part's restore
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-aba36dea75a6f7f1f): slow-*-photo-part (each slow still is the photo itself, no "NO PHOTO" / save failed), the error check names them; in the suite the user's settings are put back first so "before" is theirs
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate2): capture verdicts BLOCKED-HEAT instead of FAIL when the app stopped or held a capture for heat (lib.sh heat_watch); settings as found still FAIL
DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
now() { date -u +%Y-%m-%dT%H:%M:%S; }

suite_user_settings_first slowshutter
prefs "$C" "$OUT/slowshutter-prefs-before.plist"
cam settings_backup 10 -diagSettingsTest backup
T1=$(now); cam quarter_second 60 -diagManualShutter 0.25 -diagManualISO 100 -diagCaptureMode single -diagAutoShoot 2 -diagAutoShootEvery 25000
T2=$(now); cam one_second 60 -diagManualShutter 1 -diagManualISO 50 -diagCaptureMode single -diagAutoShoot 2 -diagAutoShootEvery 25000
T3=$(now); cam iso_auto 25 -diagManualShutter 0.002 -diagManualISO 100 -diagISOAuto YES
T4=$(now)
cam settings_restore 12 -diagSettingsTest restore
# Inside run-all.sh the restore used up the suite's backup: made again (as found now) for the suite's final restore
# (build 13 camera-only run 2026-12-31: the same pattern in suggestions.sh left the UI tests' camera settings behind).
[[ -n $DEVICE_SUITE ]] && cam settings_backup_for_suite 8 -diagSettingsTest backup
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/slowshutter-camera.jsonl"
# Leave justScope open in front (the phone auto-locks on the home screen), without test arguments.
xcrun devicectl device process launch --device "$C" --terminate-existing "$B" >/dev/null 2>&1 || say "final launch failed"
sleep 6
prefs "$C" "$OUT/slowshutter-prefs-after.plist"

python3 -I - "$OUT/slowshutter-camera.jsonl" "$T1" "$T2" "$T3" "$T4" > "$OUT/slowshutter-verdicts.txt" <<'EOF'
import datetime, json, re, sys
path, t1, t2, t3, t4 = sys.argv[1:]
rows = []
for line in open(path, encoding="utf-8"):
    try: j = json.loads(line)
    except ValueError: continue
    rows.append((j.get("time", ""), j.get("event", "")))
def ev(a, b): return [(t, e) for t, e in rows if a <= t < b]
def secs(t): return datetime.datetime.fromisoformat(t.replace("Z", "")[:19]).timestamp()
def say(name, ok, note): print(name, "PASS" if ok else "FAIL", note)

def judge(name, a, b, shutter, seconds, live_iso):
    w = ev(a, b)
    test = [e for _, e in w if e.startswith("[SLOW_SHUTTER] test: manual")]
    live = [e for _, e in w if e.startswith("[SLOW_SHUTTER] live view 1/15 s ISO")]
    asks = [e for _, e in w if "[SLOW_SHUTTER] capture" in e and " asks " in e]
    delivered = [e for _, e in w if "[SLOW_SHUTTER] capture" in e and " delivered: EXIF" in e]
    exif = [float(m.group(1)) for m in (re.search(r"EXIF ([0-9.]+) s", e) for e in delivered) if m]
    kept = [e for e in delivered if ": kept;" in e]
    # Each slow still's photo is the photo itself, not a bracket part (build 13 iPhone 12 run 2026-12-31: the bracketing
    # merge kept it apart, so every slow still came with no photo and Photos refused the empty item).
    parts = [e for _, e in w if e.startswith("[PHOTO_PART] capture") and "kept as the photo" in e]
    nophoto = [e for _, e in w if ("[PHOTO_PART]" in e and "NO PHOTO" in e) or "delivered NO PHOTO DATA" in e or e.startswith("photo save FAILED")]
    say(f"slow-{name}-photo-part", len(parts) >= len(asks) >= 2 and not nophoto,
        f"{len(parts)} kept-as-the-photo lines for {len(asks)} slow stills, {len(nophoto)} no-photo/save-failed lines"
        + (f"; {nophoto[0][:200]}" if nophoto else (f"; {parts[-1][:200]}" if parts else "")))
    say(f"slow-{name}-live", any(f"for photo {shutter}" in e for e in live) and any(f"ISO {live_iso} " in e for e in live),
        f"{len(live)} live-view lines: " + (live[-1][:160] if live else "none"))
    say(f"slow-{name}-photo", len(asks) >= 2 and len(delivered) >= 2 and len(kept) == len(delivered),
        f"asked {len(asks)}, delivered {len(delivered)}, EXIF exposure {exif}, kept {len(kept)}"
        + (f"; {delivered[-1][:220]}" if delivered else "") + (f"; {asks[-1][:200]}" if asks else ""))
    shots = [secs(t) for t, e in w if e.startswith("auto-shoot ")]
    start = next((secs(t) for t, e in w if e.startswith("[SLOW_SHUTTER] test: manual")), None)
    fps = []
    for t, e in w:
        m = re.search(r"live picture ([0-9.]+) fps", e)
        if not m or start is None or secs(t) < start + 2: continue
        # The live view may pause while the photo exposes: a line within the exposure plus 2 s after a press is not judged.
        if any(0 <= secs(t) - s < 2 + seconds for s in shots): continue
        fps.append((round(secs(t) - start), float(m.group(1))))
    second = shots[1] - start if len(shots) > 1 and start else None
    before = [f for s, f in fps if second is not None and s < second]
    after = [f for s, f in fps if second is not None and s > second]
    say(f"slow-{name}-liveview-fps", bool(before) and bool(after) and min(before + after) >= 10,
        f"live picture fps (seconds after the manual set, fps): {fps}; second photo at {second and round(second)} s")
    return test

judge("quarter", t1, t2, "1/4", 0.25, 375)
judge("onesecond", t2, t3, "1", 1.0, 750)
w = ev(t3, t4)
loop = [e for _, e in w if e.startswith("[AUTO_ISO] loop started")]
choices = [e for _, e in w if e.startswith("[AUTO_ISO] metered")]
on = [e for _, e in w if e.startswith("[AUTO_ISO] ISO Auto on")]
say("slow-isoauto", bool(on) and bool(loop), f"switched on {len(on)}, loop started {len(loop)}, ISO choices {len(choices)}"
    + (f"; last: {choices[-1][:200]}" if choices else " (none: the light matched the first ISO, or it did not run)"))
bad = [e for t, e in rows if t1 <= t < t4 and ("NOT POSSIBLE" in e or "[SLOW_SHUTTER] capture" in e and "failed" in e
                                              or "NO PHOTO" in e or e.startswith("photo save FAILED"))]
say("slow-errors", not bad, f"{len(bad)} failure lines" + (f": {bad[0][:200]}" if bad else ""))
EOF
heat_watch "$OUT/slowshutter-camera.jsonl" "$T1"
cat "$OUT/slowshutter-verdicts.txt" | while read -r name verdict note; do result "$name" "$verdict" "$note"; done
heat_unwatch

# Settings as found: the preferences before and after, without the test's own diagnostics keys.
python3 -I - "$OUT/slowshutter-prefs-before.plist" "$OUT/slowshutter-prefs-after.plist" > "$OUT/slowshutter-prefs-diff.txt" <<'EOF'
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
pd=$(cat "$OUT/slowshutter-prefs-diff.txt")
if [[ $pd == same ]]; then result slow-settings-as-found PASS "preferences the same before and after"
else result slow-settings-as-found FAIL "$pd (files $OUT/slowshutter-prefs-*.plist)"; fi
