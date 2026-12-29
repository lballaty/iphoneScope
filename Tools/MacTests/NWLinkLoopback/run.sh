#!/bin/zsh
# File: Tools/MacTests/NWLinkLoopback/run.sh
# Description: Builds the real DigiScope/NWLink.swift with Mac stand-ins (stubs.swift) and runs the loopback test
#              (main.swift) on this Mac: connect, messages both ways, a 3 MB file with SHA-256 check, a second remote
#              turned away with the busy message, the same remote replacing its stale connection. Uses its own
#              per-run Bonjour type, so it never meets the phones. No app copy runs. Prints
#              "NWLINK LOOPBACK: PASS n/n" (exit 0) or FAIL (exit 1). Run after any change to NWLink.swift.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
HERE="${0:A:h}"
ROOT="$HERE/../../.."
BIN="${TMPDIR:-/tmp}/nwlink-loopback-$$"
swiftc -O "$ROOT/DigiScope/NWLink.swift" "$HERE/stubs.swift" "$HERE/main.swift" -o "$BIN" || { echo "NWLINK LOOPBACK: FAIL (build)"; exit 1; }
python3 -I "$HERE/../camera-lock.py" "$BIN"
rc=$?
rm -f "$BIN"
exit $rc
