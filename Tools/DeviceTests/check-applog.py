#!/usr/bin/env python3
# File: Tools/DeviceTests/check-applog.py
# Description: Checks a pulled always-on log (app-log.jsonl, optionally with app-log.1.jsonl) against the
#              logging assignment: every line has the header fields, sequence numbers rise within a session,
#              captures have IDs and every save line names one, and no name or note the user typed (taken
#              from a Send diagnostics summary.txt, if given) appears in the log as text.
#              Usage: check-applog.py LOG [LOG ...] [--summary summary.txt] [--since ISO] [--expect "text" ...]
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

    for text in a.expect:
        hit = [l for l in lines if text in l["ev"]]
        report(f"expected line: {text}", bool(hit), hit[0]["ev"][:160] if hit else "not found")

    if a.summary:
        with open(a.summary, encoding="utf-8") as f:
            summary = f.read()
        typed = set(re.findall(r'"([^"]+)" ‹text [0-9a-f]{4}›', summary))
        # The default field labels are the app's own words (and "Scope" is in "justScope").
        defaults = {"Scope", "Eyepiece", "Magnification", "Adapter", "Notes"}
        typed = {t for t in typed if len(t) >= 3 and t not in defaults}
        # The setups test's own lines (test mode only) name its made-up fixtures, not user text.
        events = "\n".join(l["ev"] for l in lines if not l["ev"].startswith("setups test:"))
        leaked = sorted(t for t in typed if t in events)
        report("user text appears only as tags", not leaked,
               f"{len(typed)} typed names/notes in the summary; found as text in the log: {leaked}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
