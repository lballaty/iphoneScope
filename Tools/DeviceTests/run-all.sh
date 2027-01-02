#!/bin/zsh
# File: Tools/DeviceTests/run-all.sh
# Description: The whole device regression suite on the wired camera phone and remote, in order:
#              found state (preferences of both devices, crash-report lists), build and install,
#              settings backup, capture regression, settings persistence, the all-controls test both
#              ways, the movable loupe, the fast shutter both ways (adds ~46 photos and 2 timelapses to
#              Photos: listed for clean-up), the layout matrix (layoutmatrix.sh), the user-simulation UI tests (unless
#              --no-ui), restore (checked), the
#              found-state diff, the crash-report check, the build to hand back, and a PASS/FAIL summary.
#              Usage: Tools/DeviceTests/run-all.sh [--no-ui] [--only "controls loupe … script:/path/extra.sh"] [--delete-test-photos]
#                     Tools/DeviceTests/run-all.sh --framing-simulator <iPad simulator ID>
#              Settings: Tools/DeviceTests/config.local.sh (see config.example.sh).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): found-state notes keys the final
#               plain launch rewrites (remote linkLastCamera) instead of counting them
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): part
#               "morecard" (the More… card's size on both devices) in the default list
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, layout-matrix):
#               layoutmatrix (layoutmatrix.sh: every reachable screen, card, sheet and menu checked for overlap, off-screen
#               controls and squeezed scroll boxes, camera and remote, English and Czech) in the default run
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               found-state notes the one-time ready-made migration of setupLibrary (ids added, nothing else changed)
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
#               parts crashlog (white-balance self-check on the real camera, deliberate exception named by the next
#               launch), reviewselect (Review long-press select, filter, delete two test photos) and holdsthemes in the
#               default run; DEVICE_CAMERA_ONLY=1 runs the camera phone's parts only (found state, restore and crash
#               reports for the camera; the remote is not touched); the crash-log test's deliberate crash report is not
#               counted as a new crash
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               device evidence): --no-ui drops only the part "ui" (it cut "ui" out of script paths: "build9" became
#               "bld9"); a script: part that cannot be read gives a FAIL result line
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
#               part driftarrow (driftarrow.sh) in the default run and in camera-only runs
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build10-verify): the camera's restore is confirmed ("the user's settings are back"), copied again after 15 s
#               and launched once more if not (a slow first launch left the backup and a run's key on the phone)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
#               part mounting (mounting.sh) in the default run and in camera-only runs
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 10 regression fixes): after every part, mounting_left_on (lib.sh) FAILs a part that left mounting mode on
#               and ends it, so it cannot block the later camera tests
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/onesession): fewer XCTest sessions per device (ONE-SESSION.md): the UI tests built once; an automation
#               warm-up on each device before the run's build is installed (waits up to 15 min for the passcode, with a
#               message, notification, sound and /tmp/iphonescope-device-attention.txt); --dry-run prints the planned
#               xcodebuild runs per device and touches no device
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a6f9e1a7a0e84436a, J3/J14): part "slowshutter" (slowshutter.sh; not in the default list)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               merge exposures): optional part mergeexposures (--only mergeexposures; not in the default run)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a816bb968860087ff, E3/E14): optional part focusbracket (focusbracket.sh; not in the default run)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a81a86168092629cb, J16/J17): part "macro" (macro.sh; not in the default list)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a5c95f3297497ca6c, J18): part "livelong" (livelong.sh; not in the default list)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a13a9803975018289, E29): part "suggestions" (suggestions.sh; not in the default list)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 cpu report): result "resource-reports" (iOS CPU, wake-up and disk-write reports, with where the CPU
#               went and the heaviest app frames) apart from "crash-reports", which now counts crashes only
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-afcdf55e167454309, hot-phone crash): part "offmainui" (offmainui.sh), in the default and
#               camera-only runs
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a206325089ad82cf3): part "phonehold" (phonehold.sh: photos in Scope and No scope at each
#               fake hold; Design/Phone-Hold.md) in the default run and in camera-only runs
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): the found state checked unchanged before the restore (found-state-file FAIL and the start
#               copy used when a part wrote it); backup markers (includes…) are not settings in the diff; BLOCKED-HEAT
#               parts named in the summary, "RESULT BLOCKED-HEAT" (exit 4) when no code FAIL, never PASS
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a08f7c27d5a372940): part "focuswarning" (focuswarning.sh; not in the default list);
#               (photo-save deadlock): part "savelock" (savelock.sh: Bursts saved while the mode switches from the main
#               thread; every photo saved, no main-thread stall over 2 s) in the default and camera-only runs
if [[ ${1:-} == --framing-simulator ]]; then
  exec zsh "${0:A:h}/ui-tests.sh" "$@"
fi

# --dry-run (ONE-SESSION.md): prints the planned xcodebuild runs per device and how many automation sessions each device
# starts; touches no device and takes no device lock. Decided before lib.sh is sourced (lib.sh takes the locks).
if (( ${@[(Ie)--dry-run]} )); then
  export ONESESSION_DRY_RUN=1 JS_NO_DEVICE_LOCKS=1
  export OUT=${OUT:-$(mktemp -d /tmp/justscope-dry-run.XXXXXX)}
fi
source "${0:A:h}/lib.sh"
# Unattended runs (2026-12-17): the Mac must not sleep mid-run. caffeinate ends by itself when this script does.
if [[ $ONESESSION_DRY_RUN != 1 ]]; then
  caffeinate -i -w $$ &
  say "Mac kept awake for this run (caffeinate pid $!)"
fi
UI=1; ONLY="regression settings controls focushelper loupe peaking shutter overlays morecard lucky dark nightsetups longstack trails driftarrow mounting phonehold offmainui savelock layoutmatrix crashlog linkstop reviewselect holdsthemes ui"; DELETE_PHOTOS=0
# DEVICE_CAMERA_ONLY=1: the remote is out of reach. Only the parts that need just the camera phone run by default; the
# remote's found state, install, put-back and crash reports are skipped. A partial run: a candidate still needs the full run.
CAMERA_ONLY=${DEVICE_CAMERA_ONLY:-0}
[[ $CAMERA_ONLY == 1 ]] && ONLY="peaking crashlog reviewselect holdsthemes driftarrow mounting phonehold offmainui savelock layoutmatrix ui"
while [[ $# -gt 0 ]]; do
  case $1 in
    --no-ui) UI=0 ;;
    --only) ONLY=$2; shift ;;
    # Opt-in: delete the Photos items test mode recorded (needs a tap on the camera phone to confirm).
    --delete-test-photos) DELETE_PHOTOS=1 ;;
    --dry-run) ;;   # handled above, before lib.sh
    *) echo "unknown option $1"; exit 2 ;;
  esac
  shift
done
# --no-ui drops the part named "ui" only. It once removed every "ui" in the list, so a script path in a "release-build9"
# folder became "release-bld9" and the part was skipped (device-evidence run 2026-12-26 08:30).
[[ $UI -eq 0 ]] && ONLY=${(j: :)${${(s: :)ONLY}:#ui}}
say "run-all: $ONLY; results in $OUT"
if [[ $ONESESSION_DRY_RUN == 1 ]]; then
  onesession_plan "$ONLY" "$CAMERA_ONLY"
  say "dry run: nothing was started on any device; plan in $OUT/dry-run-plan.txt"
  exit 0
fi
require_unlocked

# Found state, before anything is installed or launched.
prefs "$C" "$OUT/found-camera.plist" || { say "STOP: could not read the camera settings before installation"; exit 1; }
if [[ $CAMERA_ONLY == 1 ]]; then
  say "camera-only run (DEVICE_CAMERA_ONLY=1): the remote is not touched"
  cp "$OUT/found-camera.plist" "$OUT/found-remote.plist"   # placeholder: the remote's comparison below is then empty
else
  prefs "$R" "$OUT/found-remote.plist" || { say "STOP: could not read the remote settings before installation"; exit 1; }
fi
if [[ -n ${JUSTSCOPE_TEST_CAMERA_BASELINE:-} ]]; then
  # A previous run may have left a setting changed even after its restore.
  if plutil -extract diagSettingsBackup xml1 -o - "$OUT/found-camera.plist" >/dev/null 2>&1; then
    say "STOP: the camera already holds a settings backup"
    exit 1
  fi
  plutil -lint "$JUSTSCOPE_TEST_CAMERA_BASELINE" >/dev/null || exit 1
  cp "$OUT/found-camera.plist" "$OUT/before-baseline-override.plist" || exit 1
  cp "$JUSTSCOPE_TEST_CAMERA_BASELINE" "$OUT/found-camera.plist" || exit 1
  plutil -p "$OUT/found-camera.plist" > "$OUT/found-camera.plist.txt"
fi
# The found state is this run's alone: a copy taken now and a checksum checked before the restore (build 13 gate
# 2027-01-01: focusbracket.sh wrote its own found state into $OUT/found-camera.plist mid-run, with the suite's settings
# backup in it, and the final put-back and diff used that).
cp "$OUT/found-camera.plist" "$OUT/found-camera.start.plist" && chmod a-w "$OUT/found-camera.start.plist"
FOUND_SUM=$(shasum -a 256 < "$OUT/found-camera.plist")
crashes "$C" > "$OUT/crashes-camera-before.txt"; [[ $CAMERA_ONLY == 1 ]] && : > "$OUT/crashes-remote-before.txt" || crashes "$R" > "$OUT/crashes-remote-before.txt"
if grep -q diagSettingsBackup "$OUT/found-camera.plist.txt"; then
  say "NOTE: the camera phone already holds a settings backup from an earlier test: that backup is the user's"
  say "      settings and is what the restore below puts back (diff checked against it)"
fi

# Build under test: always from this checkout (incremental), so an app left in DERIVED_DATA by
# another branch is never tested by mistake.
say "build (Release) at $(git -C "$HERE/../.." log --oneline -1)"
xcodebuild -project "$HERE/../../DigiScope.xcodeproj" -scheme DigiScope -configuration Release \
  -destination generic/platform=iOS -derivedDataPath "$DERIVED_DATA" build > "$OUT/build.txt" 2>&1 || { say "STOP: build failed"; exit 1; }
# One XCTest session per device where possible (ONE-SESSION.md): the UI tests are built once here (build-for-testing; the
# parts then skip their own build), and each device's automation is turned on first with a tiny test. If iOS asks for the
# passcode ("Enter iPad Passcode for XCTest"), the operator is told loudly (terminal, notification, sound and
# /tmp/iphonescope-device-attention.txt) and the run waits up to 15 min instead of every part timing out after 60 s.
# Before the run's own build is installed, so the found state and the settings backup below are as before.
if onesession_uses_ui "$ONLY"; then
  UIDD="$DERIVED_DATA-uitests"
  say "build UI tests once for this run"
  ui_build "$OUT/ui-build.txt" || { say "STOP: UI test build failed ($OUT/ui-build.txt)"; exit 1; }
  export JUSTSCOPE_UI_BUILT="$(git -C "$HERE/../.." rev-parse --short HEAD) $(date -u +%H:%M:%S)"
  warm_ok=1
  automation_warmup "$C" camera || { warm_ok=0; say "camera phone: UI automation is not on; its UI test parts will say so"; }
  if [[ $CAMERA_ONLY != 1 ]]; then
    automation_warmup "$R" remote || { warm_ok=0; say "remote: UI automation is not on; its UI test parts will say so"; }
  fi
  # Nobody came in the full wait: the parts still alert and try, but wait 3 min each, not 15 (each part is its own process).
  (( warm_ok )) || export AUTOMATION_WAIT_MINUTES=${AUTOMATION_WAIT_MINUTES_AFTER_FAIL:-3}
fi
install_app "$C" "$APP" camera
[[ $CAMERA_ONLY == 1 ]] || install_app "$R" "$APP" remote
backup_since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam settings_backup 8 -diagSettingsTest backup -diagSettingsFoundState "$(base64 < "$OUT/found-camera.plist")"
backup_confirmed() {
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/settings-backup.jsonl" &&
    log_since "$OUT/settings-backup.jsonl" "$backup_since" | grep -qE 'settings test: (backed up the user|backup already there, kept)'
}
# The first launch after installing a new build can take longer (build 9 iPhone 12 run 2026-12-26 00:17: its log stopped
# at 0.6 s when copied after 8 s; the next run confirmed it): copied again after 15 s before stopping.
if ! backup_confirmed && { say "settings backup not confirmed yet; checking again in 15 s"; sleep 15; ! backup_confirmed; }; then
  say "STOP: the camera did not confirm its settings backup"
  exit 1
fi
# Parts that back up and restore on their own (logging, picture-checks, fastframes) take a fresh backup after
# their restore when this is set, so the final restore below still has one.
export DEVICE_SUITE=1

for t in ${=ONLY}; do
  case $t in
    regression) zsh "$HERE/regression.sh" ;;
    settings) zsh "$HERE/settings.sh" ;;
    controls) zsh "$HERE/controls.sh" ;;
    focushelper) zsh "$HERE/focushelper.sh" ;;
    loupe) zsh "$HERE/loupe.sh" ;;
    peaking) zsh "$HERE/peaking.sh" || result peaking FAIL "check exited before completion ($?)" ;;
    shutter) zsh "$HERE/shutter.sh" ;;
    afhang) zsh "$HERE/af-hang.sh" ;;
    assistant) zsh "$HERE/assistant.sh" ;;
    connector) zsh "$HERE/connector.sh" ;;
    overlays) zsh "$HERE/overlays.sh" ;;
    morecard) zsh "$HERE/morecard.sh" || result morecard FAIL "check exited before completion ($?)" ;;
    screens) zsh "$HERE/screenshots.sh" ;;
    lucky) zsh "$HERE/lucky.sh" ;;
    dark) zsh "$HERE/dark.sh" ;;
    nightsetups) zsh "$HERE/nightsetups.sh" ;;
    longstack) zsh "$HERE/longstack.sh" ;;
    # Slow shutter with a smooth live view and ISO Auto (camera phone only; J3/J14). Not in the default list yet.
    slowshutter) zsh "$HERE/slowshutter.sh" || result slowshutter FAIL "check exited before completion ($?)" ;;
    # Watch a long exposure build up (camera phone only; J18). Not in the default list yet.
    livelong) zsh "$HERE/livelong.sh" || result livelong FAIL "check exited before completion ($?)" ;;
    # Focus bracket and Merge bracket (E14/E3): not in the default run (7 to 10 test photos).
    focusbracket) zsh "$HERE/focusbracket.sh" || result focusbracket FAIL "check exited before completion ($?)" ;;
    # Macro and the autofocus range (camera phone only; J16/J17). Not in the default list yet.
    macro) zsh "$HERE/macro.sh" || result macro FAIL "check exited before completion ($?)" ;;
    # Smart suggestions (camera phone only; E29): each kind forced, its chip and action, dismiss and never again.
    suggestions) zsh "$HERE/suggestions.sh" || result suggestions FAIL "check exited before completion ($?)" ;;
    # Out-of-focus warning and No telescope seen, real (camera phone on a desk in Scope, nothing faked; 2027-01-01).
    focuswarning) zsh "$HERE/focuswarning.sh" || result focuswarning FAIL "check exited before completion ($?)" ;;
    # The phone hold (camera phone only; Design/Phone-Hold.md): a photo in Scope and No scope at each fake hold, and
    # pre-capture held sideways; file orientation and size from the log.
    phonehold) zsh "$HERE/phonehold.sh" || result phonehold FAIL "check exited before completion ($?)" ;;
    trails) zsh "$HERE/trails.sh" ;;
    # The hot-phone Stack crash (camera phone only; Design/Off-Main-UI.md): fake heat, a Stack, the cool-down wait and
    # its message, a press that cancels it, in Scope and No scope; [OFF_MAIN_UI] lines, no crash report.
    offmainui) zsh "$HERE/offmainui.sh" || result offmainui FAIL "check exited before completion ($?)" ;;
    # The build 12 photo-save freeze (camera phone only): Bursts saved while the mode switches from the main thread.
    savelock) zsh "$HERE/savelock.sh" || result savelock FAIL "check exited before completion ($?)" ;;
    # The drift arrow (camera phone only; fake drift, switch off, phone still).
    driftarrow) zsh "$HERE/driftarrow.sh" || result driftarrow FAIL "check exited before completion ($?)" ;;
    # Mounting mode (camera phone only): every capture path blocked, touches ignored, settings restored.
    mounting) zsh "$HERE/mounting.sh" || result mounting FAIL "check exited before completion ($?)" ;;
    transfer) zsh "$HERE/transfer.sh" ;;
    link) zsh "$HERE/link.sh" 6 mc ;;
    linknw) zsh "$HERE/link.sh" 6 nw ;;
    linkdecoy) zsh "$HERE/link.sh" 4 mc decoy ;;
    linknwdecoy) zsh "$HERE/link.sh" 4 nw decoy ;;
    # Layout matrix: its own result lines (layoutmatrix-<role>-<lang>…, layoutmatrix-selfchecks-<role>).
    layoutmatrix) zsh "$HERE/layoutmatrix.sh" ;;
    # An extra test script inside this run's backup and restore (e.g. another worker's feature on its own build,
    # which the script installs); it reports through lib.sh's result lines like the built-in parts.
    # A script that cannot be read is a FAIL, not a silent skip (device-evidence run 2026-12-26 08:30: a mistyped path
    # printed only "can't open input file" and the run summary never named the part).
    script:*) if [[ -r ${t#script:} ]]; then zsh "${t#script:}"; else result "script:${${t#script:}:t}" FAIL "cannot read ${t#script:}"; fi ;;
    # Before the catch-all: after it, "ui" never ran (it matched "unknown part" first).
    ui) zsh "$HERE/ui-tests.sh" ;;
    # Build 9 regressions, camera phone only (also in camera-only runs).
    crashlog) zsh "$HERE/crashlog.sh" || result crashlog FAIL "check exited before completion ($?)" ;;
    # Needs both devices (the remote switches to camera while connected; 0847b60's link crash).
    linkstop) zsh "$HERE/linkstop.sh" || result linkstop FAIL "check exited before completion ($?)" ;;
    reviewselect) zsh "$HERE/reviewselect.sh" || result reviewselect FAIL "check exited before completion ($?)" ;;
    holdsthemes) zsh "$HERE/holds-themes.sh" || result holds-themes FAIL "check exited before completion ($?)" ;;
    # Merge exposures (experimental): not in the default run while the feature is experimental (it adds 4 test photos).
    mergeexposures) zsh "$HERE/mergeexposures.sh" || result mergeexposures FAIL "check exited before completion ($?)" ;;
    *) say "unknown part '$t' (regression settings controls focushelper loupe peaking shutter overlays morecard screens afhang assistant connector lucky dark nightsetups longstack trails driftarrow mounting phonehold offmainui savelock layoutmatrix crashlog linkstop reviewselect holdsthemes mergeexposures slowshutter focusbracket macro transfer suggestions focuswarning link linknw linkdecoy linknwdecoy script:<path> ui)" ;;
  esac
  # No part may leave the camera phone in mounting mode (lib.sh; build 10 regression 2026-12-26): FAIL naming the part,
  # then it is ended so the next part runs on the camera screen.
  mounting_left_on "${${t#script:}:t:r}"
done

# Restore and compare with the found state.
# A part that wrote over the found state is a FAIL naming it, and the copy from the start is put back before the
# restore uses it ([FOUND_STATE_OVERWRITTEN]).
if [[ $(shasum -a 256 < "$OUT/found-camera.plist") != "$FOUND_SUM" ]]; then
  say "found state file changed during the run [FOUND_STATE_OVERWRITTEN]: a part wrote $OUT/found-camera.plist; the copy from the start is used"
  result found-state-file FAIL "$OUT/found-camera.plist was written by a part during the run (kept as found-camera.overwritten.plist); the start copy is put back for the restore and the diff"
  cp "$OUT/found-camera.plist" "$OUT/found-camera.overwritten.plist"
  cp "$OUT/found-camera.start.plist" "$OUT/found-camera.plist" && chmod u+w "$OUT/found-camera.plist"
  plutil -p "$OUT/found-camera.plist" > "$OUT/found-camera.plist.txt"
fi
require_unlocked
install_app "$C" "$APP" camera
restore_since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
# -diagClearCaptures: test mode's photo-byte and video copies are removed at hand-back (lead 2026-12-12 00:19).
# -diagPutBackSetups: the setups lists and "offered" flags as found (build 5; a test launch once added configurations).
cam settings_restore 10 -diagSettingsTest restore -diagPutBackKeys "$(putback_json "$OUT/found-camera.plist")" -diagClearCaptures YES \
  -diagPutBackSetups "$(putback_setups_json "$OUT/found-camera.plist")"
SIDES="camera remote"; [[ $CAMERA_ONLY == 1 ]] && SIDES=camera
[[ $CAMERA_ONLY == 1 ]] || rem remote_put_back 5 -diagPutBackKeys "$(putback_json "$OUT/found-remote.plist")" -diagClearCaptures YES
# The put-back must have run on both (it silently did nothing before 2026-12-11 22:00).
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/restore-camera.jsonl"
# The camera's restore must have finished. Its first launch after the reinstall can be slow (twice on 2026-12-26 with
# the iPhone 12 at "thermal critical": the copied log stopped 0.3 s into the restore launch, no put-back ran, and the
# settings backup and a key the run had written stayed on the phone; found-state FAIL). Copied again after 15 s, then
# the restore launched once more.
restored() { log_since "$OUT/restore-camera.jsonl" "$restore_since" | grep -qE "settings test: restore – (the user's settings are back|no backup found)"; }
if ! restored; then
  say "camera restore not confirmed yet; checking again in 15 s"
  sleep 15; pull "$C" Documents/Diagnostics/log.jsonl "$OUT/restore-camera.jsonl"
  if ! restored; then
    say "camera restore still not confirmed: launching the restore once more"
    cam settings_restore_again 15 -diagSettingsTest restore -diagPutBackKeys "$(putback_json "$OUT/found-camera.plist")" -diagClearCaptures YES \
      -diagPutBackSetups "$(putback_setups_json "$OUT/found-camera.plist")"
    pull "$C" Documents/Diagnostics/log.jsonl "$OUT/restore-camera.jsonl"
    restored || say "camera restore NOT confirmed after a second launch (found-state below shows what is left)"
  fi
fi
[[ $CAMERA_ONLY == 1 ]] || pull "$R" Documents/Diagnostics/log.jsonl "$OUT/restore-remote.jsonl"
for side in ${=SIDES}; do
  line=$(log_since "$OUT/restore-$side.jsonl" "$restore_since" | grep -o '"event":"put back keys[^"]*"' | tail -1)
  if [[ -n $line && $line != *FAIL* ]]; then result "put-back-$side" PASS "${line#*: }"; else result "put-back-$side" FAIL "${line:-no put back keys line}"; fi
  cleared=$(log_since "$OUT/restore-$side.jsonl" "$restore_since" | grep -o '"event":"test captures cleared[^"]*"' | tail -1)
  if [[ -n $cleared ]]; then result "captures-cleared-$side" PASS "${cleared#*: }"; else result "captures-cleared-$side" FAIL "no \"test captures cleared\" line"; fi
done
# Opt-in (--delete-test-photos): remove exactly the Photos items the tests saved (recorded by id in test mode; iOS asks the
# person at the camera phone to confirm, and the first time also for read/write Photos access). Lead 2026-12-12 08:59.
if [[ $DELETE_PHOTOS == 1 ]]; then
  photos_since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  say "camera: delete test photos (tap Delete on the camera phone within 60 s)"
  cam delete_test_photos 60 -diagDeleteTestPhotos YES
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/delete-photos-camera.jsonl"
  line=$(log_since "$OUT/delete-photos-camera.jsonl" "$photos_since" | grep -o '"event":"test photos \(deleted\|not deleted\)[^"]*"' | tail -1)
  if [[ $line == *"test photos deleted"* ]]; then result delete-test-photos PASS "${line#*: }"; else result delete-test-photos FAIL "${line:-no test photos line}"; fi
fi
# Once more without arguments, as the user opens it.
cam camera_plain 5
if [[ $CAMERA_ONLY == 1 ]]; then
  prefs "$C" "$OUT/after-camera.plist"; cp "$OUT/found-remote.plist" "$OUT/after-remote.plist"
  crashes "$C" > "$OUT/crashes-camera-after.txt"; : > "$OUT/crashes-remote-after.txt"
else
  rem remote_plain 5
  prefs "$C" "$OUT/after-camera.plist"; prefs "$R" "$OUT/after-remote.plist"
  crashes "$C" > "$OUT/crashes-camera-after.txt"; crashes "$R" > "$OUT/crashes-remote-after.txt"
fi

# Settings: the camera's saved settings must equal the found ones (or the found backup, if one was pending).
python3 -I - "$OUT/found-camera.plist" "$OUT/after-camera.plist" "$OUT/found-remote.plist" "$OUT/after-remote.plist" > "$OUT/prefs-diff.txt" <<'EOF'
import json, plistlib, sys
def load(p):
    with open(p, "rb") as f: return plistlib.load(f)
def norm(v):
    if isinstance(v, bytes):
        try: return json.loads(v)
        except ValueError: return v
    return v
ignore = {"diagCapture", "diagSettingsBackup", "isRemoteMode", "AppleLanguages"}
# Written again by the final plain launch above, as a user's launch writes it, after the put-back (final Build 5 device
# run 2026-12-15: remote linkLastCamera found None, now this camera). Shown as a note, not a difference.
rewritten = {("remote", "linkLastCamera"): "the remote's last camera, saved on connecting so it is tried first next time",
             # A camera phone used as the remote (build 9: the iPhone 12 while the iPads were away) gets its per-install
             # link ID at its first remote launch; the put-back removes it and the final plain remote launch writes it again.
             ("remote", "linkInstallID"): "the per-install link ID a phone gets when it runs as the remote"}
def without_ready_made(v):
    # The ready-made migration (4e03e24, first launch of a build that has it) marks each ready-made configuration with
    # its id ("readyMade") and records "readyMadeIds"; everything else must be as found.
    if not isinstance(v, dict): return v
    out = {k: x for k, x in v.items() if k != "readyMadeIds"}
    out["configurations"] = [{k: x for k, x in c.items() if k != "readyMade"} for c in v.get("configurations", [])]
    return out
bad = 0
for found_p, after_p, name in ((sys.argv[1], sys.argv[2], "camera"), (sys.argv[3], sys.argv[4], "remote")):
    found, after = load(found_p), load(after_p)
    if name == "camera" and "diagSettingsBackup" in found:
        # includesFrameBurst, includesVideoSettings, …: markers of what the backup covers, not settings (2026-12-17:
        # includesFrameBurst reported as a difference; gate 2027-01-01: includesVideoSettings "found True now None").
        found = {**found, **{k: v for k, v in found["diagSettingsBackup"].items() if not k.startswith("includes")}}
    for k in sorted(set(found) | set(after)):
        if k in ignore or k.startswith("diag"): continue
        if norm(found.get(k)) != norm(after.get(k)):
            if (name, k) in rewritten:
                print(f"note: {name}: {k} rewritten by the final plain launch ({rewritten[(name, k)]})")
                continue
            f_, a_ = norm(found.get(k)), norm(after.get(k))
            if k == "setupLibrary" and isinstance(f_, dict) and "readyMadeIds" not in f_ and "readyMadeIds" in (a_ or {}) \
                    and without_ready_made(f_) == without_ready_made(a_):
                print(f"note: {name}: setupLibrary migrated once (ready-made configuration ids added, as for any user's update); otherwise as found")
                continue
            # One-time hold tips already shown: every launch, the final plain one and a put-back one included, shows the next
            # tip and remembers it (Design/Press-And-Hold.md), so this can only grow on a test phone. Tips added are a
            # note; a tip removed would be a real difference (build 9 runs 2026-12-26, iPhone 12 and 13).
            if k == "holdHintsShown.v1":
                hints = lambda v: set(str(v or "").split(",")) - {""}
                if hints(f_) <= hints(a_):
                    print(f"note: {name}: {k} {f_!r} -> {a_!r}: one-time hold tips shown by the run's launches")
                    continue
            bad += 1
            print(f"{name}: {k} found {norm(found.get(k))!r} now {norm(after.get(k))!r}")
print(f"settings differences: {bad}")
EOF
diffs=$(tail -1 "$OUT/prefs-diff.txt")
if [[ $diffs == "settings differences: 0" ]]; then result found-state PASS "both devices' settings as found"; else result found-state FAIL "$diffs (see $OUT/prefs-diff.txt)"; fi

# The crash-log part's deliberate crash (crashlog.sh lists it in expected-crashes-camera.txt) is not a new crash.
touch "$OUT/expected-crashes-camera.txt"
comm -13 <(sort "$OUT/crashes-camera-before.txt") <(sort "$OUT/crashes-camera-after.txt") | grep -vxF -f "$OUT/expected-crashes-camera.txt" > "$OUT/new-reports-camera.txt"
comm -13 <(sort "$OUT/crashes-remote-before.txt") <(sort "$OUT/crashes-remote-after.txt") > "$OUT/new-reports-remote.txt"
# Crashes and resource reports apart (build 13 regression 2, 2026-12-31: a CPU use report read as "1 new crash report").
newc=$(grep -v '_resource-' "$OUT/new-reports-camera.txt" | grep -c .)
newr=$(grep -v '_resource-' "$OUT/new-reports-remote.txt" | grep -c .)
expc=$(grep -c . "$OUT/expected-crashes-camera.txt")
if [[ $newc -eq 0 && $newr -eq 0 ]]; then result crash-reports PASS "none new$( (( expc > 0 )) && echo " (besides the crash-log test's deliberate one)")"; else result crash-reports FAIL "$newc new on the camera phone, $newr on the remote: $(grep -hv '_resource-' "$OUT/new-reports-camera.txt" "$OUT/new-reports-remote.txt" | tr '\n' ' ')"; fi
# A resource report stays a FAIL (Design/Main-Thread-Load.md: 54 % over three minutes was screen-update waste, not the
# expected cost of the test), labelled for what it is, with where the CPU went and the heaviest app frames.
: > "$OUT/resource-reports.txt"
for side in camera remote; do
  dev=$C; [[ $side == remote ]] && dev=$R
  while IFS= read -r name; do
    is_resource_report "$name" || continue
    echo "$side: $(resource_report_line "$dev" "$name" "$OUT/$side-$name")" >> "$OUT/resource-reports.txt"
  done < "$OUT/new-reports-$side.txt"
done
nres=$(grep -c . "$OUT/resource-reports.txt")
if [[ $nres -eq 0 ]]; then result resource-reports PASS "no CPU, wake-up or disk-write report from iOS"
else result resource-reports FAIL "$nres resource report(s), not crashes: $(head -c 900 "$OUT/resource-reports.txt" | tr '\n' ' ') (all: $OUT/resource-reports.txt)"; fi

if [[ -n $HANDBACK_APP && -d $HANDBACK_APP ]]; then
  install_app "$C" "$HANDBACK_APP" camera closed
  [[ $CAMERA_ONLY == 1 ]] || install_app "$R" "$HANDBACK_APP" remote closed
  say "handed back with $HANDBACK_APP on both"
else
  # No hand-back app: still leave no test state behind (defect 2027-01-01 09:37: the "camera_plain" launch carries the
  # test arguments, and the group file was emptied only by the hand-back install, so the iPhone 12 stayed in run group
  # 8039f1 overnight and declined the operator's iPad 539 times). Empty the group file, then reopen the app as the
  # user opens it, with no test arguments (diagnostics off, so it pairs only with its real pairings). Launched 5 s after
  # camera_plain, so the screen is not dimmed when the test copy is replaced.
  handback_plain() {
    push_pair_group "$1" "$2" ""
    local out
    if out=$(xcrun devicectl device process launch --device "$1" --terminate-existing "$B" 2>&1); then
      result "handback-plain-$2" PASS "test group file emptied; app reopened with no test arguments"
    else
      result "handback-plain-$2" FAIL "plain relaunch failed: $(echo "$out" | grep -m1 -iE 'error|reason' | cut -c1-160)"
    fi
  }
  handback_plain "$C" camera
  [[ $CAMERA_ONLY == 1 ]] || handback_plain "$R" remote
fi

say "SUMMARY"
cat "$OUT/results.txt"
# A part fails only by its own verdict (the 2nd field): notes such as "26 PASS, 0 FAIL" made a
# clean run read as FAIL (assistant run 2026-12-12 01:16).
# BLOCKED-HEAT (lib.sh heat_watch): the app stopped or held a capture because the phone was too hot, as it should; the
# part proved nothing either way and must run again on a cool phone. Never a PASS (build 13 gate 2027-01-01: longstack
# and livelong read as code FAILs with 0 frames at thermal critical).
heat_parts=$(awk '$2 == "BLOCKED-HEAT" { print $1 }' "$OUT/results.txt" | sort -u | tr '\n' ' ')
[[ -n $heat_parts ]] && say "BLOCKED BY HEAT: ${heat_parts% } — the phone was too hot; these need a rerun on a cool phone (not a code FAIL, not a PASS)"
awk '$2 == "FAIL" { f = 1 } END { exit !f }' "$OUT/results.txt" && { say "RESULT FAIL${heat_parts:+ (and blocked by heat, rerun on a cool phone: ${heat_parts% })}"; exit 1; }
[[ -n $heat_parts ]] && { say "RESULT BLOCKED-HEAT: no code FAIL, but ${heat_parts% } need a rerun on a cool phone"; exit 4; }
say "RESULT PASS"
