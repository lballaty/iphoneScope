#!/bin/zsh
# File: Tools/DeviceTests/putback-setups.sh
# Description: Puts the camera phone's setups keys (the configurations and framings lists, their unreadable copy, the
#              "offered" flags) back exactly as in a found-state preferences file from an earlier run, then checks every
#              one of them against that file and hands the phone back with HANDBACK_APP. For repairing a device a run
#              left changed (worker-astro's slot 2026-12-12 02:13: a test launch had added the night configurations).
#              Builds this checkout (Release), installs it on the camera phone, launches it once with
#              -diagPutBackSetups, pulls the preferences and compares.
#              Usage: Tools/DeviceTests/putback-setups.sh <found-camera.plist>
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
# Created: 2026-12-12
FOUND=$1
source "${0:A:h}/lib.sh"
[[ -f $FOUND ]] || { say "STOP: no found-state file '$FOUND'"; exit 2; }
require_unlocked
say "build (Release) at $(git -C "$HERE/../.." log --oneline -1)"
xcodebuild -project "$HERE/../../DigiScope.xcodeproj" -scheme DigiScope -configuration Release \
  -destination generic/platform=iOS -derivedDataPath "$DERIVED_DATA" build > "$OUT/build.txt" 2>&1 || { say "STOP: build failed"; exit 1; }
prefs "$C" "$OUT/before-camera.plist"
install_app "$C" "$APP" camera
cam put_back_setups 8 -diagPutBackSetups "$(putback_setups_json "$FOUND")"
prefs "$C" "$OUT/after-camera.plist"
python3 -I - "$FOUND" "$OUT/before-camera.plist" "$OUT/after-camera.plist" <<'EOF' | tee -a "$OUT/results.txt"
import plistlib, sys
keys = ["setupLibrary", "setupLibrary.unreadable", "nightConfigurationsOffered", "actionConfigurationOffered"]
found, before, after = (plistlib.load(open(p, "rb")) for p in sys.argv[1:4])
def show(v):
    return "absent" if v is None else (f"<{len(v)} bytes>" if isinstance(v, bytes) else repr(v))
bad = 0
for k in keys:
    ok = after.get(k) == found.get(k)
    bad += 0 if ok else 1
    print(f"putback-setups {'PASS' if ok else 'FAIL'} {k}: found {show(found.get(k))}, before {show(before.get(k))}, now {show(after.get(k))}")
print(f"putback-setups {'PASS' if bad == 0 else 'FAIL'} all setups keys as found ({len(keys) - bad} of {len(keys)})")
EOF
if [[ -n $HANDBACK_APP && -d $HANDBACK_APP ]]; then
  install_app "$C" "$HANDBACK_APP" camera
  say "handed back with $HANDBACK_APP on the camera phone"
fi
grep -q " FAIL" "$OUT/results.txt" && { say "RESULT FAIL"; exit 1; }
say "RESULT PASS"
