#!/bin/zsh
# File: Tools/LogTests/run.sh
# Description: Builds and runs the Mac test of the always-on log's text rules: compiles the app's own
#              DigiScope/DiagnosticsText.swift with Tools/LogTests/main.swift (no simulator, no device).
#              Exit status 0 when every case passes.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
HERE="${0:A:h}"
BIN="$(mktemp -d)/diagnostics-text-test"
xcrun swiftc -O "$HERE/../../DigiScope/DiagnosticsText.swift" "$HERE/main.swift" -o "$BIN" || exit 2
"$BIN"
