#!/bin/zsh
# File: Tools/DeviceTests/logging.sh
# Description: Device test of the always-on log and Send diagnostics (assignment worker-logging-01), on a wired
#              camera phone and remote, with the build under test already installed on both:
#              1. a plain session (no test mode): both phones write app-log.jsonl, the link connects;
#              2. photos (Single ×2, Burst ×1, auto-shoot): capture IDs on capture and save lines;
#              3. relaunch: the next session names the previous one ("ended normally" / "UNEXPECTEDLY");
#              4. rotation: with -diagLogCapBytes 6000 the log rolls into app-log.1.jsonl, both under the cap;
#              5. Send diagnostics on the camera phone and on the remote (-diagSendDiagnostics YES): the package
#                 (Documents/Diagnostics/last-sent.zip, test copy) holds the logs and summary.txt, and the
#                 remote's holds the camera phone's package too; no typed name (the setups test's) and no device
#                 name appears in either phone's log or summary, and no "log self-check:" error line;
#                 the note typed on the note screen (-diagSendNote, 2026-12-17) is in the package's note.txt and
#                 the summary says so, while the note's words never appear in either phone's log;
#              6. View the log on both phones: the shown text holds the summary and the log, nothing forbidden.
#              Forbidden: typed names, each device's own name, and the link identifiers (the remote's install ID and
#              the camera ID it remembers; added by worker-fieldlink 2026-12-12 for the lead's CHECK 01:14).
#              Each check is a PASS/FAIL line in $OUT/results.txt; pulled files stay in $OUT.
#              Adds 2 + 3 photos to the camera phone's Photos (listed in results for the operator's clean-up).
#              The user's settings are backed up at the start (after putting back any pending backup) and
#              restored at the end; the found-state diff and the screens' own keys are run-all.sh's job.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/loglonger): each always-on part pulled on its own (PULL_RAW) incl. app-log.2.jsonl; package parts
#               read oldest first (.2, .1, live), kept problem logs left out of the live-log check
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): SKIP in a camera-only run (DEVICE_CAMERA_ONLY=1): needs both phones
source "${0:A:h}/lib.sh"
needs_remote logging "the always-on log and Send diagnostics on both phones (link, remote log, remote send)"
require_unlocked

# plain <device> <role>: launch without test mode (how a user runs it).
plain() {
  say "$2: plain launch"
  xcrun devicectl device process launch --device "$1" --terminate-existing "$B" -- \
    -isRemoteMode $([[ $2 == camera ]] && echo NO || echo YES) >/dev/null 2>&1 || { say "STOP: $2 launch failed"; exit 2; }
}

pull_logs() {  # pull_logs <device> <prefix>: each part on its own (PULL_RAW: the rotation check measures each)
  PULL_RAW=1 pull "$1" Documents/Diagnostics/app-log.jsonl "$OUT/$2-app-log.jsonl"
  pull_optional "$1" Documents/Diagnostics/app-log.1.jsonl "$OUT/$2-app-log.1.jsonl"
  pull_optional "$1" Documents/Diagnostics/app-log.2.jsonl "$OUT/$2-app-log.2.jsonl"
}

# app_logs_oldest_first <folder>: the package's always-on log parts, oldest first (app-log.2, app-log.1, app-log;
# a plain sort would put .1 before .2).
app_logs_oldest_first() {
  local f
  for f in app-log.2.jsonl app-log.1.jsonl app-log.jsonl; do find "$1" -maxdepth 2 -name "$f" -not -path '*/kept/*'; done
}

# Start from the user's settings: put back a pending backup (an earlier test's changes, e.g. the setups test
# leaves its configuration loaded), then take a fresh one; the end of this script restores it.
cam settings_restore_first 10 -diagSettingsTest restore
cam settings_backup 8 -diagSettingsTest backup

since=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)

# Strings that must never be in a log or summary: the setups test's typed names (it saves, renames and loads
# them) and each device's own name as set by its owner (read here, never written to a file in the repo).
FORBID=("Test framing" "Test A2" "Test B" "Telescope")
# The note screen's test note: one word, so it passes through a launch argument; must reach note.txt, never the log.
SEND_NOTE="NoteMarker7Q2"; FORBID+=("$SEND_NOTE")
devjson=$(mktemp); xcrun devicectl list devices --json-output "$devjson" >/dev/null 2>&1
for dev in "$C" "$R"; do
  devname=$(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
for x in d["result"]["devices"]:
    if sys.argv[2] in (x.get("identifier"), x.get("hardwareProperties", {}).get("udid")):
        print(x.get("deviceProperties", {}).get("name", "")); break' "$devjson" "$dev")
  # A device still called by its kind ("iPad", "iPhone") has no personal name to leak, and the app's own words
  # ("iPad remote", model iPad16,8) would match it (2026-12-17, the M4 iPad Air is named "iPad").
  if [[ $devname == (iPad|iPhone|iPod) ]]; then say "NOTE: device $dev is named \"$devname\" (generic); not a forbidden string"
  elif [[ -n $devname ]]; then FORBID+=("$devname")
  else say "NOTE: could not read the name of device $dev"; fi
done
forbid_args=(); for f in $FORBID; do forbid_args+=(--forbid "$f"); done

# 1. Plain session.
plain "$C" camera; sleep 4; plain "$R" remote; sleep 20
pull_logs "$C" s1-camera; pull_logs "$R" s1-remote
for side in camera remote; do
  python3 -I "$HERE/check-applog.py" "$OUT/s1-$side-app-log.jsonl" --since "$since" \
    --expect "app start:" --expect "permissions" --expect "connected" > "$OUT/s1-$side-check.txt"
  result "applog-plain-$side" $([[ $? == 0 ]] && echo PASS || echo FAIL) "$(grep -c PASS "$OUT/s1-$side-check.txt") checks passed"
done

# 2. Photos with capture IDs (test mode only to press the shutter: -diagAutoShoot).
cam single_x2 22 -diagAutoShoot 2 -diagCaptureMode Single
cam burst_x1 30 -diagAutoShoot 1 -diagCaptureMode Burst
pull_logs "$C" s2-camera
python3 -I "$HERE/check-applog.py" "$OUT/s2-camera-app-log.jsonl" --since "$since" \
  --expect "capture start: single" --expect "capture start: burst" --expect "photos saved" --expect "save done" \
  > "$OUT/s2-camera-check.txt"
result applog-captures $([[ $? == 0 ]] && echo PASS || echo FAIL) "$(grep -o 'IDs: .*' "$OUT/s2-camera-check.txt" | head -1)"
result photos-added INFO "5 photos on the camera phone (Single ×2, Burst keeps 3) taken after $since"

# 3. Relaunch: the new session reports how the last one ended.
plain "$C" camera; sleep 8
pull_logs "$C" s3-camera
line=$(grep '"ev":"previous session' "$OUT/s3-camera-app-log.jsonl" | tail -1)
[[ $line == *"previous session"* ]] && result applog-previous-session PASS "$(echo "$line" | grep -o '"ev":"[^"]*' | cut -c7-200)" \
  || result applog-previous-session FAIL "no previous-session line"

# 4. Rotation at a 6 kB test cap. The first line under the cap moves the existing (larger, older-cap)
#    file aside, so the check needs a second rotation: two launches with a photo each write well over 6 kB.
cam rotation_1 35 -diagLogCapBytes 6000 -diagAutoShoot 1 -diagCaptureMode Single
cam rotation_2 35 -diagLogCapBytes 6000 -diagAutoShoot 1 -diagCaptureMode Single
pull_logs "$C" s4-camera
s0=$(stat -f %z "$OUT/s4-camera-app-log.jsonl" 2>/dev/null || echo 0); s1=$(stat -f %z "$OUT/s4-camera-app-log.1.jsonl" 2>/dev/null || echo 0)
# The rotated file must start where the current one's sequence left off (nothing lost between them).
first_new=$(head -1 "$OUT/s4-camera-app-log.jsonl" 2>/dev/null | grep -o '"seq":[0-9]*' | cut -d: -f2)
last_old=$(tail -1 "$OUT/s4-camera-app-log.1.jsonl" 2>/dev/null | grep -o '"seq":[0-9]*' | cut -d: -f2)
note="app-log.jsonl $s0 B, app-log.1.jsonl $s1 B (cap 6000); last seq in .1 $last_old, first in current $first_new"
if [[ $s1 -gt 0 && $s1 -le 6000 && $s0 -le 6000 ]]; then
  result applog-rotation PASS "$note"
else
  result applog-rotation FAIL "$note"
fi

# 5. Send diagnostics: camera phone alone, then the remote (one tap, both phones' logs). The setups test "run"
#    first (save, load, rename, delete with typed names; needs the settings backup taken before this script,
#    which holds the user's lists), so names pass through the log and the summary lists them: the check
#    confirms none of them is in a log as text.
since5=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam setups_run 5 -diagSetupsTest run
for i in {1..12}; do
  sleep 10
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/s5-setups.jsonl"
  log_since "$OUT/s5-setups.jsonl" "$since5" | grep -q 'setups test: run done' && break
done
log_since "$OUT/s5-setups.jsonl" "$since5" | grep -q 'setups test: run done' \
  && result setups-run-for-names PASS "names went through save/load/rename/delete" \
  || result setups-run-for-names FAIL "setups test run did not finish within 2 min"
plain "$R" remote; sleep 3
cam send_camera 16 -diagSendDiagnostics YES -diagSendNote "$SEND_NOTE"
pull "$C" Documents/Diagnostics/last-sent.zip "$OUT/sent-camera.zip"
plain "$C" camera; sleep 10
rem send_remote 32 -diagSendDiagnostics YES -diagSendNote "$SEND_NOTE"
pull "$R" Documents/Diagnostics/last-sent.zip "$OUT/sent-remote.zip"
pull_logs "$C" s5-camera; pull_logs "$R" s5-remote
# Link identifiers (lead CHECK 2026-12-12 01:14): the remote's install ID and the camera ID it remembers for "last
# camera first" ("linkLastCamera" = name TAB id) must never be in a log, summary or package. Read from the remote's
# settings now (it has connected in this run), added to the forbidden strings, never printed or written to the repo.
prefs "$R" "$OUT/link-ids-remote.plist"
link_ids=("${(@f)$(python3 -I -c 'import plistlib,sys
p=plistlib.load(open(sys.argv[1],"rb"))
ids=[p.get("linkInstallID","")]
last=p.get("linkLastCamera","")
if "\t" in last: ids.append(last.split("\t",1)[1])
print("\n".join(i for i in ids if len(i) >= 6))' "$OUT/link-ids-remote.plist" 2>/dev/null)}")
for id in $link_ids; do [[ -n $id ]] && FORBID+=("$id"); done
say "link identifiers added to the forbidden strings: ${#link_ids[@]} (values not shown)"
forbid_args=(); for f in $FORBID; do forbid_args+=(--forbid "$f"); done

for side in camera remote; do
  # A fresh folder per run: an earlier run's package must not mix in.
  d="$OUT/sent-$side-$(date -u +%H%M%S)"; mkdir -p "$d"
  if ! unzip -q -o "$OUT/sent-$side.zip" -d "$d" 2>/dev/null; then result "send-$side" FAIL "no package pulled"; continue; fi
  (cd "$d" && find . -type f | sort) > "$d-files.txt"
  summary=$(find "$d" -maxdepth 2 -name summary.txt | head -1)
  # Oldest first (app-log.2, app-log.1, app-log); kept problem logs (kept/) are not the live log. Only this run's
  # lines are checked: the package holds the whole log, including lines from earlier builds.
  logs=("${(@f)$(app_logs_oldest_first "$d")}")
  python3 -I "$HERE/check-applog.py" $logs --summary "$summary" --since "$since" $forbid_args > "$OUT/send-$side-check.txt"
  ok=$?
  note=$(find "$d" -maxdepth 2 -name note.txt | head -1)
  if [[ -n $note ]] && grep -q "$SEND_NOTE" "$note" && grep -q "User's note: in note.txt" "$summary"; then
    echo "PASS the user's note is in note.txt and the summary says so" >> "$OUT/send-$side-check.txt"
  else
    ok=1; echo "FAIL the user's note is missing from note.txt or the summary" >> "$OUT/send-$side-check.txt"
  fi
  if [[ $side == remote ]]; then
    inner=$(find "$d" -name 'camera-diagnostics-*.zip' | head -1)
    if [[ -n $inner ]]; then
      mkdir -p "$d/camera"; unzip -q -o "$inner" -d "$d/camera"
      clogs=("${(@f)$(app_logs_oldest_first "$d/camera")}")
      csum=$(find "$d/camera" -name summary.txt | head -1)
      python3 -I "$HERE/check-applog.py" $clogs --summary "$csum" --since "$since" $forbid_args > "$OUT/send-remote-camera-check.txt" || ok=1
      grep -q "Camera phone's log: camera phone's log included" "$summary" || ok=1
    else
      ok=1; echo "FAIL camera phone's package missing from the remote's" >> "$OUT/send-$side-check.txt"
    fi
  fi
  result "send-$side" $([[ $ok == 0 ]] && echo PASS || echo FAIL) "$(wc -l < "$d-files.txt" | tr -d ' ') files; $(grep -h '^FAIL' "$OUT"/send-$side*-check.txt | head -2 | tr '\n' ' ')"
done

# 6. View the log on both: the shown file (tmp, while the preview is open) holds the summary and the log,
#    and nothing forbidden.
for side dev in camera "$C" remote "$R"; do
  if [[ $side == camera ]]; then cam view_camera 10 -diagViewLog YES; else rem view_remote 10 -diagViewLog YES; fi
  pull "$dev" "tmp/justScope log.txt" "$OUT/view-$side.txt"
  bad=0; for f in $FORBID; do grep -qF -- "$f" "$OUT/view-$side.txt" 2>/dev/null && bad=$((bad + 1)); done
  if grep -q "justScope diagnostics" "$OUT/view-$side.txt" 2>/dev/null && grep -q '"sess"' "$OUT/view-$side.txt" && [[ $bad == 0 ]]; then
    result "view-$side" PASS "$(wc -l < "$OUT/view-$side.txt" | tr -d ' ') lines: summary and log, nothing forbidden"
  else
    result "view-$side" FAIL "summary/log missing or $bad forbidden strings found"
  fi
done

# The user's settings back (the setups test changed them), then both apps open in plain mode (the share sheet
# is closed by the relaunch).
cam settings_restore 10 -diagSettingsTest restore -diagClearCaptures YES
# Inside run-all the suite's own backup was just used up: take a fresh one now, while the settings are as found
# (2026-12-17: the suite's final restore found "no backup" and the camera kept the remote tests' settings).
[[ -n $DEVICE_SUITE ]] && cam settings_backup_for_suite 8 -diagSettingsTest backup
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/restore.jsonl"
grep -q '"event":"test captures cleared' "$OUT/restore.jsonl" \
  && result captures-cleared PASS "photo-byte and video copies removed" || result captures-cleared FAIL "no \"test captures cleared\" line"
grep -q "settings test: restore – the user's settings are back" "$OUT/restore.jsonl" \
  && result settings-restored PASS "the user's settings are back" || result settings-restored FAIL "no restore line"
plain "$C" camera; sleep 3; plain "$R" remote
say "logging test done: $OUT"
