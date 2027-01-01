#!/bin/zsh
# File: Tools/DeviceTests/lib.sh
# Description: Shared functions for the device tests: settings from config.local.sh, install (always
#              followed by a launch, so a device never sits idle on the home screen and auto-locks),
#              launch with diagnostics, pulling files from the app container, crash-report lists,
#              lock checks and the PASS/FAIL result file. Sourced by the other scripts.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): putback_json lists every
#               found key, so the app removes keys the run created
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               putback_json includes fieldPowerThreshold (found-state FAIL: camera 30 left at 15)
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               require_unlocked checks the camera phone only when DEVICE_CAMERA_ONLY=1
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
#               xcui_test: one XCUITest run with one retry when iOS timed out enabling automation mode; putback_json
#               includes holdHintsShown.v1 (found-state FAIL on the iPhone 13); crashes() lists report names only
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
#               putback_json includes driftArrow (the drift arrow device test switches it)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
#               putback_json includes mounting mode's saved on/off and "Side buttons take a photo"
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 10 regression fixes): mounting_on / mounting_left_on (a part that leaves mounting mode on is a FAIL)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/pairgroups): two runs at once (operator 2026-12-27: "testing simultaneous devices in parallel"): each run
#               has its own pair group (JUSTSCOPE_TEST_PAIR_GROUP, -diagPairGroup and the app's test-pair-group.txt), its own
#               build folder (JUSTSCOPE_TEST_DERIVED_DATA) and devices (JUSTSCOPE_TEST_CAMERA_ID / _REMOTE_ID), and a lock per
#               device: a run stops if another live run holds one of its devices
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/onesession): sources uisession.sh (one XCTest session per device, automation warm-up, ONE-SESSION.md);
#               xcui_test waits for the passcode through it instead of one blind retry; ONESESSION_DRY_RUN=1 touches no device
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/loglonger): a copy of app-log.jsonl puts app-log.2.jsonl and app-log.1.jsonl in front (oldest
#               first); PULL_RAW=1 copies the live part alone
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 cpu report): is_resource_report and resource_report_line (CPU use reports told apart from crashes)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aba36dea75a6f7f1f): suite_user_settings_first (a part's "before" is the user's settings,
#               not what the previous part left)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): heat_watch / heat_unwatch and the BLOCKED-HEAT verdict (a capture part's FAIL while the
#               app's log shows it stopped or held a capture for heat; gate 2027-01-01: longstack and livelong 0 frames
#               at thermal critical)

HERE="${0:A:h}"
JS_LIB_DIR="${${(%):-%x}:A:h}"
if [[ ${ONESESSION_DRY_RUN:-0} == 1 ]]; then
  # run-all.sh --dry-run: nothing touches a device, so no device locks; placeholders when there is no config.
  JS_NO_DEVICE_LOCKS=1
  if [[ -f "$HERE/config.local.sh" ]]; then source "$HERE/config.local.sh"
  else CAMERA_ID=CAMERA-ID; REMOTE_ID=REMOTE-ID; BUNDLE_ID=test.bundle; DERIVED_DATA=/tmp/justscope-dry-run-dd; RESULTS_DIR=/tmp; fi
  CAMERA_LINK_NAME=${CAMERA_LINK_NAME:-bench-camera}
elif [[ ! -f "$HERE/config.local.sh" ]]; then
  echo "Missing $HERE/config.local.sh: copy config.example.sh to config.local.sh and fill in your device IDs." >&2
  exit 2
else
  source "$HERE/config.local.sh"
fi
C="${JUSTSCOPE_TEST_CAMERA_ID:-$CAMERA_ID}"
R="${JUSTSCOPE_TEST_REMOTE_ID:-$REMOTE_ID}"
B="$BUNDLE_ID"
# Two runs at once: each needs its own build folder (they would rebuild over each other) and results folder. Exported, so
# the parts run-all.sh starts (they source this file again) keep the run's choice.
DERIVED_DATA="${JUSTSCOPE_TEST_DERIVED_DATA:-$DERIVED_DATA}"
export JUSTSCOPE_TEST_CAMERA_ID="$C" JUSTSCOPE_TEST_REMOTE_ID="$R" JUSTSCOPE_TEST_DERIVED_DATA="$DERIVED_DATA"
APP="$DERIVED_DATA/Build/Products/Release-iphoneos/DigiScope.app"
OUT="${OUT:-$RESULTS_DIR/run-$(date -u +%Y%m%d-%H%M%S)-$$}"
mkdir -p "$OUT"
export OUT

say() { echo "== $* $(date -u +%H:%M:%S)" | tee -a "$OUT/run.log"; }

# The run's pair group (PairGroup.swift): a random token both of its devices get, so they connect only with each other
# and never with another run's devices on the same network. Made once per run (exported to its parts); only its short
# tag reaches the logs. JUSTSCOPE_TEST_PAIR_GROUP may be set to reuse one (for example, a rerun of a single part).
export JUSTSCOPE_TEST_PAIR_GROUP="${JUSTSCOPE_TEST_PAIR_GROUP:-run-$(openssl rand -hex 8)}"

# One run per device (2026-12-27): a lock file per device ID in /tmp holds the run's process ID. A run stops (exit 4) if a
# device is held by another run that is still alive; a lock whose process has ended is taken over. The parts run-all.sh
# starts share its locks (JUSTSCOPE_TEST_LOCK_OWNER). Released when the run that took them ends.
JS_DEVICE_LOCKS=()
claim_device() {
  local dev=$1 name=$2 lock="/tmp/justscope-devicetest-$1.lock" holder
  [[ -z $dev ]] && return 0
  if ! ( set -o noclobber; echo $$ > "$lock" ) 2>/dev/null; then
    holder=$(cat "$lock" 2>/dev/null)
    if [[ -n $holder && $holder == ${JUSTSCOPE_TEST_LOCK_OWNER:-none} ]]; then return 0; fi
    if [[ -n $holder ]] && kill -0 "$holder" 2>/dev/null; then
      say "STOP: the $name device is in use by another test run (process $holder, lock $lock). Choose other devices with JUSTSCOPE_TEST_CAMERA_ID / JUSTSCOPE_TEST_REMOTE_ID, or wait"
      exit 4
    fi
    say "the $name device's lock was left by an ended run (process ${holder:-unknown}); taking it over"
    rm -f "$lock"
    ( set -o noclobber; echo $$ > "$lock" ) 2>/dev/null || { say "STOP: could not lock the $name device ($lock)"; exit 4; }
  fi
  JS_DEVICE_LOCKS+=("$lock")
}
release_device_locks() {
  local lock
  for lock in $JS_DEVICE_LOCKS; do [[ $(cat "$lock" 2>/dev/null) == $$ ]] && rm -f "$lock"; done
}
if [[ ${JS_NO_DEVICE_LOCKS:-0} != 1 ]]; then
  claim_device "$C" camera
  [[ ${DEVICE_CAMERA_ONLY:-0} == 1 ]] || claim_device "$R" remote
  if (( ${#JS_DEVICE_LOCKS} )); then
    zshexit_functions+=(release_device_locks)
    export JUSTSCOPE_TEST_LOCK_OWNER=${JUSTSCOPE_TEST_LOCK_OWNER:-$$}
  fi
fi

# result <test> PASS|FAIL|SKIP|BLOCKED-HEAT <note>
# Between heat_watch and heat_unwatch a FAIL becomes BLOCKED-HEAT when the app's log showed a capture stopped or held
# back for heat (HEAT_REASON): the app did what it should, the capture needs a rerun on a cool phone. Build 13 gate
# 2027-01-01: longstack and livelong failed with 0 frames, "long stack stopped: phone too hot (thermal critical)".
result() {
  local verdict=$2 note=${3:-}
  if [[ $verdict == FAIL && -n ${HEAT_REASON:-} ]]; then
    verdict=BLOCKED-HEAT
    note="$HEAT_REASON; rerun on a cool phone (the FAIL it replaces: $note)"
  fi
  echo "$1 $verdict $note" | tee -a "$OUT/results.txt"
}

# heat_reason: the app's heat stops and holds in log lines on stdin, as one line (nothing when there are none). The
# lines are the app's own: LongStackCapture ("long stack stopped: phone too hot (thermal critical)"; Long exposure and
# Stop and keep too) and CameraModel.heavyRun ("<run> waits N s to cool down first (heat …)", "<run> not started: its
# cool-down wait was cancelled"). The thermal state is named from the lines, or from the last "thermal state:" line.
heat_reason() {
  python3 -I -c '
import json, re, sys
stops, state = [], None
pat = re.compile(r"long stack stopped: phone too hot \((thermal \w+)\)|waits \d+ s to cool down first \(heat (\w+)|not started: its cool-down wait was cancelled")
for line in sys.stdin:
    try: e = json.loads(line).get("event", "")
    except ValueError: continue
    m = re.search(r"thermal state: (\w+)", e)
    if m: state = m.group(1)
    m = pat.search(e)
    if m:
        stops.append(e)
        state = (m.group(1) or "").replace("thermal ", "") or m.group(2) or state
if stops:
    name = state or "unknown"
    print(f"phone too hot (thermal {name}): the app stopped or held {len(stops)} capture(s) for heat, first: {stops[0][:140]}")
'
}

# heat_watch <log file> <since>: the verdicts that follow become BLOCKED-HEAT instead of FAIL if the part's log window
# shows heat stops (and says so on the run log); heat_unwatch before verdicts heat cannot explain (settings as found).
heat_watch() {
  HEAT_REASON=$(log_since "$1" "$2" | heat_reason)
  [[ -n $HEAT_REASON ]] && say "heat: $HEAT_REASON [BLOCKED_HEAT]"
  return 0
}
heat_unwatch() { HEAT_REASON=; }

# Stops the run (exit 3) if a device is locked: every later step would fail for that reason only.
# Unattended runs (2026-12-17): a device that is briefly out of reach (Wi-Fi drop, cable reseated, asleep) is waited
# for, up to DEVICE_WAIT_MINUTES (default 15), with a line each minute, before the run stops.
require_unlocked() {
  local dev name state waited
  for dev name in "$C" camera "$R" remote; do
    # DEVICE_CAMERA_ONLY=1 (remote out of reach; peaking.sh, ui-tests.sh): only the camera phone must be reachable.
    [[ ${DEVICE_CAMERA_ONLY:-0} == 1 && $name == remote ]] && continue
    waited=0
    while true; do
      state=$(xcrun devicectl device info lockState --device "$dev" 2>&1)
      grep -q "passcodeRequired: false" <<< "$state" && break
      if (( waited >= ${DEVICE_WAIT_MINUTES:-15} )); then
        say "STOP: the $name device was locked or out of reach for $waited min ($(grep -m1 -oE 'passcodeRequired: [a-z]+|ERROR: .*' <<< "$state" | cut -c1-120)); Auto-Lock Never and no passcode avoid this"
        exit 3
      fi
      say "waiting for the $name device: $(grep -m1 -oE 'passcodeRequired: [a-z]+|ERROR: .*' <<< "$state" | cut -c1-120)"
      sleep 60; (( waited++ ))
    done
    (( waited > 0 )) && say "the $name device is back after $waited min"
  done
}

# launch <device> <name> <args…>: starts justScope with diagnostics; stops the run on failure, with iOS's reason.
# -diagPairWithAny YES (pairing, Design/Pairing.md): every test device counts as paired with the fixed test key and nothing
# is kept, so the two devices connect without the code, and only with each other: a test camera never lets in the
# operator's own remote, and a test remote never reaches the operator's camera. It is the default in a test run anyway;
# said here so the scripts state it. A pairing test launches with devicectl itself and -diagPairWithAny NO.
# -diagPairGroup: the run's pair group (above), so a second run on the same network stays apart from this one.
launch() {
  local dev=$1 name=$2; shift 2
  local out
  out=$(xcrun devicectl device process launch --device "$dev" --terminate-existing "$B" -- -diagCapture YES -diagPairWithAny YES \
    -diagPairGroup "$JUSTSCOPE_TEST_PAIR_GROUP" "$@" 2>&1) && return 0
  say "STOP: $name launch failed: $(echo "$out" | grep -m1 -o 'NSLocalizedFailureReason = .*')"
  exit 2
}

# The test camera's name on the link (its model, e.g. "iPhone 12"): the remote tries it first, ahead of the camera it
# used last. Without it the remote joined another phone in camera mode nearby (2026-12-18 14:22: the operator's iPhone
# 13 was open in camera mode for manual testing, and the camera sweep's steps never reached the iPad). Pairing
# (Design/Pairing.md) keeps the operator's own phones out; between two test devices this preference still picks the camera.
camera_link_name() {
  xcrun devicectl list devices --json-output /dev/stdout 2>/dev/null | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except ValueError: sys.exit()
for x in d.get("result",{}).get("devices",[]):
    if x.get("hardwareProperties",{}).get("udid")==sys.argv[1]: print(x["hardwareProperties"].get("marketingName","")); break' "$C"
}
CAMERA_LINK_NAME=${CAMERA_LINK_NAME:-$(camera_link_name)}
export CAMERA_LINK_NAME

cam() { say "camera: $1"; local s=$2; shift 2; launch "$C" camera -isRemoteMode NO "$@"; sleep "$s"; }
# Inside run-all.sh, a part that compares the preferences before and after itself: put the suite's backup (the user's
# settings) back first and back it up again, so "before" is the user's settings and not what the previous part left.
# Its own backup then finds the suite's ("backup already there, kept") and its restore puts back exactly that.
# (Build 13 iPhone 12 run 2026-12-31: slowshutter ran after the layout matrix's UI tests, whose Lucky/Moon settings were
# its "before"; its restore rightly put the user's settings back, and the comparison FAILed on 9 keys.)
suite_user_settings_first() {
  [[ -n $DEVICE_SUITE ]] || return 0
  cam "${1}_user_settings_first" 12 -diagSettingsTest restore
  cam "${1}_suite_backup_again" 8 -diagSettingsTest backup
}
rem() {
  say "remote: $1"; local s=$2; shift 2
  # A script that names its own preferred camera (link.sh's decoy) keeps it.
  if [[ -n $CAMERA_LINK_NAME && ${@[(Ie)-diagLinkPreferCamera]} -eq 0 ]]; then
    launch "$R" remote -isRemoteMode YES -diagLinkPreferCamera "$CAMERA_LINK_NAME" "$@"
  else
    launch "$R" remote -isRemoteMode YES "$@"
  fi
  sleep "$s"
}

# install <device> <app> <role: camera|remote>: install, then open the app at once (no idle home screen).
install_app() {
  say "install $(basename "$(dirname "$(dirname "$2")")") on $3"
  xcrun devicectl device install app --device "$1" "$2" >/dev/null 2>&1 || { say "STOP: install on $3 failed"; exit 2; }
  # The run's pair group also as a file, for the UI tests, which launch the app without the scripts' arguments; emptied at
  # the hand-back (an empty file is no group, and the app ignores it whenever diagnostics are off).
  push_pair_group "$1" "$3" "$([[ ${4:-} == closed ]] || echo "$JUSTSCOPE_TEST_PAIR_GROUP")"
  # A 4th argument "closed" (the final hand-back) leaves the app installed but not running: an app left open as camera or
  # remote joined other benches' runs on 2026-12-26 (the iPad Air held the iPhone 12 another bench needed). Installing
  # replaces the running copy, so nothing is left open.
  if [[ ${4:-} == closed ]]; then say "$3: left closed after the hand-back"; return 0; fi
  if [[ $3 == camera ]]; then launch "$1" camera -isRemoteMode NO; else launch "$1" remote -isRemoteMode YES; fi
}

# push_pair_group <device> <role> <token or empty>: writes Documents/Diagnostics/test-pair-group.txt in the app's container.
# A failed copy is said in run.log; the scripts' own launches still pass -diagPairGroup.
push_pair_group() {
  local file="$OUT/pair-group-$2.txt" err
  print -rn -- "$3" > "$file"
  err=$(xcrun devicectl device copy to --device "$1" --domain-type appDataContainer --domain-identifier "$B" \
    --source "$file" --destination Documents/Diagnostics/test-pair-group.txt 2>&1) \
    || say "pair group file not copied to the $2 device: $(echo "$err" | grep -m1 -iE 'error|fail|reason' | cut -c1-160)"
  rm -f "$file"
}

# pull <device> <source in the app container> <destination>: copies a file from the device, up to 3 tries.
# Never leaves a stale file to be judged (defect 2026-12-11 23:44: a failed copy kept an earlier copy in place,
# and the reason was thrown away). On failure: devicectl's own error in run.log, the destination removed, and a
# result line "copy-<file> FAIL log not copied …", so the part can't pass on old content. A copied log (.jsonl,
# not a rotated .1.jsonl) whose newest line is older than this run's start gives "copy-<file> FAIL log stale".
# Each try is limited to PULL_TIMEOUT seconds (default 60; defect 2026-12-12 00:12: a copy hung 17.5 min) and a
# timed-out try is killed and reported as "timed out". The test log is rotated on the phone (TestLogFiles.swift):
# a copy of log.jsonl also fetches log.1.jsonl and puts it in front, so a part never loses lines to a rotation.
# Returns 1 on any failure.
RUN_START=${RUN_START:-$(date -u +%Y-%m-%dT%H:%M:%S)}
export RUN_START

# devicectl_copy <device> <source> <destination>: one copy, killed after PULL_TIMEOUT s (exit 142 = timed out).
# The copy runs in its own process group and the whole group is killed: a helper process left holding the output
# pipe would otherwise keep the caller waiting (seen in test-lib-pull.sh).
devicectl_copy() {
  perl -e '$t = shift @ARGV; $pid = fork; if ($pid == 0) { setpgrp(0, 0); exec @ARGV or exit 127 }
           $SIG{ALRM} = sub { kill "KILL", -$pid; exit 142 }; alarm $t; waitpid($pid, 0); exit($? >> 8)' \
    "${PULL_TIMEOUT:-60}" \
    xcrun devicectl device copy from --device "$1" --domain-type appDataContainer --domain-identifier "$B" \
    --source "$2" --destination "$3" 2>&1
}

pull() {
  local dev=$1 src=$2 dest=$3 try err rc last="" name=${3:t}
  for try in 1 2 3; do
    err=$(devicectl_copy "$dev" "$src" "$dest"); rc=$?
    if [[ $rc == 0 ]]; then
      if [[ $src == */log.jsonl || $src == log.jsonl ]]; then
        # The rotated part (may be absent): placed in front, so the lines stay in time order.
        local older="$dest.older.$$"
        if pull_optional "$dev" "${src%log.jsonl}log.1.jsonl" "$older"; then
          cat "$older" "$dest" > "$dest.joined.$$" && mv "$dest.joined.$$" "$dest"
          rm -f "$older"
        fi
      elif [[ ( $src == */app-log.jsonl || $src == app-log.jsonl ) && -z $PULL_RAW ]]; then
        # The always-on log's rotated parts (feat/loglonger: app-log.jsonl → .1 → .2), each may be absent: put in
        # front oldest first (.2, .1), so a run that rotated keeps all its lines in time order. PULL_RAW=1 copies the
        # live part alone (logging.sh's rotation check measures each part).
        local part older2="$dest.older2.$$" older1="$dest.older1.$$"
        pull_optional "$dev" "${src%app-log.jsonl}app-log.2.jsonl" "$older2"
        pull_optional "$dev" "${src%app-log.jsonl}app-log.1.jsonl" "$older1"
        if [[ -f $older2 || -f $older1 ]]; then
          for part in "$older2" "$older1"; do [[ -f $part ]] && cat "$part"; done > "$dest.joined.$$"
          cat "$dest" >> "$dest.joined.$$" && mv "$dest.joined.$$" "$dest"
        fi
        rm -f "$older2" "$older1"
      fi
      if [[ $src == *.jsonl && $src != *.1.jsonl ]]; then
        local newest
        newest=$(tail -c 4000 "$dest" 2>/dev/null | grep -o '"t\(ime\)\{0,1\}":"[0-9T:.-]*' | tail -1 | cut -d'"' -f4)
        if [[ -z $newest || $newest < $RUN_START ]]; then
          say "copy $src from $dev: STALE (newest line ${newest:-none}, run started $RUN_START)"
          result "copy-$name" FAIL "log stale: newest line ${newest:-none} is older than the run's start $RUN_START"
          return 1
        fi
      fi
      [[ $try -gt 1 ]] && say "copy $src from $dev: OK on try $try"
      return 0
    fi
    if [[ $rc == 142 ]]; then
      last="timed out after ${PULL_TIMEOUT:-60} s"
    else
      last=$(echo "$err" | grep -m1 -iE 'error|fail|reason' | cut -c1-200)
    fi
    say "copy $src from $dev FAILED (try $try): $last"
    sleep "${PULL_RETRY_WAIT:-2}"
  done
  rm -f "$dest"
  result "copy-$name" FAIL "log not copied: $src from $dev after 3 tries, last: $last (details in run.log)"
  return 1
}

# pull_optional <device> <source> <destination>: for a file that may legitimately be absent (a rotated
# app-log.1.jsonl): one try, no result line; the destination is removed when it isn't there, never left stale.
pull_optional() {
  devicectl_copy "$1" "$2" "$3" >/dev/null || { rm -f "$3"; return 1; }
}

# Report names only: iOS moves older reports into Retired/ during a run, and the listing's size and date columns
# change with it (build 9 iPhone 12 run 2026-12-26: two old cpu_resource reports and the deliberate crash counted again).
crashes() { xcrun devicectl device info files --device "$1" --domain-type systemCrashLogs 2>/dev/null | grep -i digiscope | awk '{ n = $1; sub(/^.*\//, "", n); print n }' | sort -u; }

# Resource reports (DigiScope.cpu_resource-…, wakeups_resource, diskwrites_resource) are iOS saying the app used too much
# CPU, too many wake-ups or disk writes over a few minutes: not a crash (build 13 regression 2, 2026-12-31: a CPU report
# on the iPhone 12 read as "1 new crash report"). run-all.sh counts them apart with their own result.
is_resource_report() { [[ $1 == *_resource-* ]]; }

# resource_report_line <device> <report name> <copy destination>: copies the report from the device's crash logs (60 s at
# most) and prints summarize-resource-report.py's one line, symbolicated with the run's dSYMs when the UUID matches.
resource_report_line() {
  local dev=$1 name=$2 dest=$3 src
  src=$(xcrun devicectl device info files --device "$dev" --domain-type systemCrashLogs 2>/dev/null |
        awk -v n="$name" '{ p = $1; b = p; sub(/^.*\//, "", b); if (b == n) { print p; exit } }')
  if [[ -n $src ]] && perl -e '$t = shift @ARGV; $pid = fork; if ($pid == 0) { setpgrp(0, 0); exec @ARGV or exit 127 }
           $SIG{ALRM} = sub { kill "KILL", -$pid; exit 142 }; alarm $t; waitpid($pid, 0); exit($? >> 8)' \
       "${PULL_TIMEOUT:-60}" xcrun devicectl device copy from --device "$dev" --domain-type systemCrashLogs \
       --source "$src" --destination "$dest" >/dev/null 2>&1 && [[ -s $dest ]]; then
    python3 -I "$HERE/summarize-resource-report.py" "$dest" "$DERIVED_DATA" "$DERIVED_DATA-uitests"
  else
    echo "resource report (not a crash) $name: not copied from the device (${src:-not in the crash-log list})"
  fi
}

prefs() { pull "$1" "Library/Preferences/$B.plist" "$2"; plutil -p "$2" > "$2.txt" 2>/dev/null; }

# The screens' own keys of a found preferences file, as the app's -diagPutBackKeys JSON, plus every key it had
# ("found"): the app removes saved keys the found state did not have, keys the run created (Astro device run
# 2026-12-14: viewBoost and remoteTimerLoadApplied were left behind).
putback_json() {
  python3 -I - "$1" <<'EOF'
import json, plistlib, sys
keys = ["panelTab", "colourView", "timerSeconds", "remoteTimerSeconds", "cameraLoupe", "remoteLoupe", "cameraLoupeArea",
        "remoteLoupeArea", "cameraFullScreen", "remoteFullScreen", "showGrid", "exposureWarnings", "nightMode",
        "linkLastCamera", "fieldPowerThreshold", "holdHintsShown.v1", "driftArrow",
        "mountingMode.on", "mountingMode.by", "sideButtonsShutter"]
with open(sys.argv[1], "rb") as f:
    p = plistlib.load(f)
print(json.dumps({"present": {k: p[k] for k in keys if k in p}, "absent": [k for k in keys if k not in p],
                  "found": sorted(p)}))
EOF
}

# mounting_on <preferences plist>: prints "on <first asker>" when the saved mounting mode is on, nothing otherwise.
# (The key has a dot in its name, so plutil -extract would read it as a key path.)
mounting_on() {
  python3 -I - "$1" <<'EOF'
import plistlib, sys
try:
    with open(sys.argv[1], "rb") as f:
        p = plistlib.load(f)
except Exception:
    sys.exit()
if p.get("mountingMode.on") is True:
    print("on", p.get("mountingMode.by", "?"))
EOF
}

# mounting_left_on <part>: after each run-all part, the camera phone must not be left in mounting mode. Build 10
# regression (2026-12-26 22:05): the mounting part's UI test pulled down iOS's Notification Centre with a swipe from the
# top edge, its Done hold never reached the app, and mounting mode (saved, so it survives launches by design) blocked
# every later camera test ("camera screen never appeared"); nothing said why. Now: a FAIL line naming the part that
# left it on, then mounting mode is ended (the keys removed by -diagPutBackKeys, the app opened once) and checked again.
mounting_left_on() {
  local part=$1 f="$OUT/mounting-state-after-$1.plist" state
  prefs "$C" "$f" >/dev/null 2>&1 || { say "mounting state after $part: the camera's settings could not be read"; return 0; }
  state=$(mounting_on "$f")
  [[ -z $state ]] && return 0
  say "mounting mode left ON after the $part part (${state#on }); ending it"
  launch "$C" camera -isRemoteMode NO -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
  sleep "${MOUNTING_END_WAIT:-10}"
  prefs "$C" "$f.after" >/dev/null 2>&1
  if [[ -z $(mounting_on "$f.after") ]]; then
    result "mounting-left-on-$part" FAIL "mounting mode was still on after the $part part (first asked by ${state#on }); ended for the next part"
  else
    result "mounting-left-on-$part" FAIL "mounting mode was still on after the $part part (first asked by ${state#on }) and could NOT be ended; later camera tests will fail"
  fi
}

# The setups keys (lists, unreadable copy, "offered" flags) of a found preferences file, as the app's
# -diagPutBackSetups JSON; data values as {"data": "<base64>"}. Build 5: a test launch had added the night
# configurations to the user's setups (worker-astro slot, 2026-12-12 02:13).
putback_setups_json() {
  python3 -I - "$1" <<'EOF'
import base64, json, plistlib, sys
keys = ["setupLibrary", "setupLibrary.unreadable", "nightConfigurationsOffered", "actionConfigurationOffered"]
with open(sys.argv[1], "rb") as f:
    p = plistlib.load(f)
def wrap(v):
    return {"data": base64.b64encode(v).decode()} if isinstance(v, bytes) else v
print(json.dumps({"present": {k: wrap(p[k]) for k in keys if k in p}, "absent": [k for k in keys if k not in p]}))
EOF
}

# Lines of a pulled log written since a UTC time (ISO 8601, e.g. 2026-12-11T19:00:00Z).
# xcui_test <device> <bundle path> <output file> <test id(s)> [env…]: one test-without-building run of DigiScopeUITests
# (needs PROJECT and UIDD; several test ids space-separated run in the same session). When iOS times out enabling
# automation mode (build 9 on the iPhone 13, 2026-12-26 00:00; the passcode sheet, ONE-SESSION.md), the automation
# warm-up's wait runs (uisession.sh: the operator is alerted, up to 15 min) and the run is tried once more into
# <bundle>-retry. Returns xcodebuild's exit status.
xcui_test() {
  local dev=$1 bundle=$2 out=$3 test=$4; shift 4
  ui_session_run "$dev" "$bundle" "$out" "$test" "" "" "$@"
}

log_since() { awk -v t="$2" -F'"time":"' '{ split($2, a, "\""); if (a[1] >= t) print }' "$1"; }

# Fewer XCTest sessions per device and the automation warm-up (uisession.sh, ONE-SESSION.md), from lib.sh's own folder.
if [[ -r "$JS_LIB_DIR/uisession.sh" ]]; then
  source "$JS_LIB_DIR/uisession.sh"
else
  echo "lib.sh: $JS_LIB_DIR/uisession.sh missing: UI test sessions (xcui_test, ui_group) are not available" >&2
fi
