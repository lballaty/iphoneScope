#!/bin/zsh
# File: Tools/DeviceTests/focuswarning.sh
# Description: The out-of-focus warning and "No telescope seen" on the camera phone alone (operator 2027-01-01;
#              Design/Focus-Warning.md, Design/Smart-Suggestions.md). No fake values: the phone lies on a desk with no
#              telescope, the app is launched in Scope (focus locked at infinity, so a near scene is blurred) with smart
#              suggestions on, and left alone for FW_WAIT seconds (default 45). Judged from the camera's test log:
#                focuswarn-selfcheck   "[FOCUS_CHECK] self-check PASS" (the measure on synthetic edges, as built for the phone)
#                focuswarn-measured    "[FOCUS_CHECK]" readings with an edge width (the values are reported)
#                focuswarn-shown       "out-of-focus warning shown [FOCUS_WARNING]" and its "drawn … (camera phone)" line
#                notelescope-counting  "[NO_TELESCOPE_WATCH]: counting"
#                notelescope-chip      "SUGGEST_SHOWN kind=noTelescope action=noScope" within 30 s of "camera running" (the
#                                      rule's 20 s plus the 5 s start quiet), and "SUGGEST_CHIP drawn kind=noTelescope"
#              The finder's reasons ([RING_REASONS]) and the widths are printed for the record. Settings are backed up first
#              and put back after (Scope mode, the suggestion switches as found); mounting found on is turned off for the
#              run and back on after; preferences compared before and after. Zoom 1× (-diagZoom) and one test photo at
#              35 s (-diagAutoShoot): focuswarn-photo-record needs its "[FOCUS_RECORD]: Out of focus" line.
#              Usage: run-all.sh --only "script:$PWD/Tools/DeviceTests/focuswarning.sh" (camera-only: DEVICE_CAMERA_ONLY=1)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940)
# Created: 2027-01-01
DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
now() { date -u +%Y-%m-%dT%H:%M:%S; }
WAIT=${FW_WAIT:-45}

prefs "$C" "$OUT/fw-prefs-before.plist"
cam fw_settings_backup 10 -diagSettingsTest backup
pref() { python3 -I -c 'import plistlib,sys; v=plistlib.load(open(sys.argv[1],"rb")).get(sys.argv[2]); print("" if v is None else v)' "$OUT/fw-prefs-before.plist" "$1" 2>/dev/null; }
if [[ $(pref mountingMode.on) == True ]]; then
  MOUNTING_BY=$(pref mountingMode.by); [[ -n $MOUNTING_BY ]] || MOUNTING_BY="camera phone"
  cam fw_mounting_off 8 -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
fi
# The keys this part may change outside the settings backup, as found (put back at the end).
PUTBACK=$(python3 -I - "$OUT/fw-prefs-before.plist" <<'EOF'
import json, plistlib, sys
p = plistlib.load(open(sys.argv[1], "rb"))
keys = ["scopeMode", "suggestionsTurnedOff", "suggestionsEnabled"]
print(json.dumps({"present": {k: p[k] for k in keys if k in p}, "absent": [k for k in keys if k not in p]}))
EOF
)
T0=$(now)
# Scope (scopeMode absent = Scope), suggestions on with none turned off; nothing faked.
# Zoom 1× 3 s after launch (-diagZoom with -diagAutoShoot: the saved Scope zoom may be past the rule's 1.2×, iPhone 12
# run 2027-01-01 20:52: 2.1×), and one photo at 35 s, taken with the focus at infinity on the near desk: its setup
# record must say "Out of focus" (Review's badge reads it).
cam fw_scope_desk $WAIT -diagPutBackKeys '{"present":{},"absent":["scopeMode","suggestionsTurnedOff"]}' -suggestionsEnabled YES \
  -diagZoom 1 -diagAutoShoot 1 -diagAutoShootFirst 35
T1=$(now)
# The sharp baseline: the same desk in No scope (autofocus), the measure read anyway (-diagFocusCheckAlways): its widths
# must stay under the warning's, and no warning may show (autofocus never shows one).
cam fw_noscope_baseline 25 -diagPutBackKeys '{"present":{"scopeMode":"noScope"},"absent":[]}' -diagFocusCheckAlways YES
T2=$(now)
if [[ -n ${MOUNTING_BY:-} ]]; then
  cam fw_mounting_back 8 -diagPutBackKeys "{\"present\":{\"mountingMode.on\":true,\"mountingMode.by\":\"$MOUNTING_BY\"},\"absent\":[]}"
fi
cam fw_putback 8 -diagPutBackKeys "$PUTBACK"
cam fw_settings_restore 12 -diagSettingsTest restore
[[ -n $DEVICE_SUITE ]] && cam fw_settings_backup_for_suite 8 -diagSettingsTest backup
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/fw-camera.jsonl"
xcrun devicectl device process launch --device "$C" --terminate-existing "$B" >/dev/null 2>&1 || say "final launch failed"
sleep 6
prefs "$C" "$OUT/fw-prefs-after.plist"

python3 -I - "$OUT/fw-camera.jsonl" "$T0" "$T1" "$T2" > "$OUT/fw-verdicts.txt" <<'EOF'
import json, re, sys
from datetime import datetime
path, t0, t1, t2 = sys.argv[1:]
rows, base = [], []
for line in open(path, encoding="utf-8"):
    try: j = json.loads(line)
    except ValueError: continue
    t, e = j.get("time", ""), j.get("event", "")
    if t0 <= t < t1: rows.append((t, e))
    elif t1 <= t < t2: base.append((t, e))
# Widths in samples; under the warning's hide level (8) with autofocus, and the infinity readings at or over its show
# level (11): the two must be told apart on the same desk.
widths = [float(m.group(1)) for _, e in base for m in [re.search(r"\[FOCUS_CHECK\]: edge width ([0-9.]+) samples", e)] if m]
warned = [e for _, e in base if e.startswith("out-of-focus warning shown")]
print("focuswarn-sharp-baseline", "PASS" if widths and max(widths) < 8 and not warned else "FAIL",
      f"No scope, autofocus, same desk: widths {widths} samples (under 8 needed; the warning shows at 11), warnings {len(warned)}")
def say(name, ok, note): print(name, "PASS" if ok else "FAIL", note.replace("\n", " "))
def first(lines, n=240): return lines[0][1][:n] if lines else "none"
def sec(t):
    try: return datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp()
    except ValueError: return None
selfcheck = [r for r in rows if "[FOCUS_CHECK] self-check" in r[1]]
say("focuswarn-selfcheck", any("self-check PASS" in e for _, e in selfcheck), first(selfcheck))
readings = [r for r in rows if r[1].startswith("focus check [FOCUS_CHECK]: edge width")]
say("focuswarn-measured", bool(readings), f"{len(readings)} readings; " + " | ".join(e[27:110] for _, e in readings[:4]))
shown = [r for r in rows if r[1].startswith("out-of-focus warning shown [FOCUS_WARNING]")]
drawn = [r for r in rows if r[1].startswith("out-of-focus warning drawn [FOCUS_WARNING] (camera phone)")]
say("focuswarn-shown", bool(shown) and bool(drawn), f"shown {len(shown)}, drawn {len(drawn)}; {first(shown)}")
counting = [r for r in rows if "[NO_TELESCOPE_WATCH]: counting" in r[1]]
say("notelescope-counting", bool(counting), first(counting))
start = [r for r in rows if r[1] == "camera running"]
chip = [r for r in rows if r[1].startswith("SUGGEST_SHOWN kind=noTelescope action=noScope")]
chipDrawn = [r for r in rows if r[1].startswith("SUGGEST_CHIP drawn kind=noTelescope") and "(camera phone)" in r[1]]
delay = (sec(chip[0][0]) - sec(start[0][0])) if chip and start and sec(chip[0][0]) and sec(start[0][0]) else None
say("notelescope-chip", bool(chip) and bool(chipDrawn) and delay is not None and delay <= 30,
    f"after {delay:.1f} s from camera running" if delay is not None else f"shown {len(chip)}, camera running {len(start)}"
    + f"; drawn {len(chipDrawn)}; {first(chip)}")
record = [r for r in rows if "[FOCUS_RECORD]" in r[1]]
say("focuswarn-photo-record", any("Out of focus" in e for _, e in record), first(record))
reasons = [r for r in rows if "[RING_REASONS]" in r[1]]
watch = [r for r in rows if "[NO_TELESCOPE_WATCH]" in r[1]]
print("focuswarn-info INFO", "ring reasons: " + (" | ".join(e[e.find("]:") + 3:][:120] for _, e in reasons[:3]) or "none")
      + "; watch: " + (" | ".join(e[28:150] for _, e in watch[:3]) or "none"))
EOF
cat "$OUT/fw-verdicts.txt" | while read -r name verdict note; do
  if [[ $verdict == INFO ]]; then say "$note"; else result "$name" "$verdict" "$note"; fi
done

python3 -I - "$OUT/fw-prefs-before.plist" "$OUT/fw-prefs-after.plist" > "$OUT/fw-prefs-diff.txt" <<'EOF'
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
pd=$(cat "$OUT/fw-prefs-diff.txt")
if [[ $pd == same ]]; then result focuswarn-settings-as-found PASS "preferences the same before and after"
else result focuswarn-settings-as-found FAIL "$pd (files $OUT/fw-prefs-*.plist)"; fi
