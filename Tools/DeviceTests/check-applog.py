#!/usr/bin/env python3
# File: Tools/DeviceTests/check-applog.py
# Description: Checks a pulled always-on log (app-log.jsonl, optionally with app-log.1.jsonl) against the
#              logging assignment: every line has the header fields, sequence numbers rise within a session,
#              captures have IDs and every save line names one, no "log self-check:" error line, and none of
#              the --forbid strings (typed names, the device's own name) appears in a line or in summary.txt.
#              The forbidden strings are reported by number only, so the output never repeats them.
#              Usage: check-applog.py LOG [LOG ...] [--summary summary.txt] [--since ISO] [--expect "text" ...]
#                     [--forbid "text" ...]
#              Prints one PASS/FAIL line per check and exits 1 if any failed.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
# Created: 2026-12-11

import argparse
import json
import re
import sys

FIELDS = ["t", "lvl", "ev", "src", "app", "dev", "ios", "role", "sess", "seq"]
SAVE_WORDS = ["photos saved", "photo save FAILED", "video saved to Photos", "video save FAILED", "save done", "save queued"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("logs", nargs="+")
    ap.add_argument("--summary")
    ap.add_argument("--since", default="")
    ap.add_argument("--expect", action="append", default=[], help="text that must appear in some event")
    ap.add_argument("--forbid", action="append", default=[],
                    help="text that must not appear in any line or in the summary (typed names, the device name)")
    a = ap.parse_args()

    lines, bad_json = [], 0
    for path in a.logs:
        with open(path, encoding="utf-8") as f:
            for raw in f:
                raw = raw.strip()
                if not raw:
                    continue
                try:
                    lines.append(json.loads(raw))
                except json.JSONDecodeError:
                    bad_json += 1
    lines = [l for l in lines if l.get("t", "") >= a.since]
    failed = False

    def report(name, ok, note=""):
        nonlocal failed
        failed |= not ok
        print(f"{'PASS' if ok else 'FAIL'} {name}{': ' + note if note else ''}")

    report("lines read", len(lines) > 0 and bad_json == 0, f"{len(lines)} lines, {bad_json} unreadable")
    missing = [l for l in lines if any(k not in l for k in FIELDS)]
    report("header fields on every line", not missing,
           f"{len(missing)} lines missing fields" + (f", first: {missing[0]}" if missing else ""))
    ms = [l for l in lines if not re.match(r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$", l.get("t", ""))]
    report("time is UTC with milliseconds", not ms, f"{len(ms)} lines not")

    by_sess = {}
    for l in lines:
        by_sess.setdefault(l.get("sess"), []).append(l.get("seq", 0))
    gaps = [s for s, seqs in by_sess.items() if seqs != sorted(seqs) or len(set(seqs)) != len(seqs)]
    report("sequence rises within each session", not gaps, f"{len(by_sess)} sessions; out of order in {gaps}")

    starts = [l for l in lines if l["ev"].startswith("capture start:")]
    ends = [l for l in lines if l["ev"].startswith("capture end:")]
    report("captures have IDs", all("cap" in l for l in starts + ends),
           f"{len(starts)} starts, {len(ends)} ends, IDs: {sorted({l.get('cap') for l in starts})[:12]}")
    saves = [l for l in lines if any(l["ev"].startswith(w) for w in SAVE_WORDS)]
    unnamed = [l for l in saves if "cap" not in l]
    report("every save line names its capture", not unnamed,
           f"{len(saves)} save lines" + (f"; without ID: {[u['ev'][:80] for u in unnamed[:3]]}" if unnamed else ""))

    checks = [l for l in lines if l["ev"].startswith("log self-check:")]
    report("no self-check errors", not checks, "; ".join(l["ev"][:140] for l in checks[:3]))

    if a.forbid:
        blobs = [json.dumps(l, ensure_ascii=False) for l in lines]
        if a.summary:
            with open(a.summary, encoding="utf-8") as f:
                blobs.append(f.read())
        found = sorted({t for t in a.forbid if t and any(t in b for b in blobs)})
        report("no typed name or device name in the log or summary", not found,
               f"{len(a.forbid)} forbidden strings; found: {len(found)} (" + ", ".join(f"#{a.forbid.index(t) + 1}" for t in found) + ")")

    for text in a.expect:
        hit = [l for l in lines if text in l["ev"]]
        report(f"expected line: {text}", bool(hit), hit[0]["ev"][:160] if hit else "not found")

    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
