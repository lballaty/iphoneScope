#!/usr/bin/env python3
# File: Tools/AstroMeasurements/plot-alignment-log.py
# Description: Reads justScope's diagnostics log (Documents/Diagnostics/log.jsonl, one JSON object per line, the event
#              text in "ev") and pulls out the per-frame alignment lines that Lucky and Stack write
#              ("lucky align frame 12 t 0.433 ok picture dx 3.10 dy -2.00 ncc 0.91 psr 24.1 edge 0 drift 3.0,-2.1 gyro -").
#              Writes one CSV per run (frame, time, lined up, how, dx, dy, ncc, psr, edge, drift and motion-sensor
#              predictions) and, when matplotlib is installed, a PNG of shift against time with the drift line's and the
#              motion sensor's predictions beside the measured shifts. For the scope session (plan B6, research review
#              2026-12-27, measurement items 2 and 3: is the drift linear, does the ring pull shifts to zero, how far off
#              is the motion sensor at 20x, 40x and 60x). No third-party package is needed for the CSV.
#              Usage: python3 -I Tools/AstroMeasurements/plot-alignment-log.py <log.jsonl> [output folder]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, B6 rework)
# Created: 2026-12-27

import csv
import json
import re
import sys
from pathlib import Path

LINE = re.compile(
    r"(?P<mode>lucky|stack) align frame (?P<frame>\d+) t (?P<t>[-\d.]+) (?P<ok>ok|no) (?P<how>.+?) "
    r"dx (?P<dx>[-\d.]+|-) dy (?P<dy>[-\d.]+|-) ncc (?P<ncc>[-\d.]+) psr (?P<psr>[-\d.]+) edge (?P<edge>[01]) "
    r"drift (?P<drift>[-\d.,]+|-) gyro (?P<gyro>[-\d.,]+|-)"
    r"(?: coarse (?P<coarse>[-\d.,]+|-))?"
)
FIELDS = ["frame", "t", "ok", "how", "dx", "dy", "ncc", "psr", "edge", "drift_x", "drift_y", "gyro_x", "gyro_y",
          "coarse_x", "coarse_y"]


def pair(text):
    """'3.0,-2.1' -> (3.0, -2.1); '-' -> (None, None)."""
    if text == "-":
        return None, None
    x, y = text.split(",")
    return float(x), float(y)


def number(text):
    return None if text == "-" else float(text)


def runs(path):
    """Yields (mode, [rows]) per run: a run ends where frame numbers restart or the mode changes."""
    current, mode, seen = [], None, set()
    with open(path, encoding="utf-8") as handle:
        for raw in handle:
            try:
                event = json.loads(raw).get("ev", "")
            except (json.JSONDecodeError, AttributeError):
                continue
            m = LINE.search(event)
            if not m:
                continue
            frame = int(m["frame"])
            if current and (mode != m["mode"] or frame in seen):
                yield mode, current
                current, seen = [], set()
            mode = m["mode"]
            seen.add(frame)
            dx, dy = pair(m["drift"])
            gx, gy = pair(m["gyro"])
            cx, cy = pair(m["coarse"] or "-")
            current.append({
                "frame": int(m["frame"]), "t": float(m["t"]), "ok": m["ok"] == "ok", "how": m["how"],
                "dx": number(m["dx"]), "dy": number(m["dy"]), "ncc": float(m["ncc"]), "psr": float(m["psr"]),
                "edge": m["edge"] == "1", "drift_x": dx, "drift_y": dy, "gyro_x": gx, "gyro_y": gy,
                "coarse_x": cx, "coarse_y": cy,
            })
    if current:
        yield mode, current


def plot(rows, title, out_png):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        return False
    rows = sorted(rows, key=lambda r: r["t"])
    fig, axes = plt.subplots(2, 1, figsize=(9, 7), sharex=True)
    for ax, key, label in ((axes[0], "x", "shift x (px)"), (axes[1], "y", "shift y (px)")):
        ok = [r for r in rows if r["ok"]]
        ax.plot([r["t"] for r in ok], [r["d" + key] for r in ok], "o", label="lined up")
        drift = [r for r in rows if r["drift_" + key] is not None]
        ax.plot([r["t"] for r in drift], [r["drift_" + key] for r in drift], "-", label="drift line")
        gyro = [r for r in rows if r["gyro_" + key] is not None]
        if gyro:
            ax.plot([r["t"] for r in gyro], [r["gyro_" + key] for r in gyro], "x", label="motion sensor")
        failed = [r for r in rows if not r["ok"] and r["drift_" + key] is not None]
        ax.plot([r["t"] for r in failed], [r["drift_" + key] for r in failed], "r|", markersize=14, label="not lined up")
        ax.set_ylabel(label)
        ax.grid(True, alpha=0.3)
    axes[0].legend(loc="best", fontsize=8)
    axes[1].set_xlabel("time (s)")
    fig.suptitle(title)
    fig.savefig(out_png, dpi=110)
    plt.close(fig)
    return True


def main():
    if len(sys.argv) < 2:
        print("usage: python3 -I plot-alignment-log.py <log.jsonl> [output folder]")
        return 2
    source = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(".")
    out.mkdir(parents=True, exist_ok=True)
    count = 0
    for k, (mode, rows) in enumerate(runs(source), start=1):
        count += 1
        stem = out / f"alignment-{mode}-run{k:02d}"
        with open(stem.with_suffix(".csv"), "w", newline="", encoding="utf-8") as handle:
            writer = csv.DictWriter(handle, fieldnames=FIELDS)
            writer.writeheader()
            for r in sorted(rows, key=lambda r: r["t"]):
                writer.writerow(r)
        lined = sum(r["ok"] for r in rows)
        edges = sum(r["edge"] for r in rows)
        drew = plot(rows, f"{mode} run {k}: {lined} of {len(rows)} lined up, {edges} edge hits", stem.with_suffix(".png"))
        print(f"{stem.with_suffix('.csv')}: {mode}, {len(rows)} frames, {lined} lined up, {edges} edge hits"
              + (f"; plot {stem.with_suffix('.png')}" if drew else "; no plot (matplotlib not installed)"))
    if count == 0:
        print("no alignment lines found (they start 'lucky align frame' or 'stack align frame')")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
