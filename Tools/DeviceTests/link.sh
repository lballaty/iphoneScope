#!/bin/zsh
# File: Tools/DeviceTests/link.sh
# Description: Link connection regression (build 4 Part 1): with the camera phone running, the remote is relaunched
#              N times (default 6) and given 40 s each; check-link-logs.py reads both logs: every launch must
#              connect, the median time from "starting to look" to CONNECTED must be within the target (5 s, the
#              operator's goal), and no "link self-check FAILED" line may appear (a simulator on the real link,
#              1aa6a43). It prints each launch's attempts, times and the network state, so the test also records
#              which case it measured (shared Wi-Fi, mixed, no network) and which link carried it.
#              Usage: link.sh [launches] [mc|nw] [decoy]  (mc = MultipeerConnectivity, the default; nw = the
#              Network.framework peer-to-peer prototype, NWLink.swift; both phones get the same -diagLinkTransport;
#              decoy = a camera on this Mac that never answers, tried first: give-up after 2 s, connect within 3 s.
#              The decoy advertises on the real link: run it only in your own device slot.)
#              No photos. Part 1 is not fixed yet (2026-12-11): until it is, a FAIL on the target is expected
#              and its numbers are the measurement.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build10-verify):
#               the no-ids check counts this run's log lines only (older builds' lines were counted)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): SKIP in a camera-only run (DEVICE_CAMERA_ONLY=1)
source "${0:A:h}/lib.sh"
needs_remote "link-${2:-mc}${3:+-$3}" "the link connection test (the remote relaunched and connecting)"
require_unlocked
N=${1:-6}
T=${2:-mc}
MODE=${3:-}
NAME="link-$T"
EXTRA=()
CHECK=()
if [[ $MODE == decoy ]]; then
  # A camera that never answers, advertised from this Mac (Tools/MacTests/LinkDecoy), tried first on purpose
  # (-diagLinkPreferCamera): the remote must give up on it after 2 s and still connect within 3 s (lead 01:08).
  NAME="link-$T-decoy"
  swiftc -O "$HERE/../MacTests/LinkDecoy/decoy.swift" -o "$OUT/decoy" > "$OUT/decoy-build.txt" 2>&1 || { result "$NAME" FAIL "decoy did not build"; exit 1; }
  "$OUT/decoy" $(( N * 40 + 60 )) > "$OUT/$NAME-decoy.txt" 2>&1 &
  DECOY=$!
  trap 'kill $DECOY 2>/dev/null' EXIT
  sleep 2
  EXTRA=(-diagLinkPreferCamera "Decoy Camera")
  CHECK=(--decoy)
fi

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam "camera_for_${NAME}" 6 -diagLinkTransport "$T"
for i in $(seq 1 "$N"); do
  rem "remote_launch_${NAME}_$i" 40 -diagLinkTransport "$T" "${EXTRA[@]}"
done
if [[ -n $DECOY ]]; then
  kill $DECOY 2>/dev/null; wait $DECOY 2>/dev/null
  # Logged so the hand-back can show the decoy was off before the devices moved on (lead CHECK 01:14).
  if pgrep -f "dns-sd -P Decoy Camera" >/dev/null || kill -0 $DECOY 2>/dev/null; then
    result "$NAME-decoy-stopped" FAIL "the decoy or its Bonjour helper is still running"
  else
    say "decoy stopped ($(tail -1 "$OUT/$NAME-decoy.txt" 2>/dev/null))"
    result "$NAME-decoy-stopped" PASS "decoy and its Bonjour helper stopped before the next step"
  fi
fi
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/$NAME-camera.jsonl"
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/$NAME-remote.jsonl"
python3 -I "$HERE/check-link-logs.py" "$OUT/$NAME-camera.jsonl" "$OUT/$NAME-remote.jsonl" --since "$since" --launches "$N" "${CHECK[@]}" > "$OUT/$NAME-check.txt"
rc=$?
# No link identifier in either log (lead CHECK 2026-12-12 01:14): the remote's install ID and the remembered camera
# ID, read from the remote's settings; counted, never printed.
prefs "$R" "$OUT/$NAME-remote-prefs.plist"
# Only this run's lines: the phones keep their log across runs, and lines an older build wrote counted against this one
# (build 10 run B 2026-12-26: all 4 occurrences were from earlier build 9 runs, none from this run).
log_since "$OUT/$NAME-camera.jsonl" "$since" > "$OUT/$NAME-camera-since.jsonl"
log_since "$OUT/$NAME-remote.jsonl" "$since" > "$OUT/$NAME-remote-since.jsonl"
leaks=$(python3 -I -c 'import plistlib,sys
p=plistlib.load(open(sys.argv[1],"rb"))
ids=[p.get("linkInstallID","")]
last=p.get("linkLastCamera","")
if "\t" in last: ids.append(last.split("\t",1)[1])
ids=[i for i in ids if len(i) >= 6]
text="".join(open(f, encoding="utf-8", errors="replace").read() for f in sys.argv[2:])
print(sum(text.count(i) for i in ids))' "$OUT/$NAME-remote-prefs.plist" "$OUT/$NAME-camera-since.jsonl" "$OUT/$NAME-remote-since.jsonl" 2>/dev/null)
if [[ $leaks == 0 ]]; then
  result "$NAME-no-ids" PASS "no link identifier in either log"
else
  result "$NAME-no-ids" FAIL "${leaks:-?} occurrence(s) of a link identifier in the logs (values not shown)"
fi
first=$(head -1 "$OUT/$NAME-check.txt")
if [[ $rc -eq 0 ]]; then result "$NAME" PASS "$first"; else result "$NAME" FAIL "$first (details $OUT/$NAME-check.txt)"; fi
