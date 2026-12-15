#!/bin/zsh
# File: Tools/MacConnector/build.sh
# Description: Builds the Mac connector (justscope-connector) from the app's own shared files, compiled unchanged:
#              DigiScope/NWLink.swift (the link), DigiScope/AssistantControl.swift and AssistantText.swift (the
#              handlers and their text rules, shared with the App Intents), DigiScope/RepeatRun.swift (Repeat
#              settings), DigiScope/DiagnosticsText.swift (the always-on log's redaction, a second guard on the log
#              tools' output), DigiScope/ShotInfo.swift (the photo-record messages), plus the connector's files here. Output: Tools/MacConnector/build/justscope-connector
#              (git-ignored). Usage: Tools/MacConnector/build.sh [output path]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-12
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07): also the shared
#               MCP protocol code (DigiScope/Connector/ConnectorServer.swift, ConnectorApprovals.swift)
HERE="${0:A:h}"
APP="$HERE/../../DigiScope"
OUT="${1:-$HERE/build/justscope-connector}"
mkdir -p "${OUT:h}"
SHARED=("$APP/NWLink.swift" "$APP/AssistantControl.swift" "$APP/AssistantText.swift" "$APP/RepeatRun.swift" "$APP/DiagnosticsText.swift" "$APP/ShotInfo.swift"
        "$APP/Connector/ConnectorServer.swift" "$APP/Connector/ConnectorApprovals.swift")
CONNECTOR=("$HERE/WireMirror.swift" "$HERE/LinkSupport.swift" "$HERE/ConnectorLink.swift" "$HERE/ConnectorTools.swift" "$HERE/LogTools.swift" "$HERE/PhotoReviewTools.swift" "$HERE/MCPServer.swift")
xcrun swiftc -O -swift-version 5 $SHARED $CONNECTOR "$HERE/main.swift" -o "$OUT" || { echo "BUILD FAILED"; exit 1; }
echo "built $OUT"
