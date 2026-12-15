#!/usr/bin/env python3
# File: Tools/MacConnector/check-wire-contract.py
# Description: Compares the Mac connector's Codable mirrors (Tools/MacConnector/WireMirror.swift) with the app's own
#              declarations, so that a rename or a changed type in the app fails here instead of silently breaking
#              the connector's JSON: every mirrored RemoteCommand and SetupAction case (name, labels, types), every
#              mirrored field of RemoteState, SetupsState, ConfigurationInfo, Framing and DeviceWarning (name and
#              type), the raw values of CaptureMode, WhiteBalanceMode, MotionSensitivity and WarningLevel, the
#              Packet fields and message kinds, the camera numbers (CameraModel), and the preflight rule
#              (DeviceWarnings.swift). Reads the sources only.
#              Usage: check-wire-contract.py <DigiScope dir> <WireMirror.swift>   (exit 0 = PASS)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-12
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 Assist integration): enums decoded
#               from the camera's state must mirror EVERY app case (a missing Lucky made the state unreadable);
#               BurstSettings / FastShootingState compared; burst numbers come from the state, not constants;
#               the Build 5 shutter preflight rule
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): LuckyImaging.Target
#               mirrored in full; every CaptureMode settable by Siri (ShootingMode) and the connector (ConnectorTools.modes);
#               (-04) every Lucky target settable (LuckyTargetChoice, ConnectorTools.luckyTargets); setLuckyTarget mirrored
import re
import sys
from pathlib import Path


def block(text, kind, name):
    """Body of `kind name` (struct/enum), by brace depth; None when absent."""
    m = re.search(rf"^\s*(?:private |fileprivate )?{kind} {name}\b[^{{]*{{", text, re.M)
    if not m:
        return None
    depth, i = 1, m.end()
    while depth and i < len(text):
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        i += 1
    return text[m.end():i - 1]


def top_level(body):
    """Lines of a body at its own depth (nested types and computed bodies left out)."""
    out, depth = [], 0
    for line in body.splitlines():
        if depth == 0:
            out.append(line)
        depth += line.count("{") - line.count("}")
    return out


def cases(body):
    found = {}
    for line in top_level(body):
        m = re.match(r"\s*case (\w+)(\(.*\))?\s*(?:=\s*(\"[^\"]*\"|\d+))?\s*$", line.split("//")[0].rstrip())
        if m:
            found[m.group(1)] = ((m.group(2) or "").replace(" ", ""), m.group(3))
    return found


def fields(body):
    found = {}
    for line in top_level(body):
        m = re.match(r"\s*(?:private\(set\) )?(?:var|let) (\w+): ([^={]+?)\s*(?:=.*)?$", line.split("//")[0].rstrip())
        if m and "{" not in line:
            found[m.group(1)] = m.group(2).replace(" ", "")
    return found


def main():
    app, mirror_path = Path(sys.argv[1]), Path(sys.argv[2])
    src = {n: (app / n).read_text() for n in ["RemoteLink.swift", "Setups.swift", "DeviceWarnings.swift",
                                              "SceneMotionDetector.swift", "CameraModel.swift", "FastShooting.swift",
                                              "LuckyImaging.swift", "AssistantIntents.swift"]}
    allsrc = "\n".join(src.values())
    mirror = mirror_path.read_text()
    problems, checked = [], 0

    def compare_cases(kind_name, app_text, raw=False, complete=False):
        """complete: the connector DECODES this type from the camera, so a case only the app has would make the
        whole message unreadable (Build 5: CaptureMode.lucky). Send-only enums may mirror a subset."""
        nonlocal checked
        a, m = cases(block(app_text, "enum", kind_name) or ""), cases(block(mirror, "enum", kind_name) or "")
        if not m:
            problems.append(f"{kind_name}: not found in the mirror")
        if complete:
            for name in a:
                if name not in m:
                    checked += 1
                    problems.append(f"{kind_name}.{name}: in the app but not in the mirror (the camera's state would not decode)")
        for name, (sig, value) in m.items():
            checked += 1
            if name not in a:
                problems.append(f"{kind_name}.{name}: no such case in the app")
            elif a[name][0] != sig:
                problems.append(f"{kind_name}.{name}: app {a[name][0] or '()'} vs mirror {sig or '()'}")
            elif raw and a[name][1] != value:
                problems.append(f"{kind_name}.{name}: raw value app {a[name][1]} vs mirror {value}")

    compare_cases("RemoteCommand", src["RemoteLink.swift"])
    compare_cases("SetupAction", src["Setups.swift"])
    compare_cases("CaptureMode", src["RemoteLink.swift"], raw=True, complete=True)
    compare_cases("WhiteBalanceMode", src["RemoteLink.swift"], raw=True, complete=True)
    compare_cases("MotionSensitivity", src["SceneMotionDetector.swift"], raw=True, complete=True)
    compare_cases("WarningLevel", src["DeviceWarnings.swift"], raw=True, complete=True)
    compare_cases("Target", src["LuckyImaging.swift"], raw=True, complete=True)

    # Every capture mode can be set by Siri/Shortcuts (AssistantIntents ShootingMode) and by the connector's
    # set_mode (ConnectorTools.modes) (Build 5: Lucky was missing from both).
    capture = {name: value.strip('"') for name, (_, value) in
               cases(block(src["RemoteLink.swift"], "enum", "CaptureMode") or "").items()}
    m = re.search(r"enum ShootingMode: String, AppEnum \{\s*case ([\w, ]+)", src["AssistantIntents.swift"])
    shooting = {c.strip() for c in m.group(1).split(",")} if m else set()
    tools_path = mirror_path.parent / "ConnectorTools.swift"
    tools = tools_path.read_text() if tools_path.exists() else ""
    m = re.search(r"static let modes: \[String: CaptureMode\] = \[([^\]]*)\]", tools)
    connector = dict(re.findall(r'"(\w+)": \.(\w+)', m.group(1))) if m else {}
    for name in capture:
        checked += 2
        if name not in shooting:
            problems.append(f"CaptureMode.{name}: Siri/Shortcuts (ShootingMode) cannot set it")
        if connector.get(name) != name:
            problems.append(f"CaptureMode.{name}: the connector's set_mode cannot set it (ConnectorTools.modes)")

    # Likewise every Lucky target (worker-d03fd7-04): LuckyTargetChoice and ConnectorTools.luckyTargets.
    targets = cases(block(src["LuckyImaging.swift"], "enum", "Target") or "")
    m = re.search(r"enum LuckyTargetChoice: String, AppEnum \{\s*case ([\w, ]+)", src["AssistantIntents.swift"])
    choice = {c.strip() for c in m.group(1).split(",")} if m else set()
    m = re.search(r"static let luckyTargets: \[String: LuckyImaging\.Target\] = \[([^\]]*)\]", tools)
    connector_targets = dict(re.findall(r'"(\w+)": \.(\w+)', m.group(1))) if m else {}
    if not targets:
        problems.append("LuckyImaging.Target: not found in the app")
    for name in targets:
        checked += 2
        if name not in choice:
            problems.append(f"LuckyImaging.Target.{name}: Siri/Shortcuts (LuckyTargetChoice) cannot set it")
        if connector_targets.get(name) != name:
            problems.append(f"LuckyImaging.Target.{name}: the connector's set_lucky_target cannot set it (ConnectorTools.luckyTargets)")

    def compare_fields(type_name, app_body, mirror_body):
        nonlocal checked
        a, m = fields(app_body or ""), fields(mirror_body or "")
        if not m:
            problems.append(f"{type_name}: no fields found in the mirror")
        for name, typ in m.items():
            checked += 1
            if name not in a:
                problems.append(f"{type_name}.{name}: no such field in the app")
            elif a[name] != typ:
                problems.append(f"{type_name}.{name}: app type {a[name]} vs mirror {typ}")

    compare_fields("RemoteState", block(src["RemoteLink.swift"], "struct", "RemoteState"), block(mirror, "struct", "RemoteState"))
    compare_fields("Packet", block(src["RemoteLink.swift"], "struct", "Packet"), block(mirror, "struct", "Packet"))
    compare_fields("SetupsState", block(src["Setups.swift"], "struct", "SetupsState"), block(mirror, "struct", "SetupsState"))
    compare_fields("ConfigurationInfo", block(src["Setups.swift"], "struct", "ConfigurationInfo"), block(mirror, "struct", "ConfigurationInfo"))
    compare_fields("Framing", block(src["Setups.swift"], "struct", "Framing"), block(mirror, "struct", "Framing"))
    compare_fields("DeviceWarning", block(src["DeviceWarnings.swift"], "struct", "DeviceWarning"), block(mirror, "struct", "DeviceWarning"))
    compare_fields("BurstSettings", block(src["FastShooting.swift"], "struct", "BurstSettings"), block(mirror, "struct", "BurstSettings"))
    compare_fields("FastShootingState", block(src["FastShooting.swift"], "struct", "FastShootingState"),
                   block(mirror, "struct", "FastShootingState"))

    # Message kinds (RemoteLink.Kind) and the camera's numbers.
    kinds = cases(block(src["RemoteLink.swift"], "enum", "Kind") or "")
    for name, value in [("packet", "1"), ("jpegFrame", "2"), ("review", "3"), ("diagnosticsRequest", "4"),
                        ("diagnosticsFile", "5"), ("shotRequest", "7"), ("shotReply", "8")]:
        checked += 1
        if kinds.get(name, ("", None))[1] != value:
            problems.append(f"message kind {name}: app {kinds.get(name)} vs mirror {value}")
    for name in ["steadyDelay", "stackCount", "maxPendingSaves"]:
        checked += 1
        a = re.search(rf"static let {name} = (-?\d+)", src["CameraModel.swift"])
        m = re.search(rf"static let {name} = (-?\d+)", mirror)
        if not a or not m or a.group(1) != m.group(1):
            problems.append(f"CameraModel.{name}: app {a and a.group(1)} vs mirror {m and m.group(1)}")

    # The preflight rule: kinds, questions and the commands that start a long capture.
    for pattern in [r'static let preflightKinds: Set<String> = \[[^\]]*\]',
                    r'"Phone too hot – start anyway\?"', r'"Battery very low – start anyway\?"',
                    r'"Almost no storage left – start anyway\?"',
                    r'case \.record\(let start, _\), \.repeatRun\(let start, _\): starts = start',
                    r'case \.shutter: starts = \(captureMode == \.stack && isLongStacking != true\) \|\| captureMode == \.lucky',
                    r'static let keepAll = 0', r'static let standard = BurstSettings\(shots: 10, keep: 3\)',
                    r'var keepsAll: Bool \{ keep == Self\.keepAll \|\| keep >= shots \}',
                    r'var isBusy: Bool \{ countdown != nil \|\| isWaitingForSteady \|\| isCapturing \}']:
        checked += 1
        a, m = re.search(pattern, allsrc), re.search(pattern, mirror)
        if not a or not m or a.group(0) != m.group(0):
            problems.append(f"rule differs or missing: {pattern}")

    if problems:
        print(f"FAIL {len(problems)} of {checked} names and rules differ")
        for p in problems:
            print(f"  - {p}")
        return 1
    print(f"PASS {checked} mirrored names and rules match the app")
    return 0


if __name__ == "__main__":
    sys.exit(main())
