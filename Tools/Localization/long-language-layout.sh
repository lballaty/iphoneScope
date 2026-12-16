#!/bin/zsh
# File: Tools/Localization/long-language-layout.sh
# Description: Long-language layout run (Build 7 step 1): every screen in a made-up test language whose texts are
#              about 40% longer than English (German runs ~30-35% longer) with accented letters (catalog.py pseudo:
#              added to the catalog for this build only, put back byte for byte at once; LANGMODE=double uses Xcode's
#              Double-Length Pseudolanguage instead, -NSDoubleLocalizedStrings, twice as long; LANGMODE=de, pt-PT or cs runs
#              a real language from the catalog with its region's number format), on disposable simulators:
#              an iPhone 13 with the screen pinned to 320 x 693 pt (-diagScreenFrame, a Display Zoom iPhone 12) and an
#              M4 iPad Air (the remote). Each scenario launches the app in test mode with the sample camera, waits,
#              and keeps a screenshot. The app's own layout self-checks run as always (text fit of the strip line and
#              the reminder, the photo never moved or resized by status: "layout self-check FAILED" lines); the
#              app log is kept and those lines are listed. A text left in plain English (no accents) is not translatable:
#              the screenshots show it, and check.sh is the gate for it. Each device also gets one English screenshot.
#              Simulators are named "iphonescope <seat> long …" (the seat from $QUEUECTL_AGENT, "iphonescope-<seat>";
#              "manual" without one), one booted at a time, shut down and deleted after
#              (also on failure or Ctrl-C).
#              Usage: Tools/Localization/long-language-layout.sh [iphone|ipad|both]   (default both)
#              Output: $OUT (default a new /tmp/l10n-long.XXXXXX): <device>/<scenario>.png, <device>-log.jsonl,
#              summary.txt.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08)
# Created: 2026-12-15
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-09): LANGMODE=<language> for the real languages
# Last Updated: 2026-12-16 by Claude Opus 5.5 (iphonescope worker-3e75cc, 2026-12-16-worker-3e75cc-02): simulator names follow the running seat
HERE="${0:A:h}"
ROOT="${HERE:h:h}"
WHICH=${1:-both}
RUNTIME=${RUNTIME:-$(xcrun simctl list runtimes | awk '/^iOS/ {id=$NF} END {print id}')}
OUT=${OUT:-$(mktemp -d /tmp/l10n-long.XXXXXX)}
mkdir -p "$OUT" || exit 2
WAIT=${WAIT:-7}
BUNDLE=$(xcodebuild -project "$ROOT/DigiScope.xcodeproj" -scheme DigiScope -showBuildSettings 2>/dev/null | awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" {print $3; exit}')
created=()
cleanup() {
  for id in $created; do
    xcrun simctl shutdown "$id" >/dev/null 2>&1
    xcrun simctl delete "$id" && print "deleted simulator $id"
  done
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

LANGMODE=${LANGMODE:-long}
CAT="$ROOT/DigiScope/Localizable.xcstrings"
if [[ $LANGMODE == long ]]; then
  python3 -I -c 'import shutil,sys; shutil.copyfile(sys.argv[1], sys.argv[2])' "$CAT" "$OUT/Localizable.committed.xcstrings" || exit 2
  putback() { python3 -I -c 'import shutil,sys; shutil.copyfile(sys.argv[1], sys.argv[2])' "$OUT/Localizable.committed.xcstrings" "$CAT"; }
  trap 'putback; cleanup' EXIT
  python3 -I "$HERE/catalog.py" pseudo "$CAT" eo 1.4 || exit 2
  LANGARGS=(-AppleLanguages "(eo)")
elif [[ $LANGMODE == double ]]; then
  LANGARGS=(-NSDoubleLocalizedStrings YES -AppleLanguages "(en)")
else
  # A real language: de -> de_DE, pt-PT -> pt_PT, cs -> cs_CZ.
  case $LANGMODE in
    de) region=de_DE ;; pt-PT) region=pt_PT ;; cs) region=cs_CZ ;; *) region=${LANGMODE//-/_} ;;
  esac
  LANGARGS=(-AppleLanguages "($LANGMODE)" -AppleLocale $region)
fi
print "build for the simulator ($LANGMODE language)"
xcodebuild -project "$ROOT/DigiScope.xcodeproj" -scheme DigiScope -configuration Debug -sdk iphonesimulator \
  -destination "generic/platform=iOS Simulator" -derivedDataPath "$OUT/DerivedData" build > "$OUT/build.log" 2>&1 \
  || { tail -20 "$OUT/build.log"; print "STOP: build failed"; exit 2; }
APP=$(print -l "$OUT"/DerivedData/Build/Products/Debug-iphonesimulator/*.app | head -1)
if [[ $LANGMODE == long ]]; then
  putback; trap cleanup EXIT
  cmp -s "$OUT/Localizable.committed.xcstrings" "$CAT" && print "catalog put back as committed" || { print "STOP: catalog not put back"; exit 2; }
fi

# The long language and test mode, for every launch.
COMMON=($LANGARGS -diagCapture YES -diagUITest YES -cameraScreenDark NO)
# name | arguments (remote with the in-app sample camera unless the name says camera)
SCENARIOS=(
  "remote-focus|-isRemoteMode YES -diagFakeRemote YES -panelTab Focus"
  "remote-expo|-isRemoteMode YES -diagFakeRemote YES -panelTab Expo"
  "remote-colour-wb|-isRemoteMode YES -diagFakeRemote YES -panelTab Colour"
  "remote-colour-picture|-isRemoteMode YES -diagFakeRemote YES -panelTab Colour -colourView Picture"
  "remote-zoom|-isRemoteMode YES -diagFakeRemote YES -panelTab Zoom"
  "remote-shoot|-isRemoteMode YES -diagFakeRemote YES -panelTab Shoot"
  "remote-more-colour|-isRemoteMode YES -diagFakeRemote YES -panelTab Colour -diagShowMoreCard YES"
  "remote-more-shoot|-isRemoteMode YES -diagFakeRemote YES -panelTab Shoot -diagShowMoreCard YES"
  "remote-repeat|-isRemoteMode YES -diagFakeRemote YES -panelTab Shoot -diagShowRepeatPanel YES"
  "remote-setups|-isRemoteMode YES -diagFakeRemote YES -diagOpenSetups YES"
  "remote-save-photos-on|-isRemoteMode YES -diagFakeRemote YES -diagShowPhotoDestination YES -diagFakeTransfer storage"
  "remote-transfer-reminder|-isRemoteMode YES -diagFakeRemote YES -diagFakeTransfer reminder"
  "remote-transfer-storage|-isRemoteMode YES -diagFakeRemote YES -diagFakeTransfer storage"
  "remote-transfer-problem|-isRemoteMode YES -diagFakeRemote YES -diagFakeTransfer problem"
  "remote-photos-prompt|-isRemoteMode YES -diagFakeRemote YES -diagFakeTransfer prompt"
  "remote-no-camera|-isRemoteMode YES"
  "camera-shoot|-isRemoteMode NO -panelTab Shoot"
  "camera-warnings|-isRemoteMode NO -panelTab Focus -diagFakeThermal serious -diagFakeBattery 8 -diagFakeStorageMB 900"
  "review|-diagReviewModule YES"
  "english-remote-shoot|-isRemoteMode YES -diagFakeRemote YES -panelTab Shoot"
)

shoot() {  # device-id device-dir frame-args…
  local id=$1 dir=$2; shift 2
  local frame=("$@")
  mkdir -p "$dir"
  for s in $SCENARIOS; do
    local name=${s%%|*} args=${s#*|}
    [[ $name == camera-* && $dir == *ipad* ]] && continue   # an iPad is a remote only
    local extra=(${(z)args})
    local lang=($COMMON)
    [[ $name == english-* ]] && lang=(-AppleLanguages "(en)" -diagCapture YES -diagUITest YES -cameraScreenDark NO)
    local review=()
    [[ $name == review && ${#frame} -gt 0 ]] && review=(-diagReviewFrame "${frame[2]}")
    xcrun simctl terminate "$id" "$BUNDLE" >/dev/null 2>&1
    xcrun simctl launch "$id" "$BUNDLE" $lang $frame $review $extra >/dev/null 2>&1 || { print "  $name: launch FAILED"; continue; }
    sleep $WAIT
    xcrun simctl io "$id" screenshot "$dir/$name.png" >/dev/null 2>&1 && print "  $name: $dir/$name.png"
  done
  xcrun simctl terminate "$id" "$BUNDLE" >/dev/null 2>&1
}

rc=0
devices=()
[[ $WHICH == iphone || $WHICH == both ]] && devices+=("iPhone 13|iphone-320x693|-diagScreenFrame 320x693")
[[ $WHICH == ipad || $WHICH == both ]] && devices+=("iPad Air 11-inch (M4)|ipad-air-m4|")
for d in $devices; do
  type=${d%%|*}; rest=${d#*|}; dirname=${rest%%|*}; frame=(${(z)${rest#*|}})
  seat=${QUEUECTL_AGENT#iphonescope-}; seat=${seat#worker-}
  name="iphonescope ${seat:-manual} long ${type//[()]/}"
  id=$(xcrun simctl create "$name" "$type" "$RUNTIME") || { rc=1; continue; }
  created+=$id
  print "created simulator $name ($id), runtime $RUNTIME"
  xcrun simctl boot "$id" || { rc=1; continue; }
  xcrun simctl bootstatus "$id" >/dev/null
  xcrun simctl install "$id" "$APP" || { rc=1; continue; }
  xcrun simctl privacy "$id" grant photos "$BUNDLE" >/dev/null 2>&1
  xcrun simctl privacy "$id" grant camera "$BUNDLE" >/dev/null 2>&1
  shoot "$id" "$OUT/$dirname" $frame
  data=$(xcrun simctl get_app_container "$id" "$BUNDLE" data 2>/dev/null)
  log="$data/Documents/Diagnostics/log.jsonl"
  if [[ -f $log ]]; then
    python3 -I -c 'import shutil,sys; shutil.copyfile(sys.argv[1], sys.argv[2])' "$log" "$OUT/$dirname-log.jsonl"
    fails=$(grep -c 'layout self-check FAILED' "$OUT/$dirname-log.jsonl")
    print "$type: $fails layout self-check FAILED line(s); log $OUT/$dirname-log.jsonl" | tee -a "$OUT/summary.txt"
    grep -o '"event":"layout self-check FAILED[^"]*' "$OUT/$dirname-log.jsonl" | sort -u | sed 's/^/  /' | tee -a "$OUT/summary.txt"
    grep -o '"event":"transfer banner shown[^"]*' "$OUT/$dirname-log.jsonl" | sort -u | sed 's/^/  /' >> "$OUT/summary.txt"
    [[ $fails -gt 0 ]] && rc=1
  else
    print "$type: no app log" | tee -a "$OUT/summary.txt"; rc=1
  fi
  xcrun simctl shutdown "$id" >/dev/null 2>&1
done
print "screenshots and logs: $OUT"
exit $rc
