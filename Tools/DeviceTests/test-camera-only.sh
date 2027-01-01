#!/bin/zsh
# File: Tools/DeviceTests/test-camera-only.sh
# Description: Mac regression test: a camera-only run (DEVICE_CAMERA_ONLY=1) never touches the remote. Build 13 gate 3
#              (2027-01-01, extra-20270101-144641) printed "the remote is not touched" and then launched
#              remote_controls_test, remote_plain, remote_for_lucky and remote_for_dark on the config's remote. No device:
#              the scripts run from a temporary copy with a throwaway config, and `xcrun`, `xcodebuild` and `sleep` are
#              stubs first on PATH; every xcrun/xcodebuild call is written to a log. Checks:
#                1. lib.sh's helpers (rem, launch, install_app, push_pair_group, pull, pull_optional, prefs, crashes,
#                   resource_report_line, ui_xcodebuild, ui_group, automation_warmup) do nothing on the remote and say
#                   "SKIP (camera-only run …)"; the same helpers on the camera phone still run;
#                2. the last guard: a direct xcrun / xcodebuild naming the remote is refused and gives a camera-only-guard
#                   FAIL; without DEVICE_CAMERA_ONLY the remote is used as before (the guard is not too wide);
#                3. every part that names the remote (rem, $R) runs end to end in a camera-only run with no call on the
#                   remote and no camera-only-guard FAIL (a part that bypassed the helpers would be caught here);
#                4. source scan: no part calls xcrun/xcodebuild past the guard (command/builtin/absolute path/exec).
#              Also run by Tools/run-mac-checks.sh (CameraOnly).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-aa3393fb1cae6c56d)
# Created: 2027-01-01
# CAMERA_ONLY_TEST_SOURCE=<folder>: test the scripts of another tree (e.g. an older commit's Tools/DeviceTests, to show
# this test fails where the defect is).
HERE="${CAMERA_ONLY_TEST_SOURCE:-${0:A:h}}"
TMP=$(mktemp -d /tmp/justscope-camera-only-test.XXXXXX)
mkdir -p "$TMP/tools" "$TMP/bin" "$TMP/out"
# The whole folder (the parts read their checks and helpers next to themselves), without the local config.
for f in "$HERE"/*.sh "$HERE"/*.py; do [[ ${f:t} == config.local.sh ]] || cp "$f" "$TMP/tools/"; done
U="co$$-$RANDOM"
CAM="$U-cam" REM="$U-rem"
cat > "$TMP/tools/config.local.sh" <<EOF
CAMERA_ID=$CAM
REMOTE_ID=$REM
OFF_LIMITS_IDS=""
BUNDLE_ID=test.bundle
DERIVED_DATA=$TMP/dd
RESULTS_DIR=$TMP/out
CAMERA_LINK_NAME=test
EOF
cat > "$TMP/bin/xcrun" <<'EOF'
#!/bin/zsh
echo "xcrun $*" >> "$STUB_CALLS"
case "$*" in
  *"lockState"*) echo "passcodeRequired: false" ;;
  *"copy from"*) d=${@[$((${@[(i)--destination]} + 1))]}; : > "$d" ;;
esac
exit 0
EOF
cat > "$TMP/bin/xcodebuild" <<'EOF'
#!/bin/zsh
echo "xcodebuild $*" >> "$STUB_CALLS"
exit 0
EOF
printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/sleep"
chmod +x "$TMP/bin/xcrun" "$TMP/bin/xcodebuild" "$TMP/bin/sleep"
export PATH="$TMP/bin:$PATH" STUB_CALLS="$TMP/out/calls.log"
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
clean_env() { env -u JUSTSCOPE_TEST_LOCK_OWNER -u JUSTSCOPE_TEST_PAIR_GROUP -u JUSTSCOPE_TEST_CAMERA_ID -u JUSTSCOPE_TEST_REMOTE_ID \
  -u JUSTSCOPE_TEST_DERIVED_DATA -u OUT -u DEVICE_CAMERA_ONLY -u DEVICE_SUITE -u JUSTSCOPE_ALLOW_OPERATOR_PHONE "$@"; }
# Lines of the call log that name the remote (as an argument, or as id=<remote>).
remote_calls() { grep -E -- "(^| |=)$REM( |\$)" "$STUB_CALLS" 2>/dev/null; }

# 1 + 2. The helpers, one by one, on the remote and on the camera phone.
cat > "$TMP/tools/probe-helpers.sh" <<'EOF'
source "${0:A:h}/lib.sh"
PROJECT=/nonexistent; UIDD=/nonexistent
rem remote_probe_step 5 -diagX YES
launch "$R" remote -isRemoteMode YES
install_app "$R" /nonexistent/Build/Products/Release-iphoneos/DigiScope.app remote
push_pair_group "$R" remote "token"
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/remote.jsonl" && echo "PULL-REMOTE-RETURNED-OK"
pull_optional "$R" Documents/Diagnostics/log.1.jsonl "$OUT/remote.1.jsonl"
prefs "$R" "$OUT/remote.plist"
crashes "$R"
resource_report_line "$R" DigiScope.cpu_resource-x.ips "$OUT/r.ips"
ui_xcodebuild "$R" "$OUT/r.xcresult" "$OUT/r.txt" SomeTests/testOne
ui_group "$R" remote "$OUT" remote-session "" a=SomeTests/testOne
automation_warmup "$R" remote
echo "HELPERS-DONE"
# The camera phone: still used.
launch "$C" camera -isRemoteMode NO
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/camera.jsonl"
EOF
cat > "$TMP/tools/probe-direct.sh" <<'EOF'
source "${0:A:h}/lib.sh"
xcrun devicectl device install app --device "$R" /nonexistent.app && echo "DIRECT-XCRUN-RAN"
xcodebuild -project x -scheme y -destination "id=$R" test-without-building && echo "DIRECT-XCODEBUILD-RAN"
echo "DIRECT-DONE"
EOF
: > "$STUB_CALLS"
out=$(clean_env OUT="$TMP/out/h" DEVICE_CAMERA_ONLY=1 zsh "$TMP/tools/probe-helpers.sh" 2>&1); rc=$?
check "camera-only: the helper probe ran to the end" '[[ $out == *HELPERS-DONE* ]]'
check "camera-only: no helper touched the remote (no xcrun/xcodebuild call names it)" '[[ -z $(remote_calls) ]]'
check "camera-only: rem says SKIP naming camera-only" 'grep -q "remote: remote_probe_step SKIP (camera-only run (DEVICE_CAMERA_ONLY=1)" "$TMP/out/h/run.log"'
check "camera-only: a launch, install and copy on the remote say SKIP" 'grep -q "remote launch SKIP" "$TMP/out/h/run.log" && grep -q "remote: install .* SKIP" "$TMP/out/h/run.log" && grep -q "remote: copy Documents/Diagnostics/log.jsonl SKIP" "$TMP/out/h/run.log"'
check "camera-only: a copy from the remote returns failure and writes no FAIL line" '[[ $out != *PULL-REMOTE-RETURNED-OK* ]] && ! grep -q "copy-remote.jsonl FAIL" "$TMP/out/h/results.txt" 2>/dev/null'
check "camera-only: UI sessions and the warm-up on the remote say SKIP" 'grep -q "remote: UI test session (SomeTests/testOne) SKIP" "$TMP/out/h/run.log" && grep -q "remote: UI test group remote-session SKIP" "$TMP/out/h/run.log" && grep -q "remote: automation warm-up SKIP" "$TMP/out/h/run.log"'
check "camera-only: the camera phone is still launched and copied from" 'grep -q "process launch --device $CAM" "$STUB_CALLS" && grep -q "copy from --device $CAM" "$STUB_CALLS"'
check "camera-only: the remote's lock is not taken" '[[ ! -f /tmp/justscope-devicetest-$REM.lock ]]'

: > "$STUB_CALLS"
out=$(clean_env OUT="$TMP/out/d" DEVICE_CAMERA_ONLY=1 zsh "$TMP/tools/probe-direct.sh" 2>&1)
check "last guard: a direct xcrun on the remote is refused" '[[ $out != *DIRECT-XCRUN-RAN* && $out == *DIRECT-DONE* ]]'
check "last guard: a direct xcodebuild on the remote is refused" '[[ $out != *DIRECT-XCODEBUILD-RAN* ]]'
check "last guard: nothing reached the remote" '[[ -z $(remote_calls) ]]'
check "last guard: says BLOCKED [CAMERA_ONLY_REMOTE] and FAILs camera-only-guard" 'grep -q "BLOCKED \[CAMERA_ONLY_REMOTE\]" "$TMP/out/d/run.log" && grep -q "^camera-only-guard FAIL" "$TMP/out/d/results.txt"'

# Not camera-only: the remote is used as before.
: > "$STUB_CALLS"
out=$(clean_env OUT="$TMP/out/n" zsh "$TMP/tools/probe-direct.sh" 2>&1)
clean_env OUT="$TMP/out/n2" zsh -c "source $TMP/tools/lib.sh; rem remote_probe_step 0" >/dev/null 2>&1
check "full run: direct xcrun and xcodebuild on the remote run" '[[ $out == *DIRECT-XCRUN-RAN* && $out == *DIRECT-XCODEBUILD-RAN* ]]'
check "full run: rem launches the remote" 'grep -q "process launch --device $REM" "$STUB_CALLS"'

# 3. Every part that names the remote, end to end in a camera-only run. Each part gets 180 s; the process group is
# killed after that and counted as a FAIL.
parts=()
for f in "$HERE"/*.sh; do
  n=${f:t}
  [[ $n == (lib.sh|uisession.sh|run-all.sh|config.example.sh|config.local.sh|test-*.sh) ]] && continue
  grep -q 'source "${0:A:h}/lib.sh"' "$f" || continue
  grep -qE '(^|[^a-zA-Z_])rem |"\$R"|\$R\b' "$f" && parts+=("$n")
done
check "the part list is not empty (found ${#parts} parts naming the remote)" '(( ${#parts} >= 20 ))'
for p in $parts; do
  : > "$STUB_CALLS"
  args=(); [[ $p == link.sh ]] && args=(1 mc)
  perl -e '$t = shift @ARGV; $pid = fork; if ($pid == 0) { setpgrp(0, 0); exec @ARGV or exit 127 }
           $SIG{ALRM} = sub { kill "KILL", -$pid; exit 142 }; alarm $t; waitpid($pid, 0); exit($? >> 8)' \
    180 env -u JUSTSCOPE_TEST_LOCK_OWNER -u JUSTSCOPE_TEST_PAIR_GROUP -u JUSTSCOPE_TEST_CAMERA_ID -u JUSTSCOPE_TEST_REMOTE_ID \
    -u JUSTSCOPE_TEST_DERIVED_DATA -u DEVICE_SUITE OUT="$TMP/out/part-${p:r}" DEVICE_CAMERA_ONLY=1 \
    zsh "$TMP/tools/$p" $args > "$TMP/out/part-${p:r}.txt" 2>&1
  prc=$?
  rc_calls=$(remote_calls | head -3)
  check "part ${p:r}: no call on the remote in a camera-only run${rc_calls:+ (got: $rc_calls)}" '[[ -z $rc_calls ]]'
  check "part ${p:r}: no camera-only-guard FAIL (the part needs no bypass)" '! grep -q "^camera-only-guard FAIL" "$TMP/out/part-${p:r}/results.txt" 2>/dev/null'
  check "part ${p:r}: finished within 180 s (exit $prc)" '[[ $prc != 142 ]]'
done
# The three parts of the gate-3 report: a remote SKIP line, and their camera steps still launched.
for p in controls lucky dark; do
  check "part $p: says its remote steps are SKIP (camera-only)" 'grep -qE "remote: .* SKIP \(camera-only run|SKIP camera-only run" "$TMP/out/part-$p/run.log" "$TMP/out/part-$p/results.txt" 2>/dev/null'
  check "part $p: launched the camera phone" 'grep -q "camera: " "$TMP/out/part-$p/run.log"'
done
check "part controls: the remote sweep is a SKIP result, the camera sweep a verdict" 'grep -q "^controls-remote SKIP camera-only run" "$TMP/out/part-controls/results.txt" && grep -qE "^controls-camera (PASS|FAIL)" "$TMP/out/part-controls/results.txt"'

# 4. Source scan: nothing calls xcrun / xcodebuild past lib.sh's guard.
bypass=$(grep -nE '(command|builtin|exec)[[:space:]]+(xcrun|xcodebuild)|/usr/bin/(xcrun|xcodebuild)' "$HERE"/*.sh | grep -vE '^[^:]*/(lib\.sh|test-[^/]*\.sh):')
check "source scan: no part calls xcrun/xcodebuild past the camera-only guard${bypass:+ ($bypass)}" '[[ -z $bypass ]]'

rm -f /tmp/justscope-devicetest-$CAM.lock /tmp/justscope-devicetest-$REM.lock
echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED") (outputs in $TMP/out)"
exit $((fails > 0))
