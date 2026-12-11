#!/bin/zsh
# File: Tools/LogTests/run.sh
# Description: Builds and runs the Mac tests (no simulator, no device): the always-on log's text rules
#              (DigiScope/DiagnosticsText.swift with main.swift) and the live-picture checks
#              (DigiScope/PictureChecks.swift with PictureChecksTests.swift). Exit status 0 when every case passes.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
HERE="${0:A:h}"
APP="$HERE/../../DigiScope"
DIR="$(mktemp -d)"
rc=0
echo "== log text rules"
xcrun swiftc -O "$APP/DiagnosticsText.swift" "$HERE/main.swift" -o "$DIR/diagnostics-text-test" || exit 2
"$DIR/diagnostics-text-test" || rc=1
echo "== live-picture checks"
xcrun swiftc -O -parse-as-library "$APP/PictureChecks.swift" "$HERE/PictureChecksTests.swift" -o "$DIR/picture-checks-test" || exit 2
"$DIR/picture-checks-test" || rc=1
exit $rc
