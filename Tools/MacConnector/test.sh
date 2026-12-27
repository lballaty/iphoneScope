#!/bin/zsh
# File: Tools/MacConnector/test.sh
# Description: The Mac connector's tests, on this Mac only (no phone, no app copy, never on the phones' link):
#              1. wire contract: the connector's mirrors against the app's declarations (check-wire-contract.py);
#              2. tool schema: the built connector's tool list (check-tool-schema.py): one tool per App Intent,
#                 valid JSON Schema, annotations, nothing that deletes or sends; and the --test-network gate;
#              3. both eras: the MCP handshake (2025-11-25) and modern (2026-07-28) protocol through the shared
#                 ConnectorServer, with the refusals (check-both-eras.py);
#              4. loopback: a fake camera on the real NWLink.swift (test-only Bonjour type) and the MCP tools
#                 (Tests/LoopbackTests.swift).
#              Prints one PASS/FAIL line per part; exit 0 when all pass.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-12
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07): the shared
#               protocol files are compiled in; the both-era check
HERE="${0:A:h}"
APP="$HERE/../../DigiScope"
DIR="$(mktemp -d)"
rc=0

if python3 -I "$HERE/check-wire-contract.py" "$APP" "$HERE/WireMirror.swift" > "$DIR/contract.txt"; then
  echo "wire contract: $(head -1 "$DIR/contract.txt")"
else
  echo "wire contract: FAIL"; cat "$DIR/contract.txt"; rc=1
fi

zsh "$HERE/build.sh" "$DIR/justscope-connector" > "$DIR/build.txt" 2>&1 || { echo "build: FAIL"; cat "$DIR/build.txt"; exit 1; }
if python3 -I "$HERE/check-tool-schema.py" "$DIR/justscope-connector" "$APP/AssistantIntents.swift" > "$DIR/schema.txt"; then
  echo "tool schema: $(head -1 "$DIR/schema.txt")"
else
  echo "tool schema: FAIL"; cat "$DIR/schema.txt"; rc=1
fi

if python3 -I "$HERE/check-both-eras.py" "$DIR/justscope-connector" > "$DIR/eras.txt" 2>&1; then
  echo "both eras: PASS $(grep -c '^PASS' "$DIR/eras.txt") checks (handshake 2025-11-25 and modern 2026-07-28, shared ConnectorServer)"
else
  echo "both eras: FAIL"; grep -v '^PASS' "$DIR/eras.txt"; rc=1
fi

SHARED=("$APP/NWLink.swift" "$APP/AssistantControl.swift" "$APP/AssistantText.swift" "$APP/RepeatRun.swift" "$APP/DiagnosticsText.swift" "$APP/ShotInfo.swift"
        "$APP/Connector/ConnectorServer.swift" "$APP/Connector/ConnectorApprovals.swift")
CONNECTOR=("$HERE/WireMirror.swift" "$HERE/LinkSupport.swift" "$HERE/ConnectorLink.swift" "$HERE/ConnectorTools.swift" "$HERE/LogTools.swift" "$HERE/PhotoReviewTools.swift" "$HERE/MCPServer.swift")
cp "$HERE/Tests/LoopbackTests.swift" "$DIR/main.swift"
if xcrun swiftc -O -swift-version 5 $SHARED $CONNECTOR "$DIR/main.swift" -o "$DIR/loopback" > "$DIR/loopback-build.txt" 2>&1; then
  if python3 -I "$HERE/../MacTests/camera-lock.py" "$DIR/loopback" > "$DIR/loopback.txt"; then
    echo "loopback: $(tail -1 "$DIR/loopback.txt") ($(grep -c '^PASS' "$DIR/loopback.txt") checks)"
  else
    echo "loopback: FAIL"; grep -v '^PASS' "$DIR/loopback.txt"; rc=1
  fi
else
  echo "loopback: FAIL (build)"; cat "$DIR/loopback-build.txt"; rc=1
fi
exit $rc
