#!/bin/zsh
# File: Tools/DeviceTests/peaking.sh
# Description: Focus peaking on the devices (build 4). Four 32 s steps, peaking set by launch argument only (nothing
#              saved): camera phone without peaking (baseline), with peaking on the whole picture, with peaking in
#              the loupe, then the remote with peaking on (the camera phone's own off). PASS when:
#              - camera, whole picture: a 10 s peaking line with >= 100 frames (15 a second), < 5 ms per frame, no
#                frames NOT PEAKED; loupe: the same with < 3 ms per frame (2.3 ms measured on the iPhone 12, 2026-12-12);
#              - the camera phone's CPU (load lines) rises by less than 15 points with peaking on;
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
# A saved dark screen disables camera peaking. Keep the preview on for every test launch.
T0=$(now); cam peaking_baseline 32 -cameraScreenDark NO -focusPeaking NO -cameraLoupe NO
T1=$(now); cam peaking_whole 32 -cameraScreenDark NO -focusPeaking YES -cameraLoupe NO
T2=$(now); cam peaking_loupe 32 -cameraScreenDark NO -focusPeaking YES -cameraLoupe YES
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
# Mean CPU % of the load lines in a window.
cpu() { between "$1" "$2" "$3" | grep -o '"event":"load: CPU [0-9]*' | grep -o '[0-9]*$' | awk '{ s += $1; n++ } END { if (n) printf "%.0f", s / n; else print "none" }'; }
# The last peaking line of a window, retained in run.log for the stage comparison.
peak_line() { between "$1" "$2" "$3" | grep -o "peaking ($4): [^\"]*" | tail -1; }
peak_stats() { print -r -- "$1" | sed -nE 's/^.*: ([0-9]+) frames in [0-9]+ s, ([0-9.]+) ms per frame.*/\1 \2/p'; }
failed() { between "$1" "$2" "$3" | grep -c "NOT PEAKED"; }

base=$(cpu "$OUT/peaking-camera.jsonl" "$T0" "$T1")
whole=$(peak_line "$OUT/peaking-camera.jsonl" "$T1" "$T2" "camera phone")
loupe=$(peak_line "$OUT/peaking-camera.jsonl" "$T2" "$T3" "camera phone")
remote=$(peak_line "$OUT/peaking-remote.jsonl" "$T3" "$T4" remote)
say "peaking whole: ${whole:-missing}"
say "peaking loupe: ${loupe:-missing}"
say "peaking remote: ${remote:-missing}"
read wf wms <<< "$(peak_stats "$whole")"
withp=$(cpu "$OUT/peaking-camera.jsonl" "$T1" "$T2")
read lf lms <<< "$(peak_stats "$loupe")"
nf=$(( $(failed "$OUT/peaking-camera.jsonl" "$T1" "$T3") ))
read rf rms <<< "$(peak_stats "$remote")"
camwork=$(between "$OUT/peaking-camera.jsonl" "$T3" "$T4" | grep -o 'peaking [0-9]* x')
campaid=$(print -r -- "$camwork" | grep -cE '^peaking [1-9][0-9]* x')

# The thermal states the load lines reported while the camera phone peaked (a phone that turned hot mid-step shows here).
heat=$(between "$OUT/peaking-camera.jsonl" "$T1" "$T3" | grep -o '"event":"load: [^"]*thermal [a-z]*' | grep -o 'thermal [a-z]*$' | sort -u | sed 's/thermal //' | paste -sd/ -)
note="whole ${wf:-none} frames ${wms:-?} ms; loupe ${lf:-none} frames ${lms:-?} ms; not peaked $nf; CPU ${base}% -> ${withp}%; thermal ${heat:-not logged}"
# Loupe: measured 2.4 ms per frame on the iPhone 12's 1504 × 1128 live frames.
if [[ -n $wf && $wf -ge 100 && ${wms%.*} -lt 5 && -n $lf && $lf -ge 100 && ${lms%.*} -lt 3 && $nf -eq 0 ]]; then
  result peaking_camera PASS "$note"
else
  result peaking_camera FAIL "$note (want >= 100 frames per 10 s, < 5 ms whole, < 3 ms loupe, none not peaked)"
fi
if [[ $base != none && $withp != none && $(( withp - base )) -lt 15 ]]; then
  result peaking_cpu PASS "CPU ${base}% without, ${withp}% with peaking"
else
  result peaking_cpu FAIL "CPU ${base}% without, ${withp}% with peaking (want a rise under 15 points)"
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
