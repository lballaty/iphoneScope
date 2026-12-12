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
  "Siri/Shortcuts text rules" AssistantText.swift+DiagnosticsText.swift AssistantTextTests.swift library; do
  # Several app files are joined with "+".
  srcs=("${(@s:+:)source}"); paths=(); missing=0
  for s in $srcs; do paths+=("$APP/$s"); [[ -f "$APP/$s" ]] || missing=1; done
  if [[ ! -f "$HERE/$test" || $missing -eq 1 ]]; then
    echo "== $name: SKIPPED ($source or $test not on this branch)"
    continue
  fi
  source=${srcs[1]}
  echo "== $name"
  flags=(); [[ $mode == library ]] && flags=(-parse-as-library)
  xcrun swiftc -O $flags $paths "$HERE/$test" -o "$DIR/${source%.swift}-test" || exit 2
  "$DIR/${source%.swift}-test" || rc=1
done
exit $rc
