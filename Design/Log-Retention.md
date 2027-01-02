# Log retention: weeks of the always-on log, and never the hours around a problem lost

**File:** Design/Log-Retention.md
**Description:** How long the always-on log is kept on the phone and why: the compressed archive (format, cap, order), pins around MetricKit reports and unexpected ends, the session index, the low-storage stop and the disk-write budget, with the measured compression ratios, how many days fit, the sources, and the device check.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)

## What was lost

- **2026-12-29** (iPhone 13, windy field session): two raw parts of 2 MB held only the last 43 minutes. Build 13 answered with three parts of 3 MB and coalesced motion lines (`LogRotation.swift`, `LogCoalescer.swift`), about 5 hours at 1.7 MB an hour.
- **2027-01-01** (iPhone 13, build 12): the session started at 12:32. When the phone was copied at about 20:00 the raw parts began at 12:56:15: the first 24 minutes were gone, with the window of the first MetricKit CPU report (12:47:05-12:49:10) and how the app entered Scope mode. The operator: "ok we need to improve the logging and saving to more logs this is again a situation where we lost logs".

Raw parts alone cannot fix this: any fixed raw size is overrun by a long enough day, and the problem is usually found hours after it happened.

## What the app does now (`DigiScope/LogArchive.swift`, Android `LogArchive.kt`)

1. **Archive.** The part that leaves the raw chain (`app-log.2.jsonl`) is no longer deleted. The rotation renames it to `Diagnostics/archive/pending-<time>.jsonl` (a rename, instant, on the log queue). A separate queue at background priority then compresses it once to `archive/app-log-<first line>-<last line>.jsonl.gz`, reads it back and compares it with the original before removing the pending file. A pending file left by an app that ended is compressed at the next start. Names sort by time, so the archive by name followed by `app-log.2.jsonl`, `.1`, `app-log.jsonl` is the whole log in order.
2. **Cap.** The archive is kept under **50 MB**: the oldest part that is not protected is removed first, one file at a time, and only files named `app-log-*.jsonl.gz` in `archive/` are ever removed. Each removal is a log line; removing a part younger than 7 days is a warning ("holds under 7 days").
3. **Pins.** A MetricKit crash, hang, CPU or disk-write report (the `MetricKit/` folder, as before) pins its time window plus the 10 minutes before it. A launch after an unexpected end (the existing "previous session … ended UNEXPECTEDLY" check, with or without a recorded uncaught exception) pins that session from its first to its last line (its last 6 hours at most). A pin is a time window, not a file, so it follows the lines through rotation into the archive. Parts overlapping an active pin are skipped by the cap until the pin is **sent** (Mail reports Sent or the share sheet completes with it in the package) or the part is **30 days** old. Pinned parts may take the archive up to 100 MB; past that the oldest pinned part is removed too, as a warning. The same report delivered again is not pinned twice. Each pin is a log line naming the window, the reason and the parts holding it ("log pinned: …").
4. **Session index.** `Diagnostics/log-index.json` lists every archived and raw part (first and last line, sizes, sessions in it), every session (first and last line, app version with build and revision, lines, bytes, the parts holding it, whether its first line is missing, how many lines are missing in its middle from the sequence numbers, which dropped parts held it), the pins and every dropped part with its reason. It is rewritten at start, at each rotation, at each pin and before Send diagnostics. A session from the last 24 hours that lost any part or line is a warning once (`LOG_SESSION_INCOMPLETE`, `LOG_SESSION_PART_DROPPED`). The line "log index: N sessions over D days; archive …" is written at each start.
5. **Storage.** Below **500 MB** free no new compressed part is added (one warning; an info line when storage recovers); the part is recorded as dropped "storage low", and the index keeps `storageLowSince` (the warning line can itself be in a dropped part). A pinned part (about 0.15 MB) is still kept. The raw parts go on as before.
6. **The log's own writes.** `LogWriteBudget`: past 300 MB written by the log in 24 hours, info lines are left out until the window ends (warnings and errors still written, one warning `LOG_WRITE_BUDGET`). Normal use writes about 1-6 MB an hour; the 60-lines-a-second limiter alone would allow about 1.5 GB a day, above iOS's limit (below).
7. **Send diagnostics** puts the chosen archived parts in the package's `archive/` folder and `log-index.json` at the top: every pinned part, then the newest others within **15 MB** (a Mail attachment of about 20 MB is the practical limit). The index names every part left out. On the remote, the camera phone's package is made the same way.
8. **Mac side.** `Tools/LogTests/join-app-logs.py <folder>` joins a copied Diagnostics folder or an unzipped package in order (archive by name, pending, raw chain), says which sessions are missing their start or lines, and with `--check` fails when a session's sequence numbers jump where no dropped part is recorded. `Tools/DeviceTests/lib.sh` `pull` of `app-log.jsonl` now also reads the phone's index and puts the archived parts of the run (last line at or after the run's start) in front, decompressed.

## Choices, with the numbers

### Format: gzip (Apple's DEFLATE plus the RFC 1952 header and CRC-32)

Measured on the copied logs of 2027-01-01 (`/tmp/js-ip13-diag-0101`, `/tmp/js-ip12-diag-0101`, `app-log.1.jsonl` of each, with macOS `compression_tool`, the same Apple library the app uses):

| Part | Raw | LZ4 | zlib (Apple, level 5) | LZFSE | LZMA |
|---|---|---|---|---|---|
| iPhone 13, 2.0 MB (field, build 12) | 1,999,759 B | 227,707 (8.8:1) | 152,432 (13.1:1) | 132,945 (15.0:1) | 93,280 (21.4:1) |
| iPhone 12, 3.0 MB (build 12) | 2,999,827 B | 213,938 (14.0:1) | 126,213 (23.8:1) | 115,718 (25.9:1) | 81,032 (37.0:1) |
| Time on this Mac per part | | ~0 s | 0.01 s | 0.01 s | 0.11-0.12 s |

- **zlib/gzip over LZFSE:** LZFSE is 9-15 % smaller at the same speed, but only Apple tools read it. gzip is read by `zcat`, `gunzip`, Python's `gzip` and Android's `java.util.zip`, so the iPhone and Android archives are one format and the Mac helper needs nothing installed; its CRC-32 also catches a damaged part. The app writes the gzip frame itself around `NSData.compressed(using: .zlib)` (raw DEFLATE, RFC 1951); `/usr/bin/gzip -dc` reads it back byte for byte (Mac check).
- **Not LZMA:** 1.6× smaller again, but about 10× the CPU time, on every rotation for the life of the app. At 50 MB the archive already holds weeks, so the extra CPU buys nothing the operator asked for.
- **Cost:** one compression per rotation, at background priority. A part rotates every 1-3 hours in field use (3 MB at 1-3 MB an hour), so compression runs a handful of times a day for about 10 ms each on this Mac; the phone's CPU is slower but the work is the same order. The extra write is the compressed copy, about 4-8 % of the raw bytes already written.

### Cap: 50 MB, and how many days fit

Replay of the real copied logs through the app's own rotation and archive (`Tools/LogTests/LogArchiveTests.swift`, printed as "MEASURED" on every Mac check run):

| Copied log | Lines | Raw | Span | Compressed | Ratio | 50 MB holds |
|---|---|---|---|---|---|---|
| iPhone 13, field day 2027-01-01 (parts .1 + live) | 8,372 | 2.98 MB | 5.34 h | 0.242 MB | 12.3:1 | 1,101 h at the day's average rate; 536 h at its busiest hour (1.15 MB raw) = 67 field days of 8 h |
| iPhone 12, 2027-01-01 (parts .1 + live) | 11,438 | 5.13 MB | 5.50 h | 0.244 MB | 21.0:1 | 1,129 h at the average; 1,056 h at its busiest hour (1.00 MB raw) = 132 field days of 8 h |
| Worst case on record: 2026-12-29 wind, 5.6 MB an hour before coalescing, at the worst ratio 13.1:1 | | | | 0.43 MB/h | | 117 h = 14.6 field days of 8 h |

So 50 MB is at least two weeks of heavy field use and about two months of ordinary use, which is what "at least 7 days" asked for, with room for pinned parts. The Mac check fails if a real log would hold fewer than 7 field days of 8 hours.

### Disk writes

iOS writes a disk-write report when an app's writes pass a limit over 24 hours; Apple does not state the number ([Reducing disk writes](https://developer.apple.com/documentation/xcode/reducing-disk-writes)), but the reports state it themselves: "1073.75 MB of file backed memory dirtied over 15762 seconds …, exceeding limit of 12.43 KB per second over 86400 seconds", about 1 GB a day on iPhones, with higher limits seen on some devices ([Apple Developer Forums, Disk Write Exceptions](https://developer.apple.com/forums/thread/712491)). The log writes 1-6 MB an hour in use (about 25-150 MB on a long day, raw plus 4-8 % for compressed copies plus a few KB of index per rotation). The 300 MB budget keeps it under 30 % of the lowest reported limit even if something starts logging at the rate limiter's maximum.

### Storage threshold: 500 MB

The RAW capture already refuses large files below 1 GB free (`RawAndResolution.swift`: iOS and Android get unreliable below about 1 GB). The archive stops a step later, at 500 MB, so the photos' own guard acts first and the log never competes with a photo for the last space.

## Not changed, noted

- MetricKit diagnostic reports are kept in `MetricKit/` as before, up to 30 files; the iPhone 13's reports of 2027-01-01 are 0.15-3.3 MB each (CPU reports with call trees), so that folder alone could reach about 90 MB. Not part of this change; a size cap there would be the next step if storage matters.
- Kept problem logs (`KeptLogs.swift`, 30 MB) stay as they were; pins are the lighter mechanism for reports that arrive hours later (a snapshot copies the parts as they are when the anomaly is seen, which for a MetricKit report delivered at the next launch may no longer hold its window).
- An app ended by Xcode or an install also counts as an unexpected end (the existing check cannot tell them apart), so a device-test relaunch pins its session; pins are small and end when sent or 30 days old.

## Tests

- Mac (`Tools/run-mac-checks.sh` → LogTests → `LogArchiveTests.swift`): gzip round trip, CRC-32, the system's `gzip` reads the app's parts; rotation plus compression keeps every line once and in order, names sort by time; a pending part left by an ended app is compressed at the next start; the cap removes the oldest first, one file at a time, leaves other files alone, warns under 7 days; a pin keeps every line of its window through rotation and the cap, the package holds the pinned parts, after sending they go like any part, a pin stops protecting at 30 days; only the hard cap removes a pinned part; the index (parts per session, build and revision, missing lines, missing start with its dropped part, the 24 h warning once, no warning for an old session, a vanished part recorded, parts found again when the index is lost); low storage (no new part, said once, parts recorded, pinned part still kept, recovery said); the write budget; `join-app-logs.py` (joins in order, `--needed-parts`, `--check` passes on a whole log and fails on 5 lost lines); the real-log replay above. `TestLogFilesTests`: `log-index.json` is never a capture copy. `test-lib-pull.sh`: archived parts of the run decompressed and put in front, a part ending before the run not copied.
- Android (`LogArchiveTest`, JVM): order, cap, pin until sent, index, low storage, the zip's `archive/` and `log-index.json`.
- Device: see below.

## Device check (iPhone 12, camera only)

`DEVICE_CAMERA_ONLY=1 JUSTSCOPE_TEST_CAMERA_ID=<iPhone 12> zsh Tools/DeviceTests/logarchive.sh`: test switches (`-diagLogCapBytes 4000`, `-diagLogArchiveCapBytes 8000`, `-diagLogFakePin 45`, then `-diagLogFreeMB 100`) make many rotations, compressions, cap removals and a pinned window in a few minutes; the container's files are copied back after each phase and checked. The phone's own log is copied to the run folder first, because the small test caps archive it and then remove it.

- **First run (2027-01-01 20:35 UTC) found a defect:** parts were named by the second of their first and last line; with 4 kB parts several parts fell in one second, the collision suffix "-2" sorts before the plain name, and the joined log came out of order (`join-app-logs.py --check`: 4 unexplained jumps in sequence numbers). Now names carry milliseconds and a collision suffix `_0002` that sorts after the plain name and among itself; Mac checks and an Android test replay parts within one second and at the same instant. The same run showed that the "storage low" warning line can itself be in a part later dropped for low storage; the index now records `storageLowSince` and the start line says it.
- **Run 3 (20:44-20:47 UTC, build from this branch), all 6 checks PASS:** 14 compressed parts copied back (including same-instant names `…_0002.jsonl.gz`), every one passing `gzip -t` (CRC-32 and length of the original bytes); all 17 parts joined: 154 lines of session 168f837e with every sequence number in order, the 2 jumps exactly where the index records parts removed by the cap; the test pin (20:33:53-20:44:53) still covered by 14 parts present while 10 later parts were removed by the cap after it; the index lists exactly the files in the folder; with 100 MB free faked, 12 parts recorded dropped "storage low" and no unpinned part added; preferences unchanged apart from the log's own `diagLog.*` keys. Tiny 4 kB parts compress only about 5:1 (52,602 B to 10,453 B); the real 3 MB parts compress 12-24:1 (above).
- **Run 4 (2027-01-02 00:59-01:02 UTC, final code with `storageLowSince` and the kB wording), all 6 checks PASS:** 12 compressed parts, all pass `gzip -t`; 15 parts joined, 137 lines in order, the 2 jumps exactly at parts removed by the cap; the test pin covered by 12 parts present while 9 later parts were removed after it; index equals folder; 15 parts dropped "storage low", no unpinned part added, index `storageLowSince` 01:02:07.802Z; preferences unchanged. The app was left installed and closed.
