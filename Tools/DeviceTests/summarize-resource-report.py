#!/usr/bin/env python3
# File: Tools/DeviceTests/summarize-resource-report.py
# Description: One plain line for an iOS resource report (DigiScope.cpu_resource-….ips and the other *_resource
#              kinds): what iOS measured against which limit, when, where the samples were (main thread, screen
#              updates whose stack was cut short, Swift tasks, dispatch queues, other threads) and the heaviest app
#              frames, symbolicated with atos when a dSYM with the report's UUID is given or found. Build 13
#              regression 2 (2026-12-31): a CPU use report on the iPhone 12 was counted as "1 new crash report",
#              which reads like a crash; run-all.sh now reports these apart (result "resource-reports") with this line.
#              Usage: summarize-resource-report.py <report.ips> [dSYM or folder to search for DigiScope.app.dSYM …]
#              Prints the line; exit 0 (2 when the report can't be read).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 cpu report)
# Created: 2026-12-31

import glob
import json
import os
import re
import subprocess
import sys

FRAME = re.compile(r"^(\s*)(\d+)\s+(?:\?\?\?|.+?) \((\S+) \+ (\d+)\) \[(0x[0-9a-fA-F]+)\]")
SCREEN_IMAGES = {"SwiftUI", "SwiftUICore", "UIKitCore", "AttributeGraph", "CoreFoundation", "QuartzCore", "UpdateCycle"}


class Node:
    def __init__(self, depth, count, image, address):
        self.depth, self.count, self.image, self.address = depth, count, image, address
        self.children = []

    def walk(self):
        yield self
        for c in self.children:
            yield from c.walk()


def parse(text):
    """Header fields, the app's load address and the sample tree (roots) of the target process."""
    lines = text.splitlines()
    info = {}
    try:
        info.update(json.loads(lines[0]))
    except (ValueError, IndexError):
        pass
    for line in lines:
        m = re.match(r"^(Event|CPU|Wakeups|Writes|Action taken|Date/Time|End time|Duration|Steps|Hardware model|Num samples):\s+(.*)$", line)
        if m and m.group(1) not in info:
            info[m.group(1)] = m.group(2).strip()
    uuid = (info.get("slice_uuid") or "").upper()
    load = None
    for line in lines:
        if uuid and f"<{uuid}>" in line.upper():
            m = re.match(r"^\s*(0x[0-9a-fA-F]+)", line)
            if m:
                load = m.group(1)
                break
    # The sample tree: the "Powerstats for:" section of the target process, up to its blank line after the tree.
    roots, stack, in_tree = [], [], False
    for line in lines:
        if line.startswith("Powerstats for:"):
            in_tree, roots, stack = True, [], []
            continue
        if not in_tree:
            continue
        if line.startswith("Binary Images") or line.strip().startswith("Binary Images:"):
            break
        m = FRAME.match(line)
        if not m:
            if roots and not line.strip():
                in_tree = False
            continue
        depth = len(m.group(1))
        node = Node(depth, int(m.group(2)), m.group(3), m.group(5))
        while stack and stack[-1].depth >= depth:
            stack.pop()
        (stack[-1].children if stack else roots).append(node)
        stack.append(node)
    return info, load, roots


def classify(root, app):
    images = [n.image for n in root.walk()]
    if root.image == "dyld" and any(i == app for i in images[:3]):
        return "main thread"
    if root.image.startswith("libswift_Concurrency"):
        return "Swift tasks"
    if root.image == "libsystem_pthread.dylib":
        return "dispatch queues" if "libdispatch.dylib" in images else "other threads"
    if root.image in SCREEN_IMAGES:
        return "screen updates (stack cut short)"
    return "other"


def leaf_app_frames(roots, app):
    """(count, address) of each app frame with no deeper app frame below it: where the app's own time went."""
    out = []

    def visit(node):
        deeper = any(n.image == app for c in node.children for n in c.walk())
        if node.image == app and not deeper:
            out.append((node.count, node.address))
        for c in node.children:
            visit(c)
    for r in roots:
        visit(r)
    return out


def find_dwarf(uuid, places):
    """The DWARF file inside a DigiScope.app.dSYM whose UUID matches, from dSYMs or folders given."""
    candidates = []
    for p in places:
        if p.endswith(".dSYM"):
            candidates.append(p)
        elif os.path.isdir(p):
            candidates += glob.glob(os.path.join(p, "**", "DigiScope.app.dSYM"), recursive=True)
    for c in candidates:
        try:
            out = subprocess.run(["dwarfdump", "--uuid", c], capture_output=True, text=True, timeout=30).stdout
        except (OSError, subprocess.SubprocessError):
            continue
        for line in out.splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[1].upper() == uuid.upper():
                return parts[-1]
    return None


def shorten(symbol):
    s = symbol.replace(" (in DigiScope)", "")
    m = re.match(r"^(.*?)\s*\(([^()]*\.swift:\d+)\)\s*$", s)
    where = m.group(2) if m else None
    name = m.group(1) if m else s
    name = re.sub(r"^(specialized |closure #\d+ in |static |@objc )+", "", name)
    name = re.sub(r"\(.*$", "", name).strip()
    return f"{name} ({where})" if where else name


def symbolicate(dwarf, load, addresses):
    if not dwarf or not load or not addresses:
        return {}
    try:
        out = subprocess.run(["atos", "-arch", "arm64", "-o", dwarf, "-l", load] + addresses,
                             capture_output=True, text=True, timeout=60).stdout.splitlines()
    except (OSError, subprocess.SubprocessError):
        return {}
    return {a: shorten(s) for a, s in zip(addresses, out)}


def seconds_text(t):
    m = re.search(r"(\d\d:\d\d:\d\d)", t or "")
    return m.group(1) if m else "?"


def summarize(path, places, name=None):
    with open(path, encoding="utf-8", errors="replace") as f:
        text = f.read()
    return summarize_text(text, places, name or os.path.basename(path))


def summarize_text(text, places, name):
    info, load, roots = parse(text)
    app = "DigiScope"
    kind = "CPU use" if "cpu" in name.lower() or info.get("Event", "").startswith("cpu") else \
        "wake-up" if "wakeups" in name.lower() else "disk write" if "diskwrites" in name.lower() else "resource"
    measured = info.get("CPU") or info.get("Wakeups") or info.get("Writes") or info.get("Event", "?")
    m = re.match(r"(\d+) seconds cpu time over (\d+) seconds \((\d+)% cpu average\), exceeding limit of (\d+)% cpu over (\d+) seconds", measured)
    if m:
        measured = f"{m.group(1)} s CPU over {m.group(2)} s ({m.group(3)}%), iOS limit {m.group(4)}% over {m.group(5)} s"
    when = f"{seconds_text(info.get('Date/Time'))}–{seconds_text(info.get('End time'))} UTC"
    groups = {}
    for r in roots:
        g = classify(r, app)
        groups[g] = groups.get(g, 0) + r.count
    total = sum(groups.values())
    where = ", ".join(f"{g} {c}" for g, c in sorted(groups.items(), key=lambda kv: -kv[1])) or "no samples read"
    leaves = leaf_app_frames(roots, app)
    uuid = info.get("slice_uuid", "")
    dwarf = find_dwarf(uuid, places) if uuid else None
    names = symbolicate(dwarf, load, sorted({a for _, a in leaves}))
    tally = {}
    for count, address in leaves:
        offset = f"{app}+{int(address, 16) - int(load, 16):#x}" if load else address
        label = names.get(address, offset)
        tally[label] = tally.get(label, 0) + count
    top = sorted(tally.items(), key=lambda kv: -kv[1])[:5]
    frames = "; ".join(f"{label} x{c}" for label, c in top) or "none"
    symbols = "symbolicated" if names else f"not symbolicated (no dSYM with UUID {uuid or '?'})"
    return (f"{kind} report (not a crash) {name}: {measured}, {when}, action {info.get('Action taken', '?')}; "
            f"{total} samples: {where}; heaviest app frames ({symbols}): {frames}")


def main():
    if len(sys.argv) < 2:
        print(__doc__ or "usage: summarize-resource-report.py <report.ips> [dSYM or folder …]")
        return 2
    try:
        print(summarize(sys.argv[1], sys.argv[2:]))
    except OSError as e:
        print(f"resource report not readable: {sys.argv[1]}: {e}")
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
