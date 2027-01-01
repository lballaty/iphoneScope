#!/bin/zsh
# File: Tools/DeviceTests/logarchive.sh
# Description: Device check of the always-on log's archive (DigiScope/LogArchive.swift) on the camera phone only, in a few
#              minutes: test switches force small parts so many rotations, compressions, cap removals and a pinned window
#              happen quickly.
#              Phase A: -diagLogCapBytes 4000 (raw parts of 4 kB), -diagLogArchiveCapBytes 8000 (archive cap 8 kB, hard cap
#              16 kB), -diagLogFakePin 45 (45 s after the start the last minute is pinned, as a MetricKit report would).
#              The container's files are copied back while that run is still the live one (the next launch ends it, and
#              an ended-on-screen session is pinned whole). Checks: every compressed part decompresses (gzip checks the
#              CRC-32 and length of the original bytes); join-app-logs.py --check: every session's sequence numbers run on
#              by one across all parts, a jump only where the index records a dropped part; the pinned window's parts are
#              still there although later parts were removed by the cap; the index lists exactly the archived files.
#              Phase B: -diagLogFreeMB 100 (the archive sees 100 MB free): no compressed part added after the phase's
#              start except pinned ones, parts recorded as dropped "storage low", said at most once.
#              Before anything, the phone's own log parts are copied to $OUT/before/ (the small test caps move them into
#              the archive and its cap removes them). The preferences are compared before and after (the log's own
#              bookkeeping keys diagLog.* aside).
#              Camera-only: DEVICE_CAMERA_ONLY=1 JUSTSCOPE_TEST_CAMERA_ID=<iPhone 12> zsh Tools/DeviceTests/logarchive.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)
# Created: 2027-01-01
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               log archive): first run found parts joined out of order (same-second names); copy-back per phase
source "${0:A:h}/lib.sh"
require_unlocked
D=Documents/Diagnostics
JOIN="$HERE/../LogTests/join-app-logs.py"

if [[ ! -d $APP ]]; then
  say "build (Release) at $(git -C "$HERE/../.." log --oneline -1)"
  xcodebuild -project "$HERE/../../DigiScope.xcodeproj" -scheme DigiScope -configuration Release \
    -destination generic/platform=iOS -derivedDataPath "$DERIVED_DATA" build > "$OUT/build.log" 2>&1 \
    || { say "STOP: build failed ($OUT/build.log)"; exit 2; }
fi

# copy_back <folder>: every file in archive/, the index and the raw parts.
copy_back() {
  local to=$1 n
  mkdir -p "$to/archive"
  local names=(${(f)"$(xcrun devicectl device info files --device "$C" --domain-type appDataContainer --domain-identifier "$B" \
    --subdirectory "$D/archive" 2>/dev/null | grep -oE 'app-log-[0-9TZ_-]+\.jsonl\.gz|pending-[0-9TZ]+\.jsonl' | sort -u)"})
  say "archive on the phone: ${#names} files"
  for n in $names; do pull_optional "$C" "$D/archive/$n" "$to/archive/$n" || say "archive/$n not copied"; done
  pull_optional "$C" "$D/log-index.json" "$to/log-index.json"
  for n in app-log.2.jsonl app-log.1.jsonl app-log.jsonl; do pull_optional "$C" "$D/$n" "$to/$n"; done
}

# The phone's own log first (the test caps would archive it and then remove it at the small cap).
mkdir -p "$OUT/before"
for f in app-log.2.jsonl app-log.1.jsonl app-log.jsonl; do pull_optional "$C" "$D/$f" "$OUT/before/$f"; done
say "the phone's log before the check: $(ls "$OUT/before" | tr '\n' ' ')"
prefs "$C" "$OUT/prefs-before.plist"

install_app "$C" "$APP" camera
sleep 6

# Phase A: small parts, small cap, a pinned minute.
cam archive_small_parts 150 -diagLogCapBytes 4000 -diagLogArchiveCapBytes 8000 -diagLogFakePin 45
copy_back "$OUT/a"

gz=("$OUT"/a/archive/*.gz(N)); bad=0
for f in $gz; do gzip -t "$f" 2>/dev/null || { bad=$((bad + 1)); say "not readable: ${f:t}"; }; done
result archive-parts-decompress $([[ ${#gz} -ge 3 && $bad == 0 ]] && echo PASS || echo FAIL) "${#gz} compressed parts copied, $bad not readable (gzip -t: CRC-32 and length of the original bytes)"

python3 -I "$JOIN" "$OUT/a" -o "$OUT/a-joined.jsonl" --check 2> "$OUT/a-join.txt"; rc=$?
result archive-lines-in-order $([[ $rc == 0 ]] && echo PASS || echo FAIL) "$(grep -E '^CHECK (PASS|FAIL):' "$OUT/a-join.txt" | tail -1); $(grep -E '^joined ' "$OUT/a-join.txt"); $(grep -c '^CHECK session' "$OUT/a-join.txt") jumps explained by dropped parts"

python3 -I - "$OUT/a" "$OUT/a-joined.jsonl" > "$OUT/a-pins.txt" <<'EOF'
import json, os, sys
root, joined = sys.argv[1], sys.argv[2]
idx = json.load(open(os.path.join(root, "log-index.json")))
pins = [p for p in idx.get("pins", []) if "test pin" in p["reason"]]
files = set(f for f in os.listdir(os.path.join(root, "archive")) if f.endswith(".gz"))
lines = [json.loads(l) for l in open(joined) if l.strip()]
if not pins:
    print("FAIL no test pin in the index"); sys.exit(1)
p = pins[-1]
covered = [a["name"] for a in idx["archived"] if a.get("first") and a["first"] <= p["to"] and a["last"] >= p["from"]]
removed_after = [d for d in idx.get("dropped", []) if d["at"] > p["pinnedAt"] and "archive over" in d["reason"]]
in_window = [l for l in lines if p["from"] <= l.get("t", "") <= p["to"]]
index_eq = set(a["name"] for a in idx["archived"]) == files
ok = bool(covered) and all(c in files for c in covered) and bool(removed_after) and bool(in_window) and index_eq
print(("PASS" if ok else "FAIL") + f" pin {p['from']} to {p['to']}: {len(covered)} archived parts cover it, all present: "
      f"{all(c in files for c in covered)}; {len(in_window)} lines of the window in the joined log; {len(removed_after)} "
      f"later parts removed by the cap after the pin (e.g. {removed_after[0]['name'] if removed_after else '-'}); index lists "
      f"{len(idx['archived'])} parts, folder has {len(files)}, same set: {index_eq}")
sys.exit(0 if ok else 1)
EOF
result archive-pin-survives-cap $([[ $? == 0 ]] && echo PASS || echo FAIL) "$(cat "$OUT/a-pins.txt")"
pinline=$(grep -o '"ev":"log pinned: [^"]*' "$OUT/a-joined.jsonl" | tail -1 | cut -c7-260)
result archive-pin-logged $([[ -n $pinline ]] && echo PASS || echo FAIL) "${pinline:-no 'log pinned' line}"

# Phase B: low storage.
bstart=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
cam archive_low_storage 40 -diagLogCapBytes 4000 -diagLogArchiveCapBytes 8000 -diagLogFreeMB 100
copy_back "$OUT/b"
python3 -I "$JOIN" "$OUT/b" -o "$OUT/b-joined.jsonl" 2> "$OUT/b-join.txt"
python3 -I - "$OUT/b" "$OUT/b-joined.jsonl" "$bstart" > "$OUT/b-low.txt" <<'EOF'
import json, os, sys
root, joined, start = sys.argv[1], sys.argv[2], sys.argv[3]
idx = json.load(open(os.path.join(root, "log-index.json")))
low = [d for d in idx.get("dropped", []) if d["reason"] == "storage low" and d["at"] >= start]
pins = [p for p in idx.get("pins", []) if not p.get("sentAt")]
def pinned(a): return any(a["first"] <= p["to"] and a["last"] >= p["from"] for p in pins)
added = [a["name"] for a in idx["archived"] if a.get("first", "") >= start and not pinned(a)]
said = sum(1 for l in open(joined) if "log archive: storage low" in l)
since = idx.get("storageLowSince")
ok = len(low) >= 1 and not added and said <= 1 and bool(since) and since >= start
print(("PASS" if ok else "FAIL") + f" {len(low)} parts recorded dropped 'storage low' after {start}; {len(added)} unpinned compressed parts added "
      f"since; index storageLowSince {since}; the warning seen {said} time(s) in what is left of the log (said once; the part holding it may itself be dropped)")
sys.exit(0 if ok else 1)
EOF
result archive-low-storage $([[ $? == 0 ]] && echo PASS || echo FAIL) "$(cat "$OUT/b-low.txt")"

prefs "$C" "$OUT/prefs-after.plist"
python3 -I - "$OUT/prefs-before.plist" "$OUT/prefs-after.plist" > "$OUT/prefs-diff.txt" <<'EOF'
import plistlib, sys
a, b = (plistlib.load(open(p, "rb")) for p in sys.argv[1:3])
keys = sorted(k for k in set(a) | set(b) if not k.startswith("diagLog.") and a.get(k) != b.get(k))
for k in keys: print(f"{k}: {a.get(k)!r} -> {b.get(k)!r}")
EOF
result archive-prefs-unchanged $([[ ! -s $OUT/prefs-diff.txt ]] && echo PASS || echo FAIL) "$(wc -l < "$OUT/prefs-diff.txt" | tr -d ' ') keys differ besides the log's own diagLog.* ($OUT/prefs-diff.txt)"

# Hand back: installed, not running.
install_app "$C" "$APP" camera closed
say "results in $OUT/results.txt"
cat "$OUT/results.txt"
