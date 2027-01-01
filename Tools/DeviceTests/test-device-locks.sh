#!/bin/zsh
# File: Tools/DeviceTests/test-device-locks.sh
# Description: Mac regression test for running two device test runs at once (operator 2026-12-27: "testing simultaneous
#              devices in parallel"): lib.sh's lock per device and its pair group. No device: lib.sh is sourced from a
#              temporary folder with throwaway configs, and `xcrun` is a stub first on PATH that records app launches and
#              file copies. Checks: a second run on a device a live run holds stops (exit 4) and says so; a run on other
#              devices starts; a part started by the run (same lock owner) shares its locks; a lock left by an ended run is
#              taken over; the run's locks are gone when it ends; two runs get different pair groups, a part keeps its
#              run's group, and launches and installs pass it (-diagPairGroup, test-pair-group.txt; empty at hand-back).
#              Also run by Tools/run-mac-checks.sh (DeviceLocks).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairgroups)
# Created: 2026-12-27
HERE="${0:A:h}"
TMP=$(mktemp -d)
mkdir -p "$TMP/tools" "$TMP/bin" "$TMP/out"
cp "$HERE/lib.sh" "$TMP/tools/lib.sh"
# Device IDs unique to this test run, so a parallel test or a real run never shares a lock with it.
U="t$$-$RANDOM"
cat > "$TMP/tools/config.local.sh" <<EOF
CAMERA_ID=$U-cam1
REMOTE_ID=$U-rem1
OFF_LIMITS_IDS=""
BUNDLE_ID=test.bundle
DERIVED_DATA=/nonexistent
RESULTS_DIR=$TMP/out
CAMERA_LINK_NAME=test
EOF
cat > "$TMP/bin/xcrun" <<'EOF'
#!/bin/zsh
[[ "$*" == *"process launch"* ]] && echo "$*" >> "$STUB_LOG"
if [[ "$*" == *"copy to"* ]]; then
  src=${@[$((${@[(i)--source]} + 1))]}
  echo "copy-to [$(cat "$src")] $*" >> "$STUB_LOG"
fi
exit 0
EOF
chmod +x "$TMP/bin/xcrun"
# hold.sh: a run that sources lib.sh, writes its group and pid, and waits until told to end.
cat > "$TMP/tools/hold.sh" <<'EOF'
source "${0:A:h}/lib.sh"
echo "$$ $JUSTSCOPE_TEST_PAIR_GROUP" > "$HOLD_INFO"
while [[ ! -f $HOLD_END ]]; do sleep 0.2; done
EOF
# probe.sh: sources lib.sh, says it started, prints its group, launches and installs once.
cat > "$TMP/tools/probe.sh" <<'EOF'
source "${0:A:h}/lib.sh"
echo "STARTED group=$JUSTSCOPE_TEST_PAIR_GROUP"
launch "$C" camera -isRemoteMode NO
install_app "$C" /nonexistent/Build/Products/Release-iphoneos/DigiScope.app camera >/dev/null
install_app "$C" /nonexistent/Build/Products/Release-iphoneos/DigiScope.app camera closed >/dev/null
EOF
export PATH="$TMP/bin:$PATH" STUB_LOG="$TMP/out/stub.log" HOLD_INFO="$TMP/out/hold.info" HOLD_END="$TMP/out/hold.end"
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
clean_env() { env -u JUSTSCOPE_TEST_LOCK_OWNER -u JUSTSCOPE_TEST_PAIR_GROUP -u JUSTSCOPE_TEST_CAMERA_ID -u JUSTSCOPE_TEST_REMOTE_ID \
  -u JUSTSCOPE_TEST_DERIVED_DATA -u OUT "$@"; }

# Run A holds cam1 + rem1.
clean_env OUT="$TMP/out/a" zsh "$TMP/tools/hold.sh" &
for i in {1..50}; do [[ -s $HOLD_INFO ]] && break; sleep 0.1; done
read A_PID A_GROUP < "$HOLD_INFO"
check "run A started and locked its devices" '[[ -n $A_PID && -f /tmp/justscope-devicetest-$U-cam1.lock && $(cat /tmp/justscope-devicetest-$U-cam1.lock) == $A_PID ]]'

# Run B on the same camera: refused.
out=$(clean_env OUT="$TMP/out/b" zsh "$TMP/tools/probe.sh" 2>&1); rc=$?
check "a second run on a held device stops with exit 4" '[[ $rc == 4 ]]'
check "it says the device is in use by another run" 'grep -q "in use by another test run" <<< "$out" || grep -q "in use by another test run" "$TMP/out/b/run.log"'
check "it did not launch anything" '[[ ! -f $STUB_LOG ]] || ! grep -q "process launch" "$STUB_LOG"'

# Run C on other devices: starts, and has another group than A.
out=$(clean_env OUT="$TMP/out/c" JUSTSCOPE_TEST_CAMERA_ID=$U-cam2 JUSTSCOPE_TEST_REMOTE_ID=$U-rem2 zsh "$TMP/tools/probe.sh" 2>&1); rc=$?
C_GROUP=$(grep -o 'group=[^ ]*' <<< "$out" | cut -d= -f2)
check "a run on other devices starts" '[[ $rc == 0 && $out == *STARTED* ]]'
check "two runs get two pair groups" '[[ -n $C_GROUP && -n $A_GROUP && $C_GROUP != $A_GROUP ]]'
check "launches pass the pair group of the run" 'grep -q -- "-diagPairGroup $C_GROUP" "$STUB_LOG"'
check "an install copies the group file with the token" 'grep -q "^copy-to \[$C_GROUP\] .*test-pair-group.txt" "$STUB_LOG"'
check "the hand-back copies an empty group file" 'grep -q "^copy-to \[\] .*test-pair-group.txt" "$STUB_LOG"'
check "run C released its locks when it ended" '[[ ! -f /tmp/justscope-devicetest-$U-cam2.lock && ! -f /tmp/justscope-devicetest-$U-rem2.lock ]]'

# A part of run A (same lock owner and group, as run-all.sh's parts): shares the locks and the group.
: > "$STUB_LOG"
out=$(clean_env OUT="$TMP/out/a" JUSTSCOPE_TEST_LOCK_OWNER=$A_PID JUSTSCOPE_TEST_PAIR_GROUP=$A_GROUP zsh "$TMP/tools/probe.sh" 2>&1); rc=$?
check "a part of the run shares its locks" '[[ $rc == 0 && $out == *STARTED* ]]'
check "a part keeps the pair group of the run" 'grep -q -- "-diagPairGroup $A_GROUP" "$STUB_LOG"'
check "the part left the lock of run A in place" '[[ $(cat /tmp/justscope-devicetest-$U-cam1.lock 2>/dev/null) == $A_PID ]]'

# Run A ends: its locks go.
touch "$HOLD_END"; wait
check "run A released its locks when it ended" '[[ ! -f /tmp/justscope-devicetest-$U-cam1.lock && ! -f /tmp/justscope-devicetest-$U-rem1.lock ]]'

# A lock left by an ended process is taken over.
echo 999999 > /tmp/justscope-devicetest-$U-cam1.lock
out=$(clean_env OUT="$TMP/out/d" zsh "$TMP/tools/probe.sh" 2>&1); rc=$?
check "a lock left by an ended run is taken over" '[[ $rc == 0 && $out == *STARTED* ]] && grep -q "left by an ended run" "$TMP/out/d/run.log"'
check "and released at the end" '[[ ! -f /tmp/justscope-devicetest-$U-cam1.lock ]]'

echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED")"
exit $((fails > 0))
