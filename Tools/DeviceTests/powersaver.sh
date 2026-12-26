#!/bin/zsh
# File: Tools/DeviceTests/powersaver.sh
# Description: Measures what Field power saver saves on the camera phone (operator 2026-12-26: "i want to optimize
#              it when using this app ... ideally with the click of a button"). Runs the camera with nothing taken
#              for PS_MINUTES (default 3) with the power saver off, then the same with it on (turned on by the
#              simulated 15 % battery and a 30 % threshold, launch arguments only, nothing saved), and compares the
#              app's own "load: CPU %" lines (every 10 s in test mode) and the live picture's frames a second.
#              Checks the log for "camera frame rate: capped at 15 fps", "motion sensors: 15 readings a second" and
#              "screen brightness …, dimmed by the power saver". PASS when the power saver's mean CPU is at least
#              PS_MIN_SAVING % (default 25) lower and every one of those lines is there. Takes no photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, feat/powersaver)
# Created: 2026-12-26
source "${0:A:h}/lib.sh"
MIN=${PS_MINUTES:-3}
MIN_SAVING=${PS_MIN_SAVING:-25}
require_unlocked

phase() {  # phase <name> <launch args…>: runs the camera for MIN minutes; prints the mean CPU % of its load lines
  local name=$1; shift
  local since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cam "power saver $name" $((MIN * 60)) -fieldPowerThreshold "$@"
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/powersaver-$name.jsonl" || return 1
  log_since "$OUT/powersaver-$name.jsonl" "$since" > "$OUT/powersaver-$name-run.jsonl"
}

phase off 0 || { result powersaver FAIL "log not copied (power saver off)"; exit 1; }
phase on 30 -diagFakeBattery 15 || { result powersaver FAIL "log not copied (power saver on)"; exit 1; }

mean_cpu() { grep -o '"event":"load: CPU [0-9]*' "$1" | grep -o '[0-9]*$' | tail -n +2 | awk '{s+=$1; n++} END {if (n) printf "%.0f", s/n; else print "-1"}'; }
mean_fps() { grep -o 'live picture [0-9.]* fps' "$1" | grep -o '[0-9.]*' | awk '{s+=$1; n++} END {if (n) printf "%.1f", s/n; else print "-"}'; }
off=$(mean_cpu "$OUT/powersaver-off-run.jsonl")
on=$(mean_cpu "$OUT/powersaver-on-run.jsonl")
fps_off=$(mean_fps "$OUT/powersaver-off-run.jsonl"); fps_on=$(mean_fps "$OUT/powersaver-on-run.jsonl")
ON="$OUT/powersaver-on-run.jsonl"
capped=$(grep -c 'camera frame rate: capped at 15 fps' "$ON")
motion=$(grep -c 'motion sensors: 15 readings a second' "$ON")
dimmed=$(grep -c 'dimmed by the power saver' "$ON")
saverOn=$(grep -c 'field power saver on' "$ON")
errors=$(grep -c '"event":"[^"]*ERROR' "$ON")
saving=-1
[[ $off -gt 0 && $on -ge 0 ]] && saving=$(( (off - on) * 100 / off ))
note="CPU off ${off}% on ${on}% (saving ${saving}%), live picture ${fps_off} -> ${fps_on} fps, saver on $saverOn, capped $capped, motion $motion, dimmed $dimmed, error lines $errors"
say "$note"
if [[ $saverOn -ge 1 && $capped -ge 1 && $motion -ge 1 && $dimmed -ge 1 && $saving -ge $MIN_SAVING ]]; then
  result powersaver PASS "$note"
else
  result powersaver FAIL "$note (logs $OUT/powersaver-*-run.jsonl)"
fi
