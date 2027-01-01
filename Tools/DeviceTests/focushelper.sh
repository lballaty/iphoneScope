#!/bin/zsh
# File: Tools/DeviceTests/focushelper.sh
# Description: Runs only the scope-focus controls on both phones. Run through run-all.sh for settings restore.
# Author: Libor Ballaty, with Codex (iphonescope worker-b3rawcheck)
# Created: 2026-12-12
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: the remote sweep is SKIP, the camera's runs alone
source "${0:A:h}/lib.sh"
require_unlocked

scope_sweep() {
  local which=$1 device phone since log i
  if [[ $which == remote ]] && camera_only; then remote_half_skip focushelper-remote "the scope-focus sweep driven from the remote"; return; fi
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  log="$OUT/focushelper-$which.jsonl"
  if [[ $which == remote ]]; then
    device=$R; phone=remote
    cam camera_plain 6
    rem remote_focushelper 5 -diagRemoteControlsTest YES -diagScopeFocusOnly YES
  else
    device=$C; phone="camera phone"
    rem remote_plain 5
    cam camera_focushelper 5 -diagCameraControlsTest YES -diagScopeFocusOnly YES
  fi
  for i in {1..18}; do
    pull "$device" Documents/Diagnostics/log.jsonl "$log"
    if log_since "$log" "$since" | grep -q "controls test ($phone): RESULT PASS"; then
      result "focushelper-$which" PASS "lens lock, readings, loupe, and restoration; $log"
      return
    fi
    if log_since "$log" "$since" | grep -q "controls test ($phone): RESULT FAIL"; then
      result "focushelper-$which" FAIL "checks failed; $log"
      return
    fi
    sleep 5
  done
  result "focushelper-$which" FAIL "no sweep verdict; $log"
}

scope_sweep remote
scope_sweep camera
