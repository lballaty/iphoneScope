#!/usr/bin/env python3
# File: Tools/DeviceTests/check-layout-logs.py
# Description: Oracle for the layout, loupe and overlay rules (operator 2026-12-11 23:10–23:22), from the always-on log lines
#              (LayoutLog in DigiScope/Loupe.swift):
#                - "layout (<phone>): <what changed>; now tab …, full screen on|off, screen WxH, panel N; photo x,y WxH pt; loupe …"
#                  For each phone, screen size and full-screen state, the photo must be the same rectangle whatever the
#                  tab, Colour view or More… card (it changed size with the tab: defect 23:10).
#                - "layout ERROR (…): loupe aim changed by layout" (the area moved with a layout change: rule 23:17)
#                - "layout ERROR (…): screen content N pt wide on a M pt display" (content off screen: 2026-12-12 02:54)
#                - "loupe ERROR (…): box outside the photo" (box drawn over the margins or the controls: defect 23:16)
#                - "tap ignored: outside the photo" lines are counted (defect 23:18; the sweep's own taps are inside).
#                - "layout self-check FAILED: More… card …" (the card cut while its content fits: operator 2026-12-25).
#                  With the More… card open ("more on") the picture may be smaller on purpose, so open-card layouts are
#                  compared only with the same tab's open card; "more off" (or no "more" part: older builds) as before.
#              Exit 0 = all good, 1 = a FAIL. Usage: check-layout-logs.py LOG [LOG …] [--since 2026-12-11T19:00:00Z]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 10 final
#               regression): only settled layouts compared (a line followed within 300 ms is mid-change), and an open card's
#               panel taken from the next line (SwiftUI folds panel changes into later passes); self-test
#               test-check-layout-logs.py. Run 12 iPad Pro upright: every panel height gave one picture (photo + panel = 1222 pt)
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): the More…
#               card's self-check; open-card layouts grouped per tab
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               open-card layouts grouped per tab and panel height (the card grows with its content)
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): a photo move right after a
#               transfer status line ("reminder shown", "transfer banner shown") is named as such
import json
import re
import sys

LAYOUT = re.compile(r"^layout \(([^)]*)\): (.*); now (.*); photo (\S+ \S+) pt; loupe (\w+) (\S+)$")


def main():
    args = sys.argv[1:]
    since = ""
    if "--since" in args:
        i = args.index("--since")
        since = args[i + 1]
        del args[i:i + 2]
    expect = []
    if "--expect" in args:
        i = args.index("--expect")
        expect = [x for x in args[i + 1].split(",") if x]
        del args[i:i + 2]
    lines = []
    # Per line: (log file, milliseconds since that app launch), to tell a settled layout from one still moving.
    stamps = []
    for path in args:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    e = json.loads(line)
                except ValueError:
                    continue
                if e.get("stage") == "mark" and e.get("time", "") >= since:
                    lines.append(e.get("event", ""))
                    stamps.append((path, e.get("ms")))
    problems = [x for x in lines if x.startswith("layout ERROR") or x.startswith("loupe ERROR")
                or x.startswith("overlay ERROR") or x.startswith("layout self-check FAILED: More… card")]
    overlays = [x for x in lines if x.startswith("overlays on the photo")]
    for name in expect:
        # Each named overlay (warning <id>, Enhanced chip, message, …) must have been seen, so the test
        # really covered it; where it sat is in the line (0% = off the photo).
        if not any(f": {name} " in x or f", {name} " in x for x in overlays):
            problems.append(f"overlay '{name}' never reported (not shown, or not covered by the overlay log)")
    groups = {}
    count = 0
    # Only settled layouts are compared: a line followed within SETTLE_MS by another layout line of the same phone (same
    # log, same launch) was taken mid-change. The panel height and the card's open state reach the log one layout pass
    # after the picture has given way, ~30 ms later (onGeometryChange / preference; build 10 run 12, iPad Pro upright:
    # "photo 740x986 → 564x752; … more off" at 56676 ms, then "more off → more on; … photo 564x752" at 56705 ms), so
    # the first line pairs the new picture with the old state. The settled line after it pairs them correctly.
    SETTLE_MS = 300
    parsed = [(i, m) for i, m in ((i, LAYOUT.match(x)) for i, x in enumerate(lines)) if m]
    lagging = set()
    for k, (i, m) in enumerate(parsed):
        nxt = next(((j, n) for j, n in parsed[k + 1:] if n.group(1) == m.group(1)), None)
        if not nxt:
            continue
        (path_a, ms_a), (path_b, ms_b) = stamps[i], stamps[nxt[0]]
        if path_a == path_b and isinstance(ms_a, (int, float)) and isinstance(ms_b, (int, float)) and 0 <= ms_b - ms_a < SETTLE_MS:
            lagging.add(i)
    # The panel height a settled line's picture was on screen with: the "from" value of the next panel change of the
    # same phone, when there is one. SwiftUI can fold a panel change into a later pass without a line of its own (run
    # 12: "… panel 337, more on; photo 716x955", then at the card's close "panel 267 → panel 236"): the picture was
    # sized for 267 all along, and only the close line says so.
    panel_on_screen = {}
    for k, (i, m) in enumerate(parsed):
        nxt = next((n for _, n in parsed[k + 1:] if n.group(1) == m.group(1)), None)
        if not nxt:
            continue
        moved = re.search(r"(?:^|, )panel (\d+) → panel \d+", nxt.group(2))
        if moved:
            panel_on_screen[i] = moved.group(1)
        else:
            # No panel change named in the next line: the panel it reports was already the one on screen.
            later = re.search(r"(?:^|, )panel (\d+)(?:,|$)", nxt.group(3))
            if later:
                panel_on_screen[i] = later.group(1)
    for i, x in enumerate(lines):
        m = LAYOUT.match(x)
        if not m:
            continue
        count += 1
        if i in lagging:
            continue
        phone, _, now, photo = m.group(1), m.group(2), m.group(3), m.group(4)
        parts = dict((p.split(" ", 1) + [""])[:2] for p in now.split(", ")) if now else {}
        # Start-up lines before the panel or the preview has been measured.
        if parts.get("panel") == "0" or photo.endswith(" 0x0") or " 0x" in photo:
            continue
        more = parts.get("more", "off")
        if i in panel_on_screen:
            parts["panel"] = panel_on_screen[i]
        # An open card is as tall as its content (MoreCardSizing): when a row appears in it the panel grows and the
        # picture gives way (build 7 device run 2026-12-25: Shoot card panel 361 -> 377 pt). So open-card layouts are
        # compared per tab AND panel height: the same card size must give the same picture.
        key = (phone, parts.get("screen", "?"), parts.get("full", "?") + ("" if more == "off" else
               f", More… open on {parts.get('tab', '?')}, panel {parts.get('panel', '?')}"))
        # The same rectangle within 1 pt (rounding: 92,47 689x919 vs 93,48 689x918 on the iPad, 2026-12-12).
        nums = [int(v) for v in re.findall(r"-?\d+", photo)]
        bucket = groups.setdefault(key, {})
        same = next((p for p in bucket if len(nums) == 4 and all(abs(a - b) <= 1 for a, b in
                     zip(nums, [int(v) for v in re.findall(r"-?\d+", p)]))), photo)
        bucket.setdefault(same, []).append(parts.get("tab", "?"))
    for (phone, screen, full), photos in sorted(groups.items()):
        if len(photos) > 1:
            problems.append(f"{phone}, screen {screen}, full {full}: the photo changed size or place with the layout: "
                            + "; ".join(f"{p} on tab(s) {sorted(set(t))}" for p, t in photos.items()))
    # Name the cause when a photo move came with nothing the user opened (no tab, full-screen or screen change) right
    # after a "Save photos on" status line appeared: the banner in the column above the photo did that (final Build 5
    # device run 2026-12-15). Up to 5 lines back.
    for i, x in enumerate(lines):
        m = re.match(r"^layout \(([^)]+)\): photo (\S+ \S+) → photo (\S+ \S+);", x)
        if not m:
            continue
        before = lines[max(0, i - 5):i]
        cause = next((b for b in reversed(before) if b.startswith("transfer: reminder shown") or b.startswith("transfer banner shown")), None)
        if cause:
            problems.append(f"{m.group(1)}: the photo moved ({m.group(2)} → {m.group(3)}) when a transfer status appeared: {cause[:90]}")
    ignored = [x for x in lines if x.startswith("tap ignored: outside the photo")]
    checks = [x for x in lines if x.startswith("loupe check")]
    print(f"layout: {count} layout lines, {len(checks)} loupe checks, {len(ignored)} taps outside the photo ignored, "
          f"{len(overlays)} overlay lines, {len(problems)} problem(s)")
    seen = {}
    for x in overlays:
        for part in x.split(": ", 1)[1].split(", "):
            name, _, rest = part.rpartition(" ")
            if name and rest.endswith("%"):
                seen[name] = max(seen.get(name, 0), int(rest[:-1]))
            elif "%" in part:
                n, pct = part.split(" (")[0].rsplit(" ", 1)
                seen[n] = max(seen.get(n, 0), int(pct.rstrip("%")))
    if seen:
        print("  largest share of the photo each overlay covered: "
              + ", ".join(f"{k} {v}%" for k, v in sorted(seen.items())))
    for (phone, screen, full), photos in sorted(groups.items()):
        print(f"  {phone}, screen {screen}, full {full}: photo {', '.join(photos)}")
    for p in problems:
        print("FAIL", p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
