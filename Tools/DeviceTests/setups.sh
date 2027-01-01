#!/bin/zsh
# File: Tools/DeviceTests/setups.sh
# Description: Saved settings (framings and configurations) and the Settings button's quick choice of five (pinned
#              first, then the most recently loaded; operator 2026-12-19), checked on the devices through the app's
#              own test (SetupsDeviceTest.swift): the camera phone's run (save, load, rename, delete, pin, quick
#              choice), its check after a relaunch (lists and pins kept), then the same from the remote. Every
#              "setups test: PASS|FAIL" line of each phase is counted; any FAIL or a phase that does not finish
#              fails the part. Before 2026-12-19 these lines were written but no script read them (logging.sh only
#              waited for the run to end). The suite's settings backup holds the user's lists and puts them back.
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/setups.sh"
#              SETUPS_CAMERA_ONLY=1 skips the remote phase (and the remote's lock check) when only the camera is at hand.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
# Created: 2026-12-19
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): DEVICE_CAMERA_ONLY=1 skips the remote phase too (setups-remote SKIP)

source "${0:A:h}/lib.sh"
[[ -n $SETUPS_CAMERA_ONLY ]] || require_unlocked
camera_only && SETUPS_CAMERA_ONLY="$CAMERA_ONLY_WHY"

# phase <name> <device> <log name> <done pattern> <launch…>: launches, waits up to 2 min for the done line, judges.
phase() {
  local name=$1 dev=$2 file=$3 done=$4; shift 4
  local since=$(date -u +%Y-%m-%dT%H:%M:%SZ) lines pass fail i
  "$@"
  for i in {1..12}; do
    sleep 10
    pull "$dev" Documents/Diagnostics/log.jsonl "$OUT/$file" || continue
    log_since "$OUT/$file" "$since" | grep -q "$done" && break
  done
  lines=$(log_since "$OUT/$file" "$since" | grep -o '"event":"setups test: \(PASS\|FAIL\)[^"]*' | cut -d'"' -f4)
  print -r -- "$lines" > "$OUT/$name-results.txt"
  pass=$(grep -c "PASS" <<< "$lines"); fail=$(grep -c "FAIL" <<< "$lines")
  if ! log_since "$OUT/$file" "$since" | grep -q "$done"; then
    result "$name" FAIL "did not finish within 2 min ($pass PASS, $fail FAIL so far; $OUT/$name-results.txt)"
  elif [[ $fail -gt 0 || $pass -eq 0 ]]; then
    result "$name" FAIL "$pass PASS, $fail FAIL: $(grep FAIL <<< "$lines" | head -3 | tr '\n' ';')"
  else
    result "$name" PASS "$pass checks passed"
  fi
}

phase setups-camera "$C" setups-camera.jsonl 'setups test: run done' cam setups_run 0 -diagSetupsTest run
# The relaunch check prints PASS/FAIL lines only; its last one is the selection line.
phase setups-relaunch "$C" setups-check.jsonl 'setups test: [A-Z]* the selection is in the state' cam setups_check 0 -diagSetupsTest check
if [[ -n $SETUPS_CAMERA_ONLY ]]; then
  if camera_only; then remote_half_skip setups-remote "the remote phase"
  else result setups-remote SKIP "SETUPS_CAMERA_ONLY set (remote not available)"; fi
  launch "$C" camera -isRemoteMode NO
  return 0 2>/dev/null || exit 0
fi
cam setups_camera_for_remote 8
phase setups-remote "$R" setups-remote.jsonl 'setups test: remote done' rem setups_remote 0 -diagSetupsTest remote
launch "$C" camera -isRemoteMode NO
launch "$R" remote -isRemoteMode YES
