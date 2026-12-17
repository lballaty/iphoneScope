#!/bin/zsh
# File: Tools/DeviceTests/photonames.sh
# Description: Photo names, sessions and albums (operator 2026-12-17) on the camera phone: one Single photo in test
#              mode with a session name given for this launch only (-diagPhotoSession). Checks the always-on log:
#              the photo got a TEST_justScope_ name with the session shown as ‹session›, the setup caption carries the
#              session and name, and the photo went into the "justScope Tests" album (or the log says why not, e.g.
#              no library access). The typed session name must never appear in the log. Saved settings untouched.
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/photonames.sh"
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
# Created: 2026-12-17

source "${0:A:h}/lib.sh"
require_unlocked

SESSION="Zq Marker 9F"
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam photonames_single 25 -diagAutoShoot 1 -diagCaptureMode Single -diagPhotoSession "$SESSION"
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/photonames-camera-app-log.jsonl"
pull_optional "$C" Documents/Diagnostics/app-log.1.jsonl "$OUT/photonames-camera-app-log.1.jsonl"
logs=("$OUT/photonames-camera-app-log.jsonl")
[[ -f "$OUT/photonames-camera-app-log.1.jsonl" ]] && logs=("$OUT/photonames-camera-app-log.1.jsonl" $logs)

python3 -I "$HERE/check-applog.py" $logs --since "$since" \
  --expect "photo name: TEST_justScope_" --expect "_‹session›_Single_" --expect "photos saved" \
  --forbid "$SESSION" --forbid "${SESSION// /-}" > "$OUT/photonames-check.txt"
rc=$?
# The last "album: …" line since the start (app-log lines: "t" time, "ev" text).
album=$(python3 -I -c 'import json,sys
since=sys.argv[1]; last=""
for path in sys.argv[2:]:
    for line in open(path, encoding="utf-8"):
        try: x=json.loads(line)
        except ValueError: continue
        if x.get("t","") >= since and x.get("ev","").startswith("album: "): last=x["ev"]
print(last)' "$since" $logs)
if [[ $rc -eq 0 && $album == *"tests album"* && $album == *"added"* ]]; then
  result photonames PASS "name, caption and tests album ($album)"
else
  result photonames FAIL "check exit $rc ($(grep -c '^FAIL' "$OUT/photonames-check.txt") failed: $(grep '^FAIL' "$OUT/photonames-check.txt" | head -2 | tr '\n' ' ')); album: ${album:-no album line}"
fi
