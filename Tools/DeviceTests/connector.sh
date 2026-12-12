#!/bin/zsh
# File: Tools/DeviceTests/connector.sh
# Description: The Mac connector against the real camera phone (ONLY inside a device slot: it joins the phones' link
#              as a remote). The camera phone runs the Network.framework link (-diagLinkTransport nw), which a remote
#              on the default link cannot hold, so the connector is its only remote. connector-session.py drives the
#              MCP tools as Claude Code would (status, setups, zoom, mode, focus, one Single photo; zoom and mode put
#              back); then the camera phone's log must show each command "asked by Claude (Mac connector)" and must
#              not contain the connector's link ID. The camera phone is left on its default link.
#              Takes 1 photo. Part "connector" of run-all.sh.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-12
source "${0:A:h}/lib.sh"
require_unlocked
BIN="$OUT/justscope-connector"
zsh "$HERE/../MacConnector/build.sh" "$BIN" > "$OUT/connector-build.txt" 2>&1 || { result connector FAIL "connector build failed ($OUT/connector-build.txt)"; exit 0; }

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam camera_nw_link 6 -diagLinkTransport nw
python3 -I "$HERE/connector-session.py" "$BIN" "$OUT/connector-transcript.txt" > "$OUT/connector-session.txt" 2>&1
session=$(tail -1 "$OUT/connector-session.txt")
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/connector-camera.jsonl"
asked=$(log_since "$OUT/connector-camera.jsonl" "$since" | grep -c 'asked by Claude (Mac connector)')
id_file="$HOME/Library/Application Support/justScope Connector/link-id"
leak=0
if [[ -s $id_file ]] && log_since "$OUT/connector-camera.jsonl" "$since" | grep -qF "$(cat "$id_file")"; then leak=1; fi
cam camera_plain 5

if [[ $session == "SESSION PASS" && $asked -ge 6 && $leak -eq 0 ]]; then
  result connector PASS "$(grep '^INFO' "$OUT/connector-session.txt" | head -1); $asked commands asked by Claude (Mac connector) on the camera phone; no connector ID in its log"
else
  result connector FAIL "${session:-no session result}; $asked commands with the connector's source (need 6); ID in camera log: $leak (details $OUT/connector-session.txt)"
fi
