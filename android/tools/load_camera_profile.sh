#!/bin/bash
# File: android/tools/load_camera_profile.sh
# Description: Loads a camera profile into justScope (debug build) on the emulator or a test phone, so the app shows
#              that phone's camera controls and limits (see CameraProfile.kt). Accepts a short profile
#              (android/profiles/*.json) or a full camera-report.json sent by a tester with Send diagnostics.
#              Restarts the app so the profile takes effect. --clear removes the profile again.
#              Usage: load_camera_profile.sh <profile.json>
#                     load_camera_profile.sh --clear
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
# Created: 2026-12-24

set -euo pipefail
ADB="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
PKG=com.searchingfool.justscope

if [ "${1:-}" = "--clear" ]; then
    "$ADB" shell run-as "$PKG" rm -f files/camera-profile.json
    echo "profile removed"
elif [ -f "${1:-}" ]; then
    python3 -c "import json,sys; f=json.load(open(sys.argv[1])).get('format'); sys.exit(0 if f in ('justscope-camera-profile-1','justscope-camera-report-1') else 'not a justScope profile or camera report: format=%s' % f)" "$1"
    "$ADB" push "$1" /data/local/tmp/justscope-camera-profile.json >/dev/null
    "$ADB" shell run-as "$PKG" cp /data/local/tmp/justscope-camera-profile.json files/camera-profile.json
    "$ADB" shell rm /data/local/tmp/justscope-camera-profile.json
    echo "profile loaded: $1"
else
    echo "usage: $0 <profile.json> | --clear" >&2
    exit 2
fi
"$ADB" shell am force-stop "$PKG"
"$ADB" shell am start -n "$PKG/.MainActivity" >/dev/null
