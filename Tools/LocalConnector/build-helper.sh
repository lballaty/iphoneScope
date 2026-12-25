#!/bin/zsh
# File: Tools/LocalConnector/build-helper.sh
# Description: Builds justscope-mcp, the local connector's helper (Tools/LocalConnector/Helper/main.swift), from the
#              app's own connector files, compiled unchanged (DigiScope/Connector: catalogue, policy, server,
#              socket, review tools). Unsigned, for the Mac checks; the signed helper inside the app comes with the
#              Mac's registration (Design/Mac-Local-Connector.md §5).
#              Usage: Tools/LocalConnector/build-helper.sh [output path]   (default Tools/LocalConnector/build/justscope-mcp)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
# Created: 2026-12-15
HERE="${0:A:h}"
APP="$HERE/../../DigiScope/Connector"
OUT="${1:-$HERE/build/justscope-mcp}"
mkdir -p "${OUT:h}"
SHARED=("$APP/ConnectorCatalog.swift" "$APP/ConnectorPolicy.swift" "$APP/ConnectorServer.swift" "$APP/ConnectorSocket.swift" "$APP/ConnectorReviewTools.swift" "$APP/ConnectorApprovals.swift")
xcrun swiftc -O -swift-version 5 $SHARED "$HERE/Helper/main.swift" -o "$OUT" || { echo "BUILD FAILED"; exit 1; }
echo "built $OUT"
