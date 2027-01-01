#!/bin/zsh
# File: Tools/DeviceTests/assistant.sh
# Description: Siri/Shortcuts (build 5, AI assistants phase 1). First the Mac-side check of the built
#              app's App Intents metadata (every action opens the app and needs the phone unlocked, none
#              deletes or sends, phrases valid). Then the in-app assistant sweep three ways: on the
#              camera phone (handlers act directly), from the remote (through the link), and the
#              preflight run (camera phone faking a critical temperature: a stack photo, a video and a
#              Repeat start must each ask the shutter's question and start nothing on Cancel). Each
#              sweep checks the camera's own readback per step; check-assistant-logs.py then checks
#              both phones' logs. The sweeps include a long photo (Stack after a 5 s timer): Siri is
#              answered "started" within 5 s and the follow-up reports it taken. Then cold starts on each
#              phone (-diagAssistantColdStart: a request the moment justScope launches; the wait is
#              logged). Takes about 5 photos and 2 short videos. The spoken Siri test is manual:
#              Design/Assistant-Siri-Checklist.md.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-11
# Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-assist): long photo and cold-start parts
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: the remote's sweep and cold start SKIP
source "${0:A:h}/lib.sh"
require_unlocked

if python3 -I "$HERE/check-intents-metadata.py" "$APP" > "$OUT/assistant-metadata.txt"; then
  result assistant-metadata PASS "$(head -1 "$OUT/assistant-metadata.txt")"
else
  result assistant-metadata FAIL "$(head -1 "$OUT/assistant-metadata.txt") (details $OUT/assistant-metadata.txt)"
fi

# wait_result <device> <log name> <phone label> <since>: polls the device log for the sweep's RESULT line.
wait_result() {
  local dev=$1 name=$2 phone=$3 since=$4 i
  for i in {1..24}; do
    sleep 10
    pull "$dev" Documents/Diagnostics/log.jsonl "$OUT/$name.jsonl"
    if log_since "$OUT/$name.jsonl" "$since" | grep -q "\"event\":\"assistant sweep ($phone): RESULT"; then return 0; fi
  done
  return 1
}

# sweep <name> <driving phone: camera|remote> [extra camera arguments]
sweep() {
  local name=$1 which=$2; shift 2
  local since phone drv summary rc first
  if [[ $which == remote ]] && camera_only; then remote_half_skip "$name" "the assistant sweep driven from the remote"; return; fi
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [[ $which == remote ]]; then
    phone=remote; drv="$R"
    cam camera_plain 6 "$@"
    rem remote_assistant_sweep 5 -diagAssistantSweep YES
  else
    phone="camera phone"; drv="$C"
    rem remote_plain 5
    cam camera_assistant_sweep 5 -diagAssistantSweep YES "$@"
  fi
  wait_result "$drv" "$name-driver" "$phone" "$since" || { result "$name" FAIL "no RESULT within 4 min"; return; }
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/$name-camera.jsonl"
  summary=$(log_since "$OUT/$name-driver.jsonl" "$since" | grep -o "\"event\":\"assistant sweep ($phone): summary[^\"]*\"" | tail -1)
  python3 -I "$HERE/check-assistant-logs.py" "$OUT/$name-driver.jsonl" "$OUT/$name-camera.jsonl" --phone "$phone" --since "$since" > "$OUT/$name-check.txt"
  rc=$?
  first=$(head -1 "$OUT/$name-check.txt")
  if [[ $rc -eq 0 ]]; then
    result "$name" PASS "${summary#*summary: }; logs: $first"
  else
    result "$name" FAIL "${summary#*summary: }; logs: $first (details $OUT/$name-check.txt)"
  fi
}

# coldstart <name> <camera|remote>: justScope launched fresh with a Siri request at once
# (-diagAssistantColdStart: status, then a zoom change and back). PASS needs the test's RESULT PASS and a
# "cold start" camera-ready line with its wait time.
coldstart() {
  local name=$1 which=$2 since phone dev i line ready
  if [[ $which == remote ]] && camera_only; then remote_half_skip "$name" "the assistant cold start on the remote"; return; fi
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [[ $which == remote ]]; then
    phone=remote; dev="$R"
    cam camera_plain 6
    rem remote_cold_start 2 -diagAssistantColdStart YES
  else
    phone="camera phone"; dev="$C"
    rem remote_plain 5
    cam camera_cold_start 2 -diagAssistantColdStart YES
  fi
  for i in {1..12}; do
    sleep 10
    pull "$dev" Documents/Diagnostics/log.jsonl "$OUT/$name.jsonl"
    line=$(log_since "$OUT/$name.jsonl" "$since" | grep -o "\"event\":\"assistant cold start test ($phone): RESULT[^\"]*\"" | tail -1)
    [[ -n $line ]] && break
  done
  ready=$(log_since "$OUT/$name.jsonl" "$since" | grep -o '"event":"assistant: [^"]*cold start[^"]*"' | head -1)
  if [[ $line == *"RESULT PASS"* && -n $ready ]]; then
    result "$name" PASS "${line#*RESULT PASS – }; ${ready#*assistant: }"
  else
    result "$name" FAIL "${line:-no RESULT within 2 min}; ready line: ${ready:-none}"
  fi
}

sweep assistant-camera camera
sweep assistant-remote remote
sweep assistant-preflight camera -diagFakeThermal critical -diagAssistantSweepPreflight YES
coldstart assistant-coldstart-camera camera
coldstart assistant-coldstart-remote remote
# Leave the camera phone without the fake temperature or a pending test.
cam camera_plain 5
