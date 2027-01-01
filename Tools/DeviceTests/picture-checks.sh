#!/bin/zsh
# File: Tools/DeviceTests/picture-checks.sh
# Description: Device test of the live-picture checks (CameraPictureChecks.swift), on a wired camera phone and
#              remote with the build under test installed. The oracle is the always-on log (app-log.jsonl) on
#              both phones:
#              1. dark  (-diagPictureCheck dark: shortest shutter, lowest ISO): camera "picture very dark … likely
#                 cause: manual …" and "exposure far below the meter: manual …", ONE note with the meter's text
#                 ("Manual exposure is N stops darker than the meter"), shown on the remote, shrinking to an icon;
#              2. long  (-diagPictureCheck long: 1/2 s): "long shutter 1/2 s", "live picture slow: … fps", the
#                 "Long shutter (1/2 s)" warning on the camera and the note shown on the remote;
#              3. nudge (-diagNudgeLens YES): "focus: lens moved while locked";
#              4. no "log self-check:" line in either log, and no "overlay ERROR" line (worker-loupe's overlay
#                 self-check: nothing over the photo, operator rule 2026-12-11 23:34); on the camera phone (an
#                 iPhone) each note shrinks to an icon after its full text.
#              The user's settings are backed up first (after putting back a pending backup) and restored at the end.
#              Takes no photos.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): SKIP in a camera-only run (DEVICE_CAMERA_ONLY=1): the notes are checked
#               on the remote too
source "${0:A:h}/lib.sh"
needs_remote picture-checks "the live-picture checks (each note is checked as shown on the remote)"
require_unlocked

plain() {
  xcrun devicectl device process launch --device "$1" --terminate-existing "$B" -- \
    -isRemoteMode $([[ $2 == camera ]] && echo NO || echo YES) >/dev/null 2>&1 || { say "STOP: $2 launch failed"; exit 2; }
}

# ev_since <file> <UTC ISO>: the always-on log's events since a time.
ev_since() { python3 -I -c 'import json,sys
for l in open(sys.argv[1], encoding="utf-8"):
    try: j = json.loads(l)
    except ValueError: continue
    if j.get("t", "") >= sys.argv[2]: print(j.get("lvl", ""), j.get("ev", ""))' "$1" "$2" 2>/dev/null; }

expect() {  # expect <name> <file> <since> <regex> <note>
  if ev_since "$2" "$3" | grep -qE -- "$4"; then result "$1" PASS "$5"; else result "$1" FAIL "no line matching: $4"; fi
}

test_start=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
cam settings_restore_first 10 -diagSettingsTest restore
cam settings_backup 8 -diagSettingsTest backup
plain "$R" remote; sleep 3

for check in dark long; do
  since=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  cam "picture_check_$check" 22 -diagPictureCheck $check
  pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/pc-$check-camera.jsonl"
  pull "$R" Documents/Diagnostics/app-log.jsonl "$OUT/pc-$check-remote.jsonl"
  if [[ $check == dark ]]; then
    expect pc-dark-log "$OUT/pc-dark-camera.jsonl" "$since" '^warning picture very dark: .*likely cause: manual' "camera logged it with its cause"
    # One note for a dark picture (2026-12-12): here the meter check (worker-steady's low-light warning) explains it,
    # so its text wins over "Picture very dark – manual …".
    expect pc-lowlight-log "$OUT/pc-dark-camera.jsonl" "$since" 'exposure far below the meter: manual' "meter check logged it"
    expect pc-dark-note "$OUT/pc-dark-camera.jsonl" "$since" 'warning amber: Manual exposure is [0-9]+ stops darker than the meter' "one note, the meter's text, on the camera phone"
    if ev_since "$OUT/pc-dark-camera.jsonl" "$since" | grep -q 'warning amber: Picture very dark'; then
      result pc-one-note FAIL "a second dark note was set (must be one note)"
    else
      result pc-one-note PASS "no second dark note"
    fi
    expect pc-dark-remote "$OUT/pc-dark-remote.jsonl" "$since" 'warning shown in full .*: dark' "note shown on the remote"
    expect pc-dark-icon "$OUT/pc-dark-camera.jsonl" "$since" 'warning shrunk to an icon: dark' "note shrinks to an icon on the phone"
  else
    expect pc-long-log "$OUT/pc-long-camera.jsonl" "$since" 'long shutter 1/2 s: live picture updates slowly' "long shutter logged"
    expect pc-long-fps "$OUT/pc-long-camera.jsonl" "$since" '^warning live picture slow: [0-9.]+ fps' "low frame rate logged with its reason"
    expect pc-long-note "$OUT/pc-long-camera.jsonl" "$since" 'warning amber: Long shutter \(1/2 s\)' "note set on the camera phone"
    expect pc-long-remote "$OUT/pc-long-remote.jsonl" "$since" 'warning shown in full .*: slowView' "note shown on the remote"
    expect pc-long-icon "$OUT/pc-long-camera.jsonl" "$since" 'warning shrunk to an icon: slowView' "note shrinks to an icon on the phone"
  fi
done

since=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
cam lens_nudge 14 -diagNudgeLens YES
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/pc-nudge-camera.jsonl"
expect pc-lens-moved "$OUT/pc-nudge-camera.jsonl" "$since" '^warning focus: lens moved while locked' "lens move while locked logged"

for side in camera remote; do
  # Only this run's lines (the pulled logs hold earlier sessions too).
  bad=$(cat "$OUT"/pc-*-$side.jsonl 2>/dev/null | python3 -I -c 'import json,sys
for l in sys.stdin:
    try: j = json.loads(l)
    except ValueError: continue
    e = j.get("ev", "")
    if j.get("t", "") >= sys.argv[1] and (e.startswith("log self-check:") or e.startswith("overlay ERROR")): print(e[:120])' "$test_start" | sort -u | head -3)
  if [[ -n $bad ]]; then result "pc-self-checks-$side" FAIL "$bad"; else result "pc-self-checks-$side" PASS "no self-check or overlay ERROR line"; fi
done

cam settings_restore 10 -diagSettingsTest restore
# Inside run-all the suite's own backup was just used up: take a fresh one now, while the settings are as found
# (2026-12-17: the suite's final restore found "no backup" and the camera kept the remote tests' settings).
[[ -n $DEVICE_SUITE ]] && cam settings_backup_for_suite 8 -diagSettingsTest backup
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/pc-restore.jsonl"
grep -q "settings test: restore – the user's settings are back" "$OUT/pc-restore.jsonl" \
  && result pc-settings-restored PASS "the user's settings are back" || result pc-settings-restored FAIL "no restore line"
plain "$C" camera; sleep 3; plain "$R" remote
say "picture checks done: $OUT"
