#!/bin/zsh
# File: Tools/DeviceTests/photonames.sh
# Description: Photo names, sessions and albums (operator 2026-12-17) on the camera phone: one Single photo in test
#              mode with a session name given for this launch only (-diagPhotoSession). Checks the always-on log:
#              the photo got a TEST_justScope_ name with the session shown as ‹session›, the setup caption carries the
#              session and name, and the photo went into the "justScope Tests" album (or the log says why not, e.g.
#              no library access). The typed session name must never appear in the log. Saved settings untouched.
#              Then (defects found by the manual playbook, 2026-12-17): a Burst with "Record setup in photos" off for
#              that launch only (-recordSetupInPhotos <false/>) must still carry the mode in its name; and Review opened
#              on its "justScope album" source (-diagReviewModule YES -diagReviewSource) must find the photos in the
#              session and test albums, not only in an album called exactly "justScope".
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/photonames.sh"
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
# Created: 2026-12-17
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/loglonger): the always-on log's rotated parts come joined from lib.sh's pull

source "${0:A:h}/lib.sh"
require_unlocked

SESSION="Zq Marker 9F"
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam photonames_single 25 -diagAutoShoot 1 -diagCaptureMode Single -diagPhotoSession "$SESSION"
since_off=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam photonames_record_off 30 -diagAutoShoot 1 -diagCaptureMode Burst -diagPhotoSession "$SESSION" -recordSetupInPhotos "<false/>"
since_review=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam photonames_review_album 15 -diagReviewModule YES -diagReviewSource "justScope album"
# pull puts the rotated parts (app-log.2, app-log.1) in front of the live one, oldest first (lib.sh).
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/photonames-camera-app-log.jsonl"
logs=("$OUT/photonames-camera-app-log.jsonl")

python3 -I "$HERE/check-applog.py" $logs --since "$since" \
  --expect "photo name: TEST_justScope_" --expect "_‹session›_Single_" --expect "photos saved" \
  --forbid "$SESSION" --forbid "${SESSION// /-}" > "$OUT/photonames-check.txt"
rc=$?
# last_line <since> <until or ""> <prefix>: the last app-log line ("t" time, "ev" text) in that window with that prefix.
last_line() { python3 -I -c 'import json,sys
since, until, prefix = sys.argv[1:4]; last=""
for path in sys.argv[4:]:
    for line in open(path, encoding="utf-8"):
        try: x=json.loads(line)
        except ValueError: continue
        t=x.get("t","")
        if t >= since and (not until or t < until) and x.get("ev","").startswith(prefix): last=x["ev"]
print(last)' "$1" "$2" "$3" $logs; }
album=$(last_line "$since" "$since_off" "album: ")
off_name=$(last_line "$since_off" "$since_review" "photo name: ")
review=$(last_line "$since_review" "" "review: open justScope album")
problems=()
[[ $rc -eq 0 ]] || problems+=("check exit $rc ($(grep -c '^FAIL' "$OUT/photonames-check.txt") failed: $(grep '^FAIL' "$OUT/photonames-check.txt" | head -2 | tr '\n' ' '))")
[[ $album == *"tests album"* && $album == *"added"* ]] || problems+=("album: ${album:-no album line}")
[[ $off_name == *"_‹session›_Burst_"* ]] || problems+=("record off: ${off_name:-no photo name line} (want the mode Burst in it)")
# "review: open justScope album: N photo(s), …, from M justScope album(s)": at least one photo, found in an app album.
[[ $review =~ ': ([0-9]+) photo' && ${match[1]} -ge 1 && $review == *"justScope album(s)"* ]] || problems+=("review album: ${review:-no review open line}")
if (( ${#problems} == 0 )); then
  result photonames PASS "name, caption and tests album ($album); record off: ${off_name#photo name: }; $review"
else
  result photonames FAIL "${(j:; :)problems}"
fi
