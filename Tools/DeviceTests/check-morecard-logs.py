#!/usr/bin/env python3
# File: Tools/DeviceTests/check-morecard-logs.py
# Description: Oracle for the More… card's size (operator 2026-12-25, iPad Pro 12.9: "compressed into a tiny window that
#              scrolls … make sure it works better on ipads and on iphone"), from the app's always-on lines
#              (DigiScope/MoreCardSizing.swift):
#                "More… card layout on the <tab> tab (<phone>): content N pt, card N pt, limit N pt (<room>), scrolls yes|no"
#                "layout self-check FAILED: More… card on the <tab> tab (<phone>) cut while it fits: …"
#              FAIL when: a FAILED line appears; a wanted tab/phone pair logged no line; its last (settled) line says
#              the room was never measured; or a card on an iPad or Mac (room "55 %" or "side column") scrolls at all
#              (the defect itself). A phone card over its 45 % limit may
#              scroll; it is reported, not failed. Since 2026-12-29 also FAIL when a wanted pair logged no
#              "More… card open (over the picture|in the side column) …: preview WxH pt …, card WxH pt" line, and on
#              "layout self-check FAILED: More… card … resized the picture" (the card shrank the picture: operator
#              2026-12-29, "it reduces the display image too tiny").
#              Usage: check-morecard-logs.py --since <UTC> --want "camera phone:Colour,Shoot,Focus" [--want "remote:…"] LOG…
#              Exit 0 = PASS, 1 = FAIL.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
# Created: 2026-12-25
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               morecardoverlay): the open line (picture and card sizes) is required per device and tab
import json
import re
import sys

LINE = re.compile(r"^More… card layout on the (\w+) tab \(([^)]+)\): content (\d+) pt, card (\d+) pt, limit (\d+) pt \((.*)\), scrolls (yes|no)$")
OPEN = re.compile(r"^More… card open (over the picture|in the side column) on the (\w+) tab \(([^)]+)\): preview \d+x\d+ pt")


def main():
    args = sys.argv[1:]
    since, wants, logs = "", [], []
    while args:
        a = args.pop(0)
        if a == "--since":
            since = args.pop(0)
        elif a == "--want":
            phone, _, tabs = args.pop(0).partition(":")
            wants += [(phone, t) for t in tabs.split(",") if t]
        else:
            logs.append(a)
    events = []
    for path in logs:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    e = json.loads(line)
                except ValueError:
                    continue
                if e.get("time", "") >= since:
                    events.append(e.get("event", ""))
    problems, seen = [], {}
    for ev in events:
        if ev.startswith("layout self-check FAILED: More… card"):
            problems.append(ev)
        m = LINE.match(ev)
        if m:
            seen[(m.group(2), m.group(1))] = m  # the settled (last) line per device and tab is judged
    for (phone, tab), m in seen.items():
        _, _, content, card, limit, room, scrolls = m.groups()
        large = "55 %" in room or "side column" in room
        if large and scrolls == "yes":
            problems.append(f"{phone}, {tab}: the card scrolls on an iPad or Mac (content {content} pt in {card} pt, limit {limit} pt, {room})")
        if room.startswith("not measured"):
            problems.append(f"{phone}, {tab}: the card's room was never measured (held to the tab height: the old defect)")
    # The open line (operator 2026-12-29: the card must slide out over the picture, which keeps its size): picture and
    # card sizes in points, per device and tab.
    opened = {}
    for ev in events:
        m = OPEN.match(ev)
        if m:
            opened[(m.group(3), m.group(2))] = ev
    for phone, tab in wants:
        if (phone, tab) not in seen:
            problems.append(f"{phone}, {tab}: no More… card layout line (card not opened, or the build lacks the self-check)")
        if (phone, tab) not in opened:
            problems.append(f"{phone}, {tab}: no “More… card open …” line with the picture and card sizes (build before 2026-12-29?)")
    print(f"morecard: {len(seen)} card line(s), {len(problems)} problem(s)")
    for (phone, tab), m in sorted(seen.items()):
        print(f"  {m.group(0)}")
    for p in problems:
        print("FAIL", p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
