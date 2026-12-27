#!/bin/zsh
# File: Tools/DeviceTests/powersaver.sh
# Description: Measures what Field power saver saves on the camera phone (operator 2026-12-26: "i want to optimize
#              it when using this app ... ideally with the click of a button"). Runs the camera with nothing taken
#              for PS_MINUTES (default 3) with the power saver off, then the same with it on (turned on by the
#              simulated 15 % battery and a 30 % threshold, launch arguments only, nothing saved), PS_RUNS times
#              each (default 1; the battery protocol below asks for 3), and compares the app's own "load: CPU %"
#              lines (every 10 s in test mode) and the live picture's frames a second. Checks the log for "camera
#              frame rate: capped at 15 fps", "motion sensors: 15 readings a second" and "screen brightness …, dimmed
#              by the power saver". PASS when the power saver's mean CPU is at least PS_MIN_SAVING % (default 25) lower
#              and every one of those lines is there. Takes no photos.
#              Battery package (2026-12-27): also summarises the app's "power:" lines (screen, location mode, camera
#              cap, still scene, camera pressure, live picture asked and sent, KB a second) and the battery slope, and
#              PS_DRAIN=1 runs the 30-minute drain arms instead (battery %/h is the pass figure that matters to people;
#              CPU alone can't see the screen, the camera sensor or the radio). See README → Battery measurement.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, feat/powersaver)
# Created: 2026-12-26
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/batterypackage): PS_RUNS, PS_DRAIN, the "power:" line summary and the battery slope
source "${0:A:h}/lib.sh"
MIN=${PS_MINUTES:-3}
[[ ${PS_DRAIN:-0} == 1 ]] && MIN=${PS_MINUTES:-30}
RUNS=${PS_RUNS:-1}
MIN_SAVING=${PS_MIN_SAVING:-25}
require_unlocked

phase() {  # phase <name> <launch args…>: runs the camera for MIN minutes and keeps its log lines from this run
  local name=$1; shift
  local since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cam "power saver $name" $((MIN * 60)) -fieldPowerThreshold "$@"
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/powersaver-$name.jsonl" || return 1
  log_since "$OUT/powersaver-$name.jsonl" "$since" > "$OUT/powersaver-$name-run.jsonl"
}

# Arms alternate (off, on, off, on …) so warming up over the run doesn't favour one side.
: > "$OUT/powersaver-off-all.jsonl"; : > "$OUT/powersaver-on-all.jsonl"
for r in $(seq 1 $RUNS); do
  phase off-$r 0 || { result powersaver FAIL "log not copied (power saver off, run $r)"; exit 1; }
  cat "$OUT/powersaver-off-$r-run.jsonl" >> "$OUT/powersaver-off-all.jsonl"
  phase on-$r 30 -diagFakeBattery 15 || { result powersaver FAIL "log not copied (power saver on, run $r)"; exit 1; }
  cat "$OUT/powersaver-on-$r-run.jsonl" >> "$OUT/powersaver-on-all.jsonl"
done

mean_cpu() { grep -o '"event":"load: CPU [0-9]*' "$1" | grep -o '[0-9]*$' | tail -n +2 | awk '{s+=$1; n++} END {if (n) printf "%.0f", s/n; else print "-1"}'; }
mean_fps() { grep -o 'live picture [0-9.]* fps' "$1" | grep -o '[0-9.]*' | awk '{s+=$1; n++} END {if (n) printf "%.1f", s/n; else print "-"}'; }
# Battery %/h from the load lines' "battery N%" (coarse steps: compare the slope over the whole arm, not readings).
drain() { python3 -c '
import json, sys
from datetime import datetime
pts = []
for line in open(sys.argv[1]):
    try: e = json.loads(line)
    except ValueError: continue
    ev, tm = e.get("event", ""), e.get("time", "")
    if ev.startswith("load: ") and " battery " in ev and tm:
        try: pts.append((datetime.fromisoformat(tm.replace("Z", "+00:00")).timestamp(), int(ev.split(" battery ")[1].split("%")[0])))
        except ValueError: pass
if len(pts) > 1 and pts[-1][0] > pts[0][0]:
    print("%.1f" % ((pts[0][1] - pts[-1][1]) / ((pts[-1][0] - pts[0][0]) / 3600)))
else:
    print("-")' "$1"; }
# The battery package's "power:" lines: mean KB/s sent, and which levers showed up.
mean_kbs() { grep -o 'sent [0-9.]*/s [0-9]* KB/s' "$1" | grep -o '[0-9]* KB/s' | grep -o '[0-9]*' | awk '{s+=$1; n++} END {if (n) printf "%.0f", s/n; else print "-"}'; }
still_seen() { grep -c 'still scene yes' "$1"; }
pressure() { grep -o 'camera pressure [a-z]*' "$1" | sort | uniq -c | awk '{printf "%s %s ", $3, $1}'; }

OFF="$OUT/powersaver-off-all.jsonl"; ON="$OUT/powersaver-on-all.jsonl"
off=$(mean_cpu "$OFF"); on=$(mean_cpu "$ON")
fps_off=$(mean_fps "$OFF"); fps_on=$(mean_fps "$ON")
capped=$(grep -c 'camera frame rate: capped at 1[05] fps' "$ON")
motion=$(grep -c 'motion sensors: 15 readings a second' "$ON")
dimmed=$(grep -c 'dimmed by the power saver' "$ON")
saverOn=$(grep -c 'field power saver on' "$ON")
errors=$(grep -c '"event":"[^"]*ERROR' "$ON")
saving=-1
[[ $off -gt 0 && $on -ge 0 ]] && saving=$(( (off - on) * 100 / off ))
note="$RUNS run(s) x $MIN min each side; CPU off ${off}% on ${on}% (saving ${saving}%), live picture ${fps_off} -> ${fps_on} fps, battery off $(drain "$OFF") on $(drain "$ON") %/h, stream off $(mean_kbs "$OFF") on $(mean_kbs "$ON") KB/s, still scene readings on $(still_seen "$ON"), pressure on: $(pressure "$ON")saver on $saverOn, capped $capped, motion $motion, dimmed $dimmed, error lines $errors"
say "$note"
say "Not measured here (README → Battery measurement): Instruments Power Profiler traces (display, GPU, networking), the remote phone's side, MetricKit location time per accuracy."
if [[ $saverOn -ge 1 && $capped -ge 1 && $motion -ge 1 && $dimmed -ge 1 && $saving -ge $MIN_SAVING ]]; then
  result powersaver PASS "$note"
else
  result powersaver FAIL "$note (logs $OUT/powersaver-*-run.jsonl)"
fi
