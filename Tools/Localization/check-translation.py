#!/usr/bin/env python3
# File: Tools/Localization/check-translation.py
# Description: Parity check for a machine-drafted language in the iPhone, iPad and Mac string catalogs
#              (DigiScope/Localizable.xcstrings, DigiScope/InfoPlist.xcstrings): German (de) and Portuguese
#              (Portugal, pt-PT). The same rules as the Czech check (check-czech.py, whose helpers it uses), except
#              that a draft still waiting for its native-speaker review is a WARNING, not a failure: the plan of
#              record is a machine draft plus a native check per language, and drafts stay "needs_review" until
#              that check. FAILS when a text
#                1. has no translation in the language,
#                2. has a translation whose placeholders (%@, %lld, %1$@ …, ${name}) differ from the English,
#                3. has English plural forms but no one/other forms in the language,
#                4. has a translation identical to the English (proper nouns, units and the language's own
#                   kept words aside; deliberate cases in the language's allowlist).
#              WARNS (exit 0) with the count of texts still "needs_review" / "new" (needs native review).
#              Texts marked "do not translate" and stale texts are skipped. Allowlists:
#              Tools/Localization/german-allowlist.txt, portuguese-allowlist.txt (rule<TAB>key<TAB>reason; rules
#              missing, same-as-english). The check first proves on built-in samples that every rule fires.
#              Usage: python3 -I Tools/Localization/check-translation.py de|pt-PT [repo root]   (exit 0 = PASS)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt)
# Created: 2026-12-26
import importlib.util
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("check_czech", os.path.join(HERE, "check-czech.py"))
cz = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(cz)

LANGS = {
    "de": {"name": "German", "allowlist": "Tools/Localization/german-allowlist.txt",
           "glossary": "Design/German-Glossary.md",
           # Words German writes exactly as English (glossary keeps them, or they are German words too).
           "same": {"info", "status", "start", "stopp", "panel", "zoom", "video", "fokus", "name", "film", "foto",
                    "fotos", "text", "modus", "filter", "pause", "standard", "minus", "plus", "setup", "setups",
                    "build", "timer", "jupiter", "mars", "saturn", "venus", "mf", "rec", "km", "lucky", "imaging",
                    "original", "export", "live", "details", "format", "sensor", "display", "app", "apps",
                    "intervall", "konfiguration", "kamera", "position", "region", "radius", "test", "online",
                    "offline"}},
    "pt-PT": {"name": "Portuguese (Portugal)", "allowlist": "Tools/Localization/portuguese-allowlist.txt",
              "glossary": "Design/Portuguese-Glossary.md",
              "same": {"zoom", "lucky", "imaging", "peaking", "focus", "timelapse", "panel", "original", "jupiter",
                       "saturno", "mf", "rec", "km", "status", "info", "normal", "manual", "local", "total",
                       "flash", "live", "online", "offline", "app", "apps", "radar"}},
}
PLURAL_FORMS = ("one", "other")


def check_entry(key, entry, lang, allowed):
    """(problems, needs_review) for one entry. problems: [(rule, detail)]; needs_review: True when not reviewed."""
    if entry.get("shouldTranslate") is False or entry.get("extractionState") == "stale":
        return [], False
    locs = entry.get("localizations", {})
    en = cz.forms(locs.get("en")) or {"": ("translated", key)}
    tr = cz.forms(locs.get(lang))
    if not tr:
        return ([] if (key, "missing") in allowed else [("missing", "no translation")]), False
    problems = []
    needs_review = any(s != "translated" for s, _ in tr.values())
    if any(f.startswith("plural.") for f in en):
        lacking = [f for f in PLURAL_FORMS if f"plural.{f}" not in tr]
        if lacking:
            problems.append(("plural", "lacks plural forms " + ", ".join(lacking)))
    en_text = en.get("plural.other", en.get("", (None, key)))[1]
    en_ph = cz.placeholders(en_text)
    for name, (_, value) in tr.items():
        ph = cz.placeholders(value)
        if ph != en_ph and not (name == "plural.one" and cz._drops_only_count(en_ph, ph)):
            problems.append(("placeholders", f"{name or 'text'}: {sorted(map(str, ph.items()))} vs "
                                             f"English {sorted(map(str, en_ph.items()))}"))
        en_same = en.get(name, (None, en_text))[1]
        if value.strip() == en_same.strip() and cz.has_own_words(value) and (key, "same-as-english") not in allowed:
            problems.append(("same-as-english", f"{name or 'text'}: {value!r}"))
    return problems, needs_review


def self_test():
    def unit(v, s="needs_review"):
        return {"stringUnit": {"state": s, "value": v}}
    en_plural = {"variations": {"plural": {"one": unit("%lld photo", "translated"),
                                           "other": unit("%lld photos", "translated")}}}
    good_plural = {"variations": {"plural": {"one": unit("%lld Foto"), "other": unit("%lld Fotos")}}}
    samples = {
        "ok": ({"localizations": {"xx": unit("Sichern")}}, set(), True),
        "ok-reviewed": ({"localizations": {"xx": unit("Sichern", "translated")}}, set(), False),
        "ok-plural": ({"localizations": {"en": en_plural, "xx": good_plural}}, set(), True),
        "ISO %@": ({"localizations": {"xx": unit("ISO %@")}}, set(), True),
        "missing": ({"localizations": {}}, {"missing"}, False),
        "Save photo": ({"localizations": {"xx": unit("Save photo")}}, {"same-as-english"}, True),
        "%@ of %lld": ({"localizations": {"xx": unit("%@ von %@")}}, {"placeholders"}, True),
        "${action} video": ({"localizations": {"xx": unit("Aufnahme")}}, {"placeholders"}, True),
        "%lld photos": ({"localizations": {"en": en_plural, "xx": unit("Fotos: %lld")}}, {"plural"}, True),
        "stale": ({"extractionState": "stale", "localizations": {}}, set(), False),
        "fixed": ({"shouldTranslate": False}, set(), False),
    }
    failures = []
    for key, (entry, want, want_review) in samples.items():
        problems, review = check_entry(key, entry, "xx", {})
        got = {r for r, _ in problems}
        if got != want or review != want_review:
            failures.append(f"self-test {key!r}: rules {sorted(got)} review {review}, expected {sorted(want)} "
                            f"review {want_review}")
    if check_entry("Save photo", samples["Save photo"][0], "xx", {("Save photo", "same-as-english"): 1})[0]:
        failures.append("self-test: an allowlisted text is still reported")
    return failures


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in LANGS:
        print(f"usage: check-translation.py {'|'.join(LANGS)} [repo root]")
        return 2
    lang = sys.argv[1]
    info = LANGS[lang]
    root = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else os.path.join(HERE, "..", "..")
    cz.SAME_WORDS |= info["same"]
    label = f"{info['name'].upper()} ({lang}) PARITY"
    failures = self_test()
    if failures:
        print("\n".join(failures))
        print(f"{label}: FAIL (the check itself is broken)")
        return 1
    strings = {}
    for rel in cz.CATALOGS:
        with open(os.path.join(root, rel), encoding="utf-8") as f:
            strings[os.path.basename(rel)] = json.load(f)["strings"]
    allowed, bad = cz.load_allowlist(os.path.join(root, info["allowlist"]))
    every_key = {k for s in strings.values() for k in s}
    unused = [f"line {n}: {rule} {key!r} is no longer in the catalogs" for (key, rule), n in allowed.items()
              if key not in every_key]
    offenders, review, counted = [], 0, 0
    for cat, s in strings.items():
        for key in sorted(s):
            if s[key].get("shouldTranslate") is not False and s[key].get("extractionState") != "stale":
                counted += 1
            problems, needs = check_entry(key, s[key], lang, allowed)
            review += needs
            offenders += [(cat, key, r, d) for r, d in problems]
    for cat, key, rule, detail in offenders[:40]:
        print(f"  {rule}: {cat} {key!r} – {detail}")
    if len(offenders) > 40:
        print(f"  … and {len(offenders) - 40} more")
    for line in bad + unused:
        print(f"  allowlist {info['allowlist']} {line}")
    by_rule = {}
    for _, _, rule, _ in offenders:
        by_rule[rule] = by_rule.get(rule, 0) + 1
    summary = ", ".join(f"{n} {r}" for r, n in sorted(by_rule.items())) or "no offenders"
    ok = not offenders and not bad and not unused
    if review:
        print(f"  WARNING: {review} of {counted} texts are machine drafts that need native review "
              f"(state needs_review; {info['glossary']})")
    print(f"{label}: {'PASS' if ok else 'FAIL'} – {counted} texts checked, {summary}, "
          f"{review} need native review, {len(allowed)} allowlisted exceptions")
    if not ok:
        print(f"  Fix: give the text a {info['name']} draft (state \"needs_review\", {info['glossary']}), or add a "
              f"reasoned line to {info['allowlist']}.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
