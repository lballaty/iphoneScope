#!/usr/bin/env python3
# File: Tools/DeviceTests/check-intents-metadata.py
# Description: Mac-side check of the Siri/Shortcuts actions as iOS will see them: reads the App Intents
#              metadata Xcode extracted into a built app (DigiScope.app/Metadata.appintents) and checks
#              the safety rules of build 5's assistant phase 1:
#                - every justScope intent opens the app and needs the phone unlocked (a default given
#                  through a protocol extension is NOT extracted: seen 2026-12-11, all intents came
#                  out as "allowed when locked");
#                - the expected intents are all there, and none deletes or sends anything;
#                - at most 10 App Shortcuts, every phrase names the app, every phrase parameter exists.
#              Usage: check-intents-metadata.py <path to DigiScope.app>   (exit 0 = PASS, 1 = FAIL)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-11
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04): SetLuckyTargetIntent expected
import json
import re
import sys
from pathlib import Path

EXPECTED = {
    "TakePhotoIntent", "VideoIntent", "RepeatIntent", "MotionTriggerIntent", "SetModeIntent", "SetZoomIntent",
    "SetFocusIntent", "SetExposureIntent", "SetExposureCompensationIntent", "LoadConfigurationIntent",
    "SelectFramingIntent", "CameraStatusIntent", "SetLuckyTargetIntent",
}
# Words that must never appear in an assistant action's name (operator rule: nothing that deletes or sends data).
FORBIDDEN = re.compile(r"delete|remove|erase|clear|send|share|upload|export|email", re.IGNORECASE)
# LNAuthenticationPolicy: 0 = always allowed, 1 = requires authentication, 2 = requires local device authentication.
NEEDS_UNLOCK = {1, 2}


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__ or "usage: check-intents-metadata.py <DigiScope.app>")
        return 2
    path = Path(sys.argv[1]) / "Metadata.appintents" / "extract.actionsdata"
    if not path.is_file():
        print(f"FAIL no App Intents metadata at {path}")
        return 1
    data = json.loads(path.read_text())
    actions = data.get("actions", {})
    problems = []

    missing = EXPECTED - set(actions)
    if missing:
        problems.append(f"missing intents: {', '.join(sorted(missing))}")
    for name, action in sorted(actions.items()):
        if FORBIDDEN.search(name):
            problems.append(f"{name}: name suggests deleting or sending data")
        if action.get("openAppWhenRun") is not True:
            problems.append(f"{name}: does not open the app (openAppWhenRun {action.get('openAppWhenRun')})")
        if action.get("authenticationPolicy") not in NEEDS_UNLOCK:
            problems.append(f"{name}: runs on a locked phone (authenticationPolicy {action.get('authenticationPolicy')})")

    shortcuts = data.get("autoShortcuts", [])
    if len(shortcuts) > 10:
        problems.append(f"{len(shortcuts)} App Shortcuts (Apple allows 10)")
    phrases = 0
    for sc in shortcuts:
        ident = sc.get("actionIdentifier")
        params = {p.get("name") for p in actions.get(ident, {}).get("parameters", [])}
        for tpl in sc.get("phraseTemplates", []):
            phrases += 1
            key = tpl.get("key", "")
            if "${applicationName}" not in key:
                problems.append(f"{ident}: phrase without the app name: {key!r}")
            for ref in re.findall(r"\$\{(\w+)\}", key):
                if ref != "applicationName" and ref not in params:
                    problems.append(f"{ident}: phrase refers to unknown parameter {ref!r}: {key!r}")

    summary = f"{len(actions)} intents, {len(shortcuts)} App Shortcuts, {phrases} phrases"
    if problems:
        print(f"FAIL {summary}; {len(problems)} problems")
        for p in problems:
            print(f"  - {p}")
        return 1
    print(f"PASS {summary}; all open the app and need the phone unlocked; none deletes or sends")
    return 0


if __name__ == "__main__":
    sys.exit(main())
