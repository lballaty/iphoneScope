#!/usr/bin/env python3
# File: Tools/PhotoNaming/check-photo-name-logs.py
# Description: Source scan: no always-on log line in DigiScope/ carries a photo name with the session name the person
#              typed. A photo name (justScope_<date>_<time>_<session>_<mode>_<number>) must reach the log only through
#              PhotoNamePattern.logText, which shows the session as ‹session›. Build 13 shipped "[PHOTO_SAVED] name=…"
#              and "[PHOTO_ORIENTATION] name=…" with the full name while the "photo name:" line was masked (2027-01-01).
#              Flags, per function: a log call (CaptureDiagnostics.mark, HoldCenter.log, log(...), Self.log, write(...))
#              that interpolates a photo name (…photoName, originalFilename, or a variable set from PhotoNaming.next /
#              PhotoNamePattern.name / photoName) without PhotoNamePattern.logText on the same line; a log-line
#              builder (a string with "name=\(") that does not use PhotoNamePattern.logText; a call of the two
#              photo-name line builders (SavedPhotoLine.text, orientationLine) without a session: argument.
#              A self-test first proves each rule fires on a made-up bad line and stays quiet on the fixed form.
#              Usage: python3 -I Tools/PhotoNaming/check-photo-name-logs.py <repo root>   (run-mac-checks: PhotoNameLogs)
#              Exit 0 when clean, 1 on a finding or a failed self-test.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 log privacy)
# Created: 2027-01-01

import pathlib
import re
import sys

LOG_CALL = re.compile(r"(CaptureDiagnostics\.mark|HoldCenter\.log|ReviewLog\.\w+|\bSelf\.log|\blog|\bwrite|\bwarn)\(")
FUNC = re.compile(r"^\s*(?:@\w+\s+)*(?:(?:public|private|fileprivate|internal|static|class|override|nonisolated|final|mutating)\s+)*func\s")
NAME_SOURCE = re.compile(r"\b(?:let|var)\s+(\w+)\s*(?::\s*String\??\s*)?=.*(?:PhotoNaming\.next\(|PhotoNamePattern\.name\(|photoName\b|originalFilename)")
ALWAYS_NAME = re.compile(r"\\\([^)]*(?:photoName|originalFilename)")
BUILDERS = re.compile(r"\b(SavedPhotoLine\.text|orientationLine)\(")
MASK = "PhotoNamePattern.logText"
MASKED_SOURCE = re.compile(r"\b(?:let|var)\s+(\w+)\s*(?::\s*String\??\s*)?=.*PhotoNamePattern\.logText")


def uses(name, line):
    """Whether the line interpolates the variable's value (a nil test such as "(named != nil ? ...)" is not)."""
    return re.search(r"\\\(\s*" + re.escape(name) + r"\b(?!\s*[!=]=\s*nil)", line) is not None


def scan_text(path, text):
    """Findings for one Swift file: list of (path, line number, rule, line)."""
    found = []
    lines = text.splitlines()
    names, masked = set(), set()
    for i, raw in enumerate(lines, 1):
        line = raw.split("//", 1)[0] if not raw.lstrip().startswith("///") else ""
        if not line.strip():
            continue
        if FUNC.match(line):
            names, masked = set(), set()  # a new function: its own variables
        m = MASKED_SOURCE.search(line)
        if m:
            masked.add(m.group(1))
        else:
            m = NAME_SOURCE.search(line)
            if m:
                names.add(m.group(1))
        if LOG_CALL.search(line) and MASK not in line:
            if ALWAYS_NAME.search(line) or any(uses(n, line) for n in names):
                found.append((path, i, "log call interpolates a photo name without PhotoNamePattern.logText", raw.strip()))
        built = re.search(r'name=\\\(\s*(\w+)', line)
        if built and MASK not in line and built.group(1) not in masked:
            found.append((path, i, "log line builder writes name=… without PhotoNamePattern.logText", raw.strip()))
        b = BUILDERS.search(line)
        if b and not re.search(r"(static\s+)?func\s+" + re.escape(b.group(1).split(".")[-1]), line):
            call = " ".join(l.split("//", 1)[0] for l in lines[i - 1:i + 2])
            if "session:" not in call:
                found.append((path, i, f"{b.group(1)} called without the session: argument", raw.strip()))
    return found


def self_test():
    cases = [
        ("unmasked PHOTO_SAVED builder", 'var line = "photo saved [PHOTO_SAVED] name=\\(name ?? "-")"', 1),
        ("masked builder", 'var line = "photo saved [PHOTO_SAVED] name=\\(name.map { PhotoNamePattern.logText($0, session: session) } ?? "-")"', 0),
        ("log of shot.photoName", 'CaptureDiagnostics.mark("saved \\(shot.photoName ?? "")")', 1),
        ("log of a name from PhotoNaming.next",
         'func f() {\n let name = PhotoNaming.next(mode: nil, settings: s)\n CaptureDiagnostics.mark("named \\(name)")\n}', 1),
        ("masked log of a name", 'func f() {\n let name = PhotoNaming.next(mode: nil)\n'
         ' CaptureDiagnostics.mark("photo name: \\(PhotoNamePattern.logText(name, session: s))")\n}', 0),
        ("same variable name in another function is not a photo name",
         'func f() {\n let name = PhotoNaming.next(mode: nil)\n}\nfunc g() {\n CaptureDiagnostics.mark("link: \\(name) connected")\n}', 0),
        ("builder call without session", 'CaptureDiagnostics.mark(SavedPhotoLine.text(name: n, photo: p,\n raw: r, rawKind: k))', 1),
        ("builder call with session", 'CaptureDiagnostics.mark(SavedPhotoLine.text(name: n, session: s,\n photo: p, raw: r, rawKind: k))', 0),
        ("builder using a variable set from logText",
         'func f() {\n let logged = name.map { PhotoNamePattern.logText($0, session: s) } ?? "-"\n return "x name=\\(logged) y"\n}', 0),
        ("nil test of a photo name is not its value",
         'func f() {\n let named = fields["photoName"]\n CaptureDiagnostics.mark("named \\(named != nil ? "here" : "there")")\n}', 0),
        ("the value of that name is",
         'func f() {\n let named = fields["photoName"]\n CaptureDiagnostics.mark("named \\(named ?? "-")")\n}', 1),
        ("originalFilename logged", 'Self.log("file \\(resource.originalFilename)")', 1),
    ]
    fails = 0
    for label, src, want in cases:
        got = len(scan_text("self-test", src))
        ok = (got > 0) == (want > 0)
        print(f"{'PASS' if ok else 'FAIL'} self-test: {label} ({got} finding(s))")
        fails += 0 if ok else 1
    return fails


def main():
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    fails = self_test()
    findings = []
    files = sorted((root / "DigiScope").rglob("*.swift"))
    for f in files:
        findings += scan_text(str(f.relative_to(root)), f.read_text(encoding="utf-8"))
    for path, n, rule, line in findings:
        print(f"FAIL {path}:{n}: {rule}: {line}")
    print(f"photo name logs: {len(files)} files scanned, {len(findings)} finding(s), {fails} self-test failure(s)")
    return 1 if findings or fails else 0


if __name__ == "__main__":
    sys.exit(main())
