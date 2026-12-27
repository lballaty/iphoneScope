#!/bin/zsh
# File: Tools/DeviceTests/nightsetups.sh
# Description: Ready-made night configurations (build 5) on the camera phone: launched with -diagNightSetupsOffer YES,
#              the camera offers "Moon", "Planets", "Stars" and "Night scene" again for this launch. Checks the log:
#              each of the four is either added (with a SELF-CHECK PASS read-back) or not added because a
#              configuration of that name already exists; no SELF-CHECK FAIL. Build 12 adds "Meteors" and
#              "Aurora" (six names). A plain relaunch must not offer them
#              again. Expects the settings backup to have been taken (run-all.sh does it): its restore puts the
#              user's setups back exactly.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
# Created: 2026-12-11
source "${0:A:h}/lib.sh"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
require_unlocked
cam night_setups_offer 12 -diagNightSetupsOffer YES
MID=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam night_setups_plain 12
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/nightsetups-camera.jsonl"
L=$(log_since "$OUT/nightsetups-camera.jsonl" "$START")
L2=$(log_since "$OUT/nightsetups-camera.jsonl" "$MID")
judged=0
# Build 12: Meteors and Aurora are offered by the same launch (their own once-flag).
for n in Moon Planets Stars "Night scene" Meteors Aurora; do
  a=$(echo "$L" | grep -c "ready-made \\[$n\\] added\|ready-made \\[$n\\] not added")
  [[ $a -ge 1 ]] && judged=$((judged + 1))
done
added=$(echo "$L" | grep -c 'ready-made \[[^]]*\] added (offered once)')
passed=$(echo "$L" | grep -c 'night setups SELF-CHECK PASS')
failed=$(echo "$L" | grep -c 'night setups SELF-CHECK FAIL')
again=$(echo "$L2" | grep -c 'ready-made \[\(Moon\|Planets\|Stars\|Night scene\|Meteors\|Aurora\)\]')
# A plain test launch never offers them (device slot 2026-12-12: a test launch added them to the user's setups).
skipped=$(echo "$L2" | grep -c 'ready-made night configurations not offered (test-mode launch')
echo "$L" | grep -o '"event":"\(setups: ready-made\|night setups\)[^"]*' | sed 's/^"event":"/  /' | tee -a "$OUT/run.log"
# (No " FAIL" in the note: run-all.sh's verdict looks for it; "read back PASS 4, FAIL 0" turned a passing run into
#  RESULT FAIL on 2026-12-12 02:33.)
note="6 names judged: $judged, added $added, read back the same $passed, read back different $failed, offered again on a plain launch $again, test launch said not offered $skipped"
if [[ $judged -eq 6 && $passed -eq $added && $failed -eq 0 && $again -eq 0 && $skipped -ge 1 ]]; then
  result nightsetups PASS "$note"
else
  result nightsetups FAIL "$note (log $OUT/nightsetups-camera.jsonl)"
fi
