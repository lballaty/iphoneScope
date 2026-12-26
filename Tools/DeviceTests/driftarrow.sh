#!/bin/zsh
# File: Tools/DeviceTests/driftarrow.sh
# Description: The drift arrow on the camera phone (DriftArrow.swift, DriftArrowView.swift), three short launches,
#              checked from the always-on log by check-driftarrow-logs.py:
#                fake  -diagFakeDrift "20,-10" (a steady drift up and right) with the switch on: the badge on screen
#                      heading 335°, the rules confirming it, reading lines, the badge among the overlays, no ERROR;
#                off   the same with the switch off (-driftArrow NO, a launch argument: nothing saved): logged, never on
#                      screen;
#                real  no fake, the phone lying still: the arrow hidden with a reason, never shown.
#              Camera phone only (DEVICE_CAMERA_ONLY=1 is fine); no photos taken; the switch is never saved (launch
#              arguments only) and run-all.sh's put-back covers driftArrow anyway. About 2 minutes.
#              Results: "driftarrow-fake|off|real PASS|FAIL …".
#              Usage: Tools/DeviceTests/driftarrow.sh   (also: run-all.sh --only driftarrow)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker)
# Created: 2026-12-26
source "${0:A:h}/lib.sh"
require_unlocked

phase() {
  local name=$1 wait=$2; shift 2
  local since
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  cam "driftarrow_$name" "$wait" "$@"
  if ! pull "$C" Documents/Diagnostics/log.jsonl "$OUT/driftarrow-$name.jsonl"; then
    result "driftarrow-$name" FAIL "log not copied"; return
  fi
  python3 -I "$HERE/check-driftarrow-logs.py" "$OUT/driftarrow-$name.jsonl" --since "$since" --phase "$name" > "$OUT/driftarrow-$name-check.txt"
  local rc=$? line
  line=$(head -1 "$OUT/driftarrow-$name-check.txt")
  if [[ $rc -eq 0 ]]; then result "driftarrow-$name" PASS "${line#*: }"
  else result "driftarrow-$name" FAIL "${line#*: } (details $OUT/driftarrow-$name-check.txt)"; fi
}

# The rules need about 13 s of steady readings; 30 s also covers two reading lines (every 10 s).
phase fake 30 -diagFakeDrift "20,-10" -driftArrow YES
phase off 20 -diagFakeDrift "20,-10" -driftArrow NO
phase real 30 -driftArrow YES
# Leave the app open as the user does (no test arguments).
cam driftarrow_plain 3
