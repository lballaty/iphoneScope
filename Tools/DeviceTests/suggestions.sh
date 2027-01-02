#!/bin/zsh
# File: Tools/DeviceTests/suggestions.sh
# Description: Smart suggestions (E29, Design/Smart-Suggestions.md) on the camera phone alone (DEVICE_CAMERA_ONLY: no
#              remote needed). The user's settings are backed up first and put back at the end, and the app's preferences
#              file is compared before and after (differences reported; the part FAILs on one). Mounting mode found on is
#              turned off for the run and back on after. One launch per kind with -diagFakeSuggestion <kind>, which feeds
#              the real rules fixed measurements for that kind (they still hold 3 s and are rate limited), and
#              -diagSuggestionAnswer accept, which taps the action 2 s after the chip appears through the same path as a
#              tap. Each launch is judged from the camera's test log (log.jsonl):
#                SUGGEST_SHOWN with the expected action and its measured values, SUGGEST_CHIP drawn on the camera phone,
#                SUGGEST_ANSWER accept, SUGGEST_ACTION, and the action's own line (capture mode, metering, bracket,
#                ISO Auto, power saver, stack frames);
#              then one launch answering "dismiss" (the same kind is suppressed for the session: SUGGEST_SUPPRESSED
#              reason=dismissedThisSession, no second chip) and one answering "neverAgain" (suggestion turned off, stored).
#              Takes no photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
# Created: 2026-12-31
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 regression fixes): inside run-all.sh the suite's settings backup is made again after this part's restore
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a08f7c27d5a372940): noTelescope (starts in Scope; Switch to No scope; scopeMode put back)
DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
now() { date -u +%Y-%m-%dT%H:%M:%S; }
WAIT=${SUGGEST_WAIT:-18}

prefs "$C" "$OUT/suggest-prefs-before.plist"
cam settings_backup 10 -diagSettingsTest backup
pref() { python3 -I -c 'import plistlib,sys; v=plistlib.load(open(sys.argv[1],"rb")).get(sys.argv[2]); print("" if v is None else v)' "$OUT/suggest-prefs-before.plist" "$1" 2>/dev/null; }
if [[ $(pref mountingMode.on) == True ]]; then
  MOUNTING_BY=$(pref mountingMode.by); [[ -n $MOUNTING_BY ]] || MOUNTING_BY="camera phone"
  cam mounting_off 8 -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
fi
# The keys this part may change outside the settings backup, as found (put back at the end).
PUTBACK=$(python3 -I - "$OUT/suggest-prefs-before.plist" <<'EOF'
import json, plistlib, sys
p = plistlib.load(open(sys.argv[1], "rb"))
keys = ["lastPhotoMode", "suggestionsTurnedOff", "suggestionsEnabled", "scopeMode"]
print(json.dumps({"present": {k: p[k] for k in keys if k in p}, "absent": [k for k in keys if k not in p]}))
EOF
)
KINDS=(power handheldShake lowLightHandheld lowLightMounted shimmer backlit noTelescope)
typeset -A T
for k in $KINDS; do
  # noTelescope (2027-01-01) starts in Scope (scopeMode absent); its action switches to No scope, put back at the end.
  extra=(); [[ $k == noTelescope ]] && extra=(-diagPutBackKeys '{"present":{},"absent":["scopeMode"]}')
  T[$k]=$(now); cam "suggest_$k" $WAIT -diagFakeSuggestion $k -diagSuggestionAnswer accept -suggestionsEnabled YES $extra
done
T[dismiss]=$(now); cam suggest_dismiss $WAIT -diagFakeSuggestion shimmer -diagSuggestionAnswer dismiss -suggestionsEnabled YES
T[never]=$(now); cam suggest_never $WAIT -diagFakeSuggestion backlit -diagSuggestionAnswer neverAgain -suggestionsEnabled YES
T[end]=$(now)
# Mounting back on first (as found), then the settings restore writes the camera settings over anything it saved.
if [[ -n ${MOUNTING_BY:-} ]]; then
  cam mounting_back 8 -diagPutBackKeys "{\"present\":{\"mountingMode.on\":true,\"mountingMode.by\":\"$MOUNTING_BY\"},\"absent\":[]}"
fi
cam putback 8 -diagPutBackKeys "$PUTBACK"
cam settings_restore 12 -diagSettingsTest restore
# Inside run-all.sh the restore just used up the suite's own backup; made again (as found now), like fastframes.sh, so
# the suite's final restore still has one (camera-only run 2026-12-31 04:40: "restore – no backup found", the UI tests'
# camera settings left behind, found-state FAIL).
[[ -n $DEVICE_SUITE ]] && cam settings_backup_for_suite 8 -diagSettingsTest backup
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/suggest-camera.jsonl"
# Leave justScope open in front (the phone auto-locks on the home screen), without test arguments.
xcrun devicectl device process launch --device "$C" --terminate-existing "$B" >/dev/null 2>&1 || say "final launch failed"
sleep 6
prefs "$C" "$OUT/suggest-prefs-after.plist"

python3 -I - "$OUT/suggest-camera.jsonl" "${T[power]}" "${T[handheldShake]}" "${T[lowLightHandheld]}" "${T[lowLightMounted]}" \
  "${T[shimmer]}" "${T[backlit]}" "${T[noTelescope]}" "${T[dismiss]}" "${T[never]}" "${T[end]}" > "$OUT/suggest-verdicts.txt" <<'EOF'
import json, sys
path, *times = sys.argv[1:]
rows = []
for line in open(path, encoding="utf-8"):
    try: j = json.loads(line)
    except ValueError: continue
    rows.append((j.get("time", ""), j.get("event", "")))
def ev(a, b): return [e for t, e in rows if a <= t < b]
def say(name, ok, note): print(name, "PASS" if ok else "FAIL", note.replace("\n", " "))
def first(lines, n=260): return lines[0][:n] if lines else "none"
kinds = ["power", "handheldShake", "lowLightHandheld", "lowLightMounted", "shimmer", "backlit", "noTelescope"]
action = {"power": "powerSaver", "handheldShake": "burst", "lowLightHandheld": "isoAuto", "lowLightMounted": "stack",
          "shimmer": "lucky", "backlit": "protectHighlights", "noTelescope": "noScope"}
# The ordinary command the action sends, as the camera logs it ("command … (asked by suggestion)").
effect = {"power": "setFieldPowerSaver(true)", "handheldShake": "burst)", "lowLightHandheld": "setISOAuto(true)",
          "lowLightMounted": "stack)", "shimmer": "lucky)", "backlit": "highlights", "noTelescope": "setScopeMode"}
for i, k in enumerate(kinds):
    w = ev(times[i], times[i + 1])
    forced = [e for e in w if e.startswith(f"SUGGEST_FORCED kind={k}")]
    shown = [e for e in w if e.startswith(f"SUGGEST_SHOWN kind={k} action={action[k]}")]
    values = [e for e in shown if "ISO " in e and "mean " in e and "hand-held " in e and "shimmer " in e]
    drawn = [e for e in w if e.startswith(f"SUGGEST_CHIP drawn kind={k}") and "(camera phone)" in e]
    accepted = [e for e in w if e.startswith(f"SUGGEST_ANSWER kind={k} answer=accept") and "from the camera phone" in e]
    acted = [e for e in w if e.startswith(f"SUGGEST_ACTION {action[k]}")]
    after = [e for e in w if e.startswith("command ") and "(asked by suggestion)" in e and effect[k] in e]
    say(f"suggest-{k}-shown", bool(forced) and bool(values), f"forced {len(forced)}, shown {len(shown)}; {first(shown)}")
    say(f"suggest-{k}-chip", bool(drawn), first(drawn))
    say(f"suggest-{k}-accept", bool(accepted) and bool(acted) and bool(after),
        f"answer {len(accepted)}, action {len(acted)}, effect {len(after)}; {first(after, 200)}")
w = ev(times[7], times[8])
shown = [e for e in w if e.startswith("SUGGEST_SHOWN kind=shimmer")]
dismissed = [e for e in w if e.startswith("SUGGEST_ANSWER kind=shimmer answer=dismiss")]
quiet = [e for e in w if e.startswith("SUGGEST_SUPPRESSED kind=shimmer reason=dismissedThisSession")]
say("suggest-dismiss-quiet", len(shown) == 1 and bool(dismissed) and bool(quiet),
    f"shown {len(shown)} (1 expected), dismissed {len(dismissed)}, suppressed after {len(quiet)}; {first(quiet, 120)}")
w = ev(times[8], times[9])
never = [e for e in w if e.startswith("suggestion turned off: backlit")]
say("suggest-never-again", bool(never), first(never))
bad = [e for t, e in rows if times[0] <= t < times[9] and (e.startswith("SUGGEST_ANSWER ignored") or "no such chip on screen" in e)]
say("suggest-errors", not bad, f"{len(bad)} problem lines" + (f": {bad[0][:200]}" if bad else ""))
EOF
cat "$OUT/suggest-verdicts.txt" | while read -r name verdict note; do result "$name" "$verdict" "$note"; done

# Settings as found: the preferences before and after, without the test's own diagnostics keys.
python3 -I - "$OUT/suggest-prefs-before.plist" "$OUT/suggest-prefs-after.plist" > "$OUT/suggest-prefs-diff.txt" <<'EOF'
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
pd=$(cat "$OUT/suggest-prefs-diff.txt")
if [[ $pd == same ]]; then result suggest-settings-as-found PASS "preferences the same before and after"
else result suggest-settings-as-found FAIL "$pd (files $OUT/suggest-prefs-*.plist)"; fi
