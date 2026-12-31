//
// File: Tools/ScopeMode/ScopeModeCheck/main.swift
// Description: Scope / No scope modes on the Mac (plan E23, Design/Scope-Modes.md; DigiScope/ScopeMode.swift): the mode
//              values (unknown ones read as Scope), what each mode shows, when a switch is refused, the commands No scope
//              refuses, the lens lock rule, the camera choice, the lens buttons and user zoom on real lens layouts, the
//              level line's tilt, the one-time migration and its counts, the presets per mode (the shutter hold, the
//              quick choice, All settings… headings), the scenes per mode, the log lines and the self-check; then a scan
//              of the app's source that FAILS when the Zoom tab, the Focus tab, the camera, the remote or the lists stop
//              consulting the mode, and when mounting stops refusing a switch.
//              Scope focus at infinity (2026-12-30, DigiScope/ScopeFocusRule.swift): the decision table (mode x profile x
//              event => focus), the tap and save rules, the indicator, the migration and its counts, the log lines and the
//              self-check; a scan that FAILS when start, switch, resume, restart, load, save, the tap, the presets or the
//              screens stop consulting the rule.
//              Build: xcrun swiftc -o /tmp/ScopeModeCheck Tools/ScopeMode/ScopeModeCheck/main.swift DigiScope/ScopeMode.swift \
//                     DigiScope/QuickSettings.swift DigiScope/ReadyMadeConfigurations.swift DigiScope/MountingMode.swift \
//                     DigiScope/ScopeFocusRule.swift DigiScope/ScopeModeSettings.swift
//              Run:   /tmp/ScopeModeCheck DigiScope      (run by Tools/run-mac-checks.sh). Exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopemode)
// Created: 2026-12-29
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb): the
//               level line in Scope too, and a scan that no screen offers it in No scope only.
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): Scope focus at infinity rule, presets, migration, log lines and source scan
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): each mode its own settings (keys, sources, a simulated switch round trip, the Photo
//               default, the selected configuration), the per-shot quality rule, the log lines, and a source scan that
//               FAILS when a path goes back to one shared set or a No scope Single stops asking for .quality
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fullscreengestures): the source scan also fails a custom exposure set without isExposureModeSupported(.custom)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): the fast-shutter scan covers both ways a Single is asked for (at the press, in runCapture)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): a tap in Scope at infinity shows a message (source scan)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a3417d015d3a76998, regression 2): ... and logs "exposure set there" (source scan)
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: The mode

check("raw values are the shared names", ScopeMode.scope.rawValue == "scope" && ScopeMode.noScope.rawValue == "noScope")
check("settings key", ScopeMode.key == "scopeMode")
check("absent (every existing user) reads as Scope", ScopeMode.from(nil) == .scope)
check("unknown (a newer phone's) reads as Scope", ScopeMode.from("tripod") == .scope && !ScopeMode.isKnown("tripod"))
check("known values", ScopeMode.from("noScope") == .noScope && ScopeMode.isKnown("scope"))
check("other", ScopeMode.scope.other == .noScope && ScopeMode.noScope.other == .scope)
check("record names (photos, session log)", ScopeMode.scope.recordName == "Scope" && ScopeMode.noScope.recordName == "No scope")

// MARK: What each mode shows

let scopeAids = ScopeAids.of(.scope), noAids = ScopeAids.of(.noScope)
check("Scope keeps today's aids", scopeAids.fitToEyepiece && scopeAids.scopeFocusAssistant && scopeAids.eyepieceRing
      && scopeAids.scopeAimCalibration && scopeAids.driftArrowDefault && scopeAids.levelIndicator && !scopeAids.lensButtons
      && scopeAids.shakeScale == 1)
check("No scope hides the scope's aids", !noAids.fitToEyepiece && !noAids.scopeFocusAssistant && !noAids.eyepieceRing
      && !noAids.scopeAimCalibration)
check("No scope: drift arrow off by default (Q3), level on (Q4), lens buttons", !noAids.driftArrowDefault && noAids.levelIndicator
      && noAids.lensButtons)
check("No scope: looser shake limits", noAids.shakeScale > 1, "\(noAids.shakeScale)")
check("drift arrow keys: Scope keeps the existing one", ScopeAids.driftArrowKey(.scope) == "driftArrow"
      && ScopeAids.driftArrowKey(.noScope) == "driftArrow.noScope")
check("level line key", ScopeAids.levelIndicatorKey == "levelIndicator")

// MARK: When a switch is refused

typealias Busy = ScopeModeRules.Busy
check("idle: allowed", ScopeModeRules.refusal(Busy()) == nil)
check("mounting refuses (mounting never switches mode)", ScopeModeRules.refusal(Busy(mounting: true)) == "mounting")
check("mounting named first", ScopeModeRules.refusal(Busy(mounting: true, recording: true)) == "mounting")
check("recording", ScopeModeRules.refusal(Busy(recording: true)) == "recording")
check("Repeat", ScopeModeRules.refusal(Busy(repeating: true)) == "repeating")
check("long stack", ScopeModeRules.refusal(Busy(longStacking: true)) == "long stack")
check("a photo", ScopeModeRules.refusal(Busy(capturing: true)) == "capturing")
check("a timer", ScopeModeRules.refusal(Busy(countingDown: true)) == "timer")
check("photos still being saved (review 2026-12-29)", ScopeModeRules.refusal(Busy(photosInFlight: true)) == "saving")
check("an armed motion trigger", ScopeModeRules.refusal(Busy(armed: true)) == "armed")

// RAW per mode (review 2026-12-29: a round trip through No scope turned RAW off for good).
check("RAW keys per mode", ScopeModeRules.rawKey(.scope) == "scopeMode.raw.scope" && ScopeModeRules.rawKey(.noScope) == "scopeMode.raw.noScope")
check("into No scope without RAW: off, and said", ScopeModeRules.rawAfterSwitch(saved: nil, current: true, available: false) == (false, true))
check("back to Scope: the saved RAW choice returns", ScopeModeRules.rawAfterSwitch(saved: true, current: false, available: true) == (true, false))
check("a saved off stays off", ScopeModeRules.rawAfterSwitch(saved: false, current: true, available: true) == (false, false))
check("nothing saved: the choice in use carries over", ScopeModeRules.rawAfterSwitch(saved: nil, current: true, available: true) == (true, false))
check("RAW off and none: nothing to say", ScopeModeRules.rawAfterSwitch(saved: false, current: false, available: false) == (false, false))

check("No scope refuses Fit to eyepiece", ScopeModeRules.refuses(kind: "fitZoomToEyepiece", startsScopeFocus: false, in: .noScope))
check("No scope refuses starting the scope focus assistant", ScopeModeRules.refuses(kind: "setScopeFocus", startsScopeFocus: true, in: .noScope))
check("No scope still stops a running assistant", !ScopeModeRules.refuses(kind: "setScopeFocus", startsScopeFocus: false, in: .noScope))
check("No scope keeps the rest (zoom, shutter, Lucky)", !["setZoom", "shutter", "setLuckyTarget", "setCaptureMode", "setMounting"]
      .contains { ScopeModeRules.refuses(kind: $0, startsScopeFocus: false, in: .noScope) })
check("Scope refuses nothing", !ScopeModeRules.refuses(kind: "fitZoomToEyepiece", startsScopeFocus: true, in: .scope)
      && !ScopeModeRules.refuses(kind: "setScopeFocus", startsScopeFocus: true, in: .scope))

check("lens locked during a run in No scope", ScopeModeRules.lensLocked(mode: .noScope, running: true))
check("lens switching automatic between photos", !ScopeModeRules.lensLocked(mode: .noScope, running: false))
check("Scope: nothing to lock (one lens)", !ScopeModeRules.lensLocked(mode: .scope, running: true))

// MARK: Camera choice

let all: Set<String> = [ScopeLens.triple, ScopeLens.dualWide, ScopeLens.wideAngle]
check("Scope: the main lens alone, always", ScopeLens.deviceChoice(.scope, available: all) == ScopeLens.wideAngle)
check("No scope: the triple camera on a Pro", ScopeLens.deviceChoice(.noScope, available: all) == ScopeLens.triple)
check("No scope: dual wide on an iPhone 12/13", ScopeLens.deviceChoice(.noScope, available: [ScopeLens.dualWide, ScopeLens.wideAngle]) == ScopeLens.dualWide)
check("No scope: dual (wide + tele)", ScopeLens.deviceChoice(.noScope, available: [ScopeLens.dual, ScopeLens.wideAngle]) == ScopeLens.dual)
check("No scope: one lens only → the main lens", ScopeLens.deviceChoice(.noScope, available: [ScopeLens.wideAngle]) == ScopeLens.wideAngle)
check("device type names are AVFoundation's", ScopeLens.triple == "AVCaptureDeviceTypeBuiltInTripleCamera"
      && ScopeLens.wideAngle == "AVCaptureDeviceTypeBuiltInWideAngleCamera")

// MARK: Lens buttons and user zoom (switch-over zooms as the phones report them)

typealias Info = ScopeLens.Info
let pro13 = Info(lenses: [.ultraWide, .wide, .telephoto], switchOvers: [2, 6], isVirtual: true)
check("13 Pro: wide factor 2 (1x = the main lens)", pro13.wideFactor == 2)
check("13 Pro: buttons 0.5 1 3", pro13.lensButtons == [0.5, 1, 3], "\(pro13.lensButtons)")
check("13 Pro: lowest 0.5", pro13.minUserZoom == 0.5)
check("13 Pro: lens by zoom", pro13.lens(atUserZoom: 0.5) == .ultraWide && pro13.lens(atUserZoom: 0.99) == .ultraWide
      && pro13.lens(atUserZoom: 1) == .wide && pro13.lens(atUserZoom: 2.9) == .wide && pro13.lens(atUserZoom: 3) == .telephoto
      && pro13.lens(atUserZoom: 12) == .telephoto)
check("13 Pro: a scene's lens → its zoom", pro13.userZoom(of: .telephoto) == 3 && pro13.userZoom(of: .ultraWide) == 0.5
      && pro13.userZoom(of: .wide) == 1)
let dualWide = Info(lenses: [.ultraWide, .wide], switchOvers: [2], isVirtual: true)
check("iPhone 12/13: buttons 0.5 1, no telephoto", dualWide.lensButtons == [0.5, 1] && dualWide.userZoom(of: .telephoto) == nil)
let dual = Info(lenses: [.wide, .telephoto], switchOvers: [2], isVirtual: true)
check("dual (wide + tele): 1x is the camera's 1x, tele 2x", dual.wideFactor == 1 && dual.lensButtons == [1, 2] && dual.minUserZoom == 1)
let max15 = Info(lenses: [.ultraWide, .wide, .telephoto], switchOvers: [2, 10], isVirtual: true)
check("15 Pro Max: tele 5x", max15.lensButtons == [0.5, 1, 5], "\(max15.lensButtons)")
let max12 = Info(lenses: [.ultraWide, .wide, .telephoto], switchOvers: [2, 5], isVirtual: true)
check("12 Pro Max: tele 2.5x", max12.lensButtons == [0.5, 1, 2.5], "\(max12.lensButtons)")
let unordered = Info(lenses: [.wide, .ultraWide], switchOvers: [2], isVirtual: true)
check("first lens not the ultra wide: no wide factor", unordered.wideFactor == 1)
check("main lens alone: no buttons, factor 1", Info.mainOnly.lensButtons.isEmpty && Info.mainOnly.wideFactor == 1
      && Info.mainOnly.userZoom(of: .wide) == 1 && Info.mainOnly.userZoom(of: .ultraWide) == nil)
check("user zoom → the camera's zoom", ScopeLens.deviceZoom(user: 0.5, wideFactor: 2) == 1 && ScopeLens.deviceZoom(user: 3, wideFactor: 2) == 6)
check("the camera's zoom → user zoom", ScopeLens.userZoom(device: 6, wideFactor: 2) == 3 && ScopeLens.userZoom(device: 4, wideFactor: 1) == 4)
check("Scope: zoom unchanged (factor 1)", ScopeLens.deviceZoom(user: 2.4, wideFactor: 1) == 2.4)
check("a bad factor never shrinks the zoom", ScopeLens.deviceZoom(user: 2, wideFactor: 0) == 2)

// MARK: Level line

check("level upright", ScopeLevel.tilt(rollDeg: 0) == 0)
check("tilted 3°", ScopeLevel.tilt(rollDeg: 3) == 3)
check("held sideways, 2° off", abs(ScopeLevel.tilt(rollDeg: 92) - 2) < 1e-9 && abs(ScopeLevel.tilt(rollDeg: -88) - 2) < 1e-9)
check("upside down counts as level", abs(ScopeLevel.tilt(rollDeg: 180)) < 1e-9)
check("never past 45°", (-180...180).allSatisfy { abs(ScopeLevel.tilt(rollDeg: Double($0))) <= 45 })
check("0.5° steps", ScopeLevel.shown(rollDeg: 1.26) == 1.5 && ScopeLevel.shown(rollDeg: 1.24) == 1.0)
check("within 1° shows level", ScopeLevel.isLevel(0.5) && !ScopeLevel.isLevel(1.0))
check("a bad reading is level, not a crash", ScopeLevel.tilt(rollDeg: .nan) == 0 && ScopeLevel.normalised(.nan) == 0)
// Drawn turned by minus the roll itself (review 2026-12-29): held sideways the published roll is about ±90, so the line
// runs up the portrait screen, along the real horizon; folding it to the nearest quarter turn drew it across.
check("sideways: the published roll keeps the quarter turn", ScopeLevel.shown(rollDeg: 92.1) == 92 && ScopeLevel.shown(rollDeg: -88.2) == -88)
check("sideways within 1° is level", ScopeLevel.isLevel(90.4) && ScopeLevel.isLevel(-89.6) && !ScopeLevel.isLevel(92))
check("roll normalised to -180…180", ScopeLevel.normalised(270) == -90 && ScopeLevel.normalised(-190) == 170 && ScopeLevel.normalised(180) == 180)
// Hysteresis: a new step only past half a step plus the band (0.25 + 0.2 = 0.45°).
check("hysteresis: first reading sets the step", ScopeLevel.updated(nil, rollDeg: 1.1) == 1.0)
check("hysteresis: tremor at a step's edge does not redraw", ScopeLevel.updated(1.0, rollDeg: 1.3) == 1.0
      && ScopeLevel.updated(1.0, rollDeg: 0.6) == 1.0 && ScopeLevel.updated(1.0, rollDeg: 1.44) == 1.0)
check("hysteresis: a real move takes the new step", ScopeLevel.updated(1.0, rollDeg: 1.46) == 1.5 && ScopeLevel.updated(1.0, rollDeg: 0.5) == 0.5)
check("hysteresis across ±180", ScopeLevel.updated(180, rollDeg: -179.8) == 180)
check("remote copy at most twice a second", ScopeLevel.remoteInterval >= 0.5)

// MARK: Migration

let m = ScopeModeMigration.migrated(configurationModes: [nil, nil, "noScope"], framingModes: [nil, "scope"])
check("migration marks every unmarked configuration scope, keeps a set one", m.configurations == ["scope", "scope", "noScope"])
check("migration marks framings too", m.framings == ["scope", "scope"])
check("migration counts", m.counts == ScopeModeMigration.Counts(configurationsMarked: 2, configurationsKept: 1, framingsMarked: 1, framingsKept: 1))
let again = ScopeModeMigration.migrated(configurationModes: m.configurations, framingModes: m.framings)
check("migration again changes nothing", again.configurations == m.configurations && again.counts.configurationsMarked == 0
      && again.counts.framingsMarked == 0)
let empty = ScopeModeMigration.migrated(configurationModes: [], framingModes: [])
check("an empty library stays empty", empty.configurations.isEmpty && empty.framings.isEmpty)
check("migration log names the counts", ScopeModeLog.migration(m.counts)
      == "scope mode: migration [SCOPE_MODE_MIGRATION] v1 – configurations: 2 marked scope, 1 kept; framings: 1 marked scope, 1 kept",
      ScopeModeLog.migration(m.counts))

// MARK: Presets per mode

let names = ["Action", "Moon", "Birds 2", "Portrait", "Backlit", "Family"]
let modes: [String?] = ["scope", "scope", nil, "noScope", "noScope", "noScope"]
check("Scope's names (unmarked counts as Scope)", ScopeModePresets.names(in: .scope, names: names, modes: modes) == ["Action", "Moon", "Birds 2"])
check("No scope's names", ScopeModePresets.names(in: .noScope, names: names, modes: modes) == ["Portrait", "Backlit", "Family"])
let secs = ScopeModePresets.sections(current: .noScope, names: names, modes: modes)
check("All settings…: both, the current mode first", secs.map(\.mode) == [.noScope, .scope] && secs[0].names.count == 3)
check("All settings…: an empty mode has no heading", ScopeModePresets.sections(current: .noScope, names: ["Moon"], modes: ["scope"]).map(\.mode) == [.scope])
let readyMade = ["Action": "action", "Moon": "moon", "Portrait": "nsPortrait", "Backlit": "nsBacklit"]
let noScopeHold = QuickSettings.presets(pinned: ["Moon", "Family"], recent: ["Birds 2", "Backlit"],
                                        all: ScopeModePresets.names(in: .noScope, names: names, modes: modes), readyMade: readyMade)
check("the shutter hold in No scope: its pins first, the other mode's pin left out",
      noScopeHold.map(\.name) == ["Family", "Portrait", "Backlit"], "\(noScopeHold.map(\.name))")
check("the shutter hold in No scope: sources", noScopeHold.map(\.source) == [.pinned, .readyMade, .readyMade])
let scopeHold = QuickSettings.presets(pinned: ["Moon", "Family"], recent: ["Birds 2", "Backlit"],
                                      all: ScopeModePresets.names(in: .scope, names: names, modes: modes), readyMade: readyMade)
check("the shutter hold in Scope: pinned, ready-made, recent of Scope only", scopeHold.map(\.name) == ["Moon", "Action", "Birds 2"],
      "\(scopeHold.map(\.name))")
let quick = QuickSettings.list(pinned: ["Portrait"], recent: ["Moon"], all: ScopeModePresets.names(in: .scope, names: names, modes: modes))
check("the quick choice in Scope leaves No scope's pin out", quick.map(\.name) == ["Moon", "Action", "Birds 2"], "\(quick.map(\.name))")

// MARK: Scenes per mode

let readyIds = Set(ReadyMade.all.map(\.id))
check("every ready-made id belongs to exactly one mode", readyIds == Set(ScopeScenes.scope + ScopeScenes.noScope)
      && Set(ScopeScenes.scope).isDisjoint(with: ScopeScenes.noScope), "\(readyIds.symmetricDifference(ScopeScenes.scope + ScopeScenes.noScope))")
check("Scope scenes: the existing ones plus birds and landscape",
      ScopeScenes.scope == ["action", "moon", "planets", "stars", "nightScene", "meteors", "aurora", "birds", "landscape"])
check("No scope scenes (design §3)", ScopeScenes.noScope == ["nsNight", "nsAction", "nsLandscape", "nsPortrait", "nsMacro", "nsBacklit", "nsMeteors", "nsAurora"])
check("no Sun scene in either mode", !(ScopeScenes.scope + ScopeScenes.noScope).contains { $0.lowercased().contains("sun") })
check("mode of a ready-made id", ScopeScenes.mode(ofReadyMade: "moon") == .scope && ScopeScenes.mode(ofReadyMade: "nsPortrait") == .noScope
      && ScopeScenes.mode(ofReadyMade: "comet") == nil)
check("Lucky stays in No scope's reach (Q2): Lucky is not refused there",
      !ScopeModeRules.refuses(kind: "setLuckyTarget", startsScopeFocus: false, in: .noScope))
check("stored names unique (No scope ones never collide with Scope ones)",
      Set(ReadyMade.all.map { $0.name.lowercased() }).count == ReadyMade.all.count)
check("scenes offered key", ScopeScenes.offeredKey == "scopeModeScenesOffered")
let nsAll = ScopeScenes.noScope.map { ScopeModePresets.names(in: .noScope, names: [ReadyMade.storedName(id: $0) ?? ""], modes: ["noScope"]) }
check("No scope's ready-made have stored names", nsAll.allSatisfy { $0.first?.isEmpty == false })

// MARK: Log lines

check("launch line", ScopeModeLog.launch(.scope, saved: nil) == "scope mode: at launch [SCOPE_MODE_LAUNCH] mode=scope (saved: none)")
check("launch line with an unknown saved value", ScopeModeLog.launch(.scope, saved: "tripod").contains("'tripod' (unknown, read as scope)"))
check("switch line", ScopeModeLog.switched(from: .scope, to: .noScope, by: "remote", lens: .wide, zoom: 1)
      == "scope mode: switched [SCOPE_MODE_SWITCH] scope -> noScope by=remote lens=wide zoom=1.00")
check("refused line", ScopeModeLog.refused(to: "noScope", by: "camera phone", reason: "recording")
      == "scope mode: refused [SCOPE_MODE_REFUSED] to=noScope by=camera phone reason=recording")
check("camera line", ScopeModeLog.camera(mode: .noScope, device: "Back Triple Camera", info: pro13, raw: false, seconds: 0.41)
      == "scope mode: camera [SCOPE_MODE_CAMERA] mode=noScope device=Back Triple Camera lenses=[ultraWide, wide, telephoto] buttons=[0.5, 1, 3] wideFactor=2.00 raw=no took=0.41s",
      ScopeModeLog.camera(mode: .noScope, device: "Back Triple Camera", info: pro13, raw: false, seconds: 0.41))
check("lens line", ScopeModeLog.lens(from: .wide, to: .telephoto, zoom: 3, seconds: 0.28, mode: .noScope)
      == "scope mode: lens [SCOPE_MODE_LENS] wide -> telephoto zoom=3.00 took=0.28s mode=noScope")
check("lens lock line", ScopeModeLog.lensLock(true, lens: .wide, mode: .noScope, supported: true)
      == "scope mode: lens switching [SCOPE_MODE_LENS_LOCK] locked (run) lens=wide mode=noScope")
check("presets after mounting line", ScopeModeLog.presetsAfterMounting(mode: .noScope, phone: "camera phone", rows: 6)
      == "scope mode: presets after mounting [SCOPE_MODE_PRESETS_AFTER_MOUNTING] mode=noScope phone=camera phone rows=6")
let pass = ScopeModeLog.selfCheck(mode: .noScope, fitShown: false, focusHelperShown: false, ringSearch: false, cameraIsMainOnly: false)
check("self-check passes when No scope hides the aids", pass.ok && pass.line.contains("SELF-CHECK PASS [SCOPE_MODE_SELF_CHECK]"), pass.line)
let fail = ScopeModeLog.selfCheck(mode: .noScope, fitShown: true, focusHelperShown: false, ringSearch: true, cameraIsMainOnly: false)
check("self-check fails when Fit or the ring search is left on", !fail.ok && fail.line.contains("Fit to eyepiece shown")
      && fail.line.contains("ring search on"), fail.line)
check("self-check fails when Scope is not on the main lens alone",
      !ScopeModeLog.selfCheck(mode: .scope, fitShown: true, focusHelperShown: true, ringSearch: true, cameraIsMainOnly: false).ok)

// MARK: Old saves and older builds (review 2026-12-29)
//
// The app's own NamedConfiguration, Framing, SetupLibrary, RemoteState and RemoteCommand need the whole app (UIKit,
// AVFoundation) and do not build here. So: (1) the source scan below checks that every E23 field is declared Optional
// with a nil default, which is what lets a synthesized Codable read a file or packet without it; (2) these mirrors,
// declared the same way, show what that declaration does when an old file meets the new build, and a new packet meets
// an old build; (3) the remote only sends setScopeMode to a camera phone whose state has scopeMode (scanned below).

struct OldLibrary: Codable { var configurations: [OldConfig]; var readyMadeIds: Int? }
struct OldConfig: Codable { var name: String; var readyMade: String? = nil }
struct NewLibrary: Codable { var configurations: [NewConfig]; var readyMadeIds: Int?; var scopeModes: Int? }
struct NewConfig: Codable { var name: String; var readyMade: String? = nil; var mode: String? = nil }
let oldFile = try! JSONEncoder().encode(OldLibrary(configurations: [OldConfig(name: "Moon", readyMade: "moon"), OldConfig(name: "Birds")], readyMadeIds: 1))
let readNew = try? JSONDecoder().decode(NewLibrary.self, from: oldFile)
check("an older saved library reads in the new build (modes nil, migration not done)",
      readNew?.configurations.map(\.mode) == [nil, nil] && readNew?.scopeModes == nil && readNew?.configurations.count == 2)
if let lib = readNew {
    let migrated = ScopeModeMigration.migrated(configurationModes: lib.configurations.map(\.mode), framingModes: [])
    check("…and the migration marks both scope (SetupLibrary.migrateScopeModes runs exactly this)", migrated.configurations == ["scope", "scope"])
}
let newFile = try! JSONEncoder().encode(NewLibrary(configurations: [NewConfig(name: "Portrait", readyMade: "nsPortrait", mode: "noScope")], readyMadeIds: 1, scopeModes: 1))
check("a new saved library reads in an older build (the extra fields ignored)",
      (try? JSONDecoder().decode(OldLibrary.self, from: newFile))?.configurations.first?.name == "Portrait")

struct OldState: Codable { var zoom: Double; var mounting: Bool? = nil }
struct NewState: Codable { var zoom: Double; var mounting: Bool? = nil; var scopeMode: String? = nil; var lensZooms: [Double]? = nil
                           var minZoom: Double? = nil; var activeLens: String? = nil; var levelTilt: Double? = nil }
let newPacket = try! JSONEncoder().encode(NewState(zoom: 0.5, scopeMode: "noScope", lensZooms: [0.5, 1, 3], minZoom: 0.5, activeLens: "ultraWide", levelTilt: 2))
check("an older remote reads the new camera state (the new fields ignored)", (try? JSONDecoder().decode(OldState.self, from: newPacket))?.zoom == 0.5)
let oldPacket = try! JSONEncoder().encode(OldState(zoom: 2, mounting: false))
let fromOld = try? JSONDecoder().decode(NewState.self, from: oldPacket)
check("the new remote reads an older camera's state (no mode: no switch shown)", fromOld?.zoom == 2 && fromOld?.scopeMode == nil && fromOld?.lensZooms == nil)
enum OldCommand: Codable { case setZoom(Double); case setMounting(Bool) }
enum NewCommand: Codable { case setZoom(Double); case setMounting(Bool); case setScopeMode(String) }
let newCommand = try! JSONEncoder().encode(NewCommand.setScopeMode("noScope"))
check("an older camera cannot read setScopeMode (why the remote sends it only when the state has scopeMode)",
      (try? JSONDecoder().decode(OldCommand.self, from: newCommand)) == nil)
check("the older commands still read both ways", (try? JSONDecoder().decode(OldCommand.self, from: try! JSONEncoder().encode(NewCommand.setZoom(3)))) != nil)

// MARK: Ready-made ids by name (review 2026-12-29)

check("an old library's own Portrait / Landscape / Backlit are not taken for E23 scenes",
      ReadyMade.migratedIds(names: ["Portrait", "Landscape", "Backlit", "Close-up", "Moon"], ids: [nil, nil, nil, nil, nil])
        == [nil, nil, nil, nil, "moon"])
check("only the seven pre-E23 ids are tagged by name", ReadyMade.taggedByName == ["action", "moon", "planets", "stars", "nightScene", "meteors", "aurora"])

// MARK: Mounting

check("mounting refuses a switch (it never switches mode)", MountingRules.refusedCommands.contains("setScopeMode")
      && !MountingRules.allows(kind: "setScopeMode"))

// MARK: The app's source consults the mode

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
func source(_ file: String) -> String { (try? String(contentsOfFile: "\(root)/\(file)", encoding: .utf8)) ?? "" }
let panel = source("ControlPanel.swift"), model = source("CameraModel.swift"), link = source("RemoteLink.swift")
let setups = source("Setups.swift"), cameraScreen = source("CameraScreen.swift"), remoteScreen = source("RemoteScreen.swift")
check("source: files read", !panel.isEmpty && !model.isEmpty && !link.isEmpty && !setups.isEmpty, "run with the DigiScope folder as argument")
check("Zoom tab: Fit to eyepiece by the mode rule", panel.contains("} else if Self.showsFitToEyepiece(state) {")
      && panel.contains("canFitToEyepiece: Bool { Self.showsFitToEyepiece(state) }"))
check("Zoom tab: lens buttons by the mode", panel.contains("ForEach(Self.zoomButtons(state)"))
check("Zoom tab: the slider from the lowest lens", panel.contains("state.minZoom ?? 1"))
check("Focus tab: the scope focus assistant by the mode rule", panel.contains("if Self.showsScopeFocusAssistant(state) {"))
check("camera: No scope's refusals before the commands run", model.contains("if refusedInScopeMode(command, source: source) { return }"))
check("camera: setScopeMode handled", model.contains("case .setScopeMode(let raw): setScopeMode(raw: raw, source: source)"))
check("camera: no ring search in No scope", model.contains("if wantRing && frameRingSearch {"))
check("camera: the mode's camera at start", model.contains("Self.scopeCamera(for: startMode)"))
check("camera: user zoom → the camera's zoom", model.contains("self.deviceZoom(forUser: clamped)"))
check("camera: lens lock follows runs", model.contains("Publishers.CombineLatest4($isCapturing, $isRecording, $isRepeating, $isLongStacking)"))
check("camera: the migration at start", model.contains("marked.migrateScopeModes()"))
check("camera: the mode in the state", model.contains("scopeMode: scopeMode.rawValue,"))
check("remote command and state fields", link.contains("case setScopeMode(String)") && link.contains("var scopeMode: String? = nil")
      && link.contains("var lensZooms: [Double]? = nil") && link.contains("var minZoom: Double? = nil"))
check("lists: the shutter hold filtered by mode", setups.contains("all: namesInMode, readyMade: readyMade"))
check("lists: the quick choice filtered by mode", setups.contains("quick: lib.quickList(in: scopeMode)"))
check("lists: a preset of the other mode switches mode", setups.contains("setScopeMode(configMode, source: \"preset\""))
check("lists: a framing switches to its mode (Q1)", setups.contains("setScopeMode(framingMode, source: \"framing\""))
check("camera screen and remote show the switch", cameraScreen.contains("ScopeModeSwitch(mode: camera.scopeMode")
      && remoteScreen.contains("link.send(.setScopeMode(next.rawValue))"))
// Review 2026-12-29 fixes, each kept in place.
let preview = source("CameraPreview.swift"), switchView = source("ScopeModeSwitch.swift"), controls = source("CameraControlButton.swift")
check("swap: the preview's rotation and drawing put back", model.contains("SharedPreview.inputChanged(session: self.session")
      && preview.contains("static func inputChanged(session: AVCaptureSession"))
check("swap: exposure ranges read again", model.contains("self.minDuration = minD") && model.contains("self.maxISO = maxI"))
check("manual exposure clamped to the camera in use", model.contains("let safeDur = max(f.minExposureDuration.seconds"))
check("lens lock never set on an unsupported camera", model.contains("d.activePrimaryConstituentDeviceSwitchingBehavior != .unsupported"))
check("no switch with photos in flight or the trigger armed", model.contains("photosInFlight: pendingSaves > 0") && model.contains("armed: isArmed"))
check("RAW choice remembered per mode", model.contains("ScopeModeRules.rawKey(from)") && model.contains("ScopeModeRules.rawAfterSwitch("))
check("a failed swap rolls back and saves nothing", model.contains("rollBackScopeMode(rollback, failed: mode")
      && !model.contains("scopeMode = mode\n        UserDefaults.standard.set(mode.rawValue, forKey: ScopeMode.key)"))
// Build 13 (Design/Phone-Hold.md): the roll is nil while the phone lies flat, so the update is mapped over it.
check("level line: hysteresis, nothing when unseen, remote at a low rate", model.contains("ScopeLevel.updated(levelRoll, rollDeg: $0)")
      && model.contains("levelTilt: remoteLevelTilt,") && model.contains("let local = shows && levelLineOn && !screenDark")
      && model.contains("let shows = ScopeAids.of(scopeMode).levelIndicator"))
// The level line and tilt in Scope too (operator 2026-12-30): no screen may gate its switch on No scope again.
check("level line offered in Scope on the camera phone and the remote", cameraScreen.contains("if ScopeAids.of(camera.scopeMode).levelIndicator {")
      && remoteScreen.contains("link.remoteState?.shownScopeMode == .noScope || link.remoteState?.levelTilt != nil"))
check("level line drawn along the horizon (minus the roll)", switchView.contains(".rotationEffect(.degrees(-roll))"))
check("No scope's refusals matched directly (no log text per command)", model.contains("case .fitZoomToEyepiece: kind = \"fitZoomToEyepiece\""))
check("Camera Control reinstalled after a swap, in user zoom", model.contains("self.cameraControls.install(on: self.session, device: next, model: self,")
      && controls.contains("wideFactor: Double = 1"))
check("self-check reads what is drawn", model.contains("ScopeAidsOnScreen.count(.fitToEyepiece) > 0")
      && panel.contains(".scopeAidOnScreen(.fitToEyepiece, counted: !sizingCopy)")
      && panel.contains(".scopeAidOnScreen(.scopeFocusAssistant,"))
check("E23 fields Optional with nil defaults (old files and packets read)", setups.contains("    var mode: String? = nil\n    /// Scope only") && setups.contains("    var focusChosen: Bool? = nil\n")
      && setups.contains("    var mount: String? = nil\n}")   // J4's mount follows focusChosen, also Optional
      && setups.contains("var scopeModes: Int?") && link.contains("var activeLens: String? = nil") && link.contains("var levelTilt: Double? = nil"))
check("the remote sends setScopeMode only to a camera phone that has modes",
      remoteScreen.contains("if let raw = link.remoteState?.scopeMode, link.connectedPeer != nil {"))
check("Q9: the preset list after mounting (camera and remote)", cameraScreen.contains("PresetListRequest.ask(phone: \"camera phone\")")
      && panel.contains("PresetListRequest.ask(phone: presetPhone)"))

// MARK: - Scope focus at infinity (operator 2026-12-30)

typealias SF = ScopeFocusRule
let own = SF.Profile(name: "Mine", focusChosen: true, lockedLens: 0.6)
let ownAuto = SF.Profile(name: "Mine AF", focusChosen: true, lockedLens: nil)
let ownInf = SF.Profile(name: "Mine ∞", focusChosen: true, lockedLens: 1)
let inherited = SF.Profile(name: "Old", focusChosen: false, lockedLens: 0.8314)
// The decision table: mode x profile x event => focus.
for event in SF.Event.allCases {
    let e = event.rawValue
    func d(_ mode: ScopeMode, _ p: SF.Profile?, _ pm: ScopeMode? = .scope, mounting: Bool = false, helper: Bool = false) -> SF.Decision {
        let profile = SF.profile(for: event, selected: p, selectedMode: pm, loading: p)
        return SF.decide(mode: mode, mounting: mounting, focusHelper: helper, profile: profile)
    }
    check("\(e): Scope, no profile -> infinity", d(.scope, nil) == .infinity)
    check("\(e): Scope, focus only inherited (the 29 Dec 0.8314) -> infinity", d(.scope, inherited) == .infinity)
    check("\(e): Scope, focus chosen in the profile -> its lens", d(.scope, own) == .manual(0.6, profile: "Mine"))
    check("\(e): Scope, autofocus chosen in the profile -> auto", d(.scope, ownAuto) == .auto(profile: "Mine AF"))
    check("\(e): Scope, chosen at infinity -> infinity", d(.scope, ownInf) == .infinity)
    check("\(e): No scope unchanged (autofocus etc. stay)", d(.noScope, own) == .leave("no scope") && d(.noScope, nil) == .leave("no scope"))
    check("\(e): mounting leaves it (mounting sets ∞ itself)", d(.scope, own, mounting: true) == .leave("mounting"))
    check("\(e): the focus assistant holds the lens", d(.scope, own, helper: true) == .leave("focus assistant"))
    let fromNoScopeList = d(.scope, own, .noScope)
    check("\(e): a selected No scope profile counts only when loaded", event == .load ? fromNoScopeList == .manual(0.6, profile: "Mine") : fromNoScopeList == .infinity)
}
check("event names (logged)", SF.Event.allCases.map(\.rawValue) == ["camera start", "switched to Scope", "resume", "session restart", "configuration loaded"])
check("lens asked per decision", SF.lens(for: .infinity) == .some(1) && SF.lens(for: .manual(0.6, profile: "x")) == .some(0.6)
      && SF.lens(for: .auto(profile: "x")) == .some(nil) && SF.lens(for: .leave("no scope")) == .none)
check("at infinity: locked at 0.99 or more", SF.atInfinity(locked: true, lens: 1) && SF.atInfinity(locked: true, lens: 0.99)
      && !SF.atInfinity(locked: true, lens: 0.98) && !SF.atInfinity(locked: false, lens: 1))
check("tap: Scope at infinity sets exposure only", !SF.tapSetsFocus(mode: .scope, atInfinity: true))
check("tap: Scope held elsewhere, and No scope, follow the tap setting", SF.tapSetsFocus(mode: .scope, atInfinity: false)
      && SF.tapSetsFocus(mode: .noScope, atInfinity: true))
check("save: chosen only in Scope away from infinity", SF.focusChosenOnSave(mode: .scope, atInfinity: false)
      && !SF.focusChosenOnSave(mode: .scope, atInfinity: true) && !SF.focusChosenOnSave(mode: .noScope, atInfinity: false))
// The indicator.
check("chip: Scope at infinity", SF.chip(scopeMode: "scope", mounting: false, focusHelper: false, locked: true, lens: 1) == .infinity)
check("chip: Scope manual 0.83", SF.chip(scopeMode: "scope", mounting: false, focusHelper: false, locked: true, lens: 0.83) == .manual(0.83))
check("chip: Scope auto", SF.chip(scopeMode: "scope", mounting: false, focusHelper: false, locked: false, lens: 1) == .auto)
check("chip: none in No scope, from an older camera phone, mounting or the assistant",
      SF.chip(scopeMode: "noScope", mounting: false, focusHelper: false, locked: true, lens: 0.5) == nil
      && SF.chip(scopeMode: nil, mounting: false, focusHelper: false, locked: true, lens: 0.5) == nil
      && SF.chip(scopeMode: "scope", mounting: true, focusHelper: false, locked: true, lens: 0.5) == nil
      && SF.chip(scopeMode: "scope", mounting: false, focusHelper: true, locked: true, lens: 0.5) == nil)
// Migration: defaults become infinity, the user's own chosen focus stays.
typealias ME = ScopeFocusMigration.Entry
let entries = [ME(mode: "scope", readyMade: "birds", lockedLens: nil), ME(mode: "scope", readyMade: "moon", lockedLens: 0.7),
               ME(mode: "scope", readyMade: nil, lockedLens: 0.8314), ME(mode: "scope", readyMade: nil, lockedLens: nil),
               ME(mode: nil, readyMade: nil, lockedLens: 1), ME(mode: "noScope", readyMade: "nsPortrait", lockedLens: nil),
               ME(mode: "noScope", readyMade: nil, lockedLens: 0.3)]
let mig = ScopeFocusMigration.migrated(entries, lastSettingsLens: .some(0.8314), lastSettingsMode: .scope)
check("migration outcomes", mig.outcomes == [.infinity, .infinity, .kept, .infinity, .infinity, .unchanged, .unchanged], "\(mig.outcomes)")
check("migration counts", mig.counts.readyMadeToInfinity == 2 && mig.counts.ownToInfinity == 2 && mig.counts.ownKept == 1 && mig.counts.noScope == 2,
      "\(mig.counts)")
check("migration: Scope last settings 0.8314 -> infinity", mig.counts.lastSettingsWas == Float(0.8314))
check("migration: last settings already at infinity, in No scope, or none: unchanged",
      ScopeFocusMigration.migrated([], lastSettingsLens: .some(1), lastSettingsMode: .scope).counts.lastSettingsWas == nil
      && ScopeFocusMigration.migrated([], lastSettingsLens: .some(0.5), lastSettingsMode: .noScope).counts.lastSettingsWas == nil
      && ScopeFocusMigration.migrated([], lastSettingsLens: .none, lastSettingsMode: .scope).counts.lastSettingsWas == nil)
check("migration: Scope last settings on autofocus -> infinity", ScopeFocusMigration.migrated([], lastSettingsLens: .some(nil), lastSettingsMode: .scope).counts.lastSettingsWas == -1)
check("migration version", ScopeFocusMigration.version == 1)
// Log lines (Android writes the same).
check("log: infinity", ScopeFocusLog.infinity(.start, lensWas: 0.8314) == "scope focus: infinity (camera start) [SCOPE_FOCUS_INFINITY] lens was 0.8314")
check("log: manual by user", ScopeFocusLog.manual(0.83, byProfile: nil) == "scope focus: manual 0.8300 (by user) [SCOPE_FOCUS_MANUAL]")
check("log: manual by profile", ScopeFocusLog.manual(0.6, byProfile: "Mine") == "scope focus: manual 0.6000 (by profile “Mine”) [SCOPE_FOCUS_MANUAL]")
check("log: auto", ScopeFocusLog.manual(nil, byProfile: nil) == "scope focus: auto (by user) [SCOPE_FOCUS_MANUAL]")
let reached = ScopeFocusLog.check(.resume, lens: 1, locked: true), missed = ScopeFocusLog.check(.start, lens: 0.8314, locked: true)
check("log: reached", reached.ok && reached.line == "scope focus: at infinity [SCOPE_FOCUS_CHECK] lens 1.0000 after 1 s (resume)")
check("log: WARN when not at 0.99 within 1 s", !missed.ok && missed.line == "scope focus: WARN not at infinity [SCOPE_FOCUS_CHECK] lens 0.8314 after 1 s (camera start)")
check("log: tap", ScopeFocusLog.tap == "scope focus: tap sets exposure only [SCOPE_FOCUS_TAP] focus stays at infinity")
check("log: migration", ScopeFocusLog.migration(mig.counts) == "scope focus: migration [SCOPE_FOCUS_MIGRATION] v1 – configurations: 2 ready-made and 2 own set to infinity, 1 own kept (chosen), 2 no scope unchanged; last settings: 0.8314 -> infinity",
      ScopeFocusLog.migration(mig.counts))
let scPass = ScopeFocusLog.selfCheck(mode: .scope, wanted: .infinity, lens: 1, locked: true, tapExposure: true)
check("self-check PASS (as SCOPE_MODE_SELF_CHECK)", scPass.ok && scPass.line == "scope focus: SELF-CHECK PASS [SCOPE_FOCUS_SELF_CHECK] mode=scope want=infinity lens=1.0000 locked=yes tap=exposure")
check("self-check FAIL: lens left at 0.83", !ScopeFocusLog.selfCheck(mode: .scope, wanted: .infinity, lens: 0.83, locked: true, tapExposure: false).ok)
check("self-check: a profile's lens", ScopeFocusLog.selfCheck(mode: .scope, wanted: .manual(0.6, profile: "x"), lens: 0.6, locked: true, tapExposure: false).ok
      && !ScopeFocusLog.selfCheck(mode: .scope, wanted: .manual(0.6, profile: "x"), lens: 1, locked: true, tapExposure: true).ok)
// Source scan: every path consults the rule.
let focusCamera = source("ScopeFocusCamera.swift"), night = source("NightSetups.swift"), fast = source("FastShooting.swift")
let scenes = source("ScopeScenes.swift"), overlays = source("Overlays.swift"), strings = source("Localizable.xcstrings")
check("focus: camera start puts the rule's lens in the restore", model.contains("let scopeFocusStart = scopeFocusAdjust(&s)")
      && model.contains("scopeFocusApplied(scopeFocusStart, .start, lensWas: lensWas)"))
check("focus: start with nothing saved", model.contains("event: \"launch\", summary: \"defaults\"))\n            applyScopeFocus(.start)"))
check("focus: switching into Scope", model.contains("mode == .scope ? self.scopeFocusAdjust(&carry) : nil")
      && model.contains("self.scopeFocusApplied(scopeFocusSwitch, .modeSwitch, lensWas: lensWas)"))
check("focus: resume", model.contains("applyScopeFocus(.resume)"))
check("focus: session restart", model.contains("self.applyScopeFocus(.restart)"))
// Scope's last settings are always Scope's own since 2026-12-30 (ScopeModeSettings), whichever mode the camera starts in.
check("focus: the migration before the restore", model.contains("focusLibrary.migrateScopeFocus(last: &scopeSaved, lastMode: .scope)"))
check("focus: a tap at infinity sets exposure only", model.contains("if scopeTapSetsExposureOnly() {"))
check("focus: user changes logged", model.contains("noteScopeFocusByUser(value); setLensPosition(value)")
      && model.contains("noteScopeFocusByUser(1); focusAtInfinity()") && model.contains("autoFocusOnly(); noteScopeFocusByUser(nil)"))
check("focus: the one lens path (setLensPosition, the Focus tab's ∞)", focusCamera.contains("case .infinity: setLensPosition(1)")
      && !focusCamera.contains("setFocusModeLocked"))
check("focus: read back after 1 s with the self-check", focusCamera.contains("ScopeFocusLog.check(event, lens: d.lens, locked: d.focusLocked)")
      && focusCamera.contains("ScopeFocusLog.selfCheck("))
check("focus: loading a Scope configuration", setups.contains("c.camera.lockedLensPosition = scopeFocusForLoad(named, mode: configMode)"))
check("focus: saving records chosen only on purpose", setups.components(separatedBy: "scopeFocusChosenOnSave(name)").count == 3
      && setups.contains("var focusChosen: Bool? = nil") && setups.contains("var scopeFocus: Int?"))
check("presets: every Scope ready-made offered at ∞ with tap = exposure", night.contains("if ScopeMode.from(named.mode) == .scope { named.configuration.camera.setScopeFocusDefaults() }")
      && fast.contains("config.camera.setScopeFocusDefaults()")
      && focusCamera.contains("lockedLensPosition = 1\n        tapAction = .exposureOnly"))
check("presets: Birds and Landscape at ∞, tap = exposure", scenes.contains("$0.timer = CameraModel.steadyDelay\n                $0.camera.setScopeFocusDefaults()")
      && scenes.contains("$0.picture.haze = .low\n                $0.camera.setScopeFocusDefaults()\n            }, readyMade: \"landscape\""))
check("presets: No scope scenes unchanged", !scenes.contains("tapAction = .exposureOnly"))
check("screens: the chip with a tap to ∞ on camera and remote", overlays.contains("ScopeFocusChip(chip: chip, onInfinity: onFocusInfinity)")
      && cameraScreen.contains("onFocusInfinity: { camera.handle(.focusAtInfinity) }") && remoteScreen.contains("onFocusInfinity: { link.send(.focusAtInfinity) }"))
check("screens: the focus badge reads ∞", cameraScreen.contains("ScopeFocusChip.topBarBadge(") && remoteScreen.contains("ScopeFocusChip.topBarBadge(ScopeFocusChip.chip(s)"))
check("strings: EN keys with reviewed Czech", ["\"Focus manual %@\"", "\"Focus auto\"", "\"Focus ∞\"", "\"Back to focus at infinity\"", "Ostření ruční %@", "Ostření auto", "Ostření ∞"]
      .allSatisfy { strings.contains($0) })

// MARK: Custom camera values only where the camera in use supports them
// Crash on start, 2026-12-30 (iPhone 13 in No scope): the saved manual white balance was applied to the Back Dual Wide
// virtual camera, which can't take custom gains; the exception can't be caught. Every gains lock in the app's source
// must be guarded by customWhiteBalanceSupported, and every custom lens position by its own support check.
do {
    let folder = URL(fileURLWithPath: root)
    let files = (try? FileManager.default.contentsOfDirectory(atPath: root))?.filter { $0.hasSuffix(".swift") } ?? []
    var unguardedWB: [String] = [], unguardedFocus: [String] = [], unguardedExposure: [String] = []
    for name in files {
        let lines = ((try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) ?? "").components(separatedBy: "\n")
        for (i, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
            let before = lines[max(0, i - 25)..<i].joined(separator: "\n")
            if line.contains("setWhiteBalanceModeLocked(with:") && !before.contains("customWhiteBalanceSupported(") {
                unguardedWB.append("\(name):\(i + 1)")
            }
            if line.contains("setFocusModeLocked(lensPosition:") && !before.contains("isLockingFocusWithCustomLensPositionSupported") {
                unguardedFocus.append("\(name):\(i + 1)")
            }
            // Custom exposure (feat/fullscreengestures: the full-screen shutter drag): only after the camera's own check.
            if (line.contains("setExposureModeCustom(") || line.contains("exposureMode = .custom"))
                && !before.contains("isExposureModeSupported(.custom)") {
                unguardedExposure.append("\(name):\(i + 1)")
            }
        }
    }
    check("source: every custom exposure checks the camera supports it", !files.isEmpty && unguardedExposure.isEmpty,
          "unguarded: \(unguardedExposure.joined(separator: ", "))")
    check("source: every white balance gains lock checks the camera supports custom gains", !files.isEmpty && unguardedWB.isEmpty,
          "unguarded: \(unguardedWB.joined(separator: ", "))")
    check("source: every custom lens position checks the camera supports it", unguardedFocus.isEmpty,
          "unguarded: \(unguardedFocus.joined(separator: ", "))")
}

// MARK: - Each mode its own settings; No scope photos like the Camera app's (operator 2026-12-30)
// "the image when I use no scope is not good - in fact it is much worse than when I use the standard iphone camera",
// "I see now it was automatically set to action": one shared last-settings set carried Scope's Action into No scope.

check("keys: Scope keeps the existing ones (no existing user loses anything)",
      ScopeModeSettings.cameraKey(.scope) == "cameraSettings" && ScopeModeSettings.pictureKey(.scope) == "pictureSettings")
check("keys: No scope has its own", ScopeModeSettings.cameraKey(.noScope) == "cameraSettings.noScope"
      && ScopeModeSettings.pictureKey(.noScope) == "pictureSettings.noScope")
check("keys: the two modes never share a key", Set(ScopeMode.allCases.flatMap {
    [ScopeModeSettings.cameraKey($0), ScopeModeSettings.pictureKey($0), ScopeModeSettings.selectedKey($0)] }).count == 6)
check("selected keys", ScopeModeSettings.selectedKey(.scope) == "scopeMode.selected.scope"
      && ScopeModeSettings.selectedKey(.noScope) == "scopeMode.selected.noScope")

// Where a mode's settings come from.
check("first time in No scope: the Photo default", ScopeModeSettings.source(for: .noScope, hasSaved: false) == .photoDefault)
check("No scope again: its own last settings", ScopeModeSettings.source(for: .noScope, hasSaved: true) == .saved)
check("Scope: its own last settings (every existing user)", ScopeModeSettings.source(for: .scope, hasSaved: true) == .saved)
check("Scope with nothing saved: the app's defaults, never No scope's", ScopeModeSettings.source(for: .scope, hasSaved: false) == .appDefault)
check("a deliberate profile wins over both", ScopeModeSettings.source(for: .noScope, hasSaved: false, loadingConfiguration: true) == .configuration
      && ScopeModeSettings.source(for: .scope, hasSaved: true, loadingConfiguration: true) == .configuration)

// A simulated phone: two keys, a switch saves the mode being left and loads the one entered (CameraModel.setScopeMode).
do {
    var store: [String: ScopeModeSettings.PhotoDefault] = [:]
    var action = ScopeModeSettings.PhotoDefault()
    action.captureMode = "Burst"; action.fastShutter = true; action.shutterLimit = 0.001; action.preCaptureSeconds = 1
    action.highSpeedBurst = true; action.whiteBalanceAuto = false; action.zoom = 2; action.focusLocked = true
    action.tapSetsFocusAndExposure = false; action.pictureNeutral = false
    var current = action                                       // in Scope with Action's settings
    func enter(_ mode: ScopeMode, leaving: ScopeMode) -> ScopeModeSettings.Source {
        store[ScopeModeSettings.cameraKey(leaving)] = current
        let saved = store[ScopeModeSettings.cameraKey(mode)]
        let src = ScopeModeSettings.source(for: mode, hasSaved: saved != nil)
        current = saved ?? (mode == .noScope ? ScopeModeSettings.photo : ScopeModeSettings.PhotoDefault())
        return src
    }
    check("switch Scope (Action) -> No scope: Photo default, nothing of Action's", enter(.noScope, leaving: .scope) == .photoDefault
          && current == ScopeModeSettings.photo && ScopeModeSettings.differences(fromPhoto: current).isEmpty)
    current.zoom = 0.5                                          // the person picks the ultra wide in No scope
    check("back to Scope: Action's settings exactly as left", enter(.scope, leaving: .noScope) == .saved && current == action)
    check("No scope again: its own 0.5x kept, Scope's not leaked", enter(.noScope, leaving: .scope) == .saved
          && current.zoom == 0.5 && current.captureMode == "Single" && !current.fastShutter && current.shutterLimit == nil)
    check("the Action values carried before are named as differences", Set(ScopeModeSettings.differences(fromPhoto: action)).isSuperset(of:
          ["mode Burst", "fast shutter", "shutter limit", "pre-capture", "high-speed burst", "white balance not auto", "zoom 2.00",
           "focus locked", "tap", "picture adjusted"]))
}

// The Photo default itself (as the iPhone's Camera app).
let photo = ScopeModeSettings.photo
check("Photo default: 1x (main lens, no digital crop)", photo.zoom == 1)
check("Photo default: continuous autofocus, tap = focus + exposure", !photo.focusLocked && photo.tapSetsFocusAndExposure)
check("Photo default: auto exposure, not locked, EV 0, no shutter cap", photo.autoExposure && !photo.exposureLocked
      && photo.exposureBias == 0 && photo.shutterLimit == nil)
check("Photo default: auto white balance", photo.whiteBalanceAuto)
check("Photo default: Single with quality (no fast shutter), no pre-capture, no high-speed burst",
      photo.captureMode == "Single" && !photo.fastShutter && photo.preCaptureSeconds == 0 && !photo.highSpeedBurst)
check("Photo default: no RAW, no motion trigger", !photo.raw && photo.motionTrigger == "Off" && !photo.armed)
check("Photo default: no picture adjustments (photo saved as the camera made it)", photo.pictureNeutral)

// The selected configuration per mode.
let lists: [(name: String, mode: ScopeMode)] = [("Action", .scope), ("Moon", .scope), ("Portrait", .noScope)]
check("entering No scope: Scope's Action is never shown selected",
      ScopeModeSettings.selectedOnEntry(remembered: "Action", existing: lists, mode: .noScope) == nil)
check("entering a mode: its remembered configuration comes back",
      ScopeModeSettings.selectedOnEntry(remembered: "Portrait", existing: lists, mode: .noScope) == "Portrait"
      && ScopeModeSettings.selectedOnEntry(remembered: "Action", existing: lists, mode: .scope) == "Action")
check("a remembered configuration since deleted: none",
      ScopeModeSettings.selectedOnEntry(remembered: "Birds", existing: lists, mode: .scope) == nil)

// Quality per shot.
check("No scope Single (Photo default): quality",
      PhotoQuality.prioritization(fast: photo.fastShutter, overlapped: false, raw: photo.raw) == .quality)
check("Fast shutter or a burst frame: speed", PhotoQuality.prioritization(fast: true, overlapped: false, raw: false) == .speed)
check("another capture in flight: speed", PhotoQuality.prioritization(fast: false, overlapped: true, raw: false) == .speed)
check("RAW: none (iOS refuses a prioritization with Bayer RAW)", PhotoQuality.prioritization(fast: true, overlapped: true, raw: true) == .none)
check("diagnostics switch: speed", PhotoQuality.prioritization(fast: false, overlapped: false, raw: false, speedDiagnostics: true) == .speed)
check("why: words for each", PhotoQuality.why(fast: false, overlapped: false, raw: false, speedDiagnostics: false) == "full processing"
      && PhotoQuality.why(fast: true, overlapped: false, raw: false, speedDiagnostics: false) == "fast shutter or burst frame")

// Log lines (Android writes the same words and codes).
check("log: entering No scope the first time",
      ScopeModeSettingsLog.entered(.noScope, source: .photoDefault, event: "switch", summary: "zoom 1.00", notPhoto: [])
      == "scope mode: settings [SCOPE_MODE_SETTINGS] mode=noScope from=Photo default at=switch: zoom 1.00 (= Photo default)")
check("log: No scope differing from the Photo default",
      ScopeModeSettingsLog.entered(.noScope, source: .saved, event: "launch", summary: "s", notPhoto: ["zoom 0.50", "RAW"])
      == "scope mode: settings [SCOPE_MODE_SETTINGS] mode=noScope from=its last settings at=launch: s (differs from Photo default: zoom 0.50, RAW)")
check("log: Scope says nothing about the Photo default",
      ScopeModeSettingsLog.entered(.scope, source: .saved, event: "switch", summary: "s", notPhoto: ["mode Burst"])
      == "scope mode: settings [SCOPE_MODE_SETTINGS] mode=scope from=its last settings at=switch: s")
check("log: kept", ScopeModeSettingsLog.kept(.scope, summary: "s") == "scope mode: settings kept [SCOPE_MODE_SETTINGS] mode=scope: s")
check("log: selected", ScopeModeSettingsLog.selected(.noScope, name: nil, was: "‹text 1›")
      == "scope mode: selected configuration [SCOPE_MODE_SETTINGS] mode=noScope now=none was=‹text 1›")
let qLine = PhotoQuality.line(id: 20, mode: .noScope, kind: "single", asked: .quality, maxQuality: "quality", codec: "hvc1",
                              width: 4032, height: 3024, zeroShutterLag: true, responsive: true, fastPrioritization: true,
                              constituentDelivery: false, lensSwitching: "automatic", lens: "wide", zoom: 1, deviceZoom: 2,
                              shutter: 1.0 / 60, iso: 100, pictureNeutral: true, why: "full processing")
check("log: PHOTO_QUALITY per shot", qLine.hasPrefix("photo quality [PHOTO_QUALITY] capture=20 mode=noScope kind=single prioritization=quality (max quality, full processing) codec=hvc1 size=4032x3024")
      && qLine.contains("constituents=no lensSwitching=automatic lens=wide zoom=1.00 deviceZoom=2.00 shutter=1/60 ISO=100 picture=as the camera made it"), qLine)

// The app's source uses all of this (fails when a path goes back to one shared set, or a No scope single to speed).
do {
    let model = source("CameraModel.swift"), saved = source("SavedCameraSettings.swift"), mounting = source("MountingCapture.swift")
    let mountTest = source("MountingSelfTest.swift"), persist = source("SettingsPersistenceTest.swift")
    check("source: settings saved under the current mode's key", model.contains("now.save(scopeMode)") && !model.contains("now.save()"))
    check("source: SavedCameraSettings has no mode-less load or save", !saved.contains("static func load() ->") && !saved.contains("func save() {")
          && saved.contains("ScopeModeSettings.cameraKey(mode)"))
    check("source: start restores the mode's own settings, the Photo default the first time in No scope",
          model.contains("SavedCameraSettings.load(.noScope)") && model.contains("SavedCameraSettings.photoDefault")
          && model.contains("event: \"launch\""))
    check("source: a switch saves the mode being left and loads the one entered",
          model.contains("leaving.save(from)") && model.contains("SavedCameraSettings.load(mode)")
          && model.contains("self.applySavedSettings(carry, resetOthers: true)") && model.contains("self.setPicture(Self.loadPicture(mode))"))
    check("source: a switch does not carry the old mode's settings", !model.contains("carrySettings: carrySettings ? currentSettings() : nil"))
    check("source: picture adjustments per mode", model.contains("ScopeModeSettings.pictureKey(scopeMode)")
          && model.contains("ScopeModeSettings.pictureKey(mode)") && !model.contains("forKey: Self.pictureKey"))
    check("source: selected configuration per mode at launch and switch", model.contains("selectConfigurationForMode(scopeMode, event: \"launch\")")
          && model.contains("self.selectConfigurationForMode(mode, event: \"switch\")"))
    check("source: Photo default built from ScopeModeSettings.photo", saved.contains("let p = ScopeModeSettings.photo")
          && saved.contains("s.fastShutter = nil") && saved.contains("s.shutterLimit = p.shutterLimit") && saved.contains("s.preCaptureSeconds = nil")
          && saved.contains("s.whiteBalance = .auto") && saved.contains("s.tapAction = nil"))
    check("source: mounting saves under the mode's key", mounting.contains("full.save(scopeMode)") && mountTest.contains("original.save(scopeMode)"))
    check("source: the settings test backs up No scope's keys", persist.contains("\"cameraSettings.noScope\", \"pictureSettings.noScope\""))
    // Quality: the per-shot rule decides; .quality is set for it; the ceiling is .quality at start and after a swap.
    check("source: photo settings take PhotoQuality's rule", model.contains("switch PhotoQuality.prioritization(fast: fast, overlapped: false")
          && model.contains("case .quality: settings.photoQualityPrioritization = .quality"))
    // One exception (build 13, Design/Bracketing.md): an exposure bracket asks for speed (no multi-frame fusion of
    // brackets; each photo keeps its own exposure for a later merge). MeteringCheck checks that line itself.
    check("source: no other place sets a shot's prioritization (bracket's speed aside)",
          model.components(separatedBy: "settings.photoQualityPrioritization = .").count == 4
          && model.components(separatedBy: "// iOS: brackets get no multi-frame processing; speed is always allowed").count == 2)
    check("source: quality ceiling at start and after a camera swap", model.components(separatedBy: "maxPhotoQualityPrioritization = .quality").count == 3)
    check("source: a Single takes the person's fast shutter only (Photo default: off => quality)",
          // J15: the RAW in the capture comes from the shot's RAW plan (RawAndResolution.swift); fast is still the person's.
          // Both ways a Single is asked for: at the press (shutter(delay:), Design/Shutter-Delay.md) and in runCapture.
          model.components(separatedBy: "let fast = fastShutter\n").count == 3
          && model.contains("photo = await startPhoto(raw: singleRaw.inCapture != nil, fast: fast,")
          && model.contains("beginPhoto(raw: plan.inCapture != nil, fast: fast,"))
    check("source: PHOTO_QUALITY logged per shot and for the output", model.contains("CaptureDiagnostics.mark(PhotoQuality.line(")
          && model.contains("photo output [PHOTO_QUALITY]"))
    check("source: constituent photos never forced", !model.contains("isVirtualDeviceConstituentPhotoDeliveryEnabled = true"))
    // Video settings (Design/Video-Settings.md, feat/videosettings): the one forced format is Video mode's, set in
    // applyVideoFormat; leaving Video mode puts the .photo preset back, so photos always come from the photo format.
    check("source: session preset .photo, a forced active format only in Video mode", model.contains("session.sessionPreset = .photo")
          && model.components(separatedBy: "activeFormat = ").count == 2
          && model.contains("if d.activeFormat != format { d.activeFormat = format }")
          && model.contains("if self.session.canSetSessionPreset(.photo) { self.session.sessionPreset = .photo }"))
}

// A tap in Scope at infinity says on screen what it did (build 13 device regression 2026-12-31: overlays-remote found no
// message after its picture tap; the manual-focus tap had always said "Manual focus kept").
do {
    if let at = model.range(of: "if scopeTapSetsExposureOnly() {") {
        // Up to the branch's own return (the next tap branch starts with "if tapAction == .exposureOnly").
        let rest = String(model[at.lowerBound...])
        let block = rest.range(of: "if tapAction == .exposureOnly").map { String(rest[..<$0.lowerBound]) } ?? String(rest.prefix(1500))
        check("scope tap at infinity: message when exposure is set", block.contains("show(\"Exposure set here – focus stays at infinity\")"))
        check("scope tap at infinity: message when exposure is manual", block.contains("show(\"Focus stays at infinity – exposure is manual\")"))
        // And logs what it did in the words every tap branch uses (regression 2, 2026-12-31: settings.sh counted
        // "0 exposure taps" because this branch logged only its message). The log line comes before exposeAt.
        let logged = block.range(of: "\"exposure set there\""), exposed = block.range(of: "exposeAt(point)")
        check("scope tap at infinity: logs \"exposure set there\" before setting it",
              logged != nil && exposed != nil && logged!.lowerBound < exposed!.lowerBound
              && block.contains("\"exposure is manual, nothing set\""))
        // Every exposeAt(point) in tapToFocus has an "exposure set there" log line in its branch.
        if let t = model.range(of: "func tapToFocus(atDevicePoint point: CGPoint) {"),
           let end = model[t.upperBound...].range(of: "\n    func ") {
            let body = String(model[t.upperBound..<end.lowerBound])
            let exposes = body.components(separatedBy: "exposeAt(point)").count - 1
            let says = body.components(separatedBy: "exposure set there").count - 1
            check("tapToFocus: every exposeAt has an \"exposure set there\" line (\(exposes) exposeAt, \(says) lines)", exposes >= 1 && says >= exposes - 1)
        } else { check("tapToFocus found", false) }
    } else { check("scope tap at infinity: block found", false) }
}

print(failures == 0 ? "ScopeModeCheck: all passed" : "ScopeModeCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
