#!/bin/zsh
# File: Tools/DeviceTests/test-lib-pull.sh
# Description: Mac regression test for lib.sh's pull (defect 2026-12-11 23:44: a failed log copy left an older copy in
#              place and parts judged it). No device: lib.sh is sourced from a temporary folder with a throwaway
#              config, and devicectl is replaced by a stub that fails, copies old content, or copies fresh content.
#              Checks: a copy that never succeeds reports FAIL "log not copied" and removes the old file; old content
#              reports FAIL "log stale"; fresh content passes; a copy that fails once then works passes with
#              "OK on try 2"; a rotated .1.jsonl may be old; pull_optional never leaves a stale file.
#              Exit status 0 when every case passes.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
HERE="${0:A:h}"
TMP=$(mktemp -d)
mkdir -p "$TMP/tools"
cp "$HERE/lib.sh" "$TMP/tools/lib.sh"
cat > "$TMP/tools/config.local.sh" <<'EOF'
CAMERA_ID=test-camera
REMOTE_ID=test-remote
BUNDLE_ID=test.bundle
DERIVED_DATA=/nonexistent
RESULTS_DIR=/nonexistent
EOF
cat > "$TMP/tools/run-cases.sh" <<'EOF'
export OUT="$1"
export PULL_RETRY_WAIT=0
export RUN_START=2026-12-11T23:00:00
source "${0:A:h}/lib.sh"
MODE=""
# The stub runs in a subshell (pull captures its output), so calls are counted in a file.
COUNT="$OUT/calls"
calls() { cat "$COUNT" 2>/dev/null || echo 0; }
# The stub: the destination is the argument after --destination.
xcrun() {
  local CALLS=$(( $(calls) + 1 )); echo $CALLS > "$COUNT"
  local dest=${@[$((${@[(i)--destination]} + 1))]}
  case $MODE in
    fail) echo "ERROR: The operation couldn't be completed. (test stub)"; return 1 ;;
    old) echo '{"time":"2026-12-11T15:28:00Z","event":"old"}' > "$dest" ;;
    fresh) echo '{"t":"2026-12-11T23:35:00.123Z","ev":"fresh"}' > "$dest" ;;
    flaky) if [[ $CALLS == 1 ]]; then echo "ERROR: busy (test stub)"; return 1; fi
           echo '{"time":"2026-12-11T23:36:00Z","event":"fresh"}' > "$dest" ;;
  esac
}
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

echo '{"time":"2026-12-11T15:00:00Z","event":"stale from an earlier copy"}' > "$OUT/a.jsonl"
MODE=fail; echo 0 > "$COUNT"; pull dev Documents/Diagnostics/log.jsonl "$OUT/a.jsonl"; rc=$?
check "copy never succeeds: returns 1" '[[ $rc == 1 ]]'
check "copy never succeeds: tried 3 times" '[[ $(calls) == 3 ]]'
check "copy never succeeds: old file removed" '[[ ! -e $OUT/a.jsonl ]]'
check "copy never succeeds: FAIL log not copied" 'grep -q "^copy-a.jsonl FAIL log not copied" "$OUT/results.txt"'
check "copy never succeeds: devicectl reason in run.log" 'grep -q "FAILED (try 1): ERROR: The operation" "$OUT/run.log"'

MODE=old; pull dev Documents/Diagnostics/log.jsonl "$OUT/b.jsonl"; rc=$?
check "old content: returns 1" '[[ $rc == 1 ]]'
check "old content: FAIL log stale" 'grep -q "^copy-b.jsonl FAIL log stale" "$OUT/results.txt"'

MODE=fresh; pull dev Documents/Diagnostics/app-log.jsonl "$OUT/c.jsonl"; rc=$?
check "fresh content (always-on log, t field): returns 0" '[[ $rc == 0 ]] && ! grep -q "^copy-c.jsonl" "$OUT/results.txt"'

MODE=flaky; echo 0 > "$COUNT"; pull dev Documents/Diagnostics/log.jsonl "$OUT/d.jsonl"; rc=$?
check "fails once then works: returns 0" '[[ $rc == 0 ]] && ! grep -q "^copy-d.jsonl" "$OUT/results.txt"'
check "fails once then works: OK on try 2 logged" 'grep -q "OK on try 2" "$OUT/run.log"'

MODE=old; pull dev Documents/Diagnostics/app-log.1.jsonl "$OUT/e.1.jsonl"; rc=$?
check "rotated .1.jsonl may be old" '[[ $rc == 0 ]] && ! grep -q "^copy-e.1.jsonl" "$OUT/results.txt"'

echo old > "$OUT/f.jsonl"
MODE=fail; pull_optional dev Documents/Diagnostics/app-log.1.jsonl "$OUT/f.jsonl"
check "pull_optional: missing file leaves nothing stale, no result line" '[[ ! -e $OUT/f.jsonl ]] && ! grep -q "^copy-f.jsonl" "$OUT/results.txt"'

echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED")"
exit $((fails > 0))
EOF
mkdir -p "$TMP/out"
zsh "$TMP/tools/run-cases.sh" "$TMP/out"
