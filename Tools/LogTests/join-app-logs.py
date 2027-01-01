#!/usr/bin/env python3
# File: Tools/LogTests/join-app-logs.py
# Description: Mac helper for the always-on log (iPhone DigiScope/LogArchive.swift, Android LogArchive.kt): joins every
#              part of a copied Diagnostics folder or an unzipped Send diagnostics package into one JSON-lines file, oldest
#              first: archive/app-log-<first>-<last>.jsonl.gz by name (decompressed), archive/pending-*.jsonl (a part the app
#              had not compressed yet), then app-log.2.jsonl, app-log.1.jsonl, app-log.jsonl. Says on stderr what it read,
#              whether the times run in order across part boundaries, and, from log-index.json, every session that is
#              missing its start or lines, and every dropped part.
#              Usage:
#                python3 -I Tools/LogTests/join-app-logs.py <folder> [-o joined.jsonl] [--since 2027-01-01T12:00:00Z] [--check]
#                  (--check: every session's sequence numbers must run on by one across all parts, except where the index
#                  records a dropped part in between; exit 1 otherwise)
#                python3 -I Tools/LogTests/join-app-logs.py --needed-parts <log-index.json> <since>
#                  (prints the archived part names whose last line is at or after <since>; lib.sh pull uses it)
#              Exit 0 when every part was read; 1 when a part could not be read or decompressed; 2 on bad arguments.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)
# Created: 2027-01-01

import argparse
import gzip
import json
import os
import re
import sys

PART = re.compile(r"^app-log-.*\.jsonl\.gz$")
TIME = re.compile(rb'"(?:t|time)":"([0-9T:.\-]+Z?)"')
CHAIN = ["app-log.2.jsonl", "app-log.1.jsonl", "app-log.jsonl"]


def find_root(folder):
    """The folder holding the log parts: the given one, or the single package folder inside it."""
    for root, dirs, files in os.walk(folder):
        dirs[:] = sorted(d for d in dirs if d != "kept")  # kept problem-log snapshots hold copies, not the log itself
        if any(f in files for f in CHAIN) or "archive" in dirs:
            return root
    return folder


def parts_in_order(root):
    arch = os.path.join(root, "archive")
    names = []
    if os.path.isdir(arch):
        names += [os.path.join("archive", n) for n in sorted(os.listdir(arch)) if PART.match(n)]
        names += [os.path.join("archive", n) for n in sorted(os.listdir(arch)) if n.startswith("pending-") and n.endswith(".jsonl")]
    names += [n for n in CHAIN if os.path.isfile(os.path.join(root, n))]
    return names


def read_part(root, name):
    path = os.path.join(root, name)
    with open(path, "rb") as f:
        data = f.read()
    return gzip.decompress(data) if name.endswith(".gz") else data


def needed_parts(index_path, since):
    with open(index_path) as f:
        idx = json.load(f)
    for p in idx.get("archived", []):
        if (p.get("last") or "") >= since:
            print(p["name"])
    return 0


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "--needed-parts":
        if len(sys.argv) != 4:
            print("usage: join-app-logs.py --needed-parts <log-index.json> <since>", file=sys.stderr)
            return 2
        return needed_parts(sys.argv[2], sys.argv[3])
    ap = argparse.ArgumentParser(description="Join the always-on log's parts (archive and raw) in order.")
    ap.add_argument("folder")
    ap.add_argument("-o", "--out")
    ap.add_argument("--since", help="only lines at or after this UTC time (ISO 8601)")
    ap.add_argument("--check", action="store_true",
                    help="check every session's sequence numbers run on by one across all parts; a jump is accepted only "
                         "where the index records a dropped part in between (exit 1 on any other jump)")
    a = ap.parse_args()
    if not os.path.isdir(a.folder):
        print(f"not a folder: {a.folder}", file=sys.stderr)
        return 2
    root = find_root(a.folder)
    names = parts_in_order(root)
    out = open(a.out, "wb") if a.out else sys.stdout.buffer
    rc, lines, prev_last, first_t, last_t = 0, 0, None, None, None
    since = a.since.encode() if a.since else None
    seq_at = {}   # session -> (last seq, its time, part)
    jumps = []    # (session, from seq, to seq, from time, to time, part)
    SESS = re.compile(rb'"(?:sess|session)":"([^"]+)"')
    SEQ = re.compile(rb'"seq":(\d+)')
    for name in names:
        try:
            data = read_part(root, name)
        except (OSError, EOFError, gzip.BadGzipFile) as e:
            print(f"FAIL {name}: not readable ({e})", file=sys.stderr)
            rc = 1
            continue
        part_lines = data.splitlines(keepends=True)
        times = [m.group(1) for m in (TIME.search(l) for l in part_lines) if m]
        if times:
            if prev_last and times[0] < prev_last:
                print(f"NOTE {name}: starts at {times[0].decode()}, before the previous part's last line {prev_last.decode()} (out of order)", file=sys.stderr)
            prev_last = times[-1]
            first_t = first_t or times[0]
            last_t = times[-1]
        n = 0
        for l in part_lines:
            if a.check:
                s, q, tm = SESS.search(l), SEQ.search(l), TIME.search(l)
                if s and q and tm:
                    sid, seq, t = s.group(1).decode(), int(q.group(1)), tm.group(1).decode()
                    if sid in seq_at and seq != seq_at[sid][0] + 1:
                        jumps.append((sid, seq_at[sid][0], seq, seq_at[sid][1], t, name))
                    seq_at[sid] = (seq, t, name)
            if since:
                m = TIME.search(l)
                if m and m.group(1) < since:
                    continue
            out.write(l if l.endswith(b"\n") else l + b"\n")
            n += 1
        lines += n
        print(f"read {name}: {len(part_lines)} lines, {len(data)} bytes" + (f", {times[0].decode()} to {times[-1].decode()}" if times else ""), file=sys.stderr)
    if a.out:
        out.close()
    print(f"joined {len(names)} parts, {lines} lines" + (f", {first_t.decode()} to {last_t.decode()}" if first_t else ""), file=sys.stderr)
    idx_path = os.path.join(root, "log-index.json")
    idx = None
    if os.path.isfile(idx_path):
        with open(idx_path) as f:
            idx = json.load(f)
    if a.check:
        dropped = (idx or {}).get("dropped", [])
        unexplained = 0
        for sid, s0, s1, t0, t1, name in jumps:
            why = [d for d in dropped if sid in d.get("sessions", []) and (d.get("first") or "") >= t0 and (d.get("last") or "") <= t1]
            if why:
                print(f"CHECK session {sid}: seq {s0} -> {s1} at {name}: dropped part {why[0]['name']} ({why[0]['reason']})", file=sys.stderr)
            else:
                unexplained += 1
                print(f"CHECK FAIL session {sid}: seq {s0} -> {s1} ({t0} to {t1}) at {name}: lines missing, no dropped part recorded", file=sys.stderr)
        total = sum(1 for _ in seq_at)
        print(f"CHECK {'PASS' if unexplained == 0 else 'FAIL'}: {total} sessions, {len(jumps)} jumps in sequence numbers, {unexplained} unexplained", file=sys.stderr)
        if unexplained:
            rc = 1
    if idx is not None:
        sess = idx.get("sessions", [])
        print(f"index: {len(sess)} sessions, {idx.get('daysHeld', 0)} days held, archive {idx.get('archiveBytes', 0) / 1e6:.1f} MB, "
              f"{len([p for p in idx.get('pins', []) if not p.get('sentAt')])} active pins, {len(idx.get('dropped', []))} dropped parts", file=sys.stderr)
        for s in sess:
            gaps = []
            if s.get("startMissing"):
                gaps.append("START MISSING")
            if s.get("missingLines"):
                gaps.append(f"{s['missingLines']} lines missing")
            if s.get("droppedParts"):
                gaps.append("dropped " + ", ".join(s["droppedParts"]))
            print(f"  session {s['id']} {s['first']} to {s['last']}, {s['lines']} lines, {s['app']}" + (f" – {'; '.join(gaps)}" if gaps else ""), file=sys.stderr)
        sent = {os.path.basename(n) for n in names}
        absent = [p["name"] for p in idx.get("archived", []) if p["name"] not in sent]
        if absent:
            print(f"index: {len(absent)} archived parts on the phone are not in this folder (left out of the package by its 15 MB budget): {absent[0]} … {absent[-1]}", file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main())
