#!/bin/zsh
# File: Tools/LocalConnector/test.sh
# Description: The local connector's Mac checks (no app, no phone, no signing): builds the helper (justscope-mcp)
#              and ConnectorCheck from the app's own connector files, runs the check with a scripted MCP client
#              against the real helper and socket host in a temporary folder, prints the gate lines and
#              "local-connector PASS|FAIL". Exit 0 when all gates pass.
#              Usage: Tools/LocalConnector/test.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
# Created: 2026-12-15
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
#               assistants-off-by-default): ConnectorSwitch.swift built into the check
HERE="${0:A:h}"
APP="$HERE/../../DigiScope/Connector"
DIR="$(mktemp -d)"
zsh "$HERE/build-helper.sh" "$DIR/justscope-mcp" > "$DIR/helper-build.txt" 2>&1 || { cat "$DIR/helper-build.txt"; echo "local-connector FAIL (helper build)"; exit 1; }
SHARED=("$APP/ConnectorCatalog.swift" "$APP/ConnectorPolicy.swift" "$APP/ConnectorServer.swift" "$APP/ConnectorSocket.swift" "$APP/ConnectorReviewTools.swift" "$APP/ConnectorApprovals.swift" "$APP/ConnectorSwitch.swift")
xcrun swiftc -O -swift-version 5 $SHARED "$HERE/ConnectorCheck/main.swift" -o "$DIR/connector-check" > "$DIR/check-build.txt" 2>&1 || { cat "$DIR/check-build.txt"; echo "local-connector FAIL (check build)"; exit 1; }
"$DIR/connector-check" "$DIR/justscope-mcp"
rc=$?
[[ $rc -eq 0 ]] && echo "local-connector PASS" || echo "local-connector FAIL"
exit $rc
