#!/bin/zsh
# File: Tools/DeviceTests/test-off-limits.sh
# Description: Mac regression test for lib.sh's refusal of off-limits devices (build 13 gate, 2027-01-01: worker
#              checkouts copied a local config naming the iPad Pro, which the operator keeps out of testing, as the remote
#              and the operator's own iPhone 13 as the camera). No device: lib.sh is sourced from a temporary folder with
#              throwaway configs and fake IDs; `xcrun` is a stub first on PATH that lists two fake devices with their
#              models and records every other call. Checks: a config without OFF_LIMITS_IDS stops (exit 2) and says how
#              to add it; an off-limits ID as CAMERA_ID, REMOTE_ID, JUSTSCOPE_TEST_REMOTE_ID or another JUSTSCOPE_TEST_*_ID
#              stops (exit 2), also in a camera-only run, naming the variable and the model; an operator's phone stops
#              unless the run sets JUSTSCOPE_ALLOW_OPERATOR_PHONE=1 (a line in the config does not allow it); a clean
#              config starts. Every refusal happens before a device is claimed (no lock file) or touched (no launch,
#              copy or install).
#              Also run by Tools/run-mac-checks.sh (OffLimits).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-aa3393fb1cae6c56d)
# Created: 2027-01-01
HERE="${0:A:h}"
TMP=$(mktemp -d /tmp/justscope-off-limits-test.XXXXXX)
mkdir -p "$TMP/tools" "$TMP/bin" "$TMP/out"
cp "$HERE/lib.sh" "$HERE/uisession.sh" "$TMP/tools/"
U="ol$$-$RANDOM"
CAM="$U-cam" REM="$U-rem" PRO="$U-pro" OPH="$U-oph"
cat > "$TMP/bin/xcrun" <<'EOF'
#!/bin/zsh
if [[ "$*" == *"list devices"* ]]; then
  print -r -- "{\"result\":{\"devices\":[{\"hardwareProperties\":{\"udid\":\"$STUB_PRO\",\"marketingName\":\"iPad Pro (test model)\"}},{\"hardwareProperties\":{\"udid\":\"$STUB_OPH\",\"marketingName\":\"iPhone 13 (test model)\"}}]}}"
  exit 0
fi
echo "xcrun $*" >> "$STUB_CALLS"
exit 0
EOF
chmod +x "$TMP/bin/xcrun"
cat > "$TMP/tools/probe.sh" <<'EOF'
source "${0:A:h}/lib.sh"
echo "STARTED"
launch "$C" camera -isRemoteMode NO
EOF
export PATH="$TMP/bin:$PATH" STUB_CALLS="$TMP/out/calls.log" STUB_PRO="$PRO" STUB_OPH="$OPH"
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
clean_env() { env -u JUSTSCOPE_TEST_LOCK_OWNER -u JUSTSCOPE_TEST_PAIR_GROUP -u JUSTSCOPE_TEST_CAMERA_ID -u JUSTSCOPE_TEST_REMOTE_ID \
  -u JUSTSCOPE_TEST_DERIVED_DATA -u OUT -u DEVICE_CAMERA_ONLY -u JUSTSCOPE_ALLOW_OPERATOR_PHONE -u JUSTSCOPE_TEST_EXTRA_ID "$@"; }
# config <camera> <remote> <extra lines…>
config() {
  local cam=$1 rem=$2; shift 2
  { print -r -- "CAMERA_ID=$cam"; print -r -- "REMOTE_ID=$rem"; print -r -- "BUNDLE_ID=test.bundle"
    print -r -- "DERIVED_DATA=/nonexistent"; print -r -- "RESULTS_DIR=$TMP/out"; print -r -- "CAMERA_LINK_NAME=test"
    for l in "$@"; do print -r -- "$l"; done } > "$TMP/tools/config.local.sh"
}
# run <name> [env…]: runs the probe; sets rc, out, log (its run.log).
run() {
  local name=$1; shift
  : > "$STUB_CALLS"
  out=$(clean_env OUT="$TMP/out/$name" "$@" zsh "$TMP/tools/probe.sh" 2>&1); rc=$?
  log=$(cat "$TMP/out/$name/run.log" 2>/dev/null)
}
untouched() { [[ ! -s $STUB_CALLS && ! -f /tmp/justscope-devicetest-$CAM.lock && ! -f /tmp/justscope-devicetest-$REM.lock \
  && ! -f /tmp/justscope-devicetest-$PRO.lock && ! -f /tmp/justscope-devicetest-$OPH.lock ]]; }
LISTS=("OFF_LIMITS_IDS=\"$U-other $PRO\"" "OPERATOR_PHONE_IDS=\"$OPH\"")

config "$CAM" "$REM"
run missing
check "a config without OFF_LIMITS_IDS stops with exit 2" '[[ $rc == 2 && $out != *STARTED* ]]'
check "it says [OFF_LIMITS_MISSING] and how to add the line" '[[ $log == *"STOP [OFF_LIMITS_MISSING]"* && $log == *"Add the line OFF_LIMITS_IDS="* && $log == *config.example.sh* ]]'
check "nothing was claimed or touched" 'untouched'

config "$CAM" "$PRO" $LISTS
run remote-pro
check "the off-limits device as REMOTE_ID stops with exit 2" '[[ $rc == 2 && $out != *STARTED* ]]'
check "the line names REMOTE_ID, the model and why" '[[ $log == *"STOP [OFF_LIMITS_DEVICE]: REMOTE_ID is $PRO (iPad Pro (test model)), a device that is off-limits for tests"* ]]'
check "nothing was claimed or touched" 'untouched'
run remote-pro-camera-only DEVICE_CAMERA_ONLY=1
check "also in a camera-only run (the config still names it)" '[[ $rc == 2 && $log == *"OFF_LIMITS_DEVICE"* ]] && untouched'

config "$CAM" "$REM" $LISTS
run env-remote-pro JUSTSCOPE_TEST_REMOTE_ID=$PRO
check "the off-limits device as JUSTSCOPE_TEST_REMOTE_ID stops with exit 2, named" '[[ $rc == 2 && $log == *"JUSTSCOPE_TEST_REMOTE_ID is $PRO (iPad Pro (test model))"* ]] && untouched'
run env-camera-pro JUSTSCOPE_TEST_CAMERA_ID=$PRO
check "the off-limits device as JUSTSCOPE_TEST_CAMERA_ID stops with exit 2" '[[ $rc == 2 && $log == *"JUSTSCOPE_TEST_CAMERA_ID is $PRO"* ]] && untouched'
run env-extra-pro JUSTSCOPE_TEST_EXTRA_ID=$PRO
check "the off-limits device as any other JUSTSCOPE_TEST_*_ID stops with exit 2" '[[ $rc == 2 && $log == *"JUSTSCOPE_TEST_EXTRA_ID is $PRO"* ]] && untouched'

config "$OPH" "$REM" $LISTS
run operator
check "the operator's phone as CAMERA_ID stops with exit 2" '[[ $rc == 2 && $out != *STARTED* ]]'
check "the line says [OPERATOR_PHONE], the model and how to allow it" '[[ $log == *"STOP [OPERATOR_PHONE]: CAMERA_ID is $OPH (iPhone 13 (test model)), the operator'"'"'s own phone"* && $log == *"JUSTSCOPE_ALLOW_OPERATOR_PHONE=1"* ]]'
check "nothing was claimed or touched" 'untouched'
run operator-allowed JUSTSCOPE_ALLOW_OPERATOR_PHONE=1
check "JUSTSCOPE_ALLOW_OPERATOR_PHONE=1 for the run allows it, and says so" '[[ $rc == 0 && $out == *STARTED* && $log == *"operator'"'"'s phone allowed for this run"* ]]'
rm -f /tmp/justscope-devicetest-$OPH.lock /tmp/justscope-devicetest-$REM.lock
config "$OPH" "$REM" $LISTS "JUSTSCOPE_ALLOW_OPERATOR_PHONE=1" "export JUSTSCOPE_ALLOW_OPERATOR_PHONE=1"
run operator-config
check "JUSTSCOPE_ALLOW_OPERATOR_PHONE=1 in the config does not allow it" '[[ $rc == 2 && $log == *"OPERATOR_PHONE"* ]] && untouched'

config "$CAM" "$REM" $LISTS
run clean
check "a clean config with both lists starts and launches the camera" '[[ $rc == 0 && $out == *STARTED* ]] && grep -q "process launch --device $CAM" "$STUB_CALLS"'
config "$CAM" "$REM" 'OFF_LIMITS_IDS=""'
run empty
check "OFF_LIMITS_IDS=\"\" (none) starts" '[[ $rc == 0 && $out == *STARTED* ]]'

rm -f /tmp/justscope-devicetest-$CAM.lock /tmp/justscope-devicetest-$REM.lock /tmp/justscope-devicetest-$OPH.lock /tmp/justscope-devicetest-$PRO.lock
echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED") (outputs in $TMP/out)"
exit $((fails > 0))
