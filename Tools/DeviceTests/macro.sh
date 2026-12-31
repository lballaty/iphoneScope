#!/bin/zsh
# File: Tools/DeviceTests/macro.sh
# Description: Macro where possible (J16, Design/Macro.md) and the autofocus range limit (J17, Design/Focus-Range-Limit.md)
#              on the camera phone alone (DEVICE_CAMERA_ONLY: no remote needed). The user's settings are backed up first
#              and put back at the end, and the app's preferences file is compared before and after (differences
#              reported, the part FAILs on one). Four launches, each judged from the camera's test log (log.jsonl):
#              1. No scope, autofocus range Far: the capability line ([MACRO] capability, from the lenses the phone
#                 reports), the range reaching the camera ([FOCUS_RANGE] … camera restriction now far, read back from the
#                 device; or "not supported by this camera");
#              2. Macro on: the range Far comes back from the saved settings; on a phone without a macro lens (iPhone 12,
#                 13) the message "Macro: closest focus of the main lens (this phone has no macro lens)", the main lens
#                 held, lens 0.000 locked, peaking on, Near in effect; on one with a macro lens the ultra wide held and
#                 cropped; the self-check reads the lens back from the device (PASS);
#              3. Macro comes back on from the saved settings, then off: the focus from before Macro returns, range Full;
#              4. the mode as found.
#              Takes no photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
# Created: 2026-12-30
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes): the suite's settings backup made again after this part's restore
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-aba36dea75a6f7f1f): in the suite the user's settings are put back first (suite_user_settings_first), so "before" is theirs
DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
now() { date -u +%Y-%m-%dT%H:%M:%S; }

suite_user_settings_first macro
prefs "$C" "$OUT/macro-prefs-before.plist"
FOUND_MODE=$(plutil -extract scopeMode raw -o - "$OUT/macro-prefs-before.plist" 2>/dev/null || echo scope)
[[ $FOUND_MODE == noScope ]] || FOUND_MODE=scope
say "mode as found: $FOUND_MODE"
cam settings_backup 10 -diagSettingsTest backup
# Mounting mode found on (another test left it): it refuses mode, Macro and range changes, so it is ended for the run;
# the suite's found-state restore puts it back as found.
# (plutil -extract reads a dot as a key path, so the dotted keys are read with Python.)
pref() { python3 -I -c 'import plistlib,sys; v=plistlib.load(open(sys.argv[1],"rb")).get(sys.argv[2]); print("" if v is None else v)' "$OUT/macro-prefs-before.plist" "$1" 2>/dev/null; }
if [[ $(pref mountingMode.on) == True ]]; then
  MOUNTING_BY=$(pref mountingMode.by); [[ -n $MOUNTING_BY ]] || MOUNTING_BY="camera phone"
  cam mounting_off 8 -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
fi
T1=$(now); cam noscope_far 22 -diagScopeMode noScope -diagFocusRange far
T2=$(now); cam macro_on 16 -diagMacro YES
T3=$(now); cam macro_off 16 -diagMacro NO -diagFocusRange full
T4=$(now); cam mode_back 14 -diagScopeMode "$FOUND_MODE"
T5=$(now)
# Mounting back on first (as found), then the settings restore writes the camera settings over anything it saved.
if [[ -n ${MOUNTING_BY:-} ]]; then
  cam mounting_back 8 -diagPutBackKeys "{\"present\":{\"mountingMode.on\":true,\"mountingMode.by\":\"$MOUNTING_BY\"},\"absent\":[]}"
fi
cam settings_restore 12 -diagSettingsTest restore
# Inside run-all.sh the restore used up the suite's backup: made again (as found now) for the suite's final restore
# (build 13 camera-only run 2026-12-31: the same pattern in suggestions.sh left the UI tests' camera settings behind).
[[ -n $DEVICE_SUITE ]] && cam settings_backup_for_suite 8 -diagSettingsTest backup
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/macro-camera.jsonl"
# Leave justScope open in front (the phone auto-locks on the home screen), without test arguments.
xcrun devicectl device process launch --device "$C" --terminate-existing "$B" >/dev/null 2>&1 || say "final launch failed"
sleep 6
prefs "$C" "$OUT/macro-prefs-after.plist"

python3 -I - "$OUT/macro-camera.jsonl" "$T1" "$T2" "$T3" "$T4" "$T5" > "$OUT/macro-verdicts.txt" <<'EOF'
import json, sys
path, t1, t2, t3, t4, t5 = sys.argv[1:]
rows = []
for line in open(path, encoding="utf-8"):
    try: j = json.loads(line)
    except ValueError: continue
    rows.append((j.get("time", ""), j.get("event", "")))
def ev(a, b): return [e for t, e in rows if a <= t < b]
def say(name, ok, note): print(name, "PASS" if ok else "FAIL", note.replace("\n", " "))
def first(lines, n=220): return lines[-1][:n] if lines else "none"

w1, w2, w3, w4 = ev(t1, t2), ev(t2, t3), ev(t3, t4), ev(t4, t5)
cap = [e for e in w1 + w2 if e.startswith("[MACRO] capability on")]
plan = "ultraWide" if any(": ultraWide (" in e for e in cap) else "mainClosest"
say("macro-capability", bool(cap), f"plan {plan}; {first(cap)}")

far = [e for e in w1 if e.startswith("[FOCUS_RANGE] set by test: chosen far, applied far in noScope")]
reached = [e for e in far if "camera restriction now far" in e]
unsupported = [e for e in far if "not supported by this camera" in e]
say("range-far-reaches-camera", bool(reached) or bool(unsupported),
    ("read back far from the camera" if reached else "camera says not supported (the choice is kept)" if unsupported else "no line")
    + f"; {first(far)}")

restored_far = [e for e in w2 if e.startswith("[FOCUS_RANGE] set to far in noScope, asked by saved settings")]
say("range-saved", bool(restored_far), f"{len(restored_far)} restore lines; {first(restored_far)}")

if plan == "mainClosest":
    on = [e for e in w2 if e.startswith("[MACRO] on: closest focus of the main lens") and "asked by test" in e]
    msg = [e for e in w2 if e.startswith("message shown: Macro: closest focus of the main lens (this phone has no macro lens)")]
    # Locked at the closest where the camera can lock a lens; a virtual camera (iPhone 12/13) uses autofocus near.
    lens = [e for e in w2 if e.startswith("focus set: asked 0.0000")] or \
           [e for e in on if "autofocus limited to near (this camera cannot lock a lens position)" in e]
    near = [e for e in w2 if e.startswith("[FOCUS_RANGE] Macro on: chosen far, applied near in noScope (Macro on)")]
    say("macro-fallback-message", bool(on) and bool(msg), f"on {len(on)}, message {len(msg)}; {first(on)}")
    say("macro-fallback-lens", bool(lens), f"{first(lens)}")
    say("macro-range-near", bool(near), f"{first(near)}")
else:
    on = [e for e in w2 if e.startswith("[MACRO] on: ultra wide at close focus") and "asked by test" in e]
    say("macro-ultrawide", bool(on) and all("lens now ultraWide" in e for e in on), f"{first(on)}")
check = [e for e in w2 if e.startswith("[MACRO] self-check")]
say("macro-self-check", bool(check) and all(" PASS:" in e for e in check), f"{first(check)}")

again = [e for e in w3 if e.startswith("[MACRO] on:") and "asked by saved settings" in e]
off = [e for e in w3 if e.startswith("[MACRO] off (turned off by test)")]
full = [e for e in w3 if e.startswith("[FOCUS_RANGE] set to full in noScope, asked by test")]
say("macro-saved", bool(again), f"{first(again)}")
say("macro-off", bool(off) and bool(full), f"off {len(off)}, range full {len(full)}; {first(off)}")

bad = [e for t, e in rows if t1 <= t < t5 and ("[MACRO] self-check FAIL" in e or "could not be set" in e and ("[MACRO]" in e or "[FOCUS_RANGE]" in e))]
say("macro-errors", not bad, f"{len(bad)} failure lines" + (f": {bad[0][:200]}" if bad else ""))
EOF
cat "$OUT/macro-verdicts.txt" | while read -r name verdict note; do result "$name" "$verdict" "$note"; done

# Settings as found: the preferences before and after, without the test's own diagnostics keys.
python3 -I - "$OUT/macro-prefs-before.plist" "$OUT/macro-prefs-after.plist" > "$OUT/macro-prefs-diff.txt" <<'EOF'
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
pd=$(cat "$OUT/macro-prefs-diff.txt")
if [[ $pd == same ]]; then result macro-settings-as-found PASS "preferences the same before and after"
else result macro-settings-as-found FAIL "$pd (files $OUT/macro-prefs-*.plist)"; fi
