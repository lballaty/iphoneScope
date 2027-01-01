#!/bin/zsh
# File: Tools/DeviceTests/config.example.sh
# Description: Template for the device-test settings. Copy it to config.local.sh (git-ignored: device
#              IDs and the bundle ID stay on this Mac) and fill in your own values. Find device IDs with
#              `xcrun devicectl list devices`.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): OFF_LIMITS_IDS (required) and OPERATOR_PHONE_IDS

# The iPhone used as the camera phone (on the scope or a stand), wired to this Mac.
CAMERA_ID="00000000-0000000000000000"
# The remote: an iPad or a second iPhone, wired to this Mac.
REMOTE_ID="00000000-0000000000000000"
# Devices a test run must never use, space-separated (e.g. a device the operator keeps out of testing). Required: a
# config without this line stops every run before any device is claimed (an old or copied config fails closed); write
# OFF_LIMITS_IDS="" when there are none. A run whose CAMERA_ID, REMOTE_ID or any JUSTSCOPE_TEST_*_ID is listed here stops
# (exit 2) and names the device's model.
OFF_LIMITS_IDS="11111111-1111111111111111"
# The operator's own phones, space-separated: refused like the above unless the run itself sets
# JUSTSCOPE_ALLOW_OPERATOR_PHONE=1 in its environment (setting it in this file has no effect).
OPERATOR_PHONE_IDS="22222222-2222222222222222"
# The app's bundle ID (as in Config/Local.xcconfig).
BUNDLE_ID="com.example.digiscope"
# The build under test (Release, device). run-all.sh builds it here if it is missing.
DERIVED_DATA="/tmp/digiscope-devicetests"
# Optional: the app to put back on both devices at the end (the current TestFlight candidate).
# Leave empty to leave the build under test installed.
HANDBACK_APP=""
# Where results, logs and pulled preferences go (a new folder per run is made inside).
RESULTS_DIR="/tmp/digiscope-devicetests-results"
