#!/usr/bin/env python3
# File: Tools/Localization/catalog.py
# Description: The app's string catalogs (DigiScope/Localizable.xcstrings, DigiScope/InfoPlist.xcstrings) after
#              Xcode's export has synced them with the code:
#                tidy    — English plural forms for the counts that can be 1 (PLURALS); "do not translate" for texts
#                          without words (symbols, "%@", product names); stale entries with no translation removed.
#                report [--release] — counts per catalog, stale entries (texts no longer in the code), entries per
#                          language that need review (machine drafts) or are not translated, plural entries, and the App Intents / Siri texts left untranslated on purpose
#                          (plan c31140b: no Siri work until the spoken checklist is run). With --release it exits 1
#                          while any language has an entry needing review or not translated (the lead decides when a
#                          language ships; nothing is shipped unreviewed).
#                pseudo <catalog> <lang> [factor] — test builds only, never committed: adds a made-up language
#                          whose every text is the English one with accented letters and padding to `factor` × its
#                          length (default 1.4, about German's), format specifiers kept; long-language-layout.sh
#                          builds with it and puts the catalog back.
#                compare A B — exit 1 when catalog B (fresh export, tidied) has texts catalog A lacks or no longer
#                          has texts A has: the committed catalog is out of date with the code.
#              Usage: python3 -I Tools/Localization/catalog.py tidy|report <catalog>… | compare <old> <new>
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08)
# Created: 2026-12-15
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-09): entries needing review per language, --release
import json
import os
import re
import sys

# Texts whose count can be 1, with their English singular. Other languages add their own plural forms in the catalog.
PLURALS = {
    "%lld photos": "%lld photo",
    "%lld shots": "%lld shot",
    "%lld items waiting to send (%@)": "%lld item waiting to send (%@)",
    "+%lld stops": "+%lld stop",
    "Saved %lld photos from before the press": "Saved %lld photo from before the press",
    "Locked exposure is %lld stops darker than the meter": "Locked exposure is %lld stop darker than the meter",
    "Manual exposure is %lld stops darker than the meter": "Manual exposure is %lld stop darker than the meter",
    "Combining %lld frames…": "Combining %lld frame…",
}
# Names that stay as they are in every language.
NEVER_TRANSLATED = {"CFBundleName", "CFBundleDisplayName", "justScope", "DigiScope"}
# App Intents and Siri: left as they are until the spoken Siri checklist is run (plan c31140b).
SIRI_FILES = ("AssistantIntents.swift",)


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save(path, data):
    # Xcode's own layout: two-space indent, " : " separators, sorted keys, newline at the end.
    text = json.dumps(data, indent=2, ensure_ascii=False, sort_keys=True, separators=(",", " : "))
    with open(path, "w", encoding="utf-8") as f:
        f.write(text + "\n")


def has_words(key):
    return re.search(r"[A-Za-z]{2,}", re.sub(r"%(\d+\$)?(lld|ld|d|@|f|\.\d+f)|\$\{\w+\}", "", key)) is not None


def tidy(path):
    data = load(path)
    strings = data["strings"]
    removed = []
    for key in list(strings):
        entry = strings[key]
        translated = [l for l in entry.get("localizations", {}) if l != "en"]
        if entry.get("extractionState") == "stale" and not translated:
            del strings[key]
            removed.append(key)
            continue
        if key in NEVER_TRANSLATED or not has_words(key):
            entry["shouldTranslate"] = False
        if key in PLURALS:
            entry.setdefault("localizations", {})["en"] = {"variations": {"plural": {
                "one": {"stringUnit": {"state": "translated", "value": PLURALS[key]}},
                "other": {"stringUnit": {"state": "translated", "value": key}},
            }}}
    save(path, data)
    return removed


def siri_texts(root):
    """Catalog keys that come from the App Intents file(s): their literals, with ${…} placeholders kept."""
    found = set()
    for name in SIRI_FILES:
        path = os.path.join(root, "DigiScope", name)
        if os.path.exists(path):
            src = open(path, encoding="utf-8").read()
            found |= {normalized(s, code=True) for s in re.findall(r'"((?:[^"\\]|\\.)*)"', src)}
    return found


def normalized(text, code=False):
    """A text with each value slot as "§": `\\(…)` in Swift source, %@ / %lld / %1$@ in a catalog key."""
    if code:
        return re.sub(r"\\\([^)]*\)", "§", text)
    return re.sub(r"%(?:\d+\$)?(?:lld|ld|d|@|f)", "§", text)


def states(entry, lang):
    """The review states of one language's entry: one per plural form, or one."""
    loc = entry.get("localizations", {}).get(lang)
    if not loc:
        return []
    if "stringUnit" in loc:
        return [loc["stringUnit"].get("state")]
    out = []
    for forms in loc.get("variations", {}).values():
        for form in forms.values():
            out.append(form.get("stringUnit", {}).get("state"))
    return out


def report(paths, release=False):
    """Prints the report; returns the number of problems that block a release (with release=True)."""
    blocking = 0
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    siri = siri_texts(root)
    for path in paths:
        strings = load(path)["strings"]
        name = os.path.basename(path)
        stale = [k for k, v in strings.items() if v.get("extractionState") == "stale"]
        manual = [k for k, v in strings.items() if v.get("extractionState") == "manual"]
        fixed = [k for k, v in strings.items() if v.get("shouldTranslate") is False]
        plural = [k for k, v in strings.items()
                  if "plural" in v.get("localizations", {}).get("en", {}).get("variations", {})]
        langs = sorted({l for v in strings.values() for l in v.get("localizations", {})} - {"en"})
        print(f"{name}: {len(strings)} texts, {len(strings) - len(fixed)} to translate, {len(fixed)} kept as they are, "
              f"{len(plural)} with English plural forms; languages besides English: {', '.join(langs) or 'none'}")
        on_hold = {k for k in strings if normalized(k) in siri or "${" in k}
        for lang in langs:
            missing = [k for k, v in strings.items() if v.get("shouldTranslate") is not False
                       and k not in on_hold and lang not in v.get("localizations", {})]
            review = [k for k, v in strings.items() if "needs_review" in states(v, lang)]
            print(f"  {lang}: {len(review)} need review, {len(missing)} not translated"
                  f" (App Intents / Siri texts on hold not counted)")
            for k in missing[:10]:
                print(f"    not translated: {k!r}")
            if release and (review or missing):
                print(f"  RELEASE BLOCKED: {lang} has {len(review)} entries needing review and {len(missing)} not translated")
                blocking += 1
        print(f"  stale (no longer in the code): {len(stale)}" + "".join(f"\n    {k!r}" for k in stale))
        print(f"  added by hand (not found in the code): {len(manual)}" + "".join(f"\n    {k!r}" for k in manual))
        intents = sorted(k for k in strings if normalized(k) in siri)
        if intents:
            print(f"  App Intents / Siri texts, left as they are (plan c31140b): {len(intents)}")
    return blocking


def compare(old_path, new_path):
    old, new = load(old_path)["strings"], load(new_path)["strings"]
    added = sorted(set(new) - set(old))
    gone = sorted(set(old) - set(new))
    for k in added:
        print(f"NOT IN THE CATALOG: {k!r}")
    for k in gone:
        print(f"NO LONGER IN THE CODE: {k!r}")
    changed = sorted(k for k in set(old) & set(new) if old[k] != new[k])
    for k in changed:
        print(f"CHANGED (comment, plural or state): {k!r}")
    return 1 if added or gone or changed else 0


ACCENTS = str.maketrans("aceinousyACEINOUSY", "àçéîñöûšýÀÇÉÎÑÖÛŠÝ")


def pseudo_value(value, factor):
    """Accented letters outside format specifiers and ${…}, padded to `factor` × the length."""
    parts = re.split(r"(%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f|%)|\$\{\w+\})", value)
    out = "".join(p if i % 2 else p.translate(ACCENTS) for i, p in enumerate(parts))
    visible = len(re.sub(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f)", "00", value))
    pad = max(1, round(visible * (factor - 1)))
    filler = ("·ŵŷẑ" * (pad // 4 + 1))[:pad]
    return f"{out} {filler}" if pad > 2 else out + filler


def pseudo(path, lang, factor):
    data = load(path)
    for key, entry in data["strings"].items():
        if entry.get("shouldTranslate") is False:
            continue
        en = entry.get("localizations", {}).get("en")
        if en and "variations" in en:
            loc = json.loads(json.dumps(en))
            for form in loc["variations"].get("plural", {}).values():
                form["stringUnit"] = {"state": "translated", "value": pseudo_value(form["stringUnit"]["value"], factor)}
        else:
            source = en["stringUnit"]["value"] if en and "stringUnit" in en else key
            loc = {"stringUnit": {"state": "translated", "value": pseudo_value(source, factor)}}
        entry.setdefault("localizations", {})[lang] = loc
    save(path, data)


def main():
    if len(sys.argv) < 3:
        print(__doc__ or "usage: catalog.py tidy|report <catalog>… | compare <old> <new>")
        return 2
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == "tidy":
        for p in args:
            removed = tidy(p)
            print(f"{os.path.basename(p)}: tidied ({len(removed)} stale untranslated entries removed)")
        return 0
    if cmd == "report":
        release = "--release" in args
        return 1 if report([a for a in args if a != "--release"], release) else 0
    if cmd == "pseudo":
        pseudo(args[0], args[1], float(args[2]) if len(args) > 2 else 1.4)
        return 0
    if cmd == "compare":
        return compare(args[0], args[1])
    return 2


if __name__ == "__main__":
    sys.exit(main())
