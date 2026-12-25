#!/usr/bin/env python3
# File: Tools/Localization/check-czech.py
# Description: Czech parity check for the iPhone, iPad and Mac string catalogs (operator 2026-12-25: a person who
#              chooses Czech sees everything in Czech, and the testing keeps it that way). Fails, printing a short
#              list of offenders, when a text in DigiScope/Localizable.xcstrings or DigiScope/InfoPlist.xcstrings
#                1. has no Czech,
#                2. has Czech that is not reviewed (state "new" or "needs_review", or no state),
#                3. has Czech identical to the English (proper nouns and units aside),
#                4. has Czech whose placeholders (%@, %lld, %1$@ …, ${name}) differ from the English,
#                5. has English plural forms but no Czech one/few/many/other forms.
#              Texts marked "do not translate" and stale texts (no longer in the code) are skipped. Deliberate
#              exceptions live in Tools/Localization/czech-allowlist.txt, one per line with a reason; an allowlist
#              line without a reason, or for a text that no longer exists, also fails. The check first proves on
#              built-in samples that every rule fires.
#              Usage: python3 -I Tools/Localization/check-czech.py [repo root]   (exit 0 = PASS)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-parity)
# Created: 2026-12-25
import json
import os
import re
import sys

LANG = "cs"
CATALOGS = ("DigiScope/Localizable.xcstrings", "DigiScope/InfoPlist.xcstrings")
ALLOWLIST = "Tools/Localization/czech-allowlist.txt"
PLURAL_FORMS = ("one", "few", "many", "other")
SPEC = re.compile(r"%(?:(\d+)\$)?(?:lld|ld|lu|llu|d|i|u|@|\.\d+f|f|g|e|x|s)|%%|\$\{(\w+)\}")
# Words that are the same in Czech and English: proper nouns, units, abbreviations the glossary keeps.
SAME_WORDS = {"justscope", "searchingfool", "publishing", "iso", "ev", "ae", "af", "wb", "raw", "dng", "heic", "hdr",
              "jpeg", "mcp", "zoom", "peaking", "lucky", "video", "ok", "mac", "iphone", "ipad", "macos", "ios",
              "claude", "chatgpt", "codex", "gemini", "fps", "mb", "gb", "kb", "px", "min", "max", "auto", "led",
              "usb", "wi", "fi", "bluetooth", "airdrop", "id", "gps", "url", "http", "https", "sdk", "api", "rgb"}


def placeholders(text):
    """{position or name: kind} for a format string; sequential specifiers get positions 1, 2, …"""
    found, seq = {}, 0
    for m in SPEC.finditer(text):
        whole = m.group(0)
        if whole == "%%":
            continue
        if m.group(2):
            found["${" + m.group(2) + "}"] = "name"
            continue
        seq += 1
        pos = int(m.group(1)) if m.group(1) else seq
        kind = re.sub(r"^%(\d+\$)?", "", whole)
        kind = "int" if kind in ("lld", "ld", "lu", "llu", "d", "i", "u") else kind
        found[pos] = kind
    return found


def has_own_words(text):
    """True when the text has a word that is not a placeholder, unit or kept term."""
    words = re.findall(r"[A-Za-zÀ-ž]{2,}", SPEC.sub(" ", text))
    return any(w.lower() not in SAME_WORDS for w in words)


def forms(loc):
    """{form: (state, value)} for one localization: {"": …} or one per plural form."""
    if not loc:
        return {}
    if "stringUnit" in loc:
        u = loc["stringUnit"]
        return {"": (u.get("state"), u.get("value", ""))}
    out = {}
    for kind, variants in loc.get("variations", {}).items():
        for name, v in variants.items():
            u = v.get("stringUnit", {})
            out[f"{kind}.{name}"] = (u.get("state"), u.get("value", ""))
    return out


def check_entry(key, entry, allowed):
    """Problems (rule, detail) for one catalog entry."""
    if entry.get("shouldTranslate") is False or entry.get("extractionState") == "stale":
        return []
    locs = entry.get("localizations", {})
    en = forms(locs.get("en")) or {"": ("translated", key)}
    cs = forms(locs.get(LANG))
    if not cs:
        return [] if (key, "missing") in allowed else [("missing", "no Czech")]
    problems = []
    if (key, "not-reviewed") not in allowed:
        bad = sorted({s or "no state" for s, _ in cs.values() if s != "translated"})
        if bad:
            problems.append(("not-reviewed", "state " + ", ".join(bad)))
    en_plural = any(f.startswith("plural.") for f in en)
    if en_plural:
        lacking = [f for f in PLURAL_FORMS if f"plural.{f}" not in cs]
        if lacking:
            problems.append(("plural", "Czech lacks plural forms " + ", ".join(lacking)))
    en_text = en.get("plural.other", en.get("", (None, key)))[1]
    en_ph = placeholders(en_text)
    for name, (_, value) in cs.items():
        if placeholders(value) != en_ph and not (name == "plural.one" and _drops_only_count(en_ph, placeholders(value))):
            problems.append(("placeholders", f"{name or 'text'}: {sorted(map(str, placeholders(value).items()))} vs "
                                             f"English {sorted(map(str, en_ph.items()))}"))
        en_same = en.get(name, (None, en_text))[1]
        if value.strip() == en_same.strip() and has_own_words(value) and (key, "same-as-english") not in allowed:
            problems.append(("same-as-english", f"{name or 'text'}: {value!r}"))
    return problems


def _drops_only_count(en_ph, cs_ph):
    """A Czech "one" form may write the count as a word ("jedna fotka") and leave out the number."""
    return all(cs_ph.get(p) == k for p, k in cs_ph.items()) and set(en_ph) - set(cs_ph) <= {
        p for p, k in en_ph.items() if k == "int"} and set(cs_ph) <= set(en_ph)


def load_allowlist(path):
    """{(key, rule)} from lines "rule<TAB>key<TAB>reason"; plus a list of malformed lines."""
    allowed, bad = {}, []
    if not os.path.exists(path):
        return allowed, bad
    for n, line in enumerate(open(path, encoding="utf-8"), 1):
        line = line.rstrip("\n")
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 3 or parts[0] not in ("missing", "not-reviewed", "same-as-english") or not parts[2].strip():
            bad.append(f"line {n}: needs 'rule<TAB>key<TAB>reason' (rule: missing, not-reviewed, same-as-english)")
            continue
        allowed[(parts[1].replace("\\n", "\n"), parts[0])] = n
    return allowed, bad


def run(strings_by_catalog, allowed):
    offenders = []
    for cat, strings in strings_by_catalog.items():
        for key in sorted(strings):
            for rule, detail in check_entry(key, strings[key], allowed):
                offenders.append((cat, key, rule, detail))
    return offenders


def self_test():
    """Every rule must fire on a sample built to break it, and stay quiet on a correct one."""
    def unit(v, s="translated"):
        return {"stringUnit": {"state": s, "value": v}}
    good_plural = {"variations": {"plural": {f: unit(v) for f, v in
                   (("one", "%lld fotka"), ("few", "%lld fotky"), ("many", "%lld fotky"), ("other", "%lld fotek"))}}}
    en_plural = {"variations": {"plural": {"one": unit("%lld photo"), "other": unit("%lld photos")}}}
    samples = {
        "ok": ({"localizations": {"cs": unit("Uložit")}}, set()),
        "ok-plural": ({"localizations": {"en": en_plural, "cs": good_plural}}, set()),
        "ISO %@": ({"localizations": {"cs": unit("ISO %@")}}, set()),
        "missing": ({"localizations": {}}, {"missing"}),
        "review": ({"localizations": {"cs": unit("Uložit", "needs_review")}}, {"not-reviewed"}),
        "new": ({"localizations": {"cs": unit("Uložit", "new")}}, {"not-reviewed"}),
        "Save photo": ({"localizations": {"cs": unit("Save photo")}}, {"same-as-english"}),
        "%@ of %lld": ({"localizations": {"cs": unit("%@ z %@")}}, {"placeholders"}),
        "${action} video": ({"localizations": {"cs": unit("video")}}, {"placeholders"}),
        "%lld photos": ({"localizations": {"en": en_plural, "cs": unit("Fotky: %lld")}}, {"plural"}),
        "stale": ({"extractionState": "stale", "localizations": {}}, set()),
        "fixed": ({"shouldTranslate": False}, set()),
    }
    failures = []
    for key, (entry, want) in samples.items():
        got = {r for r, _ in check_entry(key, entry, {})}
        if got != want:
            failures.append(f"self-test {key!r}: rules {sorted(got)}, expected {sorted(want)}")
    allowed = {("Save photo", "same-as-english"): 1}
    if check_entry("Save photo", samples["Save photo"][0], allowed):
        failures.append("self-test: an allowlisted text is still reported")
    return failures


def main():
    root = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    failures = self_test()
    if failures:
        print("\n".join(failures))
        print("CZECH PARITY: FAIL (the check itself is broken)")
        return 1
    strings = {}
    for rel in CATALOGS:
        with open(os.path.join(root, rel), encoding="utf-8") as f:
            strings[os.path.basename(rel)] = json.load(f)["strings"]
    allowed, bad = load_allowlist(os.path.join(root, ALLOWLIST))
    every_key = {k for s in strings.values() for k in s}
    unused = [f"line {n}: {rule} {key!r} is no longer in the catalogs" for (key, rule), n in allowed.items()
              if key not in every_key]
    offenders = run(strings, allowed)
    counted = sum(1 for s in strings.values() for v in s.values()
                  if v.get("shouldTranslate") is not False and v.get("extractionState") != "stale")
    for cat, key, rule, detail in offenders[:40]:
        print(f"  {rule}: {cat} {key!r} – {detail}")
    if len(offenders) > 40:
        print(f"  … and {len(offenders) - 40} more")
    for line in bad + unused:
        print(f"  allowlist {ALLOWLIST} {line}")
    by_rule = {}
    for _, _, rule, _ in offenders:
        by_rule[rule] = by_rule.get(rule, 0) + 1
    summary = ", ".join(f"{n} {r}" for r, n in sorted(by_rule.items())) or "no offenders"
    ok = not offenders and not bad and not unused
    print(f"CZECH PARITY: {'PASS' if ok else 'FAIL'} – {counted} texts checked, {summary}, "
          f"{len(allowed)} allowlisted exceptions")
    if not ok:
        print("  Fix: give the text reviewed Czech (state \"translated\", Design/Czech-Glossary.md), or add a reasoned "
              f"line to {ALLOWLIST}.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
