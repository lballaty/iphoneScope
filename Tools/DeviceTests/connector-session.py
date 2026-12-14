#!/usr/bin/env python3
# File: Tools/DeviceTests/connector-session.py
# Description: Drives the Mac connector (justscope-connector --test-network) as an MCP client would (Claude Code's
#              client name), against the real camera phone: camera_status (waits for the link), list_setups,
#              set_zoom 2, set_mode burst, set_focus infinity then auto, take_photo (Single), then puts the zoom and
#              mode back as found; then the log tools (health_check, log_summary, log_search), which fetch the camera
#              phone's Send diagnostics package over the Network.framework link. Checks each answer and prints one line per step plus "SESSION PASS|FAIL".
#              Only inside a device slot (it joins the phones' link as a remote). Usage:
#              connector-session.py <justscope-connector> <transcript file>
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-12
import json
import re
import subprocess
import sys
import time


def main():
    binary, transcript = sys.argv[1], sys.argv[2]
    proc = subprocess.Popen([binary, "--test-network"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=open(transcript + ".stderr", "w"), text=True, bufsize=1)
    log = open(transcript, "w")
    next_id = [0]
    failures = []

    def rpc(method, params=None):
        next_id[0] += 1
        msg = {"jsonrpc": "2.0", "id": next_id[0], "method": method, "params": params or {}}
        proc.stdin.write(json.dumps(msg) + "\n")
        proc.stdin.flush()
        line = proc.stdout.readline()
        log.write(f">> {json.dumps(msg)}\n<< {line}")
        return json.loads(line)

    def tool(name, args=None, expect=None, error_ok=False):
        time.sleep(1.1)  # the connector's rate limit: one action a second
        r = rpc("tools/call", {"name": name, "arguments": args or {}})["result"]
        text = r["content"][0]["text"]
        ok = (error_ok or not r["isError"]) and (expect is None or re.search(expect, text) is not None)
        print(f"{'PASS' if ok else 'FAIL'} {name} {json.dumps(args or {})}: {text}")
        if not ok:
            failures.append(name)
        return text

    rpc("initialize", {"protocolVersion": "2025-06-18", "clientInfo": {"name": "claude-code", "version": "test"}, "capabilities": {}})
    proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
    proc.stdin.flush()
    started = time.time()
    status = tool("camera_status", expect=r"Battery .*connected to camera phone")
    print(f"INFO first answer after {time.time() - started:.1f} s")
    zoom = float(re.search(r"zoom ([\d.]+)×", status).group(1)) if re.search(r"zoom ([\d.]+)×", status) else 1.0
    mode = (re.search(r"Mode (\w+)", status).group(1) if re.search(r"Mode (\w+)", status) else "Single").lower()
    tool("list_setups", expect=r"Configurations: ")
    tool("set_zoom", {"zoom": 2}, expect=r"^Zoom 2\.0×|^Zoom is already 2\.0×")
    tool("set_mode", {"mode": "burst"}, expect=r"Burst")
    tool("set_focus", {"focus": "infinity"}, expect=r"infinity and locked")
    tool("set_focus", {"focus": "auto"}, expect=r"back to auto")
    tool("set_mode", {"mode": "single"}, expect=r"Single")
    tool("take_photo", {"when": "now"}, expect=r"Photo taken|Photo started")
    time.sleep(3)
    # Stage C: pictures as MCP image content. A burst after the Single photo: the camera's records (settings
    # it was taken with, frame scores, frame pictures) for both.
    tool("set_mode", {"mode": "burst"}, expect=r"Burst")
    tool("take_photo", {"when": "now"}, expect=r"Burst taken|Burst started")
    time.sleep(8)
    for name, args, count, expect in [("latest_photo", {}, 2, r"Taken with: photo \d+ \(Burst\).*10 frames, 3 kept"),
                                      ("latest_photo", {"back": 1, "include_log": False}, 2, r"Taken with: photo \d+ \(Single\)"),
                                      ("burst_or_stack_frames", {}, 10, r"10 frames, 3 kept"),
                                      ("live_frame", {}, 1, r"Live picture")]:
        time.sleep(0.2)
        r = rpc("tools/call", {"name": name, "arguments": args})["result"]
        images = [c for c in r["content"] if c.get("type") == "image"]
        text = r["content"][0]["text"]
        ok = (not r["isError"] and len(images) == count and all(c.get("mimeType") == "image/jpeg" for c in images)
              and re.search(expect, text, re.S) is not None)
        print(f"{'PASS' if ok else 'FAIL'} {name} {json.dumps(args)}: {len(images)} images; {text[:200]}")
        if not ok:
            failures.append(name)
    tool("set_mode", {"mode": "single"}, expect=r"Single")
    tool("camera_status", expect=r"Battery")
    tool("set_zoom", {"zoom": zoom}, expect=r"Zoom")
    tool("set_mode", {"mode": mode}, expect=r"Mode")
    # Stage B: the camera phone's log over the Network.framework link (Send diagnostics package).
    tool("health_check", {"minutes": 15}, expect=r"^Health of the camera phone")
    tool("log_summary", expect=r"Log: \d+ lines")
    tool("log_search", {"query": "Mac connector", "minutes": 15}, expect=r"lines matching")
    proc.stdin.close()
    proc.wait(timeout=10)
    print("SESSION PASS" if not failures else f"SESSION FAIL ({', '.join(failures)})")
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
