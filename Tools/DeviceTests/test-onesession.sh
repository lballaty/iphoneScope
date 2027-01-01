#!/bin/zsh
# File: Tools/DeviceTests/test-onesession.sh
# Description: Mac regression test for uisession.sh (ONE-SESSION.md: one XCTest session per device and the automation
#              warm-up). No device: lib.sh and uisession.sh are sourced from a temporary folder with a throwaway config,
#              and `xcodebuild`, `xcrun`, `osascript` and `afplay` are stubs first on PATH. Checks:
#                - each listed test's part of a session's output, its pass/fail and its time window are found;
#                - ui_group runs all tests in ONE xcodebuild run (ONESESSION=0: one per test), calls the hook once per
#                  test as it ends, and a failed test fails only itself;
#                - the warm-up, when iOS waits for the passcode: the plain message, the attention file line, a
#                  notification and a sound, the signal written with its time, then PASS once automation starts;
#                - the warm-up gives up with a FAIL line after its wait, and a later session on that device is not started;
#                - a session that timed out enabling automation waits through the warm-up and is tried once more;
#                - every test the parts list (onesession_pairs) exists in DigiScopeUITests, so no session asks for a
#                  test that is not there;
#                - run-all.sh --dry-run prints the plan and the session counts and starts nothing.
#              Also run by Tools/run-mac-checks.sh (OneSession).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession)
# Created: 2026-12-29
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               b13 layout fixes): the plan lists holds-themes' 4 tests with bare ids
HERE="${0:A:h}"
ROOT="${HERE:h:h}"
TMP=$(mktemp -d)
mkdir -p "$TMP/tools" "$TMP/bin" "$TMP/out"
cp "$HERE/lib.sh" "$TMP/tools/lib.sh"
cp "$HERE/uisession.sh" "$TMP/tools/uisession.sh"
U="t$$-$RANDOM"
cat > "$TMP/tools/config.local.sh" <<EOF
CAMERA_ID=$U-cam
REMOTE_ID=$U-rem
OFF_LIMITS_IDS=""
BUNDLE_ID=test.bundle
DERIVED_DATA=$TMP/dd
RESULTS_DIR=$TMP/out
CAMERA_LINK_NAME=test
EOF
# xcodebuild stub: one "Test Case" pair per -only-testing id (a class id gets one method "testOne"). STUB_MODE:
#   pass        every test passes
#   failsecond  the second listed test fails
#   prompt      the first STUB_PROMPT_RUNS runs wait STUB_PROMPT_SECONDS, print the authentication line and time out
#               (as iOS does while the passcode sheet is up), later runs pass
cat > "$TMP/bin/xcodebuild" <<'EOF'
#!/bin/zsh
n=$(( $(cat "$STUB_DIR/xcodebuild.count" 2>/dev/null || echo 0) + 1 )); echo $n > "$STUB_DIR/xcodebuild.count"
echo "$*" >> "$STUB_DIR/xcodebuild.calls"
if [[ $STUB_MODE == prompt && $n -le ${STUB_PROMPT_RUNS:-1} ]]; then
  echo "Testing started"
  sleep ${STUB_PROMPT_SECONDS:-3}
  echo "testmanagerd: requires authentication to enable automation mode"
  echo "xcodebuild: error: The test runner failed to initialize for UI testing. (Underlying Error: Timed out while enabling automation mode.)"
  exit 65
fi
i=0; rc=0
for a in "$@"; do
  [[ $a == -only-testing:* ]] || continue
  id=${a#-only-testing:DigiScopeUITests/}; i=$(( i + 1 ))
  if [[ $id == */* ]]; then cls=${id%%/*} m=${id#*/}; else cls=$id m=testOne; fi
  echo "Test Case '-[DigiScopeUITests.$cls $m]' started."
  echo "UISIM $cls $m line $i"
  [[ $m == testAutomationReady ]] && echo "UISIM AutomationReady PASS – automation mode on: stub"
  sleep 1
  if [[ $STUB_MODE == failsecond && $i == 2 ]]; then
    echo "Test Case '-[DigiScopeUITests.$cls $m]' failed (1.0 seconds)."; rc=65
  else
    echo "Test Case '-[DigiScopeUITests.$cls $m]' passed (1.0 seconds)."
  fi
done
exit $rc
EOF
cat > "$TMP/bin/xcrun" <<'EOF'
#!/bin/zsh
echo "$*" >> "$STUB_DIR/xcrun.calls"
[[ "$*" == *lockState* ]] && echo "passcodeRequired: false"
exit 0
EOF
printf '#!/bin/zsh\necho "$*" >> "$STUB_DIR/osascript.calls"\n' > "$TMP/bin/osascript"
printf '#!/bin/zsh\necho "$*" >> "$STUB_DIR/afplay.calls"\n' > "$TMP/bin/afplay"
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH" STUB_DIR="$TMP/out" JS_NO_DEVICE_LOCKS=1 JS_REPO_ROOT="$ROOT"
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
clean_env() { env -u JUSTSCOPE_TEST_LOCK_OWNER -u JUSTSCOPE_TEST_PAIR_GROUP -u JUSTSCOPE_TEST_CAMERA_ID -u JUSTSCOPE_TEST_REMOTE_ID \
  -u JUSTSCOPE_TEST_DERIVED_DATA -u OUT -u ONESESSION -u ONESESSION_DRY_RUN -u JUSTSCOPE_UI_BUILT "$@"; }
reset_stub() { : > "$TMP/out/xcodebuild.calls"; rm -f "$TMP/out/xcodebuild.count"; : > "$TMP/out/osascript.calls"; : > "$TMP/out/afplay.calls"; }

# 1. Segments, pass/fail and windows of one session.
cat > "$TMP/tools/t1.sh" <<'EOF'
source "${0:A:h}/lib.sh"
hook() { echo "$1 $2" >> "$OUT/hook.calls"; }
ui_group "$C" camera "$OUT" sess hook a=LayoutMatrixUITests/testCameraScreens_en b=LayoutMatrixUITests/testCameraScreens_cs c=CrashLoggingTests
for n in a b c; do echo "$n rc=${UI_RC[$n]} start=${UI_START[$n]} end=${UI_END[$n]} bundle=${UI_BUNDLE[$n]:t}"; done
EOF
reset_stub
out=$(clean_env OUT="$TMP/out/t1" STUB_MODE=failsecond DEVICE_ATTENTION_FILE="$TMP/out/attention.txt" zsh "$TMP/tools/t1.sh" 2>&1)
check "one xcodebuild run for three tests" '[[ $(cat $TMP/out/xcodebuild.count) == 1 ]] && grep -q "testCameraScreens_cs.*CrashLoggingTests" $TMP/out/xcodebuild.calls'
check "each test's part of the output is its own" 'grep -q "testCameraScreens_en line 1" $TMP/out/t1/a.txt && ! grep -q "testCameraScreens_cs" $TMP/out/t1/a.txt && grep -q "CrashLoggingTests testOne" $TMP/out/t1/c.txt'
check "a failed test fails only itself" '[[ $out == *"a rc=0"* && $out == *"b rc=1"* && $out == *"c rc=0"* ]]'
check "time windows from the marks" '[[ $out =~ "a rc=0 start=20[0-9-]+T[0-9:]+ end=20[0-9-]+T[0-9:]+ bundle=sess.xcresult" ]]'
check "the hook is called once per test" '[[ $(wc -l < $TMP/out/t1/hook.calls) -eq 3 ]] && [[ $(sort -u $TMP/out/t1/hook.calls | wc -l) -eq 3 ]]'
check "the raw session output is kept" 'grep -q "^Test Case" $TMP/out/t1/sess.txt && [[ $(grep -c started $TMP/out/t1/sess.txt.marks) == 3 ]]'

# 2. ONESESSION=0: one run per test, as before.
reset_stub
out=$(clean_env OUT="$TMP/out/t2" ONESESSION=0 STUB_MODE=pass zsh "$TMP/tools/t1.sh" 2>&1)
check "ONESESSION=0 runs one session per test" '[[ $(cat $TMP/out/xcodebuild.count) == 3 && -f $TMP/out/t2/b.txt && $out == *"b rc=0"*"bundle=b.xcresult"* ]]'

# 3. The warm-up while iOS waits for the passcode, then automation starts.
cat > "$TMP/tools/t3.sh" <<'EOF'
source "${0:A:h}/lib.sh"
automation_warmup "$R" remote; echo "warmup rc=$?"
EOF
reset_stub; : > "$TMP/out/attention.txt"
out=$(clean_env OUT="$TMP/out/t3" STUB_MODE=prompt STUB_PROMPT_RUNS=1 STUB_PROMPT_SECONDS=3 AUTOMATION_START_SECONDS=2 AUTOMATION_RETRY_WAIT=0 \
  DEVICE_LABEL_OVERRIDE="iPad Air" DEVICE_KIND_OVERRIDE=iPad DEVICE_ATTENTION_FILE="$TMP/out/attention.txt" zsh "$TMP/tools/t3.sh" 2>&1)
MSG="iPad Air needs your passcode for automated testing: type it on the iPad now"
check "the operator's message is printed loudly" '[[ $out == *"!!  $MSG"* ]]'
check "the attention file has the message with the time" 'grep -qE "^20[0-9-]+T[0-9:]+Z $MSG" $TMP/out/attention.txt'
check "a Mac notification and a sound" 'grep -q "display notification \"$MSG\"" $TMP/out/osascript.calls && grep -q Glass $TMP/out/afplay.calls'
check "the authentication signal is logged with its time" 'grep -qE "^20[0-9-]+T[0-9:]+Z remote try 1: testmanagerd: requires authentication" $TMP/out/t3/automation-remote.log'
check "PASS once automation starts, on the second try" '[[ $out == *"warmup rc=0"* ]] && grep -q "automation-ready-remote PASS .*try 2; iOS asked for the passcode first" $TMP/out/t3/results.txt'
check "the attention file says when it is no longer needed" 'grep -q "automated testing allowed" $TMP/out/attention.txt'

# 4. Nobody types the passcode: FAIL after the wait; the device's next session is not started.
cat > "$TMP/tools/t4.sh" <<'EOF'
source "${0:A:h}/lib.sh"
xcui_test "$C" "$OUT/x.xcresult" "$OUT/x.txt" CrashLoggingTests; echo "first rc=$?"
calls=$(cat "$STUB_DIR/xcodebuild.count")
xcui_test "$C" "$OUT/y.xcresult" "$OUT/y.txt" ReviewSelectDeviceTests; echo "second rc=$? calls-before=$calls calls-after=$(cat "$STUB_DIR/xcodebuild.count")"
EOF
reset_stub
out=$(clean_env OUT="$TMP/out/t4" STUB_MODE=prompt STUB_PROMPT_RUNS=99 STUB_PROMPT_SECONDS=1 AUTOMATION_START_SECONDS=1 AUTOMATION_RETRY_WAIT=0 \
  AUTOMATION_WAIT_MINUTES=0.05 DEVICE_LABEL_OVERRIDE="iPhone 12" DEVICE_KIND_OVERRIDE=iPhone DEVICE_ATTENTION_FILE="$TMP/out/attention.txt" zsh "$TMP/tools/t4.sh" 2>&1)
check "FAIL after the wait, naming it" 'grep -q "automation-ready-camera FAIL .*automation not on after 0.05 min" $TMP/out/t4/results.txt && [[ $out == *"first rc=65"* ]]'
check "the timed-out output is kept for the part's checks" 'grep -q "enabling automation mode" $TMP/out/t4/x.txt'
check "the next session on that device is not started" '[[ $out =~ "second rc=1 calls-before=([0-9]+) calls-after=([0-9]+)" && ${match[1]} == ${match[2]} ]] && grep -q "enabling automation mode" $TMP/out/t4/y.txt'

# 4b. A try that never ends by itself (2026-12-31: the locked iPhone 13 waited 70 of 15 min): stopped past the deadline.
cat > "$TMP/tools/t4b.sh" <<'EOF'
source "${0:A:h}/lib.sh"
automation_warmup "$C" camera; echo "warmup rc=$?"
EOF
reset_stub
t4b=$SECONDS
out=$(clean_env OUT="$TMP/out/t4b" STUB_MODE=prompt STUB_PROMPT_RUNS=99 STUB_PROMPT_SECONDS=60 AUTOMATION_START_SECONDS=1 AUTOMATION_RETRY_WAIT=0 \
  AUTOMATION_WAIT_MINUTES=0.05 AUTOMATION_KILL_GRACE_SECONDS=1 DEVICE_LABEL_OVERRIDE="iPhone 13" DEVICE_KIND_OVERRIDE=iPhone DEVICE_ATTENTION_FILE="$TMP/out/attention.txt" zsh "$TMP/tools/t4b.sh" 2>&1)
check "a try hanging past the deadline is stopped and the wait FAILs ($(( SECONDS - t4b )) s)" '[[ $out == *"warmup rc=1"* ]] && (( SECONDS - t4b < 30 )) && grep -q "stopping this try" $TMP/out/t4b/automation-camera.log && grep -q "automation-ready-camera FAIL .*automation not on after 0.05 min" $TMP/out/t4b/results.txt'

# 5. A session that timed out enabling automation waits, then is tried once more (into <bundle>-retry).
cat > "$TMP/tools/t5.sh" <<'EOF'
source "${0:A:h}/lib.sh"
xcui_test "$C" "$OUT/z.xcresult" "$OUT/z.txt" "MountingUITests/testMountingScreenIgnoresTouches"; echo "rc=$? bundle=${UI_LAST_BUNDLE:t}"
EOF
reset_stub
out=$(clean_env OUT="$TMP/out/t5" STUB_MODE=prompt STUB_PROMPT_RUNS=1 STUB_PROMPT_SECONDS=1 AUTOMATION_START_SECONDS=1 AUTOMATION_RETRY_WAIT=0 \
  DEVICE_LABEL_OVERRIDE="iPhone 12" DEVICE_KIND_OVERRIDE=iPhone DEVICE_ATTENTION_FILE="$TMP/out/attention.txt" zsh "$TMP/tools/t5.sh" 2>&1)
check "retried after the wait and passed" '[[ $out == *"rc=0 bundle=z.xcresult-retry"* ]] && grep -q "testMountingScreenIgnoresTouches.* passed" $TMP/out/t5/z.txt'

# 6. Every test the parts list exists in the UI test sources.
missing=""
for part role in layoutmatrix camera layoutmatrix remote ui camera ui remote crashlog camera reviewselect camera mounting camera holdsthemes camera linkstop remote; do
  for p in ${(f)"$(HERE=$HERE zsh -c 'source "$1"; onesession_pairs "$2" "$3"' _ "$HERE/uisession.sh" $part $role)"}; do
    id=${p#*=}; cls=${id%%/*}
    if [[ $id == */* ]]; then grep -rqE "func ${id#*/}\(" "$ROOT/DigiScopeUITests" || missing+=" $id"
    else grep -rqE "class $cls\b" "$ROOT/DigiScopeUITests" || missing+=" $id"; fi
  done
done
grep -rqE "func testAutomationReady\(" "$ROOT/DigiScopeUITests" || missing+=" AutomationReadyTests/testAutomationReady"
check "every planned test exists in DigiScopeUITests${missing:+ (missing:$missing)}" '[[ -z $missing ]]'

# 7. run-all.sh --dry-run: the plan and the counts, nothing started.
mkdir -p "$TMP/tools2"
for f in run-all.sh lib.sh uisession.sh; do cp "$HERE/$f" "$TMP/tools2/$f"; done
cp "$TMP/tools/config.local.sh" "$TMP/tools2/config.local.sh"
reset_stub
out=$(clean_env OUT="$TMP/out/t7" zsh "$TMP/tools2/run-all.sh" --dry-run 2>&1)
check "dry run starts no xcodebuild and no device command" '[[ ! -s $TMP/out/xcodebuild.calls ]] && ! grep -qE "install|launch|copy" $TMP/out/xcrun.calls 2>/dev/null'
check "dry run: camera 7 sessions (was 12), remote 4 (was 15)" '[[ $out == *"camera: 7 automation sessions"*"it was 12"* && $out == *"remote: 4 automation sessions"*"it was 15"* ]]'
check "dry run lists the remote's ten UI tests in one run" 'grep "plan-ui-remote.xcresult" $TMP/out/t7/dry-run-plan.txt | grep -o "only-testing" | wc -l | grep -q 10'
# Build 13 device run (2026-12-31): holds-themes joined its test list before stripping the names, so 3 of its 4
# -only-testing ids kept "ui-holds-…=" and matched no test. Every planned id must be a bare Class/test.
check "dry run: holds-themes lists its 4 camera tests, none with a pair name left in" 'l=$(grep "plan-holdsthemes-camera.xcresult" $TMP/out/t7/dry-run-plan.txt); [[ $(grep -o "only-testing:DigiScopeUITests/HoldsThemesUserTests/test" <<< "$l" | wc -l) -ge 4 && $l != *"=HoldsThemes"* ]]'
check "holds-themes.sh strips every pair name (@)" 'grep -qF "\${(j: :)\${(@)pairs#*=}}" $HERE/holds-themes.sh'
out=$(clean_env OUT="$TMP/out/t7b" ONESESSION=0 zsh "$TMP/tools2/run-all.sh" --dry-run 2>&1)
check "dry run with ONESESSION=0 shows the old count" '[[ $out == *"camera: 13 automation sessions"* ]]'

echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED")"
exit $((fails > 0))
