#!/bin/zsh
# File: Tools/DeviceTests/config.example.sh
# Description: Template for the device-test settings. Copy it to config.local.sh (git-ignored: device
#              IDs and the bundle ID stay on this Mac) and fill in your own values. Find device IDs with
#              `xcrun devicectl list devices`.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11

# The iPhone used as the camera phone (on the scope or a stand), wired to this Mac.
CAMERA_ID="00000000-0000000000000000"
# The remote: an iPad or a second iPhone, wired to this Mac.
REMOTE_ID="00000000-0000000000000000"
# The app's bundle ID (as in Config/Local.xcconfig).
BUNDLE_ID="com.example.digiscope"
# The build under test (Release, device). run-all.sh builds it here if it is missing.
DERIVED_DATA="/tmp/digiscope-devicetests"
# Optional: the app to put back on both devices at the end (the current TestFlight candidate).
# Leave empty to leave the build under test installed.
HANDBACK_APP=""
# Where results, logs and pulled preferences go (a new folder per run is made inside).
RESULTS_DIR="/tmp/digiscope-devicetests-results"
