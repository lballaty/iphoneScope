#!/bin/zsh
# File: Tools/DeviceTests/offmainui.sh
# Description: The hot-phone Stack crash (build 12, operator's iPhone 13, 2026-12-31 16:06:32 UTC; Design/Off-Main-UI.md),
#              camera phone only, in Scope and in No scope. Each launch fakes a hot phone (-diagFakeThermal serious) in
#              Stack and presses the shutter three times, 25 s apart: a Stack (saved), a second Stack that must wait to
#              cool down ("Phone hot – waiting…", the message that crashed build 12 when set off the main thread), and a
#              press during that wait that cancels it. With -diagOffMainProbe YES the app also raises a message and a
#              probe write on a background queue 4 s after the start.
#              Checks per launch: stack saved, the cool-down wait and its message, the wait cancelled, an
#              "[OFF_MAIN_UI] message from …" hop line, "[OFF_MAIN_UI] SELF-CHECK PROBE OK", no "SELF-CHECK FAIL", and no new
#              iOS crash report for the app. OFFMAIN_PROBE=0 skips the probe
#              checks (build 12 patch: no probe or self-check; its hop line comes from the cool-down wait itself).
#              Run inside run-all.sh (found state, settings backup and put-back, crash reports):
#              DEVICE_CAMERA_ONLY=1 Tools/DeviceTests/run-all.sh --only offmainui
#              Adds 2 Stack photos to Photos on the camera phone (test mode, listed in the log as stack saved).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#         worktree-agent-afcdf55e167454309, build 13 hot-phone crash)
# Created: 2026-12-31
source "${0:A:h}/lib.sh"
require_unlocked
probe=${OFFMAIN_PROBE:-1}
probeargs=(); [[ $probe == 1 ]] && probeargs=(-diagOffMainProbe YES)

for mode in scope noScope; do
  crashes "$C" | grep -v '_resource-' > "$OUT/offmain-$mode-crashes-before.txt"
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cam "offmain_stack_hot_$mode" 75 -diagCaptureMode Stack -scopeMode $mode -diagFakeThermal serious \
    -diagAutoShoot 3 -diagAutoShootEvery 25000 "${probeargs[@]}"
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/offmain-$mode.jsonl"
  L=$(log_since "$OUT/offmain-$mode.jsonl" "$since")
  # A crash leaves an iOS crash report (the 16:06:32 crash did); a launch over a running app is not one.
  sleep 10
  crashes "$C" | grep -v '_resource-' > "$OUT/offmain-$mode-crashes-after.txt"
  newcrash=$(comm -13 "$OUT/offmain-$mode-crashes-before.txt" "$OUT/offmain-$mode-crashes-after.txt")
  saved=$(echo "$L" | grep -c '"event":"stack saved')
  waits=$(echo "$L" | grep -c 'waits [0-9]* s to cool down first')
  shown=$(echo "$L" | grep -c '"event":"message shown: Phone hot')
  cancelled=$(echo "$L" | grep -c 'cool-down wait cancelled')
  hops=$(echo "$L" | grep -c '\[OFF_MAIN_UI\] message from')
  probeok=$(echo "$L" | grep -c 'SELF-CHECK PROBE OK')
  selffail=$(echo "$L" | grep -c 'OFF_MAIN_UI\] SELF-CHECK FAIL')
  crashed=$(echo -n "$newcrash" | grep -c .)
  [[ -n $newcrash ]] && say "new crash report(s): ${newcrash//$'\n'/, }"
  echo "$L" | grep -o '"event":"[^"]*\(OFF_MAIN_UI\|cool down\|cool-down\|message shown: Phone hot\|stack saved\)[^"]*' \
    | sed 's/^"event":"/  /' | tee -a "$OUT/run.log"
  note="$mode: stack saved $saved, cool-down waits $waits, Phone hot shown $shown, wait cancelled $cancelled, hop lines $hops, probe OK $probeok, self-check FAIL $selffail, new crash reports $crashed"
  ok=1
  [[ $saved -ge 1 && $waits -ge 1 && $shown -ge 1 && $cancelled -ge 1 && $hops -ge 1 && $selffail -eq 0 && $crashed -eq 0 ]] || ok=0
  [[ $probe == 1 && $probeok -lt 1 ]] && ok=0
  if [[ $ok == 1 ]]; then result "offmainui-$mode" PASS "$note"; else result "offmainui-$mode" FAIL "$note (log $OUT/offmain-$mode.jsonl)"; fi
done
# The last launch carried test arguments (fake heat, Stack): open it once more without them.
cam offmain_plain 5
