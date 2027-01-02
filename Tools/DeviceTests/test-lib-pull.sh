#!/bin/zsh
# File: Tools/DeviceTests/test-lib-pull.sh
# Description: Mac regression test for lib.sh's pull (defects 2026-12-11 23:44: a failed log copy left an older copy in
#              place and parts judged it; 2026-12-12 00:12: a copy hung 17.5 min). No device: lib.sh is sourced from a
#              temporary folder with a throwaway config, and `xcrun` is a stub program first on PATH that fails, hangs,
#              copies old content, or copies fresh content (with or without a rotated log.1.jsonl).
#              Checks: a copy that never succeeds reports FAIL "log not copied" and removes the old file; a hanging copy
#              is killed and reported "timed out"; old content reports FAIL "log stale"; fresh content passes; a copy
#              that fails once then works passes with "OK on try 2"; a rotated .1.jsonl may be old; log.1.jsonl is put
#              in front of log.jsonl; app-log.2.jsonl and app-log.1.jsonl are put in front of app-log.jsonl, oldest
#              first, unless PULL_RAW=1; pull_optional never leaves a stale file. Exit status 0 when every case passes.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/loglonger): the always-on log in three parts, and PULL_RAW
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               log archive): compressed parts of the run (log-index.json names them) decompressed and put in front
HERE="${0:A:h}"
TMP=$(mktemp -d)
mkdir -p "$TMP/tools" "$TMP/bin" "$TMP/out" "$TMP/LogTests"
cp "$HERE/lib.sh" "$TMP/tools/lib.sh"
cat "$HERE/../LogTests/join-app-logs.py" > "$TMP/LogTests/join-app-logs.py"
cat > "$TMP/tools/config.local.sh" <<'EOF'
CAMERA_ID=test-camera
REMOTE_ID=test-remote
OFF_LIMITS_IDS=""
BUNDLE_ID=test.bundle
DERIVED_DATA=/nonexistent
RESULTS_DIR=/nonexistent
EOF
# The devicectl stub: STUB_MODE picks the behaviour; calls are counted in $STUB_COUNT.
cat > "$TMP/bin/xcrun" <<'EOF'
#!/bin/zsh
n=$(( $(cat "$STUB_COUNT" 2>/dev/null || echo 0) + 1 )); echo $n > "$STUB_COUNT"
src=${@[$((${@[(i)--source]} + 1))]}
dest=${@[$((${@[(i)--destination]} + 1))]}
case $STUB_MODE in
  fail) echo "ERROR: The specified file could not be transferred. (CoreDeviceError 7000)"; exit 1 ;;
  hang) sleep 30; exit 0 ;;
  old) echo '{"time":"2026-12-11T15:28:00Z","event":"old"}' > "$dest" ;;
  fresh) [[ $src == *.[12].jsonl ]] && { echo "ERROR: no such file"; exit 1; }
         echo '{"t":"2026-12-11T23:35:00.123Z","ev":"fresh"}' > "$dest" ;;
  rotated) if [[ $src == *.1.jsonl ]]; then echo '{"time":"2026-12-11T23:34:00Z","event":"older part"}' > "$dest"
           elif [[ $src == *.2.jsonl ]]; then echo "ERROR: no such file"; exit 1
           else echo '{"time":"2026-12-11T23:35:00Z","event":"newer part"}' > "$dest"; fi ;;
  rotated3) case $src in
              *.2.jsonl) echo '{"t":"2026-12-11T23:33:00Z","ev":"oldest part"}' > "$dest" ;;
              *.1.jsonl) echo '{"t":"2026-12-11T23:34:00Z","ev":"older part"}' > "$dest" ;;
              *) echo '{"t":"2026-12-11T23:35:00Z","ev":"newer part"}' > "$dest" ;;
            esac ;;
  archived) case $src in
              *.[12].jsonl) echo "ERROR: no such file"; exit 1 ;;
              */log-index.json) printf '%s' '{"archived":[{"name":"app-log-20261211T220000Z-20261211T221000Z.jsonl.gz","last":"2026-12-11T22:10:00.000Z"},{"name":"app-log-20261211T224000Z-20261211T231000Z.jsonl.gz","last":"2026-12-11T23:10:00.000Z"}]}' > "$dest" ;;
              */archive/app-log-20261211T224000Z*) echo '{"t":"2026-12-11T23:10:00Z","ev":"archived part"}' | gzip -c > "$dest" ;;
              */archive/*) echo '{"t":"2026-12-11T22:10:00Z","ev":"part before the run"}' | gzip -c > "$dest" ;;
              *) echo '{"t":"2026-12-11T23:35:00Z","ev":"newer part"}' > "$dest" ;;
            esac ;;
  flaky) if [[ $n == 1 ]]; then echo "ERROR: busy (test stub)"; exit 1; fi
         [[ $src == *.[12].jsonl ]] && { echo "ERROR: no such file"; exit 1; }
         echo '{"time":"2026-12-11T23:36:00Z","event":"fresh"}' > "$dest" ;;
esac
exit 0
EOF
chmod +x "$TMP/bin/xcrun"
cat > "$TMP/tools/run-cases.sh" <<'EOF'
export OUT="$1"
export PULL_RETRY_WAIT=0
export RUN_START=2026-12-11T23:00:00
export STUB_COUNT="$OUT/calls"
source "${0:A:h}/lib.sh"
calls() { cat "$STUB_COUNT" 2>/dev/null || echo 0; }
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

echo '{"time":"2026-12-11T15:00:00Z","event":"stale from an earlier copy"}' > "$OUT/a.jsonl"
export STUB_MODE=fail; echo 0 > "$STUB_COUNT"; pull dev Documents/Diagnostics/log.jsonl "$OUT/a.jsonl"; rc=$?
check "copy never succeeds: returns 1" '[[ $rc == 1 ]]'
check "copy never succeeds: tried 3 times" '[[ $(calls) == 3 ]]'
check "copy never succeeds: old file removed" '[[ ! -e $OUT/a.jsonl ]]'
check "copy never succeeds: FAIL log not copied" 'grep -q "^copy-a.jsonl FAIL log not copied" "$OUT/results.txt"'
check "copy never succeeds: devicectl reason in run.log" 'grep -q "FAILED (try 1): ERROR: The specified file could not be transferred" "$OUT/run.log"'

echo 'old' > "$OUT/h.jsonl"
export STUB_MODE=hang PULL_TIMEOUT=1; echo 0 > "$STUB_COUNT"; started=$SECONDS
pull dev Documents/Diagnostics/log.jsonl "$OUT/h.jsonl"; rc=$?; took=$((SECONDS - started)); unset PULL_TIMEOUT
check "hanging copy: returns 1" '[[ $rc == 1 ]]'
check "hanging copy: killed, 3 tries in under 10 s" '[[ $took -lt 10 && $(calls) == 3 ]]'
check "hanging copy: FAIL log not copied … timed out" 'grep -q "^copy-h.jsonl FAIL log not copied: .*timed out" "$OUT/results.txt"'
check "hanging copy: old file removed" '[[ ! -e $OUT/h.jsonl ]]'

export STUB_MODE=old; pull dev Documents/Diagnostics/log.jsonl "$OUT/b.jsonl"; rc=$?
check "old content: returns 1" '[[ $rc == 1 ]]'
check "old content: FAIL log stale" 'grep -q "^copy-b.jsonl FAIL log stale" "$OUT/results.txt"'

export STUB_MODE=fresh; pull dev Documents/Diagnostics/app-log.jsonl "$OUT/c.jsonl"; rc=$?
check "fresh content (always-on log, t field): returns 0" '[[ $rc == 0 ]] && ! grep -q "^copy-c.jsonl" "$OUT/results.txt"'

export STUB_MODE=rotated; pull dev Documents/Diagnostics/log.jsonl "$OUT/r.jsonl"; rc=$?
check "rotated test log: returns 0" '[[ $rc == 0 ]]'
check "rotated test log: log.1.jsonl put in front" '[[ $(head -1 "$OUT/r.jsonl") == *"older part"* && $(tail -1 "$OUT/r.jsonl") == *"newer part"* ]]'

export STUB_MODE=rotated3; pull dev Documents/Diagnostics/app-log.jsonl "$OUT/a3.jsonl"; rc=$?
check "always-on log in 3 parts: returns 0" '[[ $rc == 0 ]]'
check "always-on log in 3 parts: .2, .1, live in time order" '[[ $(sed -n 1p "$OUT/a3.jsonl") == *"oldest part"* && $(sed -n 2p "$OUT/a3.jsonl") == *"older part"* && $(sed -n 3p "$OUT/a3.jsonl") == *"newer part"* && $(wc -l < "$OUT/a3.jsonl") -eq 3 ]]'
PULL_RAW=1 pull dev Documents/Diagnostics/app-log.jsonl "$OUT/a3raw.jsonl"; rc=$?
check "PULL_RAW=1: the live part alone" '[[ $rc == 0 && $(wc -l < "$OUT/a3raw.jsonl") -eq 1 && $(cat "$OUT/a3raw.jsonl") == *"newer part"* ]]'
check "always-on log in 3 parts: no temporary parts left" '[[ -z $(ls "$OUT" | grep -E "older[12]\.|joined\.") ]]'

export STUB_MODE=archived; pull dev Documents/Diagnostics/app-log.jsonl "$OUT/ar.jsonl"; rc=$?
check "archived parts of the run: returns 0" '[[ $rc == 0 ]]'
check "archived parts of the run: decompressed and put in front, in order" '[[ $(sed -n 1p "$OUT/ar.jsonl") == *"archived part"* && $(sed -n 2p "$OUT/ar.jsonl") == *"newer part"* && $(wc -l < "$OUT/ar.jsonl") -eq 2 ]]'
check "archived parts of the run: a part ending before the run is not copied" '[[ ! -e "$OUT/ar.jsonl.archive/app-log-20261211T220000Z-20261211T221000Z.jsonl.gz" && -e "$OUT/ar.jsonl.archive/app-log-20261211T224000Z-20261211T231000Z.jsonl.gz" ]]'
check "archived parts of the run: the phone's index kept next to the log" '[[ -s "$OUT/ar.jsonl.log-index.json" ]]'

export STUB_MODE=flaky; echo 0 > "$STUB_COUNT"; pull dev Documents/Diagnostics/log.jsonl "$OUT/d.jsonl"; rc=$?
check "fails once then works: returns 0" '[[ $rc == 0 ]] && ! grep -q "^copy-d.jsonl" "$OUT/results.txt"'
check "fails once then works: OK on try 2 logged" 'grep -q "OK on try 2" "$OUT/run.log"'

export STUB_MODE=old; pull dev Documents/Diagnostics/app-log.1.jsonl "$OUT/e.1.jsonl"; rc=$?
check "rotated .1.jsonl may be old" '[[ $rc == 0 ]] && ! grep -q "^copy-e.1.jsonl" "$OUT/results.txt"'

echo old > "$OUT/f.jsonl"
export STUB_MODE=fail; pull_optional dev Documents/Diagnostics/app-log.1.jsonl "$OUT/f.jsonl"
check "pull_optional: missing file leaves nothing stale, no result line" '[[ ! -e $OUT/f.jsonl ]] && ! grep -q "^copy-f.jsonl" "$OUT/results.txt"'

echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED")"
exit $((fails > 0))
EOF
PATH="$TMP/bin:$PATH" zsh "$TMP/tools/run-cases.sh" "$TMP/out"
