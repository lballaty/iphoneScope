#!/bin/zsh
# File: Tools/DeviceTests/peaking.sh
# Description: Focus peaking on the devices (build 4). Four 32 s steps, peaking set by launch argument only (nothing
#              saved): camera phone without peaking (baseline), with peaking on the whole picture, with peaking in
#              the loupe, then the remote with peaking on (the camera phone's own off). PASS when:
#              - camera, whole picture: the median 10 s peaking line has >= 100 frames (15 a second) and < 6 ms per
#                frame, no frames NOT PEAKED; loupe: the same with < 3 ms per frame (2.3 ms measured on the iPhone 12,
#                2026-12-12); medians over PEAKING_ROUNDS launches per condition, first reading per launch dropped;
#              - the camera phone's median CPU (load lines) rises by less than 15 points with peaking on;
#              - remote: a 10 s peaking line with >= 20 frames, and the camera phone's load lines during that step
#                show no peaking work (it pays nothing for the remote's peaking).
#              - no "log self-check: peaking …" line on either phone (nothing peaked while on, or over budget).
#              Uses lib.sh (worker-loupe's harness): devices, launch, pull, results.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
# Created: 2026-12-11
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               DEVICE_CAMERA_ONLY=1 runs the camera phone's part only (remote out of reach), the rest reported SKIP
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               waits (app closed) until the camera phone is not hot before measuring; thermal state in the result
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix2):
#               steadier measurement: PEAKING_ROUNDS (default 3) launches per condition, interleaved; the first 10 s
#               reading after each launch dropped; medians judged against the same targets, spread (min–max) reported;
#               every reading kept in peaking-readings.txt. Peaking's own cost is ~6 % of a core: single readings
#               swung with other work on the phone (5.22 ms one run, 4.5 the next).
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 9):
#               whole-picture target 5 -> 6 ms a frame (operator agreed 2026-12-26; the iPhone 12 measures 5.7-6.0 ms,
#               not visible in use; the grey conversion, about 2.6 ms, is where to speed it up later)
source "${0:A:h}/lib.sh"
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
require_unlocked

# The targets are for a phone that is not hot. At "serious" the app peaks at half rate by design (15 -> 7.5 a second, so
# 75 frames in 10 s) and iOS slows the processor: the build 7 device run (2026-12-25) measured 9.81 ms a frame on an
# iPhone 12 that had been "serious" for the whole run while charging. So wait, app closed, until the camera phone says
# nominal or fair (up to PEAKING_COOL_MINUTES, default 15); a phone still hot is reported as such, not measured.
cool_state() {
  local since=$(now)
  # cam's progress line goes to the run log only: this function's output is the state alone.
  cam thermal_probe 6 -cameraScreenDark NO -focusPeaking NO -cameraLoupe NO >/dev/null
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/peaking-thermal.jsonl" >/dev/null 2>&1 || { echo unknown; return; }
  log_since "$OUT/peaking-thermal.jsonl" "$since" | grep -o '"event":"thermal state: [a-z]*' | tail -1 | sed 's/.*: //'
}
close_camera_app() {
  local pid
  pid=$(xcrun devicectl device info processes --device "$C" 2>/dev/null | grep -m1 'DigiScope.app/DigiScope' | awk '{print $1}')
  [[ -n $pid ]] && xcrun devicectl device process terminate --device "$C" --pid "$pid" >/dev/null 2>&1
}
thermal=$(cool_state)
for i in {1..${PEAKING_COOL_MINUTES:-15}}; do
  [[ $thermal == nominal || $thermal == fair ]] && break
  say "peaking: camera phone thermal ${thermal:-unknown}, app closed to cool (minute $i)"
  close_camera_app
  sleep 60
  thermal=$(cool_state)
done
say "peaking: camera phone thermal ${thermal:-unknown} at the start"
if [[ $thermal != nominal && $thermal != fair ]]; then
  result peaking_camera FAIL "ENVIRONMENT: camera phone still hot (thermal ${thermal:-unknown}) after ${PEAKING_COOL_MINUTES:-15} min with the app closed; not measured (the targets are for a phone that is not hot)"
  exit 0
fi
# Steadier measurement (lead's decision, 2026-12-25): one 10 s reading is at the mercy of whatever else the phone does
# in those seconds. So each condition is launched PEAKING_ROUNDS times (default 3), the three conditions interleaved
# so slow drift (heat, background work) touches all of them alike; the first reading after each launch (it includes
# the app's start-up) is dropped; the median of the rest is judged and the spread reported.
ROUNDS=${PEAKING_ROUNDS:-3}
typeset -a STEP_COND STEP_A STEP_B
# measure <condition> <launch arguments…>: one 32 s launch; its window starts once the launch has returned (the
# previous launch's app is ended by then), so every line in it belongs to this launch.
measure() {
  local cond=$1; shift
  say "camera: peaking_$cond (round $r of $ROUNDS)"
  launch "$C" camera -isRemoteMode NO "$@"
  STEP_COND+=$cond; STEP_A+=$(now); sleep 32; STEP_B+=$(now)
}
# A saved dark screen disables camera peaking. Keep the preview on for every test launch.
T0=$(now)
for r in {1..$ROUNDS}; do
  measure baseline -cameraScreenDark NO -focusPeaking NO -cameraLoupe NO
  measure whole -cameraScreenDark NO -focusPeaking YES -cameraLoupe NO
  measure loupe -cameraScreenDark NO -focusPeaking YES -cameraLoupe YES
done
T3=$(now); cam camera_for_remote 6 -cameraScreenDark NO -focusPeaking NO -cameraLoupe NO
# DEVICE_CAMERA_ONLY=1 (remote out of reach): the remote step is not run and reported SKIP; the camera's are complete.
CAMERA_ONLY=${DEVICE_CAMERA_ONLY:-0}
[[ $CAMERA_ONLY == 1 ]] || rem peaking_remote 32 -focusPeaking YES
T4=$(now)
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/peaking-camera.jsonl" || exit 1
if [[ $CAMERA_ONLY == 1 ]]; then : > "$OUT/peaking-remote.jsonl"
else pull "$R" Documents/Diagnostics/log.jsonl "$OUT/peaking-remote.jsonl" || exit 1; fi

# Lines of a log between two UTC times.
between() { awk -v a="$2" -v b="$3" -F'"time":"' '{ split($2, t, "\""); if (t[1] >= a && t[1] < b) print }' "$1"; }
# Readings of one condition, one per line, from every launch of it with the first reading of each launch dropped.
# kind: frames | ms (the camera phone's 10 s peaking lines) or cpu (its load lines).
readings() {
  local cond=$1 kind=$2 i
  for i in {1..${#STEP_COND}}; do
    [[ ${STEP_COND[i]} == $cond ]] || continue
    case $kind in
      frames) between "$OUT/peaking-camera.jsonl" "${STEP_A[i]}" "${STEP_B[i]}" | grep -o 'peaking (camera phone): [^"]*' |
                tail -n +2 | sed -nE 's/^.*: ([0-9]+) frames in [0-9]+ s, [0-9.]+ ms per frame.*/\1/p' ;;
      ms)     between "$OUT/peaking-camera.jsonl" "${STEP_A[i]}" "${STEP_B[i]}" | grep -o 'peaking (camera phone): [^"]*' |
                tail -n +2 | sed -nE 's/^.*: [0-9]+ frames in [0-9]+ s, ([0-9.]+) ms per frame.*/\1/p' ;;
      cpu)    between "$OUT/peaking-camera.jsonl" "${STEP_A[i]}" "${STEP_B[i]}" | grep -o '"event":"load: CPU [0-9]*' |
                tail -n +2 | grep -o '[0-9]*$' ;;
    esac
  done
}
# "median min max count" of the numbers on stdin ("none none none 0" when there are none).
stats() {
  sort -n | awk '{ v[NR] = $1 } END {
    if (!NR) { print "none none none 0"; exit }
    m = NR % 2 ? v[(NR + 1) / 2] : (v[NR / 2] + v[NR / 2 + 1]) / 2
    printf "%g %g %g %d\n", m, v[1], v[NR], NR }'
}
# lt / ge for decimals (false when the first is none).
lt() { [[ $1 != none ]] && awk -v a="$1" -v b="$2" 'BEGIN { exit !(a < b) }'; }
ge() { [[ $1 != none ]] && awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'; }
failed() { between "$1" "$2" "$3" | grep -c "NOT PEAKED"; }
# The last peaking line of a window (the remote's step).
peak_line() { between "$1" "$2" "$3" | grep -o "peaking ($4): [^\"]*" | tail -1; }
peak_stats() { print -r -- "$1" | sed -nE 's/^.*: ([0-9]+) frames in [0-9]+ s, ([0-9.]+) ms per frame.*/\1 \2/p'; }

# Every reading kept, so a median can be checked against what it came from.
{
  for c in baseline whole loupe; do
    for k in frames ms cpu; do echo "$c $k: $(readings $c $k | paste -sd' ' -)"; done
  done
} > "$OUT/peaking-readings.txt"
read wf wf_lo wf_hi wf_n <<< "$(readings whole frames | stats)"
read wms wms_lo wms_hi wms_n <<< "$(readings whole ms | stats)"
read lf lf_lo lf_hi lf_n <<< "$(readings loupe frames | stats)"
read lms lms_lo lms_hi lms_n <<< "$(readings loupe ms | stats)"
read base base_lo base_hi base_n <<< "$(readings baseline cpu | stats)"
read withp withp_lo withp_hi withp_n <<< "$(readings whole cpu | stats)"
nf=$(( $(failed "$OUT/peaking-camera.jsonl" "$T0" "$T3") ))
remote=$(peak_line "$OUT/peaking-remote.jsonl" "$T3" "$T4" remote)
say "peaking whole: median ${wms} ms (${wms_lo}–${wms_hi}), ${wf} frames (${wf_lo}–${wf_hi}), $wms_n readings"
say "peaking loupe: median ${lms} ms (${lms_lo}–${lms_hi}), ${lf} frames (${lf_lo}–${lf_hi}), $lms_n readings"
say "peaking CPU: median ${base}% without (${base_lo}–${base_hi}), ${withp}% with (${withp_lo}–${withp_hi})"
say "peaking remote: ${remote:-missing}"
read rf rms <<< "$(peak_stats "$remote")"
camwork=$(between "$OUT/peaking-camera.jsonl" "$T3" "$T4" | grep -o 'peaking [0-9]* x')
campaid=$(print -r -- "$camwork" | grep -cE '^peaking [1-9][0-9]* x')

# The thermal states the load lines reported while the camera phone was measured (a phone that turned hot shows here).
heat=$(between "$OUT/peaking-camera.jsonl" "$T0" "$T3" | grep -o '"event":"load: [^"]*thermal [a-z]*' | grep -o 'thermal [a-z]*$' | sort -u | sed 's/thermal //' | paste -sd/ -)
note="medians of $wms_n whole / $lms_n loupe readings over $ROUNDS launches each: whole $wf frames (${wf_lo}–${wf_hi}) ${wms} ms (${wms_lo}–${wms_hi}); loupe $lf frames (${lf_lo}–${lf_hi}) ${lms} ms (${lms_lo}–${lms_hi}); not peaked $nf; thermal ${heat:-not logged}"
# Loupe: measured 2.4 ms per frame on the iPhone 12's 1504 × 1128 live frames. At least one reading per launch, else
# the median stands on too little.
if (( wms_n >= ROUNDS && lms_n >= ROUNDS )) && ge "$wf" 100 && lt "$wms" 6 && ge "$lf" 100 && lt "$lms" 3 && (( nf == 0 )); then
  result peaking_camera PASS "$note"
else
  result peaking_camera FAIL "$note (want medians >= 100 frames per 10 s, < 6 ms whole, < 3 ms loupe, none not peaked, >= $ROUNDS readings each)"
fi
rise=$([[ $base != none && $withp != none ]] && awk -v a="$withp" -v b="$base" 'BEGIN { printf "%g", a - b }' || echo none)
cpunote="median CPU ${base}% without (${base_lo}–${base_hi}, $base_n readings), ${withp}% with peaking (${withp_lo}–${withp_hi}, $withp_n readings): rise $rise points"
if (( base_n >= ROUNDS && withp_n >= ROUNDS )) && lt "$rise" 15; then
  result peaking_cpu PASS "$cpunote"
else
  result peaking_cpu FAIL "$cpunote (want a rise under 15 points, >= $ROUNDS readings each)"
fi
if [[ $CAMERA_ONLY == 1 ]]; then
  result peaking_remote SKIP "camera-only run (DEVICE_CAMERA_ONLY=1): the remote's peaking not measured"
elif [[ -n $rf && $rf -ge 20 && -n $camwork && $campaid -eq 0 ]]; then
  result peaking_remote PASS "remote ${rf} frames, ${rms} ms per frame; camera phone peaking work during it: none"
else
  result peaking_remote FAIL "remote ${rf:-none} frames, ${rms:-?} ms; camera load lines with peaking work: $campaid (want >= 20 remote frames and camera load lines showing 0 peaking work)"
fi
# Self-check (worker-logging 2026-12-12): the phones' own check of peaking must have found nothing wrong.
sc=$(cat "$OUT/peaking-camera.jsonl" "$OUT/peaking-remote.jsonl" | between /dev/stdin "$T0" "$T4" | grep -om1 '"event":"log self-check: peaking[^"]*')
if [[ -z $sc ]]; then result peaking_self_check PASS "no peaking self-check line"; else result peaking_self_check FAIL "$sc"; fi
