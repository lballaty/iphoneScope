#!/usr/bin/env python3
# File: Tools/MacConnector/check-tool-schema.py
# Description: Checks the built connector's MCP tools, as a client sees them: every App Intent in
#              DigiScope/AssistantIntents.swift has its tool (same names as the intents' snake_case, see INTENT_TOOL);
#              each tool has a title, a description, a valid object input schema whose required arguments exist,
#              and annotations (readOnlyHint true only for the tools that change nothing; destructiveHint false on
#              all); no tool name suggests deleting or sending. Also checks the safety gate: without --test-network
#              the connector does not start and says why; with --no-link the MCP handshake over stdin/stdout lists
#              the same tools. Usage: check-tool-schema.py <justscope-connector> <AssistantIntents.swift>
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-12
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04): SetLuckyTargetIntent ↔ set_lucky_target
import json
import re
import subprocess
import sys

INTENT_TOOL = {
    "CameraStatusIntent": "camera_status", "TakePhotoIntent": "take_photo", "VideoIntent": "video",
    "RepeatIntent": "repeat", "MotionTriggerIntent": "motion_trigger", "SetModeIntent": "set_mode",
    "SetZoomIntent": "set_zoom", "SetFocusIntent": "set_focus", "SetExposureIntent": "set_exposure",
    "SetExposureCompensationIntent": "set_exposure_compensation", "LoadConfigurationIntent": "load_configuration",
    "SelectFramingIntent": "select_framing", "SetLuckyTargetIntent": "set_lucky_target",
}
LOG_TOOLS = {"log_summary", "log_errors", "log_since", "log_search", "health_check"}
PHOTO_TOOLS = {"latest_photo", "live_frame", "burst_or_stack_frames"}
READ_ONLY = {"camera_status", "list_setups"} | LOG_TOOLS | PHOTO_TOOLS
EXTRA = {"list_setups"} | LOG_TOOLS | PHOTO_TOOLS
FORBIDDEN = re.compile(r"delete|remove|erase|clear|send|share|upload|export|email", re.I)


def main():
    binary, intents_file = sys.argv[1], sys.argv[2]
    problems = []
    intents = set(re.findall(r"^struct (\w+): JustScopeIntent", open(intents_file).read(), re.M))
    if intents != set(INTENT_TOOL):
        problems.append(f"intents changed: app has {sorted(intents)}; update INTENT_TOOL and the connector's tools")

    listing = json.loads(subprocess.run([binary, "--list-tools"], capture_output=True, text=True, timeout=20).stdout)
    tools = {t["name"]: t for t in listing["tools"]}
    expected = set(INTENT_TOOL.values()) | EXTRA
    if set(tools) != expected:
        problems.append(f"tools {sorted(set(tools) ^ expected)} differ from the intents' list")
    for name, t in tools.items():
        if FORBIDDEN.search(name):
            problems.append(f"{name}: name suggests deleting or sending")
        if not t.get("title") or not (20 <= len(t.get("description", "")) <= 1024):
            problems.append(f"{name}: title or description missing or too long")
        schema = t.get("inputSchema", {})
        props = schema.get("properties", {})
        if schema.get("type") != "object" or not isinstance(props, dict):
            problems.append(f"{name}: input schema is not an object with properties")
        for r in schema.get("required", []):
            if r not in props:
                problems.append(f"{name}: required argument {r} is not a property")
        for p, spec in props.items():
            if spec.get("type") not in ("string", "number", "integer", "boolean"):
                problems.append(f"{name}.{p}: no simple type")
            if "enum" in spec and spec.get("default") not in (None, *spec["enum"]):
                problems.append(f"{name}.{p}: default not one of its choices")
        a = t.get("annotations", {})
        if a.get("destructiveHint") is not False:
            problems.append(f"{name}: destructiveHint must be false")
        if a.get("readOnlyHint") != (name in READ_ONLY):
            problems.append(f"{name}: readOnlyHint {a.get('readOnlyHint')} (expected {name in READ_ONLY})")

    gate = subprocess.run([binary], capture_output=True, text=True, timeout=20, stdin=subprocess.DEVNULL)
    if gate.returncode != 2 or "--test-network" not in gate.stderr or "encryption" not in gate.stderr:
        problems.append(f"gate: without --test-network it must refuse (exit 2) and say why; got exit {gate.returncode}")

    requests = [
        {"jsonrpc": "2.0", "id": 1, "method": "initialize",
         "params": {"protocolVersion": "2025-06-18", "clientInfo": {"name": "claude-code", "version": "1"}, "capabilities": {}}},
        {"jsonrpc": "2.0", "method": "notifications/initialized"},
        {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
        {"jsonrpc": "2.0", "id": 3, "method": "no/such"},
    ]
    run = subprocess.run([binary, "--no-link"], input="".join(json.dumps(r) + "\n" for r in requests),
                         capture_output=True, text=True, timeout=20)
    answers = {m["id"]: m for m in map(json.loads, run.stdout.splitlines())}
    if answers.get(1, {}).get("result", {}).get("protocolVersion") != "2025-06-18":
        problems.append("stdio: initialize did not answer the protocol version")
    if {t["name"] for t in answers.get(2, {}).get("result", {}).get("tools", [])} != set(tools):
        problems.append("stdio: tools/list differs from --list-tools")
    if answers.get(3, {}).get("error", {}).get("code") != -32601:
        problems.append("stdio: an unknown method must be a JSON-RPC error -32601")
    if len(run.stdout.splitlines()) != 3:
        problems.append(f"stdio: expected 3 answers (none for the notification), got {len(run.stdout.splitlines())}")

    if problems:
        print(f"FAIL {len(problems)} problems in {len(tools)} tools")
        for p in problems:
            print(f"  - {p}")
        return 1
    print(f"PASS {len(tools)} tools (one per App Intent, list_setups, 5 log tools, 3 picture tools), schemas valid, read-only marked, "
          f"none deletes or sends; gate refuses without --test-network; stdio handshake OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
