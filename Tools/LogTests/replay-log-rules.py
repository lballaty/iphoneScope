#!/usr/bin/env python3
# File: Tools/LogTests/replay-log-rules.py
# Description: Replays a pulled always-on log (app-log*.jsonl, oldest first, or one joined file) through the log-volume
#              rules of feat/loglonger and reports the bytes per hour before and after, and how many hours the
#              retained log (default 3 files of 3 MB) then holds. The rules, as the app applies them:
#                - "picture second: …" (once a second) and "picture steadiness: picture jumped …" (every jump) go to the
#                  test-mode log only; the always-on log gets one "picture 10 s: …" line per 10 s of picture checks;
#                - "picture steadiness: measuring / not measurable" and "shake A -> B" are written only once the new
#                  state has held 1 s (LogCoalescer), with the brief changes before it counted on the line;
#                - "shake 10 s: …" once per 10 s in which the dot changed (changes, logged, time share per state).
#              A replay is an estimate: the replay sees only the lines the old build wrote, so a change counts as held
#              when the next change came 1 s or more later; new lines are sized from the old lines they replace.
#              Usage: replay-log-rules.py <log.jsonl> [more parts, oldest first] [--files 3 --file-mb 3]
#              Prints one summary block; exit 0. Reads only the given files.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
# Created: 2026-12-30
import argparse
import collections
import datetime
import json
import re
import statistics
import sys

HOLD_S = 1.0
PERIOD_S = 10.0
SHAKE = re.compile(r"^shake (\w+) -> (\w+),")
STEADY = re.compile(r"^picture steadiness: (measuring|not measurable)")


def when(t):
    return datetime.datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp()


def coalesce(changes):
    """changes: [(time, new_state, line_bytes)] in order. Returns the indices a 1 s hold keeps (the state must differ
    from the last kept one), as the app's LogCoalescer does."""
    kept, logged = [], None
    for i, (t, state, _) in enumerate(changes):
        nxt = changes[i + 1][0] if i + 1 < len(changes) else float("inf")
        if nxt - t >= HOLD_S and state != logged:
            kept.append(i)
            logged = state
    return kept


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("logs", nargs="+")
    ap.add_argument("--files", type=int, default=3)
    ap.add_argument("--file-mb", type=float, default=3.0)
    a = ap.parse_args()

    rows = []
    for path in a.logs:
        with open(path, "rb") as f:
            for raw in f:
                try:
                    j = json.loads(raw)
                except ValueError:
                    continue
                rows.append((when(j["t"]), j.get("ev", ""), len(raw)))
    if not rows:
        print("no lines")
        return 0
    rows.sort(key=lambda r: r[0])
    hours = (rows[-1][0] - rows[0][0]) / 3600
    before = sum(r[2] for r in rows)

    kept_bytes = 0
    second_sizes, second_buckets = [], set()
    shakes, steadies = [], []
    removed = collections.Counter()
    for t, ev, n in rows:
        if ev.startswith("picture second:"):
            second_sizes.append(n)
            second_buckets.add(int(t // PERIOD_S))
            removed["picture second"] += n
        elif ev.startswith("picture steadiness: picture jumped"):
            removed["picture jumped"] += n
        elif STEADY.match(ev):
            steadies.append((t, STEADY.match(ev).group(1), n))
            removed["steadiness state"] += n
        elif SHAKE.match(ev):
            shakes.append((t, SHAKE.match(ev).group(2), n))
            removed["shake change"] += n
        else:
            kept_bytes += n

    # New lines: the 10 s picture summary is the second line plus "min … p90 …" and the label (~40 bytes); a held
    # change carries "; held 1 s after N brief changes" (~35 bytes); the shake summary is an envelope plus ~110 bytes.
    envelope = statistics.median(n - len(ev.encode()) for _, ev, n in rows)
    picture_ten = len(second_buckets) * ((statistics.median(second_sizes) if second_sizes else 0) + 40)
    kept_shake = coalesce(shakes)
    kept_steady = coalesce(steadies)
    held = sum(shakes[i][2] + 35 for i in kept_shake) + sum(steadies[i][2] + 35 for i in kept_steady)
    shake_buckets = {int(t // PERIOD_S) for t, _, _ in shakes}
    shake_ten = len(shake_buckets) * (envelope + 110)
    after = kept_bytes + picture_ten + held + shake_ten

    cap = a.files * a.file_mb * 1_000_000
    rate_before, rate_after = before / hours, after / hours
    print(f"replayed: {len(rows)} lines, {before / 1e6:.2f} MB over {hours * 60:.1f} min ({', '.join(a.logs)})")
    print(f"removed from the always-on log: " + ", ".join(f"{k} {v / before * 100:.1f} %" for k, v in removed.most_common()))
    print(f"added: picture 10 s {picture_ten / 1e3:.0f} kB ({len(second_buckets)} lines), held changes {held / 1e3:.0f} kB "
          f"(shake {len(kept_shake)} of {len(shakes)}, steadiness {len(kept_steady)} of {len(steadies)}), "
          f"shake 10 s {shake_ten / 1e3:.0f} kB ({len(shake_buckets)} lines)")
    print(f"before: {rate_before / 1e6:.2f} MB/hour; 2 x 2 MB held {4e6 / rate_before:.1f} h")
    print(f"after:  {rate_after / 1e6:.2f} MB/hour ({after / before * 100:.0f} % of before); "
          f"{a.files} x {a.file_mb:g} MB holds {cap / rate_after:.1f} h (2 x 2 MB would hold {4e6 / rate_after:.1f} h)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
