#!/bin/zsh
# File: Tools/DeviceTests/morecard.sh
# Description: The More… card's size on both devices (operator 2026-12-25, iPad Pro 12.9: the colour settings under
#              More… were "compressed into a tiny window that scrolls"). Opens the card at launch (-diagShowMoreCard YES)
#              on the Colour, Shoot and Focus tabs, on the camera phone and then on the remote, and checks the app's own
#              lines with check-morecard-logs.py: one "More… card layout …" line per tab and device, no "layout
#              self-check FAILED: More… card" line (content that fits but is cut), and no scrolling at all on an iPad or
#              Mac. Also runs check-layout-logs.py on the same logs (the picture with the card open). Launch arguments
#              last for that launch only. Run-all part "morecard" (in the default list).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
# Created: 2026-12-25
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: the camera half alone, morecard-remote SKIP
source "${0:A:h}/lib.sh"
require_unlocked

TABS=(Colour Shoot Focus)
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)

rem remote_plain 3
for t in $TABS; do
  cam "morecard_camera_$t" 7 -panelTab "$t" -colourView Picture -diagShowMoreCard YES
done
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/morecard-camera.jsonl"

if ! camera_only; then
  cam morecard_camera_for_remote 8
  for t in $TABS; do
    rem "morecard_remote_$t" 9 -panelTab "$t" -colourView Picture -diagShowMoreCard YES
  done
  pull "$R" Documents/Diagnostics/log.jsonl "$OUT/morecard-remote.jsonl"
fi

check() { # name log want
  if python3 -I "$HERE/check-morecard-logs.py" --since "$since" --want "$3:${(j:,:)TABS}" "$2" > "$OUT/$1-check.txt" &&
     python3 -I "$HERE/check-layout-logs.py" "$2" --since "$since" > "$OUT/$1-layout.txt"; then
    result "$1" PASS "$(head -1 "$OUT/$1-check.txt"); $(head -1 "$OUT/$1-layout.txt")"
  else
    result "$1" FAIL "$(grep -m1 '^FAIL' "$OUT/$1-check.txt" "$OUT/$1-layout.txt" | cut -c1-220) (details $OUT/$1-check.txt, $OUT/$1-layout.txt)"
  fi
}
if [[ -f "$OUT/morecard-camera.jsonl" ]]; then check morecard-camera "$OUT/morecard-camera.jsonl" "camera phone"
else result morecard-camera FAIL "camera log not copied"; fi
if camera_only; then remote_half_skip morecard-remote "the More… card on the remote"
elif [[ -f "$OUT/morecard-remote.jsonl" ]]; then check morecard-remote "$OUT/morecard-remote.jsonl" remote
else result morecard-remote FAIL "remote log not copied"; fi

cam camera_plain 5
rem remote_plain 5
