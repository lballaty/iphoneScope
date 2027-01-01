#!/bin/zsh
# File: Tools/DeviceTests/debuglaunch.sh
# Description: The Debug build opens on both devices (defect 2026-12-19: a Debug build crashed on every launch on the
#              iPhone 12, stack overflow on the main thread while drawing the camera screen's top bar; Release builds,
#              which the other device tests use, did not show it). Builds Debug, opens it in camera mode on the camera
#              phone and in remote mode on the remote, and requires for each: the app still running after 15 s, the
#              app log's "stack headroom at camera|remote top bar" line with at least a quarter of the stack left,
#              and no new crash report. Then puts the Release build (what the suite tests) back on both.
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/debuglaunch.sh"
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
# Created: 2026-12-19
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: debuglaunch-remote SKIP, nothing installed on the remote

source "${0:A:h}/lib.sh"
require_unlocked
DEBUG_APP="$DERIVED_DATA/Build/Products/Debug-iphoneos/DigiScope.app"
say "build (Debug)"
xcodebuild -project "$HERE/../../DigiScope.xcodeproj" -scheme DigiScope -configuration Debug \
  -destination generic/platform=iOS -derivedDataPath "$DERIVED_DATA" build > "$OUT/debuglaunch-build.txt" 2>&1 \
  || { result debuglaunch FAIL "Debug build failed ($OUT/debuglaunch-build.txt)"; exit 1; }

# check <device> <role: camera|remote> <place>
check() {
  local dev=$1 role=$2 place=$3 before after since running headroom
  if is_remote_dev "$dev"; then remote_half_skip "debuglaunch-$role" "the Debug build's launch on the remote"; return; fi
  before=$(crashes "$dev" | wc -l | tr -d ' ')
  since=$(date -u +%Y-%m-%dT%H:%M:%S)
  xcrun devicectl device install app --device "$dev" "$DEBUG_APP" >/dev/null 2>&1 || { result "debuglaunch-$role" FAIL "install failed"; return; }
  if [[ $role == camera ]]; then launch "$dev" camera -isRemoteMode NO; else rem debug_remote 0; fi
  sleep 15
  running=$(xcrun devicectl device info processes --device "$dev" 2>/dev/null | grep -c "DigiScope.app/DigiScope")
  after=$(crashes "$dev" | wc -l | tr -d ' ')
  pull "$dev" Documents/Diagnostics/app-log.jsonl "$OUT/debuglaunch-$role-app-log.jsonl"
  headroom=$(python3 -I -c 'import json,sys
since, path, place = sys.argv[1:4]
last=""
for line in open(path, encoding="utf-8"):
    try: x=json.loads(line)
    except ValueError: continue
    e=x.get("ev","")
    if x.get("t","") >= since and e.startswith("stack headroom at "+place+":"): last=e
print(last or "none")' "$since" "$OUT/debuglaunch-$role-app-log.jsonl" "$place" 2>/dev/null)
  if [[ $running -gt 0 && $after -le $before && $headroom == *"Debug build"* && $headroom != *LOW* ]]; then
    result "debuglaunch-$role" PASS "Debug build open after 15 s, no crash report; ${headroom#stack headroom at }"
  else
    result "debuglaunch-$role" FAIL "running: $running, crash reports $before → $after, headroom line: $headroom"
  fi
}

check "$C" camera "camera top bar"
check "$R" remote "remote top bar"

# The Release build back, as the rest of the suite expects.
install_app "$C" "$APP" camera
install_app "$R" "$APP" remote
