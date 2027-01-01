#!/bin/zsh
# File: Tools/DeviceTests/uisession.sh
# Description: Fewer XCTest sessions per device and an automation warm-up (Tools/DeviceTests/ONE-SESSION.md). Sourced by
#              lib.sh, so every part has it.
#              Why: each `xcodebuild test-without-building` starts a new XCUITest runner, and iOS/iPadOS turns UI
#              automation on for it. When iOS decides its last permission has expired (after a restart, an update or some
#              hours; the device need not be locked) it shows "Enter iPad Passcode for XCTest — Enable UI Automation", and
#              XCTest gives up after about 60 s ("Timed out while enabling automation mode"). One session per part and per
#              language/orientation meant the operator stood by the iPad for the whole run.
#              What this file gives the parts:
#                ui_build <log>                 build-for-testing once per run (run-all.sh builds and exports
#                                               JUSTSCOPE_UI_BUILT; parts then skip their own build)
#                automation_warmup <dev> <role> the tiny AutomationReadyTests run; if iOS waits for the passcode (or nothing
#                                               starts within AUTOMATION_START_SECONDS, default 20), a loud message, a Mac
#                                               notification and sound, and a line in /tmp/iphonescope-device-attention.txt,
#                                               then it keeps trying for up to AUTOMATION_WAIT_MINUTES (default 15)
#                ui_group <dev> <role> <dir> <session> <hook> name=test … [-- env…]
#                                               every listed test in ONE session (ONESESSION=0: one session per test, the
#                                               old way); per test afterwards: <dir>/<name>.txt (its part of the output),
#                                               UI_RC[name], UI_BUNDLE[name], UI_START[name], UI_END[name]; <hook> <name>
#                                               <test> is called as each test ends (while the next one runs: copy logs
#                                               only, never launch the app on that device)
#                ui_session_run …               one session, with the warm-up's wait and one retry when iOS timed out
#                onesession_pairs <part> <role> the name=test lists of the parts (one place, used by the parts and the plan)
#                onesession_plan <parts>        `run-all.sh --dry-run`: the planned xcodebuild runs per device
#              ONESESSION_DRY_RUN=1: xcodebuild runs are printed (and written to $OUT/dry-run-plan.txt), not started.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession)
# Created: 2026-12-29
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               b13 layout fixes): the dry-run plan strips every pair name ((@) inside the quotes)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only runs start no UI session, group or warm-up on the remote

ONESESSION=${ONESESSION:-1}
ONESESSION_DRY_RUN=${ONESESSION_DRY_RUN:-0}
DEVICE_ATTENTION_FILE=${DEVICE_ATTENTION_FILE:-/tmp/iphonescope-device-attention.txt}
AUTOMATION_WAIT_MINUTES=${AUTOMATION_WAIT_MINUTES:-15}
AUTOMATION_START_SECONDS=${AUTOMATION_START_SECONDS:-20}
AUTOMATION_REMIND_SECONDS=${AUTOMATION_REMIND_SECONDS:-120}
AUTOMATION_RETRY_WAIT=${AUTOMATION_RETRY_WAIT:-5}
# A try still waiting this long past the deadline is stopped (xcodebuild normally gives up by itself).
AUTOMATION_KILL_GRACE_SECONDS=${AUTOMATION_KILL_GRACE_SECONDS:-90}
# What xcodebuild prints while iOS waits for the passcode or has given up waiting. The device's own log says its daemon
# "requires authentication to enable automation mode"; xcodebuild says "Timed out while enabling automation mode" after
# about 60 s and sometimes "Unlock <device> to Continue" while the sheet is up.
AUTOMATION_AUTH_PATTERN=${AUTOMATION_AUTH_PATTERN:-'requires authentication|enabling automation mode|Enable UI Automation|[Uu]nlock .* to [Cc]ontinue|[Pp]asscode'}
export ONESESSION ONESESSION_DRY_RUN
typeset -gA UI_RC UI_BUNDLE UI_START UI_END UI_HOOKED JS_DEVICE_LABEL JS_DEVICE_KIND JS_NO_AUTOMATION
UI_LAST_RC=0; UI_LAST_BUNDLE=""
: ${PROJECT:="$HERE/../../DigiScope.xcodeproj"}
: ${UIDD:="$DERIVED_DATA-uitests"}

# --- Device names for the operator's messages ------------------------------------------------------------------------

# device_names <udid>: fills JS_DEVICE_LABEL (e.g. "iPad Air") and JS_DEVICE_KIND ("iPad", "iPhone") from devicectl's
# list (read-only). DEVICE_LABEL_OVERRIDE / DEVICE_KIND_OVERRIDE (tests) skip devicectl.
device_names() {
  local dev=$1 line
  [[ -n ${JS_DEVICE_LABEL[$dev]:-} ]] && return 0
  if [[ -n ${DEVICE_LABEL_OVERRIDE:-} ]]; then
    JS_DEVICE_LABEL[$dev]=$DEVICE_LABEL_OVERRIDE; JS_DEVICE_KIND[$dev]=${DEVICE_KIND_OVERRIDE:-device}; return 0
  fi
  line=$(xcrun devicectl list devices --json-output /dev/stdout 2>/dev/null | python3 -I -c 'import json,re,sys
try: d=json.load(sys.stdin)
except ValueError: sys.exit()
for x in d.get("result",{}).get("devices",[]):
    h=x.get("hardwareProperties",{})
    if h.get("udid")==sys.argv[1]:
        name=re.sub(r"\s*\(.*\)$","",h.get("marketingName","") or "")
        print(name+"\t"+(h.get("deviceType","") or "")); break' "$dev")
  JS_DEVICE_LABEL[$dev]=${${line%%$'\t'*}:-the test device}
  JS_DEVICE_KIND[$dev]=${${line#*$'\t'}:-device}
  [[ $line != *$'\t'* ]] && JS_DEVICE_KIND[$dev]=device
}

# device_attention <message>: the operator must do something at a device. A loud block in the terminal and run.log, a
# line in $DEVICE_ATTENTION_FILE (time, message, run), a Mac notification and a sound.
device_attention() {
  local msg=$1 stamp
  stamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  print -r -- ""
  print -r -- "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
  print -r -- "!!  $msg"
  print -r -- "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
  print -r -- ""
  print -r -- "== ATTENTION $msg $stamp" >> "$OUT/run.log"
  print -r -- "$stamp $msg (run $OUT)" >> "$DEVICE_ATTENTION_FILE"
  osascript -e "display notification \"${msg//\"/'}\" with title \"justScope device tests\" sound name \"Glass\"" >/dev/null 2>&1 &
  afplay /System/Library/Sounds/Glass.aiff >/dev/null 2>&1 &
}

# --- Building ----------------------------------------------------------------------------------------------------------

ui_build_cmd() {
  print -r -- xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
    -derivedDataPath "$UIDD" build-for-testing
}

# ui_build <log>: build-for-testing into $UIDD, unless this run built it already (JUSTSCOPE_UI_BUILT, set by run-all.sh).
ui_build() {
  local log=$1
  if [[ -n ${JUSTSCOPE_UI_BUILT:-} && ( -d "$UIDD/Build/Products" || $ONESESSION_DRY_RUN == 1 ) ]]; then
    print -r -- "UI tests already built for this run ($JUSTSCOPE_UI_BUILT); not built again" > "$log"
    return 0
  fi
  if [[ $ONESESSION_DRY_RUN == 1 ]]; then
    print -r -- "DRY-RUN build once: $(ui_build_cmd)" | tee -a "$OUT/dry-run-plan.txt"
    : > "$log"; return 0
  fi
  xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
    -derivedDataPath "$UIDD" build-for-testing > "$log" 2>&1
}

# --- One xcodebuild session --------------------------------------------------------------------------------------------

# ui_stamp <marks file>: passes xcodebuild's output through unchanged and writes "<UTC time>\t<line>" to the marks file
# for each "Test Case … started|passed|failed|skipped" line, so each test's time window is known afterwards.
ui_stamp() {
  perl -MPOSIX -ne 'BEGIN { $| = 1; open(M, ">>", shift @ARGV) or die "marks: $!"; select((select(M), $| = 1)[0]) }
    print;
    print M strftime("%Y-%m-%dT%H:%M:%S", gmtime), "\t", $_ if /Test Case .*\x27 (started|passed|failed|skipped)/;' "$1"
}

# ui_xcodebuild <dev> <bundle> <out> <tests> [env…]: one test-without-building run of the tests (space-separated
# "Class" or "Class/method") into <out> (+ <out>.marks). Returns xcodebuild's exit status.
ui_xcodebuild() {
  local dev=$1 bundle=$2 out=$3 tests=$4; shift 4
  local -a only cmd; local t
  # Camera-only run (lib.sh): no UI test session on the remote.
  if is_remote_dev "$dev"; then remote_skip "UI test session ($tests)"; : > "$out"; : > "$out.marks"; return 1; fi
  for t in ${=tests}; do only+=("-only-testing:DigiScopeUITests/$t"); done
  cmd=(xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$dev"
       -derivedDataPath "$UIDD" -resultBundlePath "$bundle" test-without-building $only)
  if [[ $ONESESSION_DRY_RUN == 1 ]]; then
    device_names "$dev"
    print -r -- "DRY-RUN session on ${JS_DEVICE_LABEL[$dev]} ($dev): ${(j: :)${(@q-)@}}${@:+ }${(j: :)${(@q-)cmd}}" | tee -a "$OUT/dry-run-plan.txt"
    : > "$out"; : > "$out.marks"; return 0
  fi
  : > "$out.marks"
  env "$@" $cmd 2>&1 | ui_stamp "$out.marks" > "$out"
  return ${pipestatus[1]}
}

# ui_key <test id>: the text xcodebuild names that test (or class) by, e.g. "[DigiScopeUITests.LayoutMatrixUITests testCameraScreens_cs]".
ui_key() {
  if [[ $1 == */* ]]; then print -r -- "[DigiScopeUITests.${1%%/*} ${1#*/}]"; else print -r -- "[DigiScopeUITests.$1 "; fi
}

# ui_segment <session output> <test id>: the test's own lines (from its "started" to its "passed/failed/skipped"; every
# test of a class for a class id). The whole output when the test never started, so "enabling automation mode" and
# build or install errors stay visible to the part's checks.
ui_segment() {
  local key; key=$(ui_key "$2")
  awk -v key="$key" '
    FNR == NR { if (index($0, key) && $0 ~ /\x27 started/) found = 1; next }
    !found { print; next }
    index($0, key) && $0 ~ /\x27 started/ { inside = 1 }
    inside { print }
    inside && index($0, key) && $0 ~ /\x27 (passed|failed|skipped)/ { inside = 0 }
  ' "$1" "$1"
}

# ui_test_rc <session output> <test id>: 0 when it passed or was skipped and nothing of it failed, 1 when it failed or
# never ran.
ui_test_rc() {
  local key; key=$(ui_key "$2")
  awk -v key="$key" '
    index($0, key) && /\x27 failed/ { bad = 1 }
    index($0, key) && /\x27 (passed|skipped)/ { ok = 1 }
    END { exit !(ok && !bad) }' "$1"
}

# ui_window <marks> <test id>: "<start> <end>" (UTC, seconds) of the test; the end is now when no end mark was written.
ui_window() {
  local key; key=$(ui_key "$2")
  awk -F'\t' -v key="$key" -v now="$(date -u +%Y-%m-%dT%H:%M:%S)" '
    index($2, key) && $2 ~ /\x27 started/ && s == "" { s = $1 }
    index($2, key) && $2 ~ /\x27 (passed|failed|skipped)/ { e = $1 }
    END { if (s == "") s = now; if (e == "") e = now; print s, e }' "$1"
}

# log_window <jsonl> <start> <end>: lines whose "time" lies in the window (seconds resolution, both ends included).
log_window() { awk -v s="$2" -v e="$3" -F'"time":"' '{ split($2, a, "\""); t = substr(a[1], 1, 19); if (t >= s && t <= e) print }' "$1"; }

# --- The automation warm-up and the wait for the passcode --------------------------------------------------------------

# automation_warmup <dev> <role> [reason]: runs AutomationReadyTests until it passes, up to AUTOMATION_WAIT_MINUTES. Alerts
# the operator when xcodebuild shows iOS waiting for authentication, or nothing started within AUTOMATION_START_SECONDS,
# and again every AUTOMATION_REMIND_SECONDS. Each detected signal is written with its time to $OUT/automation-<role>.log.
# Result line automation-ready-<role> PASS|FAIL. Returns 0 when automation is on.
automation_warmup() {
  local dev=$1 role=$2 reason=${3:-warm-up}
  local t0=$SECONDS deadline=$(( AUTOMATION_WAIT_MINUTES * 60 )) try=0 alerted=0 last_alert=0 asked=0
  local out bundle pid rc attempt started sig seen lock msg firsterr=""
  local log="$OUT/automation-$role.log"
  if is_remote_dev "$dev"; then remote_skip "automation warm-up"; return 1; fi
  device_names "$dev"
  msg="${JS_DEVICE_LABEL[$dev]} needs your passcode for automated testing: type it on the ${JS_DEVICE_KIND[$dev]} now"
  if [[ $ONESESSION_DRY_RUN == 1 ]]; then
    ui_xcodebuild "$dev" "$OUT/automation-ready-$role.xcresult" "$OUT/automation-ready-$role.txt" AutomationReadyTests/testAutomationReady
    print -r -- "DRY-RUN   (warm-up: if iOS waits for the passcode, the operator sees: \"$msg\"; waits up to $AUTOMATION_WAIT_MINUTES min)" | tee -a "$OUT/dry-run-plan.txt"
    return 0
  fi
  say "automation warm-up on the $role (${JS_DEVICE_LABEL[$dev]}, $reason)"
  while true; do
    try=$(( try + 1 ))
    out="$OUT/automation-ready-$role-$reason-$try.txt"; bundle="$OUT/automation-ready-$role-$reason-$try.xcresult"
    ui_xcodebuild "$dev" "$bundle" "$out" AutomationReadyTests/testAutomationReady &
    pid=$!; attempt=$SECONDS; started=0; seen=""
    while kill -0 $pid 2>/dev/null; do
      sleep 1
      grep -q "Test Case .*testAutomationReady.* started" "$out" 2>/dev/null && started=1
      sig=$(grep -m1 -E "$AUTOMATION_AUTH_PATTERN" "$out" 2>/dev/null | cut -c1-200)
      if [[ -n $sig && $sig != $seen ]]; then
        seen=$sig; asked=1
        print -r -- "$(date -u +%Y-%m-%dT%H:%M:%SZ) $role try $try: $sig" >> "$log"
      fi
      if (( ! started )) && { [[ -n $sig ]] || (( SECONDS - attempt >= AUTOMATION_START_SECONDS )); }; then
        if (( ! alerted )); then
          lock=$(xcrun devicectl device info lockState --device "$dev" 2>&1 | grep -m1 -o "passcodeRequired: [a-z]*")
          print -r -- "$(date -u +%Y-%m-%dT%H:%M:%SZ) $role try $try: automation not started after $(( SECONDS - attempt )) s (${sig:-no signal in the xcodebuild output yet}; ${lock:-lock state unknown})" >> "$log"
          device_attention "$msg"; alerted=1; last_alert=$SECONDS
        elif (( SECONDS - last_alert >= AUTOMATION_REMIND_SECONDS )); then
          device_attention "$msg (still waiting, $(( (SECONDS - t0) / 60 )) of $AUTOMATION_WAIT_MINUTES min)"; last_alert=$SECONDS
        fi
      fi
      # xcodebuild usually gives up by itself about 60 s after it began waiting, but on 2026-12-31 a try on the locked
      # iPhone 13 waited 70 min (the deadline was only checked between tries). So past the deadline plus a grace
      # period the try is stopped, logged, and the deadline check below ends the wait.
      if (( SECONDS - t0 >= deadline + AUTOMATION_KILL_GRACE_SECONDS )); then
        print -r -- "$(date -u +%Y-%m-%dT%H:%M:%SZ) $role try $try: still waiting $(( SECONDS - t0 )) s, past the $AUTOMATION_WAIT_MINUTES min deadline: stopping this try" >> "$log"
        # The try is a background subshell; stop its children (xcodebuild) first, or they outlive it.
        pkill -TERM -P $pid 2>/dev/null; kill $pid 2>/dev/null; sleep 2
        pkill -KILL -P $pid 2>/dev/null; kill -9 $pid 2>/dev/null
        break
      fi
    done
    wait $pid; rc=$?
    if [[ $rc == 0 ]] && grep -q "UISIM AutomationReady PASS" "$out"; then
      say "automation on for the $role after $(( SECONDS - t0 )) s (try $try)"
      print -r -- "$(date -u +%Y-%m-%dT%H:%M:%SZ) $role: automation on after $(( SECONDS - t0 )) s, try $try" >> "$log"
      (( alerted )) && print -r -- "$(date -u +%Y-%m-%dT%H:%M:%SZ) ${JS_DEVICE_LABEL[$dev]}: automated testing allowed, thank you; no need to stay by it (run $OUT)" >> "$DEVICE_ATTENTION_FILE"
      (( alerted )) && say "${JS_DEVICE_LABEL[$dev]}: automated testing allowed; the run goes on by itself"
      result "automation-ready-$role" PASS "$reason: automation on after $(( SECONDS - t0 )) s, try $try$( (( asked )) && echo '; iOS asked for the passcode first')"
      return 0
    fi
    # Not an automation problem (no signal, nothing started): a build, install or device error. Three tries, then stop.
    if [[ -z $seen ]] && ! grep -q "enabling automation mode" "$out"; then
      [[ -z $firsterr ]] && firsterr=$(grep -m1 -E "error:|Error|failed" "$out" | cut -c1-200)
      if (( try >= 3 && ! alerted )); then
        result "automation-ready-$role" FAIL "$reason: the warm-up test did not run three times, not an automation prompt: ${firsterr:-exit $rc} ($out)"
        return 1
      fi
    fi
    if (( SECONDS - t0 >= deadline )); then
      print -r -- "$(date -u +%Y-%m-%dT%H:%M:%SZ) ${JS_DEVICE_LABEL[$dev]}: gave up after $AUTOMATION_WAIT_MINUTES min without the passcode (run $OUT)" >> "$DEVICE_ATTENTION_FILE"
      result "automation-ready-$role" FAIL "$reason: automation not on after $AUTOMATION_WAIT_MINUTES min, $try tries; ${seen:-no authentication signal}; $log"
      return 1
    fi
    sleep "$AUTOMATION_RETRY_WAIT"
  done
}

# --- Running tests in sessions ------------------------------------------------------------------------------------------

# ui_session_run <dev> <bundle> <out> <tests> <hook> <pairs> [env…]: one session. While it runs, <hook> <name> <test> is
# called as each test ends (pairs: space-separated name=test); afterwards for every test not yet hooked. When iOS timed
# out enabling automation mode before any test started, the warm-up's wait runs (it alerts the operator) and the session
# is tried once more into <bundle>-retry. Sets UI_LAST_RC and UI_LAST_BUNDLE.
ui_session_run() {
  local dev=$1 bundle=$2 out=$3 tests=$4 hook=$5 pairs=$6; shift 6
  local role=remote pid p lock
  [[ $dev == "$C" ]] && role=camera
  UI_LAST_BUNDLE=$bundle
  # The passcode was not entered within the wait earlier in this part: the device's later sessions are not started (each
  # would wait the full time again). The text keeps "enabling automation mode", which the parts' checks look for.
  if [[ -n ${JS_NO_AUTOMATION[$dev]:-} ]]; then
    print -r -- "not run: UI automation would not start on this device earlier in this run (${JS_NO_AUTOMATION[$dev]}; Timed out while enabling automation mode)" > "$out"
    : > "$out.marks"; UI_LAST_RC=1
    if [[ -n $hook ]]; then for p in ${=pairs}; do UI_HOOKED[${p%%=*}]=1; $hook "${p%%=*}" "${p#*=}"; done; fi
    return 1
  fi
  ui_session_once "$dev" "$bundle" "$out" "$tests" "$hook" "$pairs" "$@"
  if [[ $ONESESSION_DRY_RUN != 1 ]] && grep -q "enabling automation mode" "$out" && ! grep -q "Test Case .* started" "$out"; then
    say "UI automation did not start for ${tests// /, } on the $role; waiting for it, then trying once more"
    mv "$out" "$out.first-try"
    if automation_warmup "$dev" "$role" "retry-${${bundle:t:r}//[^A-Za-z0-9-]/}"; then
      UI_LAST_BUNDLE="$bundle-retry"
      ui_session_once "$dev" "$bundle-retry" "$out" "$tests" "$hook" "$pairs" "$@"
    else
      mv "$out.first-try" "$out"
      JS_NO_AUTOMATION[$dev]="the passcode was not entered within $AUTOMATION_WAIT_MINUTES min"
      lock=$(xcrun devicectl device info lockState --device "$dev" 2>&1 | grep -o "passcodeRequired: [a-z]*")
      say "UI automation would not start for ${tests// /, } (${lock:-lock state unknown}): the passcode was not entered on the $role within $AUTOMATION_WAIT_MINUTES min; other causes: the device asleep, its battery very low, a dialog on screen, or Settings → Developer → Enable UI Automation off"
    fi
  fi
  if [[ -n $hook ]]; then
    for p in ${=pairs}; do [[ -n ${UI_HOOKED[${p%%=*}]:-} ]] || { UI_HOOKED[${p%%=*}]=1; $hook "${p%%=*}" "${p#*=}"; }; done
  fi
  return $UI_LAST_RC
}

# ui_session_once: the run itself, with the end-of-test watcher (see ui_session_run).
ui_session_once() {
  local dev=$1 bundle=$2 out=$3 tests=$4 hook=$5 pairs=$6; shift 6
  local pid p name key seen_ends=0 n
  : > "$out"; : > "$out.marks"
  ui_xcodebuild "$dev" "$bundle" "$out" "$tests" "$@" &
  pid=$!
  if [[ -n $hook ]]; then
    while kill -0 $pid 2>/dev/null; do
      sleep 2
      n=$(grep -cE "\x27 (passed|failed|skipped)" "$out.marks" 2>/dev/null)
      (( n > seen_ends )) || continue
      seen_ends=$n
      for p in ${=pairs}; do
        name=${p%%=*}; [[ -n ${UI_HOOKED[$name]:-} ]] && continue
        # A class id ends with its last test: hooked after the session.
        [[ ${p#*=} == */* ]] || continue
        key=$(ui_key "${p#*=}")
        if grep -F "$key" "$out.marks" | grep -qE "\x27 (passed|failed|skipped)"; then UI_HOOKED[$name]=1; $hook "$name" "${p#*=}"; fi
      done
    done
  fi
  wait $pid
  UI_LAST_RC=$?
  return $UI_LAST_RC
}

# ui_group <dev> <role> <dir> <session name> <hook or ""> name=test … [-- env…]: see the file header.
ui_group() {
  local dev=$1 role=$2 dir=$3 sess=$4 hook=$5; shift 5
  local -a pairs envs; local p name test w tests=""
  if is_remote_dev "$dev"; then remote_skip "UI test group $sess"; return 1; fi
  while (( $# )); do
    if [[ $1 == -- ]]; then shift; envs=("$@"); break; fi
    pairs+=("$1"); shift
  done
  for p in $pairs; do UI_HOOKED[${p%%=*}]=""; tests+="${tests:+ }${p#*=}"; done
  if [[ $ONESESSION == 1 ]]; then
    say "one UI test session on the $role: ${#pairs} tests ($sess)"
    ui_session_run "$dev" "$dir/$sess.xcresult" "$dir/$sess.txt" "$tests" "$hook" "${(j: :)pairs}" $envs
    for p in $pairs; do
      name=${p%%=*}; test=${p#*=}
      ui_segment "$dir/$sess.txt" "$test" > "$dir/$name.txt"
      ui_test_rc "$dir/$sess.txt" "$test"; UI_RC[$name]=$?
      [[ $ONESESSION_DRY_RUN == 1 ]] && UI_RC[$name]=0
      UI_BUNDLE[$name]=$UI_LAST_BUNDLE
      w=$(ui_window "$dir/$sess.txt.marks" "$test"); UI_START[$name]=${w% *}; UI_END[$name]=${w#* }
    done
  else
    for p in $pairs; do
      name=${p%%=*}; test=${p#*=}
      say "UI test session on the $role: $name"
      ui_session_run "$dev" "$dir/$name.xcresult" "$dir/$name.txt" "$test" "$hook" "$p" $envs
      ui_test_rc "$dir/$name.txt" "$test"; UI_RC[$name]=$?
      [[ $ONESESSION_DRY_RUN == 1 ]] && UI_RC[$name]=0
      UI_BUNDLE[$name]=$UI_LAST_BUNDLE
      w=$(ui_window "$dir/$name.txt.marks" "$test"); UI_START[$name]=${w% *}; UI_END[$name]=${w#* }
    done
  fi
}

# --- The parts' test lists (one place) and the dry-run plan --------------------------------------------------------------

# onesession_pairs <part> <role>: the part's name=test pairs, one per line. layoutmatrix reads LM_LANGS and
# LM_ORIENTATIONS (default "en cs", "sideways upright").
onesession_pairs() {
  local part=$1 role=$2 l o t
  case $part:$role in
    layoutmatrix:camera) for l in ${=${LM_LANGS:-en cs}}; do print -r -- "camera-$l=LayoutMatrixUITests/testCameraScreens_$l"; done ;;
    layoutmatrix:remote)
      for o in ${=${LM_ORIENTATIONS:-sideways upright}}; do for l in ${=${LM_LANGS:-en cs}}; do
        print -r -- "remote-$l-$o=LayoutMatrixUITests/testRemoteScreens_${l}_$o"; done; done ;;
    ui:camera)
      for t in FocusExposureColour ZoomShootScreen HumanMistakes EmptyAreas RandomSession; do
        print -r -- "ui-camera-$t=CameraPhoneUserTests/test$t"; done
      print -r -- "ui-camera-LoupeHit=LoupeHitTests/testControlsReactWithLoupeOnEverywhere" ;;
    ui:remote)
      print -r -- "ui-remote-sideways-FramingEdit=FramingEditTests/testConnectedRemoteFramingEdit"
      for o in sideways upright; do for t in FocusExposureColour ZoomShootScreen HumanMistakes EmptyAreas; do
        print -r -- "ui-remote-$o-$t=RemoteUserTests/test${t}_$o"; done; done
      print -r -- "ui-remote-sideways-RandomSession=RemoteUserTests/testRandomSession_sideways" ;;
    crashlog:camera) print -r -- "ui-crashlog=CrashLoggingTests" ;;
    reviewselect:camera) print -r -- "ui-reviewselect=ReviewSelectDeviceTests" ;;
    mounting:camera) print -r -- "mounting-touch=MountingUITests/testMountingScreenIgnoresTouches" ;;
    holdsthemes:camera)
      grep -oE '^[[:space:]]*func test[A-Za-z0-9_]*\(' "${JS_REPO_ROOT:-$HERE/../..}/DigiScopeUITests/HoldsThemesUserTests.swift" \
        | sed -E 's/^[[:space:]]*func //; s/\($//' | grep -v '^testRemote' | while read -r t; do print -r -- "ui-holds-$t=HoldsThemesUserTests/$t"; done ;;
    linkstop:remote) print -r -- "ui-linkstop=LinkStopTests" ;;
  esac
}

# onesession_uses_ui <parts>: true when one of the parts starts UI test sessions.
onesession_uses_ui() {
  local t
  for t in ${=1}; do case $t in layoutmatrix|ui|crashlog|reviewselect|mounting|holdsthemes|linkstop|script:*) return 0 ;; esac; done
  return 1
}

# onesession_plan <parts> <camera only 0|1>: prints the planned xcodebuild runs per device and how many automation
# sessions each device starts, now and the old way (one per part and combination). Nothing is started.
onesession_plan() {
  local parts=$1 camera_only=${2:-0} t role dev n_old n_new pairs line
  typeset -A old new
  old=(camera 0 remote 0); new=(camera 1 remote 1)
  (( camera_only )) && new[remote]=0
  print -r -- "== one-session plan for: $parts (ONESESSION=$ONESESSION)" | tee -a "$OUT/dry-run-plan.txt"
  ui_build "$OUT/ui-build.txt"
  automation_warmup "$C" camera
  (( camera_only )) || automation_warmup "$R" remote
  for t in ${=parts}; do
    for role in camera remote; do
      [[ $role == remote ]] && (( camera_only )) && continue
      dev=$C; [[ $role == remote ]] && dev=$R
      pairs=(${(f)"$(onesession_pairs "$t" "$role")"})
      (( ${#pairs} )) || continue
      if [[ $t == linkstop ]]; then
        print -r -- "DRY-RUN   (linkstop: skipped when the remote is an iPad, which has no camera role; counted below as if it runs)" | tee -a "$OUT/dry-run-plan.txt"
      fi
      print -r -- "-- part $t, $role: ${#pairs} tests" | tee -a "$OUT/dry-run-plan.txt"
      case $t in
        layoutmatrix|ui)
          # One run per combination before; one per device now (ONESESSION=0: as before).
          old[$role]=$(( old[$role] + ${#pairs} ))
          if [[ $ONESESSION == 1 ]]; then new[$role]=$(( new[$role] + 1 )); else new[$role]=$(( new[$role] + ${#pairs} )); fi
          ui_group "$dev" "$role" "$OUT" "plan-$t-$role" "" $pairs ;;
        *)
          # Already one run (its class, or its list) between the part's own device steps: one session, now with the wait.
          old[$role]=$(( old[$role] + 1 )); new[$role]=$(( new[$role] + 1 ))
          ui_xcodebuild "$dev" "$OUT/plan-$t-$role.xcresult" "$OUT/plan-$t-$role.txt" "${(j: :)${(@)pairs#*=}}" ;;
      esac
    done
  done
  for role in camera remote; do
    [[ $role == remote ]] && (( camera_only )) && continue
    print -r -- "== $role: ${new[$role]} automation sessions (warm-up included); one per part and combination it was ${old[$role]}" | tee -a "$OUT/dry-run-plan.txt"
  done
}
