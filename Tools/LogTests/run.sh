#!/bin/zsh
# File: Tools/LogTests/run.sh
# Description: Builds and runs the Mac tests (no simulator, no device), each compiling one of the app's own
#              UIKit-free files with its test: the always-on log's text rules (DiagnosticsText.swift + main.swift),
#              the live-picture checks (PictureChecks.swift + PictureChecksTests.swift) and the test-log rotation
#              (TestLogFiles.swift + TestLogFilesTests.swift). A set whose app file is not on this branch is skipped
#              and said so. Exit status 0 when every case passes.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
HERE="${0:A:h}"
APP="$HERE/../../DigiScope"
DIR="$(mktemp -d)"
rc=0
for name source test mode in \
  "log text rules" DiagnosticsText.swift main.swift script \
  "live-picture checks" PictureChecks.swift PictureChecksTests.swift library \
  "test-log rotation" TestLogFiles.swift TestLogFilesTests.swift library \
  "test-photo record" TestPhotoRecord.swift TestPhotoRecordTests.swift library; do
  if [[ ! -f "$APP/$source" || ! -f "$HERE/$test" ]]; then
    echo "== $name: SKIPPED ($source or $test not on this branch)"
    continue
  fi
  echo "== $name"
  flags=(); [[ $mode == library ]] && flags=(-parse-as-library)
  xcrun swiftc -O $flags "$APP/$source" "$HERE/$test" -o "$DIR/${source%.swift}-test" || exit 2
  "$DIR/${source%.swift}-test" || rc=1
done
exit $rc
