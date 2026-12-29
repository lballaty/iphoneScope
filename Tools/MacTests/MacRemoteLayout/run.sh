#!/bin/zsh
# File: Tools/MacTests/MacRemoteLayout/run.sh
# Description: Layout screenshots of the Mac remote on this Mac, no phone needed: the Mac app (Mac Catalyst build) is
#              opened once per state, window size and language with the sample camera (-diagFakeRemote YES), and a
#              screenshot of only its window is saved (Tools/MacTests/MacWindow). States: start (the Remote/Review
#              choice), looking (no camera; on a Mac with Local Network off this shows that message), the five panel
#              tabs, loupe, full-screen picture, Setups sheet, "Save photos on" sheet, review. Sizes: 1280x800,
#              1440x900 and 1728x1117 (this MacBook's whole screen; the window takes what fits). Languages: en, cs.
#              The Mac app's settings are copied before and put back after (found-state diff printed), and one-time
#              tips are kept out of the pictures for this launch only (-holdHintsShown.v1 as a launch argument).
#              Every launch uses the test link name digiscope-t, so it never meets a phone in use.
#              Usage: zsh Tools/MacTests/MacRemoteLayout/run.sh <DigiScope.app (Mac Catalyst)> [out dir] [state …]
#              Then look at every picture: nothing cut off, nothing overlapping, no small scrolling boxes.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote)
# Created: 2026-12-26
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
#               the sample camera drifts (-diagFakeDrift), so the drift arrow is in the pictures
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/scopemode): No scope states (noscope, noscopefocus, noscopesetups; E23)
HERE="${0:A:h}"
APP="${1:?usage: run.sh <DigiScope.app> [out dir] [state …]}"
OUT="${2:-/tmp/justscope-mac-remote-layout-$(date -u +%Y%m%d-%H%M%S)}"
shift 2 2>/dev/null
WANT=("$@")
mkdir -p "$OUT"
BIN="$OUT/macwindow"
xcrun swiftc -O -o "$BIN" "$HERE/../MacWindow/main.swift" || exit 2
PREFS="$HOME/Library/Containers/com.liborballaty.digiscope/Data/Library/Preferences/com.liborballaty.digiscope.plist"
PROC="${APP:A}/Contents/MacOS/DigiScope"
[[ -f $PREFS ]] && plutil -convert xml1 -o "$OUT/prefs-found.plist" "$PREFS"
HINTS="reviewSelect,reviewDetails,livePicture,lastPhoto,tab,slider,zoomOne,settings,quickPin,more"
# -diagFakeDrift: the sample camera reports a steady drift, so the drift arrow's badge is in every picture with a camera.
COMMON=(-diagCapture YES -diagLinkService digiscope-t -holdHintsShown.v1 "$HINTS" -diagFakeDrift 18,-9)
typeset -A STATE
STATE=(
  start    "-diagMacMode ask"
  looking  "-diagMacMode remote"
  focus    "-diagMacMode remote -diagFakeRemote YES -panelTab Focus"
  expo     "-diagMacMode remote -diagFakeRemote YES -panelTab Expo"
  colour   "-diagMacMode remote -diagFakeRemote YES -panelTab Colour"
  zoom     "-diagMacMode remote -diagFakeRemote YES -panelTab Zoom"
  shoot    "-diagMacMode remote -diagFakeRemote YES -panelTab Shoot"
  loupe    "-diagMacMode remote -diagFakeRemote YES -remoteLoupe YES"
  full     "-diagMacMode remote -diagFakeRemote YES -remoteFullScreen YES"
  setups   "-diagMacMode remote -diagFakeRemote YES -diagOpenSetups YES"
  savephotos "-diagMacMode remote -diagFakeRemote YES -diagShowPhotoDestination YES"
  review   "-diagMacMode review"
  # E23 Scope / No scope: the sample camera in No scope (launch argument only, never saved): the two-part switch in the
  # top bar, the Zoom tab with the lens in use, the Focus tab without the scope focus assistant, Settings' two headings.
  noscope  "-diagMacMode remote -diagFakeRemote YES -panelTab Zoom -scopeMode noScope"
  noscopefocus "-diagMacMode remote -diagFakeRemote YES -panelTab Focus -scopeMode noScope"
  noscopesetups "-diagMacMode remote -diagFakeRemote YES -diagOpenSetups YES -scopeMode noScope"
)
ORDER=(start looking focus expo colour zoom shoot loupe full setups savephotos review noscope noscopefocus noscopesetups)
LOG="$HOME/Library/Containers/com.liborballaty.digiscope/Data/Documents/Diagnostics/app-log.jsonl"
SINCE=$(date -u +%Y-%m-%dT%H:%M:%S)
n=0
for lang in en cs; do
  for size in 1280x800 1440x900 1728x1117; do
    for st in $ORDER; do
      [[ ${#WANT} -gt 0 && ${WANT[(Ie)$st]} -eq 0 ]] && continue
      pkill -f "$PROC"; sleep 1.5
      open -n "$APP" --args $COMMON -diagMacWindow $size -AppleLanguages "($lang)" ${=STATE[$st]}
      sleep 8
      info=$("$BIN" info | head -1)
      "$BIN" shot "$OUT/$st-$size-$lang.png" > /dev/null
      echo "$st $size $lang: $info"
      n=$((n + 1))
    done
  done
done
pkill -f "$PROC"; sleep 1
# Put the Mac app's settings back as found (the app is closed, so nothing writes them meanwhile).
if [[ -f $OUT/prefs-found.plist ]]; then
  plutil -convert xml1 -o "$OUT/prefs-after.plist" "$PREFS"
  # Through cfprefsd (a plain copy could be overwritten by its cached copy).
  defaults import "${PREFS%.plist}" "$OUT/prefs-found.plist"
  echo "settings: differences found during the run (put back):"
  diff <(plutil -p "$OUT/prefs-found.plist") <(plutil -p "$OUT/prefs-after.plist") | grep '^[<>]' | head -20
fi
# The app's own layout self-checks during the run (each line carries its time "t"; older lines are ignored).
bad=$(python3 -I - "$LOG" "$SINCE" <<'EOF2'
import json, sys
for line in open(sys.argv[1], errors="replace"):
    try: d = json.loads(line)
    except ValueError: continue
    ev = d.get("ev", "")
    if d.get("t", "") >= sys.argv[2] and any(k in ev for k in ("layout self-check FAILED", "layout ERROR", "hit check FAILED")):
        print(d["t"], ev[:200])
EOF2
)
if [[ -n $bad ]]; then echo "FAIL self-check lines during the run:"; echo "$bad" | head -20; rc=1; else echo "PASS no layout self-check failures in the Mac log"; rc=0; fi
echo "$n screenshots in $OUT"
exit $rc
