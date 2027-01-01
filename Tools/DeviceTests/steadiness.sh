#!/bin/zsh
# File: Tools/DeviceTests/steadiness.sh
# Description: Device test of the picture movement meter (shake dot, Steady, burst ranking, drift for the drift
#              arrow; DigiScope/ImageMotionMeter.swift) on a wired camera phone and remote with the build under
#              test installed (Release). The camera phone runs 70 s with the remote linked (stream on); the
#              oracle is the camera's test log (log.jsonl), after the first 15 s (start-up, warm-up):
#              1. rate: every 10 s load line has >= 85 picture checks (10 a second), or >= 42 while the phone is
#                 hot (serious/critical: 5 a second);
#              2. cost: the checks' own CPU time is under 2 ms per check on average (2% of a core at 10 a
#                 second, the meter's budget), and no check took the slow Core Image path;
#              3. no "log self-check: picture steadiness" line (the app's own budget check);
#              4. every once-a-second "picture second" line carries the drift ("drift x, y photo px/s" or
#                 "drift not measured").
#              Not judged here: the drift's direction against a known movement (needs the scope moved by hand;
#              worker-astro's drift-arrow test does that) and the dot against the scene (outdoor material).
#              The user's settings are backed up first and restored at the end. Takes no photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
# Created: 2026-12-12
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): SKIP in a camera-only run (DEVICE_CAMERA_ONLY=1): measured with the
#               remote linked (stream on)
source "${0:A:h}/lib.sh"
needs_remote steadiness "the movement meter, measured with the remote linked (stream on),"
require_unlocked

plain() {
  xcrun devicectl device process launch --device "$1" --terminate-existing "$B" -- \
    -isRemoteMode $([[ $2 == camera ]] && echo NO || echo YES) >/dev/null 2>&1 || { say "STOP: $2 launch failed"; exit 2; }
}

cam settings_restore_first 10 -diagSettingsTest restore
cam settings_backup 8 -diagSettingsTest backup
plain "$R" remote; sleep 3
started=$(date -u +%Y-%m-%dT%H:%M:%S)
cam steadiness_run 70
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/steadiness-camera.jsonl"

python3 -I - "$OUT/steadiness-camera.jsonl" "$started" > "$OUT/steadiness-verdicts.txt" <<'EOF'
import datetime, json, re, sys
path, started = sys.argv[1], sys.argv[2]
since = (datetime.datetime.fromisoformat(started) + datetime.timedelta(seconds=15)).strftime("%Y-%m-%dT%H:%M:%S")
events = []
budget = []
for line in open(path, encoding="utf-8"):
    try:
        j = json.loads(line)
    except ValueError:
        continue
    t, e = j.get("time", ""), j.get("event", "")
    if t >= started and e.startswith("log self-check: picture steadiness"):
        budget.append(e)
    if t >= since:
        events.append(e)
load = re.compile(r"thermal (\w+).*picture steadiness (\d+) x ([\d.]+) ms \(CPU ([\d.]+) ms, (\d+) by the slow path\)")
loads = [m.groups() for m in map(load.search, events) if m]
def say(name, ok, note):
    print(name, "PASS" if ok else "FAIL", note)
if not loads:
    say("steadiness-rate", False, "no load line with picture steadiness counts")
    say("steadiness-cost", False, "no load line")
else:
    low = [(th, int(n)) for th, n, *_ in loads if int(n) < (42 if th in ("serious", "critical") else 85)]
    say("steadiness-rate", not low, f"{len(loads)} load lines, checks per 10 s: {[int(l[1]) for l in loads]}"
        + (f"; too few: {low}" if low else ""))
    counted = [(int(n), float(cpu)) for _, n, _, cpu, _ in loads if int(n) > 0]
    mean = sum(n * c for n, c in counted) / max(1, sum(n for n, _ in counted))
    slow = sum(int(l[4]) for l in loads)
    wall = [float(l[2]) for l in loads]
    say("steadiness-cost", mean < 2.0 and slow == 0,
        f"CPU {mean:.2f} ms per check (wall clock {min(wall):.2f}-{max(wall):.2f} ms), {slow} by the slow path")
say("steadiness-budget-self-check", not budget, budget[0][:140] if budget else "no budget self-check line")
seconds = [e for e in events if e.startswith("picture second:")]
nodrift = [e for e in seconds if "drift" not in e]
say("steadiness-drift-logged", seconds and not nodrift,
    f"{len(seconds)} picture-second lines, {sum('drift not measured' not in e for e in seconds)} with a drift reading")
EOF
while read -r name verdict note; do result "$name" "$verdict" "$note"; done < "$OUT/steadiness-verdicts.txt"

cam settings_restore 10 -diagSettingsTest restore
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/steadiness-restore.jsonl"
grep -q "settings test: restore – the user's settings are back" "$OUT/steadiness-restore.jsonl" \
  && result steadiness-settings-restored PASS "the user's settings are back" || result steadiness-settings-restored FAIL "no restore line"
plain "$C" camera; sleep 3; plain "$R" remote
say "steadiness done: $OUT"
