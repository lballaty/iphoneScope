#!/usr/bin/env python3
# File: Tools/Localization/check-shown-text.py
# Description: Fails when an on-screen text in the app is not translatable (Build 7: adding a language must be a
#              translation in DigiScope/Localizable.xcstrings, with no code change). Reads every Swift file under
#              DigiScope/ and checks the first argument of each SwiftUI call that puts text on screen or reads it to
#              VoiceOver: Text, Label, Button, Toggle, Picker, Section, Menu, TextField, LabeledContent, Link,
#              ContentUnavailableView, .navigationTitle, .alert, .confirmationDialog, .accessibilityLabel/Value/Hint,
#              .help, .badge. Accepted:
#                - a string literal, or a choice between literals (SwiftUI looks them up; Xcode extracts them);
#                - Text(verbatim: …) / Text(…) inside a modifier: shown as it is, on purpose (a user's own name, a
#                  number, a text already translated where it was made);
#                - String(localized: …), and a value declared in the app as LocalizedStringResource or
#                  LocalizedStringKey (a bare name declared in the same file, or a member declared anywhere);
#                - `.shown` (a LocalizedStringResource made into text), and a name starting with "shown";
#                - a line marked `// l10n-exempt: <reason>` (test readbacks that are never shown).
#              Not accepted: a String variable or expression, String(format:) with words, a + joined text.
#              Usage: python3 -I Tools/Localization/check-shown-text.py [repo root]. Exit 1 with file:line for each.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08)
# Created: 2026-12-15
import os
import re
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")

CALLS = r"(?<![\w.])(Text|Label|Button|Toggle|Picker|Section|Menu|TextField|SecureField|LabeledContent|Link|ContentUnavailableView)\(" \
        r"|\.(navigationTitle|alert|confirmationDialog|accessibilityLabel|accessibilityValue|accessibilityHint|help|badge)\("
# First arguments that are not the text (a label closure follows, or the call takes no text).
NOT_TEXT_LABELS = ("action:", "isOn:", "selection:", "role:", "value:", "destination:", "systemImage:", "isPresented:",
                   "image:", "sources:", "content:", "primaryAction:", "label:", "text:", "in:", "unit:")
LOCALIZED_TYPES = r"(LocalizedStringResource|LocalizedStringKey|Text)\??"


def strip_comments(line):
    # Drop a // comment that is outside a string literal.
    out, in_str, i = [], False, 0
    while i < len(line):
        c = line[i]
        if c == "\\" and in_str:
            out.append(line[i:i + 2]); i += 2; continue
        if c == '"':
            in_str = not in_str
        if not in_str and line.startswith("//", i):
            break
        out.append(c); i += 1
    return "".join(out)


def scan(src, start, stop_at_comma=True):
    """Index where the expression starting at `start` ends: a top-level ',' or the closing bracket. Handles string
    literals with interpolations (nested code inside \\( … ) is scanned as code). None if it runs too far."""
    stack = ["code"]  # "code", "str", or "interp" (code inside \( … ) of a string)
    depth = [0]
    i = start
    while i < len(src) and i - start < 800:
        c = src[i]
        mode = stack[-1]
        if mode == "str":
            if c == "\\" and i + 1 < len(src) and src[i + 1] == "(":
                stack.append("interp"); depth.append(0); i += 2; continue
            if c == "\\":
                i += 2; continue
            if c == '"':
                stack.pop()
            i += 1; continue
        if c == '"':
            stack.append("str")
        elif c in "([{":
            depth[-1] += 1
        elif c in ")]}":
            if depth[-1] == 0:
                if mode == "interp":
                    stack.pop(); depth.pop()
                else:
                    return i
            else:
                depth[-1] -= 1
        elif c == "," and depth[-1] == 0 and mode == "code" and len(stack) == 1 and stop_at_comma:
            return i
        i += 1
    return None


def first_argument(src, start):
    end = scan(src, start)
    return None if end is None else src[start:end]


def top_level_split(expr, sep):
    """Split at `sep` outside brackets and string literals."""
    parts, depth, in_str, last, i = [], 0, 0, 0, 0
    while i < len(expr):
        c = expr[i]
        if c == '"' and (i == 0 or expr[i - 1] != "\\"):
            in_str ^= 1
        elif not in_str:
            if c in "([{":
                depth += 1
            elif c in ")]}":
                depth -= 1
            elif depth == 0 and expr.startswith(sep, i):
                parts.append(expr[last:i]); last = i + len(sep); i += len(sep); continue
        i += 1
    parts.append(expr[last:])
    return parts


def unwrap(e):
    """`(x)` → `x` when the parentheses enclose the whole expression."""
    e = e.strip()
    while e.startswith("(") and scan(e, 1, stop_at_comma=False) == len(e) - 1:
        e = e[1:-1].strip()
    return e


def split_ternary(expr):
    """Top-level choices of `cond ? a : b` (nested choices too); [expr] when there is none."""
    expr = unwrap(expr)
    q = top_level_split(expr, " ? ")
    if len(q) < 2:
        return [expr]
    rest = " ? ".join(q[1:])
    colon = top_level_split(rest, " : ")
    if len(colon) < 2:
        return [expr]
    return split_ternary(colon[0]) + split_ternary(" : ".join(colon[1:]))


def is_literal(e):
    e = e.strip()
    if not e.startswith('"'):
        return False
    end = scan(e + ")", 0)
    return end == len(e) and len(top_level_split(e, " + ")) == 1


def accepted(expr, local_names, global_members):
    e = unwrap(expr)
    if not e:
        return True
    if any(e.startswith(l) for l in NOT_TEXT_LABELS) or e.startswith("verbatim:"):
        return True
    if e.startswith("{"):
        return True
    branches = split_ternary(e)
    if len(branches) > 1:
        return all(accepted(b, local_names, global_members) for b in branches)
    parts = top_level_split(e, " ?? ")
    if len(parts) > 1:
        return all(accepted(p, local_names, global_members) for p in parts)
    if is_literal(e):
        return True
    if "String(format:" in e:
        return False
    if re.match(r"^(Text|String\(localized:|LocalizedStringResource\(|LocalizedStringKey\()", e):
        return True
    if re.search(r"\.shown\b", e) or re.search(r"\bshown[A-Z]\w*", e):
        return True
    # The value's own name: the last member of a chain, without call parentheses or subscripts.
    tail = e
    for _ in range(4):
        tail = re.sub(r"\([^()]*\)|\[[^\[\]]*\]", "", tail)
    tail = tail.strip()
    name = re.split(r"[.!?]", tail)[-1].strip() if tail else ""
    if "." in tail.lstrip("$0").lstrip("."):
        # A member: by its declaration anywhere in the app (not ambiguous with a plain String one).
        return name in global_members
    return name in local_names


def plain_names(src):
    """Names declared with a String (or [String]) type: properties, parameters, tuple elements, functions."""
    names = {m.group(1) for m in re.finditer(r"(\w+)\s*:\s*\[?String\]?\??\s*[,)={}\n]", src)}
    names |= {m.group(1) for m in re.finditer(r"(?:var|func)\s+(\w+)[^=\n{]*?->\s*\[?String\]?\??\s*\{", src)}
    names |= {m.group(1) for m in re.finditer(r"var\s+(\w+)\s*:\s*String\??\s*\{", src)}
    return names


def bound_names(src, local, global_members):
    """Names bound in this file to an accepted value: `let x = …`, `if let x = …`, `guard let x = …`, `{ x in` is not
    followed (annotate the closure parameter's type instead)."""
    names = set()
    for _ in range(3):
        for m in re.finditer(r"\blet\s+(\w+)\s*=\s*([^\n{]+)", src):
            value = top_level_split(m.group(2), ",")[0]
            if accepted(value, local | names, global_members):
                names.add(m.group(1))
    return names


def declared_names(src):
    pat = re.compile(r"(?:var|let|func|case)\s+(\w+)[^=\n{]*?(?::|->)\s*\[?" + LOCALIZED_TYPES + r"\]?\s*[{=\n]")
    names = set(pat.findall(src) and [m.group(1) for m in pat.finditer(src)])
    # Parameters: `_ name: LocalizedStringResource` and `name: LocalizedStringResource`.
    names |= {m.group(1) for m in re.finditer(r"(\w+)\s*:\s*" + LOCALIZED_TYPES + r"\s*[,)=]", src)}
    # Tuple elements: (text: LocalizedStringResource, …)
    names |= {m.group(1) for m in re.finditer(r"[(,]\s*(\w+)\s*:\s*LocalizedStringResource", src)}
    return names


def check(root):
    """Findings ("path:line: call…") for every Swift file under root/DigiScope."""
    app = os.path.join(root, "DigiScope")
    files = []
    for d, _, fs in os.walk(app):
        files += [os.path.join(d, f) for f in fs if f.endswith(".swift")]
    sources = {f: open(f, encoding="utf-8").read() for f in sorted(files)}
    global_members, plain = set(), set()
    for s in sources.values():
        global_members |= declared_names(s)
        plain |= plain_names(s)
    # A member name also declared as a plain String somewhere is ambiguous: not accepted by name alone.
    global_members -= plain
    findings = []
    for path, src in sources.items():
        local = declared_names(src)
        local |= bound_names(src, local, global_members)
        lines = src.split("\n")
        clean = "\n".join(strip_comments(l) for l in lines)
        for m in re.finditer(CALLS, clean):
            line_no = clean.count("\n", 0, m.start()) + 1
            if "l10n-exempt:" in lines[line_no - 1]:
                continue
            # Skip declarations and the app's own helpers named like SwiftUI views (e.g. `func Text(`).
            before = clean[max(0, m.start() - 6):m.start()]
            if before.endswith("func ") or before.endswith("init "):
                continue
            arg = first_argument(clean, m.end())
            if arg is None or accepted(arg, local, global_members):
                continue
            findings.append(f"{os.path.relpath(path, root)}:{line_no}: {m.group(0)}{' '.join(arg.split())[:110]}")
    return findings, len(sources)


# The check's own test: each line of BAD must be reported, no line of GOOD may be.
SELF_TEST_BAD = [
    'Text(name)',
    'Text(item.summary)',
    'Button(label, action: go)',
    '.navigationTitle(title)',
    'Text(String(format: "Blown %.1f%%", x))',
    'Text("Saved " + name)',
    '.accessibilityLabel(stateText)',
    'Label(notice, systemImage: "exclamationmark.triangle")',
    'Toggle(caption, isOn: $on)',
    'Text(on ? "Yes" : name)',
    '.alert(question ?? "", isPresented: $shown) { }',
    'Text(warning.text)',
]
SELF_TEST_GOOD = [
    'Text("Saved to Photos")',
    'Text(on ? "PAUSED" : "ARMED")',
    'Text(a ? "x" : (b ? "y" : "z"))',
    'Text("● REC \\(String(format: "%d:%02d", m, s))")',
    'Text(verbatim: name)',
    'Text(resource)',
    'Text(mode.shownName)',
    'Text(String(localized: "Setups"))',
    'Text(reading.shownText)',
    '.accessibilityValue(Text(state.darkFrame?.shownSummary ?? "None kept"))',
    'Button(action: go) { Text("Go") }',
    '.accessibilityLabel(stateText)  // l10n-exempt: test readback',
    'Text(boundShown)',
    'Text(note.shownText)',
]
SELF_TEST_DECLS = """
struct Sample {
    var name: String = ""
    var title: String = ""
    let resource: LocalizedStringResource = "x"
    var note: (shownText: LocalizedStringResource, allowButton: Bool)? = nil
}
struct Warning { var text: String }
struct Strip { var line: (text: LocalizedStringResource, level: Int)? }
"""


def self_test():
    import tempfile
    root = tempfile.mkdtemp(prefix="l10n-check-selftest-")
    os.makedirs(os.path.join(root, "DigiScope"))
    path = os.path.join(root, "DigiScope", "Sample.swift")
    body = [SELF_TEST_DECLS, "func body() {", "    let boundShown = mode.shownName"]
    first_bad = len(body) + 1
    body += ["    " + l for l in SELF_TEST_BAD]
    first_good = len(body) + 1
    body += ["    " + l for l in SELF_TEST_GOOD] + ["}"]
    text = "\n".join(body)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    offset = text.split("\n").index("func body() {")  # lines before body() in the declarations
    findings, _ = check(root)
    reported = {int(f.split(":")[1]) for f in findings}
    bad_lines = {offset + 1 + 2 + i for i in range(len(SELF_TEST_BAD))}
    good_lines = {offset + 1 + 2 + len(SELF_TEST_BAD) + i for i in range(len(SELF_TEST_GOOD))}
    missed = sorted(bad_lines - reported)
    wrong = sorted(reported & good_lines)
    lines = text.split("\n")
    for n in missed:
        print(f"SELF-TEST FAIL: not reported: {lines[n - 1].strip()}")
    for n in wrong:
        print(f"SELF-TEST FAIL: reported but fine: {lines[n - 1].strip()}")
    os.remove(path)
    os.rmdir(os.path.join(root, "DigiScope"))
    os.rmdir(root)
    ok = not missed and not wrong
    print(f"check self-test: {'PASS' if ok else 'FAIL'} ({len(SELF_TEST_BAD)} untranslatable forms caught, "
          f"{len(SELF_TEST_GOOD)} translatable forms passed)" if ok else "check self-test: FAIL")
    return ok


def main():
    if not self_test():
        return 2
    findings, count = check(ROOT)
    for f in findings:
        print(f"NOT TRANSLATABLE {f}")
    print(f"on-screen text check: {len(findings)} not translatable in {count} files")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
