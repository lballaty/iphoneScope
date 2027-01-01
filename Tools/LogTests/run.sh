#!/bin/zsh
# File: Tools/LogTests/run.sh
# Description: Builds and runs the Mac tests (no simulator, no device), each compiling one of the app's own
#              UIKit-free files with its test: the always-on log's text rules (DiagnosticsText.swift + main.swift),
#              the live-picture checks (PictureChecks.swift + PictureChecksTests.swift) and the test-log rotation
#              (TestLogFiles.swift + TestLogFilesTests.swift), and the link's peer name (PeerName.swift +
#              PeerNameTests.swift: real MCPeerIDs from 70-byte names). A set whose app file is not on this branch
#              is skipped and said so. Exit status 0 when every case passes.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): peer name set
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04): remote's Photos location
#               from the file (FileLocation.swift with the camera's writer CaptureGeo.swift)
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, -05/-06): shutter rules; timelapse writer
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/loglonger): always-on log volume (LogCoalescer, LogRotation, PictureSummary; LogVolumeTests.swift)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 regression fixes): configuration list lines kept between screen updates (ListLineCacheTests.swift)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               log archive): the always-on log archive (LogArchive.swift + LogRotation.swift; LogArchiveTests.swift)
HERE="${0:A:h}"
APP="$HERE/../../DigiScope"
DIR="$(mktemp -d)"
rc=0
for name source test mode in \
  "log text rules" DiagnosticsText.swift main.swift script \
  "live-picture checks" PictureChecks.swift PictureChecksTests.swift library \
  "test-log rotation" TestLogFiles.swift TestLogFilesTests.swift library \
  "always-on log volume (coalescer, 3-part rotation, picture summaries)" LogCoalescer.swift+LogRotation.swift+ImageMotionMeter.swift LogVolumeTests.swift library \
  "kept problem logs (anomaly table, snapshots, cap, delete only with a yes)" LogAnomaly.swift+KeptLogs.swift+LogRotation.swift LogKeepTests.swift library \
  "always-on log archive (compressed parts in order, cap, pins, session index, low storage, real-log replay)" LogArchive.swift+LogRotation.swift LogArchiveTests.swift library \
  "Siri/Shortcuts text rules" AssistantText.swift+DiagnosticsText.swift AssistantTextTests.swift library \
  "link peer name (63-byte MCPeerID limit)" PeerName.swift PeerNameTests.swift library \
  "remote's Photos location from the file" FileLocation.swift+CaptureGeo.swift+PhoneHold.swift+SetupRecord.swift+PhotoNamePattern.swift+DiagnosticsText.swift+ImageMotionMeter.swift FileLocationTests.swift library \
  "shutter dispatch rules (pre-capture never holds a press)" ShutterRules.swift ShutterRulesTests.swift library \
  "timelapse writer (error codes, bounded finish, H.264 retry)" TimelapseWriter.swift TimelapseWriterTests.swift library \
  "test-photo record" TestPhotoRecord.swift TestPhotoRecordTests.swift library \
  "configuration list lines kept between screen updates (build 13 CPU)" ListLineCache.swift ListLineCacheTests.swift library \
  "app version and release notes (About)" AppVersion.swift+ReleaseNotes.swift AppVersionTests.swift library; do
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
  if [[ $source == AppVersion.swift ]]; then
    "$DIR/${source%.swift}-test" "$APP/ReleaseNotes.plist" || rc=1
  else
    "$DIR/${source%.swift}-test" || rc=1
  fi
done
exit $rc
