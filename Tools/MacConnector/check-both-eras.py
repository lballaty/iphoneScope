#!/usr/bin/env python3
# File: Tools/MacConnector/check-both-eras.py
# Description: Checks the built Mac connector (justscope-connector --no-link, never on the phones' link) speaks both MCP
#              eras through the shared protocol code (DigiScope/Connector/ConnectorServer.swift):
#              - handshake era: initialize 2025-11-25 and 2025-06-18 answered with that version and serverInfo;
#              - modern era (2026-07-28, per-request _meta): server/discover, tools/list, tools/call;
#              - the same 22 tools in both eras, equal to --list-tools;
#              - refusals: unsupported version (-32022), no version (-32600 no_protocol_version), unknown tool
#                (-32602 "Unknown tool"), arguments not an object (bad_arguments), malformed JSON (-32700);
#              - a tool error is a tool result with isError in both eras; each call writes one always-on line on
#                standard error ("connector: <tool> client=Claude …"), and standard output carries only protocol.
#              Usage: check-both-eras.py <justscope-connector>. Prints PASS/FAIL lines; exit 0 when all pass.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07)
# Created: 2026-12-15
import json
import subprocess
import sys

MODERN = {"io.modelcontextprotocol/protocolVersion": "2026-07-28",
          "io.modelcontextprotocol/clientInfo": {"name": "claude-ai", "version": "1"}}


def session(binary, messages, timeout=60):
    """Runs one connector process, sends the messages, returns (answers by id, stdout lines, stderr)."""
    data = "".join(json.dumps(m) + "\n" if isinstance(m, dict) else m + "\n" for m in messages)
    p = subprocess.run([binary, "--no-link"], input=data, capture_output=True, text=True, timeout=timeout)
    answers, lines = {}, [l for l in p.stdout.splitlines() if l.strip()]
    for line in lines:
        o = json.loads(line)
        answers[json.dumps(o.get("id"))] = o
    return answers, lines, p.stderr


def main():
    binary = sys.argv[1]
    failures = 0

    def gate(ok, text):
        nonlocal failures
        print(("PASS " if ok else "FAIL ") + text)
        if not ok:
            failures += 1

    listed = json.loads(subprocess.run([binary, "--list-tools"], capture_output=True, text=True, timeout=30).stdout)["tools"]
    gate(len(listed) == 22, f"--list-tools: {len(listed)} tools")

    # Handshake era.
    a, lines, err = session(binary, [
        {"jsonrpc": "2.0", "id": 1, "method": "initialize",
         "params": {"protocolVersion": "2025-11-25", "clientInfo": {"name": "claude-ai", "version": "1"}, "capabilities": {}}},
        {"jsonrpc": "2.0", "method": "notifications/initialized"},
        {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
        {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "delete_photos", "arguments": {}}},
        {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {"name": "camera_status", "arguments": [1, 2]}},
        {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "list_setups", "arguments": {}}},
        '{"jsonrpc":"2.0","id":6,',
    ])
    r1 = a.get("1", {}).get("result", {})
    gate(r1.get("protocolVersion") == "2025-11-25" and r1.get("serverInfo", {}).get("title") == "justScope camera (Mac connector)"
         and "resultType" not in r1, "handshake: initialize 2025-11-25 with serverInfo (no resultType)")
    gate(a.get("2", {}).get("result", {}).get("tools") == listed, "handshake: tools/list equals --list-tools (22)")
    e3 = a.get("3", {}).get("error", {})
    gate(e3.get("code") == -32602 and "Unknown tool" in e3.get("message", "") and e3.get("data", {}).get("code") == "unknown_tool",
         f"handshake: unknown tool refused: {e3.get('message')}")
    gate(a.get("4", {}).get("error", {}).get("data", {}).get("code") == "bad_arguments", "handshake: arguments not an object: bad_arguments")
    r5 = a.get("5", {}).get("result", {})
    gate(r5.get("isError") is True and r5.get("_meta", {}).get("com.justscope/decision") == "ran",
         f"handshake: list_setups without a camera: a tool error the assistant reads ({(r5.get('content') or [{}])[0].get('text', '')[:70]})")
    gate(a.get("null", {}).get("error", {}).get("code") == -32700, "handshake: malformed JSON: -32700")
    gate(all(l.startswith("{") for l in lines), "handshake: standard output carries only protocol messages")
    gate("connector: list_setups client=Claude args={} decision=ran" in err and "connector: delete_photos client=Claude" in err
         and "decision=refused:unknown_tool" in err, "handshake: one always-on line per call (standard error)")

    a, _, _ = session(binary, [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}}])
    gate(a.get("1", {}).get("result", {}).get("protocolVersion") == "2025-06-18", "handshake: 2025-06-18 still answered (Build 5's clients)")

    # Modern era.
    a, lines, err = session(binary, [
        {"jsonrpc": "2.0", "id": 1, "method": "server/discover", "params": {"_meta": MODERN}},
        {"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {"_meta": MODERN}},
        {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "list_setups", "arguments": {}, "_meta": MODERN}},
        {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {"name": "format_disk", "_meta": MODERN}},
        {"jsonrpc": "2.0", "id": 5, "method": "tools/list",
         "params": {"_meta": {"io.modelcontextprotocol/protocolVersion": "1900-01-01"}}},
        {"jsonrpc": "2.0", "id": 6, "method": "ping", "params": {"_meta": MODERN}},
    ])
    d = a.get("1", {}).get("result", {})
    gate(d.get("supportedVersions") == ["2026-07-28"] and d.get("resultType") == "complete"
         and d.get("_meta", {}).get("io.modelcontextprotocol/serverInfo", {}).get("name") == "justscope",
         "modern: server/discover (2026-07-28, serverInfo, resultType complete)")
    t2 = a.get("2", {}).get("result", {})
    gate(t2.get("tools") == listed and t2.get("resultType") == "complete", "modern: tools/list equals --list-tools (22)")
    r3 = a.get("3", {}).get("result", {})
    gate(r3.get("isError") is True and r3.get("resultType") == "complete", "modern: list_setups without a camera: a tool error, resultType complete")
    e4 = a.get("4", {}).get("error", {})
    gate(e4.get("code") == -32602 and "Unknown tool" in e4.get("message", ""), "modern: unknown tool refused")
    e5 = a.get("5", {}).get("error", {})
    gate(e5.get("code") == -32022 and e5.get("data", {}).get("supported") == ["2026-07-28"], "modern: unsupported version: -32022 with the list")
    gate(a.get("6", {}).get("result", {}).get("resultType") == "complete", "modern: ping")
    gate("connector: list_setups client=Claude" in err, "modern: the client named from _meta clientInfo in the log")

    # Neither era: no initialize and no _meta version.
    a, _, _ = session(binary, [{"jsonrpc": "2.0", "id": 1, "method": "tools/list"}])
    gate(a.get("1", {}).get("error", {}).get("data", {}).get("code") == "no_protocol_version",
         "no initialize and no _meta version: no_protocol_version")

    print("BOTH ERAS: PASS" if failures == 0 else f"BOTH ERAS: {failures} FAILED")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
