//
// File: Tools/MountingMode/MountingModeCheck/main.swift
// Description: Mounting mode on the Mac (Design/Mounting-Mode.md; DigiScope/MountingMode.swift): the on/off state machine,
//              the save/restore comparison, which commands run while mounting, the shutter-command source names, and a
//              scan of the app's source that FAILS when a capture path does not consult mounting mode:
//                - every named capture entry (shutter, video, Repeat, motion trigger, capture, camera photo, dark frames,
//                  long stack, Lucky) checks mounting first;
//                - every function that starts a capture (CaptureDiagnostics.beginCapture, photoOutput.capturePhoto,
//                  lucky.start) checks it too, unless listed below with its reason, so a new capture path is caught;
//                - every RemoteCommand case is listed as allowed or refused while mounting;
//                - the side buttons go through CameraModel.sideButtonEvent, which blocks them while mounting and names
//                  them as the source; handle() refuses before its switch; shutter commands log their source; no settings
//                  are saved while mounting; Siri/Shortcuts photo, video and Repeat requests are refused.
//              Build: xcrun swiftc -o /tmp/MountingModeCheck Tools/MountingMode/MountingModeCheck/main.swift \
//                     DigiScope/MountingMode.swift
//              Run:   /tmp/MountingModeCheck DigiScope      (run by Tools/run-mac-checks.sh). Exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
// Created: 2026-12-26
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): remoteViewCommands are allowed ones and change nothing on the camera
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): setScopeMode refused while mounting (E23)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J6): the side-button scan follows sideButtonCaptureEvent / volumeUpCaptureEvent (volume-up hold to lock)
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: State machine

var m = MountingMachine()
let user = MountingSettings(zoom: 2.4, lockedLens: 0.412, manualDuration: 1.0 / 250, manualISO: 200, exposureLocked: false, bias: 0.7)
check("off at start", !m.isOn && m.saved == nil)
check("off while off changes nothing", m.turnOff() == .notOn && !m.isOn)
let t0 = Date(timeIntervalSince1970: 1_000)
check("on: entered", m.turnOn(by: "camera phone", saved: user, at: t0) == .entered)
check("on: who asked and what was saved kept", m.isOn && m.askedBy == "camera phone" && m.saved == user)
check("a second on changes nothing and names the first", m.turnOn(by: "remote", saved: .mounted) == .alreadyOn(by: "camera phone"))
check("a second on keeps the first saved settings", m.saved == user, "\(String(describing: m.saved))")
m.save(.mounted)
check("a later save does not replace saved settings", m.saved == user)
check("off: the saved settings to restore, and how long it was on",
      m.turnOff(at: t0.addingTimeInterval(42)) == .left(restore: user, after: 42))
check("off: back to the start", m == MountingMachine())
// On before the camera ran: settings arrive later.
_ = m.turnOn(by: "launch", saved: nil)
check("on without settings (camera not running)", m.isOn && m.saved == nil)
m.save(user)
check("settings saved once the camera runs", m.saved == user)
if case .left(let r, _) = m.turnOff() { check("off restores those settings", r == user) } else { check("off restores those settings", false) }
var bare = MountingMachine()
_ = bare.turnOn(by: "remote", saved: nil)
if case .left(let r, _) = bare.turnOff() { check("off with nothing saved restores nothing", r == nil) }
else { check("off with nothing saved restores nothing", false, "not left") }

// E23 Scope / No scope: mounting is the same in both modes and never switches mode, so a switch waits until Done.
check("setScopeMode is refused while mounting", MountingRules.refusedCommands.contains("setScopeMode")
      && !MountingRules.allows(kind: "setScopeMode") && !MountingRules.isCapture(kind: "setScopeMode"))

// MARK: Settings and the restore check

check("mounted: zoom 1×, lens at the infinity end (1.0), auto exposure, EV 0",
      MountingSettings.mounted.zoom == 1 && MountingSettings.mounted.lockedLens == 1 && MountingSettings.mounted.manualDuration == nil
      && !MountingSettings.mounted.exposureLocked && MountingSettings.mounted.bias == 0)
check("restore check: identical settings pass", MountingSettings.differences(saved: user, now: user).isEmpty)
var lens = user; lens.lockedLens = 0.412 + 1 / 255
check("restore check: lens one stop (1/255) off passes (the lens moves in steps)", MountingSettings.differences(saved: user, now: lens).isEmpty)
lens.lockedLens = 0.43
check("restore check: lens 0.43 vs 0.412 fails", !MountingSettings.differences(saved: user, now: lens).isEmpty)
var zoomed = user; zoomed.zoom = 1
check("restore check: zoom left at 1× fails", MountingSettings.differences(saved: user, now: zoomed).first?.hasPrefix("zoom") == true)
var autoFocus = user; autoFocus.lockedLens = nil
check("restore check: focus left auto fails", !MountingSettings.differences(saved: user, now: autoFocus).isEmpty)
var autoExposure = user; autoExposure.manualDuration = nil; autoExposure.manualISO = nil
check("restore check: exposure left auto fails", !MountingSettings.differences(saved: user, now: autoExposure).isEmpty)
var iso = user; iso.manualISO = 400
check("restore check: ISO 400 vs 200 fails", MountingSettings.differences(saved: user, now: iso).contains { $0.hasPrefix("ISO") })
var ev = user; ev.bias = 0
check("restore check: EV 0 vs +0.7 fails", MountingSettings.differences(saved: user, now: ev).contains { $0.hasPrefix("EV") })
let autoUser = MountingSettings(zoom: 1.5, lockedLens: nil, manualDuration: nil, manualISO: nil, exposureLocked: true, bias: 0)
var unlocked = autoUser; unlocked.exposureLocked = false
check("restore check: exposure lock lost fails", !MountingSettings.differences(saved: autoUser, now: unlocked).isEmpty)
check("restore check: the mounted settings differ from a user's", !MountingSettings.differences(saved: user, now: .mounted).isEmpty)
let pass = MountingLog.restoreCheck(saved: user, now: user), fail = MountingLog.restoreCheck(saved: user, now: .mounted)
check("restore line: PASS with code", pass.ok && pass.line.contains("restore SELF-CHECK PASS") && pass.line.contains("[MOUNTING_RESTORE_CHECK]"))
check("restore line: FAIL names what differs", !fail.ok && fail.line.contains("restore SELF-CHECK FAIL") && fail.line.contains("zoom"))
check("summary names zoom, focus, exposure and EV", user.summary == "zoom 2.40×, focus locked at lens 0.412, exposure manual 1/250 s ISO 200, EV +0.7", user.summary)

// MARK: Log lines

check("on line: code and who", MountingLog.on(by: "remote").contains("[MOUNTING_ON]") && MountingLog.on(by: "remote").contains("asked by remote"))
check("off line: code, who and time", MountingLog.off(by: "camera phone (Done held 1.5 s)", after: 75).contains("[MOUNTING_OFF]")
      && MountingLog.off(by: "camera phone (Done held 1.5 s)", after: 75).contains("after 75 s"))
let blockedLine = MountingLog.blocked(.capture("Stack", "Timer"), source: .remote)
check("blocked line: code, path and source", blockedLine.contains("[MOUNTING_CAPTURE_BLOCKED]") && blockedLine.contains("path=capture Stack (Timer)")
      && blockedLine.contains("source=remote"), blockedLine)
check("saved and restored lines carry codes", MountingLog.saved(user).contains("[MOUNTING_SAVED]") && MountingLog.restoring(user).contains("[MOUNTING_RESTORED]"))
check("side-button event line carries its code and phase", MountingLog.sideButtonEvent(phase: "ended", outcome: "x").contains("[SIDE_BUTTON_EVENT]")
      && MountingLog.sideButtonEvent(phase: "ended", outcome: "x").contains("ended"))

// MARK: Who pressed the shutter

let labels = CaptureSource.allCases.map(\.rawValue)
check("every source has its own name", Set(labels).count == labels.count, "\(labels)")
let sources: [(String, CaptureSource)] = [
    ("camera phone", .onScreenShutter), ("camera phone side button", .sideButton), ("remote", .remote), ("iPad Air", .remote),
    ("Siri/Shortcuts", .intent), ("Siri/Shortcuts on the remote", .intent), ("Claude (Mac connector)", .connector),
    ("dark test", .test),
]
for (from, want) in sources {
    check("source of “\(from)” is \(want.rawValue)", CaptureSource.of(commandSource: from) == want, "\(CaptureSource.of(commandSource: from))")
    let line = MountingLog.shutterCommand("shutter(delay: 0)", commandSource: from)
    check("shutter command line from “\(from)” names its source", line.contains("source=\(want.rawValue)") && line.contains("(asked by \(from))"), line)
}
check("on-screen and side button count as this phone", CaptureSource.isThisPhone("camera phone") && CaptureSource.isThisPhone(CaptureSource.sideButtonCommandSource)
      && !CaptureSource.isThisPhone("remote"))
check("side button and on-screen shutter are told apart", CaptureSource.of(commandSource: CaptureSource.sideButtonCommandSource) != CaptureSource.of(commandSource: CaptureSource.screenCommandSource))

// MARK: Commands while mounting

check("kind of a logged command", MountingRules.kind(ofLogText: "shutter(delay: 0)") == "shutter" && MountingRules.kind(ofLogText: "unlock") == "unlock"
      && MountingRules.kind(ofLogText: "setups(load “A”)") == "setups")
check("allowed and refused lists do not overlap", MountingRules.allowedCommands.isDisjoint(with: MountingRules.refusedCommands))
check("every capture command is refused", MountingRules.captureCommands.isSubset(of: MountingRules.refusedCommands))
// The touch test accepts these from the remote (check-mounting-logs.py): each must be one the camera carries out, and
// none may change the camera (build 10 regression run 3, setPreviewLoupeArea).
check("remote live-picture commands are allowed ones", MountingRules.remoteViewCommands.isSubset(of: MountingRules.allowedCommands),
      "\(MountingRules.remoteViewCommands.subtracting(MountingRules.allowedCommands))")
for kind in ["setZoom", "setLensPosition", "focusAt", "setExposureBias", "setManualExposure", "shutter", "setCaptureMode", "setMounting"] {
    check("not a remote live-picture command: \(kind)", !MountingRules.remoteViewCommands.contains(kind))
}
for kind in ["shutter", "record", "repeatRun", "darkFrames", "setZoom", "setLensPosition", "focusAt", "setManualExposure", "setArmed", "setups"] {
    check("refused while mounting: \(kind)", !MountingRules.allows(kind: kind))
}
check("setMounting itself is allowed (Done on the remote)", MountingRules.allows(kind: "setMounting"))
check("an unknown command is refused", !MountingRules.allows(kind: "someNewCommand"))

// MARK: Source scan

let args = CommandLine.arguments
guard args.count > 1 else { print("FAIL usage: MountingModeCheck <DigiScope folder>"); exit(1) }
let appDir = URL(fileURLWithPath: args[1])
// Optional "<file>=<path>" arguments read that app file from elsewhere: proves the scan fails on a file with a guard
// removed, without copying the app (e.g. CameraModel.swift=/tmp/CameraModel-without-guard.swift).
var overrides: [String: String] = [:]
for a in args.dropFirst(2) {
    let p = a.split(separator: "=", maxSplits: 1).map(String.init)
    if p.count == 2 { overrides[p[0]] = p[1]; print("NOTE \(p[0]) read from \(p[1])") }
}
func read(_ relative: String, _ url: URL) -> String {
    let file = overrides[relative].map { URL(fileURLWithPath: $0) } ?? url
    return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
}
func source(_ name: String) -> String { read(name, appDir.appendingPathComponent(name)) }
var allFiles: [(String, String)] = []
if let walker = FileManager.default.enumerator(at: appDir, includingPropertiesForKeys: nil) {
    for case let url as URL in walker where url.pathExtension == "swift" {
        let relative = url.path.replacingOccurrences(of: appDir.path + "/", with: "")
        allFiles.append((relative, read(relative, url)))
    }
}
check("app sources found", allFiles.count > 50, "\(allFiles.count) files in \(appDir.path)")

/// The functions declared in a file: (name with its first parameter label, body).
func functions(in text: String) -> [(signature: String, body: String)] {
    var out: [(String, String)] = []
    let chars = Array(text)
    var searchFrom = text.startIndex
    while let r = text.range(of: "func ", range: searchFrom..<text.endIndex) {
        searchFrom = r.upperBound
        let start = text.distance(from: text.startIndex, to: r.upperBound)
        var i = start
        var sig = ""
        while i < chars.count, chars[i] != "{", chars[i] != "\n" || sig.hasSuffix(",") || sig.contains("(") && !sig.contains(")") {
            sig.append(chars[i]); i += 1
        }
        guard i < chars.count, chars[i] == "{" else { continue }
        var depth = 0, j = i
        repeat {
            if chars[j] == "{" { depth += 1 } else if chars[j] == "}" { depth -= 1 }
            j += 1
        } while depth > 0 && j < chars.count
        out.append((sig.trimmingCharacters(in: .whitespaces), String(chars[(i + 1)..<max(i + 1, j - 1)])))
    }
    return out
}

let consults = ["mountingBlocks(", "mountingRefusesPhoto(", "mounting.isOn", "refuseWhileMounting("]
func consultsEarly(_ body: String, lines: Int = 8) -> Bool {
    let head = body.split(separator: "\n", omittingEmptySubsequences: false).prefix(lines).joined(separator: "\n")
    return consults.contains { head.contains($0) }
}

// Named entries: each must check mounting mode in the first lines of its body.
let entries: [(file: String, prefix: String)] = [
    ("CameraModel.swift", "shutter(delay: Int)"), ("CameraModel.swift", "startRecording("), ("CameraModel.swift", "startRepeat("),
    ("CameraModel.swift", "motionTriggered("), ("CameraModel.swift", "runCapture("), ("CameraModel.swift", "takePhoto(raw:"),
    ("DarkFrameCapture.swift", "takeDarkFrames("), ("LongStackCapture.swift", "runLongStack("), ("LuckyCapture.swift", "runLucky("),
]
for e in entries {
    let f = functions(in: source(e.file)).first { $0.signature.hasPrefix(e.prefix) }
    check("capture entry \(e.file) \(e.prefix) checks mounting mode first", f.map { consultsEarly($0.body) } ?? false,
          f == nil ? "function not found" : "no mountingBlocks/mountingRefusesPhoto in its first 8 lines")
}

// Any function that starts a capture: must check, or be listed here with why it need not.
let starters = ["CaptureDiagnostics.beginCapture(", "photoOutput.capturePhoto(", "lucky.start("]
let exempt: [String: String] = [
    "CameraModel.swift finishRepeat": "makes the Repeat run's timelapse video from photos already taken; takes no picture",
    "Review/JustTakenCheck.swift seedIfRequested": "diagnostics launch only (-diagJustTakenSeed): saves a test image, no camera",
]
var startersFound = 0
for (file, text) in allFiles where file != "MountingMode.swift" {
    for f in functions(in: text) where starters.contains(where: { f.body.contains($0) }) {
        startersFound += 1
        let name = String(f.signature.prefix { $0 != "(" && $0 != "<" })
        if let why = exempt["\(file) \(name)"] {
            print("PASS capture starter \(file) \(name) exempt: \(why)")
            continue
        }
        check("capture starter \(file) \(name) checks mounting mode", consults.contains { f.body.contains($0) },
              "starts a capture without mountingBlocks (add the check, or list it in `exempt` with a reason)")
    }
}
check("capture starters found by the scan (the scan works)", startersFound >= 4, "\(startersFound)")
for key in exempt.keys {
    let parts = key.split(separator: " ", maxSplits: 1).map(String.init)
    let present = functions(in: source(parts[0])).contains { $0.signature.hasPrefix(parts[1] + "(") }
    check("exempt function still exists: \(key)", present, "remove it from `exempt`")
}

// Every RemoteCommand case is listed as allowed or refused.
let link = source("RemoteLink.swift")
if let start = link.range(of: "enum RemoteCommand: Codable, Equatable {"),
   let end = link.range(of: "\n}\n", range: start.upperBound..<link.endIndex) {
    let block = link[start.upperBound..<end.lowerBound]
    let cases = block.split(separator: "\n").compactMap { line -> String? in
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("case ") else { return nil }
        return String(t.dropFirst(5).prefix { $0.isLetter || $0.isNumber })
    }
    check("RemoteCommand cases found (the scan works)", cases.count > 40, "\(cases.count)")
    for c in cases {
        check("command \(c) listed for mounting mode", MountingRules.allowedCommands.contains(c) || MountingRules.refusedCommands.contains(c),
              "add it to MountingRules.allowedCommands or refusedCommands (DigiScope/MountingMode.swift)")
    }
    for c in MountingRules.allowedCommands.union(MountingRules.refusedCommands) {
        check("listed command \(c) exists", cases.contains(c), "no such RemoteCommand case")
    }
} else { check("RemoteCommand found in RemoteLink.swift", false) }

// The other paths and rules.
let model = source("CameraModel.swift"), screen = source("CameraScreen.swift"), capture = source("MountingCapture.swift")
let handle = functions(in: model).first { $0.signature.hasPrefix("handle(_ command: RemoteCommand") }?.body ?? ""
check("handle() refuses while mounting before carrying out a command",
      handle.range(of: "refusedWhileMounting(command)").map { r in handle.range(of: "switch command").map { r.lowerBound < $0.lowerBound } ?? false } ?? false)
let logCommand = functions(in: model).first { $0.signature.hasPrefix("logCommand(") }?.body ?? ""
check("shutter commands log their source (logCommand uses MountingLog.shutterCommand)", logCommand.contains("MountingLog.shutterCommand("))
let runCapture = functions(in: model).first { $0.signature.hasPrefix("runCapture(") }?.body ?? ""
check("every capture start names what fired it (runCapture's capture start line)", runCapture.contains("fired by \\(trigger.kind.rawValue)"))
let save = functions(in: model).first { $0.signature.hasPrefix("saveSettingsIfChanged(") }?.body ?? ""
check("no settings saved while mounting", save.contains("mounting.isOn"))
if let r = screen.range(of: ".onCameraCaptureEvent(") {
    let after = String(screen[r.lowerBound...].prefix(900))
    // J6: the handler calls sideButtonCaptureEvent (volume down, Camera Control) and volumeUpCaptureEvent (volume up),
    // and both end in camera.sideButtonEvent; volume up waits for a hold only outside mounting mode.
    let screenFunctions = functions(in: screen)
    let generic = screenFunctions.first { $0.signature.hasPrefix("sideButtonCaptureEvent(") }?.body ?? ""
    let volumeUp = screenFunctions.first { $0.signature.hasPrefix("volumeUpCaptureEvent(") }?.body ?? ""
    let direct = after.contains("camera.sideButtonEvent(")
    let viaFunctions = after.contains("sideButtonCaptureEvent(event)") && generic.contains("camera.sideButtonEvent(")
        && (!after.contains("volumeUpCaptureEvent(") || (volumeUp.contains("sideButtonCaptureEvent(event)")
                                                         && volumeUp.contains("mounting: camera.mounting.isOn")))
    check("side buttons go through CameraModel.sideButtonEvent", direct || viaFunctions)
    check("side buttons follow “Side buttons take a photo”", after.contains("isEnabled: sideButtons"))
} else { check("side-button handler found in CameraScreen.swift", false) }
let side = functions(in: capture).first { $0.signature.hasPrefix("sideButtonEvent(") }?.body ?? ""
check("side buttons: blocked while mounting, sent with the side-button source", side.contains("mounting.isOn")
      && side.components(separatedBy: "CaptureSource.sideButtonCommandSource").count - 1 >= 2)
check("mounting mode shows only MountingScreen on the camera phone", screen.contains("if camera.mounting.isOn") && screen.contains("MountingScreen("))
let assistant = source("AssistantControl.swift")
for request in ["take photo", "start video", "start Repeat"] {
    check("Siri/Shortcuts “\(request)” refused while mounting", assistant.contains("refuseWhileMounting(s, \"\(request)\")"))
}
let mountingScreen = source("MountingScreen.swift")
check("mounting screen: the picture takes no touches", mountingScreen.contains(".allowsHitTesting(false)"))
check("mounting screen: Done needs a 1.5 s hold", mountingScreen.contains("static let seconds = 1.5") && mountingScreen.contains("onLongPressGesture(minimumDuration: Self.seconds"))

// Build 10 regression (2026-12-26): every switch to and from the mounting screen froze the camera phone 8.4–9.2 s,
// because each screen connected its own preview layer to the running session. One shared layer now; the switch is timed.
let fast = MountingLog.screenSwitch("to the mounting screen", lateSeconds: 0.05)
let frozen = MountingLog.screenSwitch("back to the camera screen", lateSeconds: 9.1)
check("screen switch: a quick switch is a PASS line with its code", fast.ok && fast.line.contains("SELF-CHECK PASS [MOUNTING_SWITCH_TIME]"), fast.line)
check("screen switch: a 9 s freeze is a FAIL line", !frozen.ok && frozen.line.contains("SELF-CHECK FAIL [MOUNTING_SWITCH_TIME]") && frozen.line.contains("9.10 s"), frozen.line)
check("screen switch: 1 s is the limit", MountingLog.screenSwitch("x", lateSeconds: 1.0).ok && !MountingLog.screenSwitch("x", lateSeconds: 1.01).ok)
check("first asker kept across launches (not wrapped again)", MountingLog.firstAsker(saved: "remote", source: "launch (on when the app closed; first asked by remote)") == "remote")
check("first asker: a fresh on records who asked", MountingLog.firstAsker(saved: nil, source: "camera phone") == "camera phone"
      && MountingLog.firstAsker(saved: "", source: "remote") == "remote")
check("enterMounting keeps the first asker (MountingLog.firstAsker) and times the switch",
      capture.contains("MountingLog.firstAsker(saved:") && capture.components(separatedBy: "timeScreenSwitch(\"").count - 1 == 2)
let preview = source("CameraPreview.swift")
let layerConnects = allFiles.filter { $0.1.contains("previewLayer.session =") }.map(\.0)
check("one preview layer for the app: only SharedPreview connects a layer to the session", layerConnects == ["CameraPreview.swift"]
      && preview.components(separatedBy: "previewLayer.session =").count - 1 == 1, "\(layerConnects)")
check("CameraPreview takes the shared layer (SharedPreview.view(for:))", preview.contains("PreviewHost(preview: SharedPreview.view(for: session))"))
check("connecting the layer is timed and a slow one logged as an error", preview.contains("PreviewLayerLog.connected(ms:") && preview.contains("[PREVIEW_LAYER_SLOW]"))

print(failures == 0 ? "MountingModeCheck: all checks passed" : "MountingModeCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
