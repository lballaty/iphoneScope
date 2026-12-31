#!/usr/bin/env python3
# File: Tools/DeviceTests/check-putback-keys.py
# Description: Mac check that every key a device-test script asks the app to put back with -diagPutBackKeys is one the
#              app accepts (UITestSupport.screenKeys in DigiScope/UITestSupport.swift). Build 13 suggestions run
#              (2026-12-31): suggestions.sh asked for lastPhotoMode, suggestionsTurnedOff and suggestionsEnabled, the app
#              skipped all three without a word ("put back keys: " empty) and suggestionsTurnedOff stayed behind; lib.sh
#              putback_json's sideButtonsShutter had never been put back either. Read from Tools/DeviceTests/*.sh:
#              the Python `keys = [...]` lists inside heredocs that print a {"present": …, "absent": …} object, and the
#              literal JSON after -diagPutBackKeys (or in a *_json variable): keys of "present" objects and items of
#              "absent" lists. Also checks the app logs a refused key as a FAIL. Usage: check-putback-keys.py [repo root]
#              (run by Tools/run-mac-checks.sh as PutBackKeys). Exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes)
# Created: 2026-12-31
import glob
import os
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
support = open(os.path.join(root, "DigiScope", "UITestSupport.swift"), encoding="utf-8").read()
m = re.search(r"static let screenKeys = \[(.*?)\]\n", support, re.S)
if not m:
    print("FAIL: UITestSupport.screenKeys not found")
    sys.exit(1)
# String literals only, comments dropped.
body = "\n".join(line.split("//")[0] for line in m.group(1).splitlines())
allowed = set(re.findall(r'"([^"]+)"', body))
print(f"app accepts {len(allowed)} keys")

KEY = r'[A-Za-z][A-Za-z0-9_.]*'
asked = {}  # key -> [where]


def note(key, where):
    asked.setdefault(key, []).append(where)


for path in sorted(glob.glob(os.path.join(root, "Tools", "DeviceTests", "*.sh"))):
    name = os.path.basename(path)
    text = open(path, encoding="utf-8").read()
    # Python heredocs that build the put-back JSON.
    for hd in re.finditer(r"<<'EOF'\n(.*?)\nEOF", text, re.S):
        block = hd.group(1)
        if '"present"' not in block:
            continue
        # The setups JSON (lib.sh putback_setups_json) goes to -diagPutBackSetups, which has its own list.
        if re.search(r"putback_setups_json\(\) \{\s*\n[^\n]*$", text[:hd.start()]):
            continue
        for lst in re.findall(r"keys = \[(.*?)\]", block, re.S):
            for k in re.findall(r'"(' + KEY + r')"', lst):
                note(k, f"{name} (keys list)")
    # Literal JSON on the command lines and in *_json variables (escaped quotes too).
    for line in text.splitlines():
        if line.lstrip().startswith("#") or ("diagPutBackKeys" not in line and "_json=" not in line):
            continue
        plain = line.replace('\\"', '"')
        for obj in re.findall(r'"present"\s*:\s*\{(.*?)\}', plain):
            for k in re.findall(r'"(' + KEY + r')"\s*:', obj):
                note(k, f"{name} (present)")
        for arr in re.findall(r'"absent"\s*:\s*\[(.*?)\]', plain):
            for k in re.findall(r'"(' + KEY + r')"', arr):
                note(k, f"{name} (absent)")

print(f"scripts ask for {len(asked)} keys")
missing = {k: v for k, v in asked.items() if k not in allowed}
ok = True
for k in sorted(missing):
    print(f"FAIL: {k} asked by {', '.join(sorted(set(missing[k])))} but not in UITestSupport.screenKeys (the app would skip it)")
    ok = False
for k in ["suggestionsTurnedOff", "sideButtonsShutter"]:
    if k not in asked:
        print(f"FAIL: the scan no longer sees {k} (asked by suggestions.sh / lib.sh): the reader is broken")
        ok = False
if "put back keys: FAIL – not allowed:" not in support:
    print("FAIL: UITestSupport no longer logs a refused put-back key")
    ok = False
print("PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
