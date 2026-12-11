#!/bin/zsh
# File: Tools/DeviceTests/lib.sh
# Description: Shared functions for the device tests: settings from config.local.sh, install (always
#              followed by a launch, so a device never sits idle on the home screen and auto-locks),
#              launch with diagnostics, pulling files from the app container, crash-report lists,
#              lock checks and the PASS/FAIL result file. Sourced by the other scripts.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11

HERE="${0:A:h}"
if [[ ! -f "$HERE/config.local.sh" ]]; then
  echo "Missing $HERE/config.local.sh: copy config.example.sh to config.local.sh and fill in your device IDs." >&2
  exit 2
fi
source "$HERE/config.local.sh"
C="$CAMERA_ID"; R="$REMOTE_ID"; B="$BUNDLE_ID"
APP="$DERIVED_DATA/Build/Products/Release-iphoneos/DigiScope.app"
OUT="${OUT:-$RESULTS_DIR/run-$(date -u +%Y%m%d-%H%M%S)}"
mkdir -p "$OUT"
export OUT

say() { echo "== $* $(date -u +%H:%M:%S)" | tee -a "$OUT/run.log"; }

# result <test> PASS|FAIL|SKIP <note>
result() { echo "$1 $2 ${3:-}" | tee -a "$OUT/results.txt"; }

# Stops the run (exit 3) if a device is locked: every later step would fail for that reason only.
require_unlocked() {
  local dev name
  for dev name in "$C" camera "$R" remote; do
    if ! xcrun devicectl device info lockState --device "$dev" 2>&1 | grep -q "passcodeRequired: false"; then
      say "STOP: the $name device is locked (unlock it; consider Auto-Lock: Never while testing)"
      exit 3
    fi
  done
}

# launch <device> <name> <args…>: starts justScope with diagnostics; stops the run on failure, with iOS's reason.
launch() {
  local dev=$1 name=$2; shift 2
  local out
  out=$(xcrun devicectl device process launch --device "$dev" --terminate-existing "$B" -- -diagCapture YES "$@" 2>&1) && return 0
  say "STOP: $name launch failed: $(echo "$out" | grep -m1 -o 'NSLocalizedFailureReason = .*')"
  exit 2
}

cam() { say "camera: $1"; local s=$2; shift 2; launch "$C" camera -isRemoteMode NO "$@"; sleep "$s"; }
rem() { say "remote: $1"; local s=$2; shift 2; launch "$R" remote -isRemoteMode YES "$@"; sleep "$s"; }

# install <device> <app> <role: camera|remote>: install, then open the app at once (no idle home screen).
install_app() {
  say "install $(basename "$(dirname "$(dirname "$2")")") on $3"
  xcrun devicectl device install app --device "$1" "$2" >/dev/null 2>&1 || { say "STOP: install on $3 failed"; exit 2; }
  if [[ $3 == camera ]]; then launch "$1" camera -isRemoteMode NO; else launch "$1" remote -isRemoteMode YES; fi
}

# pull <device> <path in the app container> <local file>: copies to a temporary file and only then
# replaces <local file>. A failed copy is retried (3 tries in all); if it still fails the old local
# file is REMOVED, so no step ever reads stale data as fresh (the lead's run 2026-12-11 23:44 read a
# settings log from 15:28 after "copy FAILED"). For a .jsonl log, the newest line's time is said,
# so a log that stopped growing shows up in run.log.
pull() {
  local try tmp="$3.pulling"
  for try in 1 2 3; do
    rm -f "$tmp"
    if xcrun devicectl device copy from --device "$1" --domain-type appDataContainer --domain-identifier "$B" \
        --source "$2" --destination "$tmp" >/dev/null 2>&1 && [[ -s $tmp ]]; then
      mv -f "$tmp" "$3"
      if [[ $3 == *.jsonl ]]; then
        local newest
        newest=$(tail -1 "$3" | grep -o '"time":"[^"]*"' | head -1)
        echo "   pulled $2 from $1 (${newest:-no time})" >> "$OUT/run.log"
      fi
      return 0
    fi
    sleep 3
  done
  rm -f "$tmp" "$3"
  say "copy $2 from $1 FAILED 3 times: $3 removed (no stale data)"
  return 1
}

crashes() { xcrun devicectl device info files --device "$1" --domain-type systemCrashLogs 2>/dev/null | grep -i digiscope; }

prefs() { pull "$1" "Library/Preferences/$B.plist" "$2"; plutil -p "$2" > "$2.txt" 2>/dev/null; }

# The screens' own keys of a found preferences file, as the app's -diagPutBackKeys JSON.
putback_json() {
  python3 -I - "$1" <<'EOF'
import json, plistlib, sys
keys = ["panelTab", "colourView", "timerSeconds", "remoteTimerSeconds", "cameraLoupe", "remoteLoupe", "cameraLoupeArea",
        "remoteLoupeArea", "cameraFullScreen", "remoteFullScreen", "showGrid", "exposureWarnings", "nightMode"]
with open(sys.argv[1], "rb") as f:
    p = plistlib.load(f)
print(json.dumps({"present": {k: p[k] for k in keys if k in p}, "absent": [k for k in keys if k not in p]}))
EOF
}

# Lines of a pulled log written since a UTC time (ISO 8601, e.g. 2026-12-11T19:00:00Z).
log_since() { awk -v t="$2" -F'"time":"' '{ split($2, a, "\""); if (a[1] >= t) print }' "$1"; }
