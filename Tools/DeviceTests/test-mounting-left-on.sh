#!/bin/zsh
# File: Tools/DeviceTests/test-mounting-left-on.sh
# Description: Mac regression test for lib.sh's mounting_left_on (build 10 regression 2026-12-26: the mounting part left
#              the camera phone in mounting mode, which is saved and survives launches, and every later camera test failed
#              with "camera screen never appeared"). No device: lib.sh is sourced from a temporary folder with a throwaway
#              config, and `xcrun` is a stub first on PATH that hands out a preferences file with mounting mode on or off
#              and records app launches. Checks: off is silent (no result line, no launch); on is a FAIL naming the part
#              and who first asked, and the app is opened with -diagPutBackKeys removing mountingMode.on and .by; when it
#              stays on, the FAIL says it could not be ended. Also run by Tools/run-mac-checks.sh (DeviceTestScripts).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 regression fixes)
# Created: 2026-12-27
HERE="${0:A:h}"
TMP=$(mktemp -d)
mkdir -p "$TMP/tools" "$TMP/bin" "$TMP/out"
cp "$HERE/lib.sh" "$TMP/tools/lib.sh"
cat > "$TMP/tools/config.local.sh" <<'EOF'
CAMERA_ID=test-camera
REMOTE_ID=test-remote
OFF_LIMITS_IDS=""
BUNDLE_ID=test.bundle
DERIVED_DATA=/nonexistent
RESULTS_DIR=/nonexistent
CAMERA_LINK_NAME=test
EOF
# The devicectl stub. STUB_STATE holds "on" or "off" (the phone's saved mounting mode); a launch that removes the keys
# turns it off unless STUB_STUCK=1. Launch arguments are appended to $STUB_LAUNCHES.
cat > "$TMP/bin/xcrun" <<'EOF'
#!/bin/zsh
if [[ "$*" == *"process launch"* ]]; then
  echo "$*" >> "$STUB_LAUNCHES"
  [[ "$*" == *'"absent":["mountingMode.on","mountingMode.by"]'* && $STUB_STUCK != 1 ]] && echo off > "$STUB_STATE"
  exit 0
fi
if [[ "$*" == *"copy from"* ]]; then
  dest=${@[$((${@[(i)--destination]} + 1))]}
  if [[ $(cat "$STUB_STATE") == on ]]; then
    python3 -I -c 'import plistlib,sys; plistlib.dump({"mountingMode.on": True, "mountingMode.by": "camera phone", "panelTab": "Focus"}, open(sys.argv[1], "wb"))' "$dest"
  else
    python3 -I -c 'import plistlib,sys; plistlib.dump({"panelTab": "Focus"}, open(sys.argv[1], "wb"))' "$dest"
  fi
  exit 0
fi
exit 0
EOF
chmod +x "$TMP/bin/xcrun"
cat > "$TMP/tools/run-cases.sh" <<'EOF'
export OUT="$1"
export PULL_RETRY_WAIT=0 MOUNTING_END_WAIT=0
export STUB_STATE="$OUT/state" STUB_LAUNCHES="$OUT/launches"
source "${0:A:h}/lib.sh"
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
launches() { [[ -f $STUB_LAUNCHES ]] && wc -l < "$STUB_LAUNCHES" | tr -d ' ' || echo 0; }

echo off > "$STUB_STATE"; : > "$OUT/results.txt"
mounting_left_on regression
check "mounting off: no result line" '[[ ! -s $OUT/results.txt ]]'
check "mounting off: the app is not opened" '[[ $(launches) == 0 ]]'

echo on > "$STUB_STATE"
mounting_left_on mounting
check "mounting left on: FAIL naming the part and who asked" 'grep -q "^mounting-left-on-mounting FAIL mounting mode was still on after the mounting part (first asked by camera phone); ended" "$OUT/results.txt"'
check "mounting left on: opened once with the keys removed" '[[ $(launches) == 1 ]] && grep -q -- "-diagPutBackKeys {\"present\":{},\"absent\":\[\"mountingMode.on\",\"mountingMode.by\"\]}" "$STUB_LAUNCHES"'
check "mounting left on: the phone is off afterwards" '[[ $(cat $STUB_STATE) == off ]]'
check "mounting left on: said in run.log" 'grep -q "mounting mode left ON after the mounting part" "$OUT/run.log"'

echo on > "$STUB_STATE"; export STUB_STUCK=1
mounting_left_on layoutmatrix
check "mounting stuck: FAIL says it could not be ended" 'grep -q "^mounting-left-on-layoutmatrix FAIL .*could NOT be ended" "$OUT/results.txt"'
unset STUB_STUCK

echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED")"
exit $((fails > 0))
EOF
PATH="$TMP/bin:$PATH" zsh "$TMP/tools/run-cases.sh" "$TMP/out"
