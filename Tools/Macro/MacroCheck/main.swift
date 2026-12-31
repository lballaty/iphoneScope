//
// File: Tools/Macro/MacroCheck/main.swift
// Description: Checks Macro (J16, Design/Macro.md) and the autofocus range limit (J17, Design/Focus-Range-Limit.md) on a
//              Mac: the capability rule from the lenses a phone reports (iPhone 13 Pro-like with a 20 mm autofocus ultra
//              wide; iPhone 12/13-like with a fixed-focus ultra wide; iPhone Air-like with the main lens only; an ultra
//              wide that reports no distance or is no closer than the main lens; the 50 mm edge), Scope vs No scope
//              (Macro and the range offered in No scope only; the lens never switched in Scope, Macro holding it in No
//              scope), the crop to the main lens's framing, the range in effect (Scope none, Macro forces near), iOS's
//              restriction names, the Android edges, setMacro / setFocusRange refused while mounting, the log lines.
//              Then a scan of the app's source: the lens lock takes Macro, a switch to Scope ends Macro, the restriction is
//              set only where supported, the Macro button and the range are shown in No scope only, the fallback message
//              is in the catalog with Czech. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/MacroCheck Tools/Macro/MacroCheck/main.swift DigiScope/MacroRules.swift \
//                     DigiScope/ScopeMode.swift DigiScope/QuickSettings.swift DigiScope/ReadyMadeConfigurations.swift \
//                     DigiScope/MountingMode.swift DigiScope/ScopeFocusRule.swift DigiScope/ScopeModeSettings.swift
//              Run:   /tmp/MacroCheck DigiScope      (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
// Created: 2026-12-30
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
typealias L = MacroRules.Lens

// MARK: Capability (from what the camera reports, not a model list)

let pro13 = [L(kind: .ultraWide, minFocusMM: 20, autofocus: true), L(kind: .wide, minFocusMM: 150, autofocus: true),
             L(kind: .telephoto, minFocusMM: 400, autofocus: true)]
let c1 = MacroRules.capability(lenses: pro13)
check("close-focus autofocus ultra wide (iPhone 13 Pro-like): ultra wide plan", c1.plan == .ultraWide && c1.ultraWideMinMM == 20 && c1.mainMinMM == 150, "\(c1)")

let iphone12 = [L(kind: .ultraWide, minFocusMM: 200, autofocus: false), L(kind: .wide, minFocusMM: 120, autofocus: true)]
let c2 = MacroRules.capability(lenses: iphone12)
check("fixed-focus ultra wide (iPhone 12/13-like): main lens at its closest", c2.plan == .mainClosest && c2.whyNotUltraWide == "ultra wide is fixed focus", "\(c2)")

let fixedButClaimsClose = [L(kind: .ultraWide, minFocusMM: 20, autofocus: false), L(kind: .wide, minFocusMM: 120, autofocus: true)]
check("a fixed-focus ultra wide never counts, whatever distance it reports", MacroRules.capability(lenses: fixedButClaimsClose).plan == .mainClosest)

let air = [L(kind: .wide, minFocusMM: 150, autofocus: true)]
let c3 = MacroRules.capability(lenses: air)
check("main lens only (iPhone Air-like, simulators): main lens at its closest", c3.plan == .mainClosest && c3.whyNotUltraWide == "no ultra wide", "\(c3)")

let unknown = [L(kind: .ultraWide, minFocusMM: -1, autofocus: true), L(kind: .wide, minFocusMM: 120, autofocus: true)]
check("ultra wide whose closest focus is not reported: main lens", MacroRules.capability(lenses: unknown).plan == .mainClosest)

let edge = [L(kind: .ultraWide, minFocusMM: 50, autofocus: true), L(kind: .wide, minFocusMM: 120, autofocus: true)]
let over = [L(kind: .ultraWide, minFocusMM: 51, autofocus: true), L(kind: .wide, minFocusMM: 120, autofocus: true)]
check("50 mm counts (closeFocusMaxMM)", MacroRules.capability(lenses: edge).plan == .ultraWide)
check("51 mm does not", MacroRules.capability(lenses: over).plan == .mainClosest && MacroRules.capability(lenses: over).whyNotUltraWide == "ultra wide focuses only to 51 mm")

let notCloser = [L(kind: .ultraWide, minFocusMM: 40, autofocus: true), L(kind: .wide, minFocusMM: 35, autofocus: true)]
check("an ultra wide no closer than the main lens gains nothing", MacroRules.capability(lenses: notCloser).plan == .mainClosest)
let mainUnknown = [L(kind: .ultraWide, minFocusMM: 25, autofocus: true), L(kind: .wide, minFocusMM: -1, autofocus: true)]
check("main lens distance not reported: a 25 mm ultra wide still counts", MacroRules.capability(lenses: mainUnknown).plan == .ultraWide)
check("lens order does not matter", MacroRules.capability(lenses: pro13.reversed()).plan == .ultraWide)

// MARK: Scope vs No scope

check("Macro offered in No scope", MacroRules.allowed(.noScope))
check("Macro never in Scope (one lens)", !MacroRules.allowed(.scope))
check("range offered in No scope only", FocusRange.offered(.noScope) && !FocusRange.offered(.scope))
check("Scope: lens never locked or switched by Macro", !ScopeModeRules.lensLocked(mode: .scope, running: false, macro: true))
check("No scope: Macro holds the lens between photos", ScopeModeRules.lensLocked(mode: .noScope, running: false, macro: true))
check("No scope without Macro: automatic between photos (unchanged)", !ScopeModeRules.lensLocked(mode: .noScope, running: false))
check("No scope: a run holds the lens (unchanged)", ScopeModeRules.lensLocked(mode: .noScope, running: true))

// MARK: Crop

check("crop at 1x on a triple camera: camera zoom 2 (the main lens's framing)", MacroRules.ultraWideZoom(userZoom: 1, wideFactor: 2, maxDeviceZoom: 123) == 2)
check("user zoom 2x: camera zoom 4 on the held ultra wide", MacroRules.ultraWideZoom(userZoom: 2, wideFactor: 2, maxDeviceZoom: 123) == 4)
check("below 1x stays at the main lens's framing", MacroRules.ultraWideZoom(userZoom: 0.5, wideFactor: 2, maxDeviceZoom: 123) == 2)
check("clamped to the camera's maximum", MacroRules.ultraWideZoom(userZoom: 50, wideFactor: 2, maxDeviceZoom: 30) == 30)
check("never below the ultra wide's full picture", MacroRules.ultraWideZoom(userZoom: 1, wideFactor: 0.5, maxDeviceZoom: 30) == 1)

// MARK: Range

check("unknown or missing range reads as full", FocusRange.from(nil) == .full && FocusRange.from("sideways") == .full)
check("stored values", FocusRange.allCases.map(\.rawValue) == ["full", "near", "far"])
check("Scope: no range on the camera", FocusRange.effective(chosen: .far, mode: .scope, macroOn: false) == .full)
check("No scope: the chosen range", FocusRange.effective(chosen: .far, mode: .noScope, macroOn: false) == .far)
check("No scope with Macro: near whatever is chosen", FocusRange.effective(chosen: .far, mode: .noScope, macroOn: true) == .near)
check("iOS restriction names", FocusRange.full.iosRestriction == "none" && FocusRange.near.iosRestriction == "near" && FocusRange.far.iosRestriction == "far")
check("Android edges: Far nearer than 3 m, Near beyond 1 m", abs(FocusRange.farNearestDiopters - 1.0 / 3) < 1e-12 && FocusRange.nearFurthestDiopters == 1)

// MARK: Mounting

check("setMacro refused while mounting", MountingRules.refusedCommands.contains("setMacro"))
check("setFocusRange refused while mounting", MountingRules.refusedCommands.contains("setFocusRange"))

// MARK: Log lines

let capLine = MacroLog.capability(c2, device: "Back Dual Wide Camera")
check("capability line", capLine == "[MACRO] capability on Back Dual Wide Camera: mainClosest (ultra wide closest 200 mm, main closest 120 mm; ultra wide is fixed focus)", capLine)
let onUW = MacroLog.onUltraWide(minMM: 20, deviceZoom: 2, userZoom: 1, lens: "ultraWide", range: "near")
check("on (ultra wide) line has lens, distance and crop", onUW.hasPrefix("[MACRO] on: ultra wide at close focus (closest 20 mm), crop 2.00x (user zoom 1.00), lens now ultraWide"), onUW)
let onMain = MacroLog.onMainClosest(minMM: 120, why: "ultra wide is fixed focus", focus: .lockedClosest, peakingTurnedOn: true)
check("on (main lens) line says so", onMain == "[MACRO] on: closest focus of the main lens (closest 120 mm; this phone has no macro lens: ultra wide is fixed focus), lens 0.000 locked, peaking turned on", onMain)
let onNear = MacroLog.onMainClosest(minMM: 120, why: nil, focus: .autofocusNear, peakingTurnedOn: false)
check("on (main lens, virtual camera) says autofocus near", onNear.contains("autofocus limited to near (this camera cannot lock a lens position), peaking already on"), onNear)

// MARK: Main-lens focus and the self-check (iPhone 12 device run 2026-12-30: the Back Dual Wide cannot lock a lens)

check("a camera that locks a lens: locked at the closest", MacroRules.mainClosestFocus(lensLockSupported: true) == .lockedClosest)
check("a virtual camera that cannot: autofocus near", MacroRules.mainClosestFocus(lensLockSupported: false) == .autofocusNear)
check("self-check: locked at 0 passes", MacroRules.selfCheckOK(plan: .mainClosest, lens: .wide, lensPosition: 0, focus: .lockedClosest, continuousAF: false, restriction: "near"))
check("self-check: locked lens left at 0.675 fails", !MacroRules.selfCheckOK(plan: .mainClosest, lens: .wide, lensPosition: 0.675, focus: .lockedClosest, continuousAF: false, restriction: "near"))
check("self-check: autofocus near passes at any lens position", MacroRules.selfCheckOK(plan: .mainClosest, lens: .wide, lensPosition: 0.675, focus: .autofocusNear, continuousAF: true, restriction: "near"))
check("self-check: autofocus without near fails", !MacroRules.selfCheckOK(plan: .mainClosest, lens: .wide, lensPosition: 0.6, focus: .autofocusNear, continuousAF: true, restriction: "far"))
check("self-check: main plan on the ultra wide fails", !MacroRules.selfCheckOK(plan: .mainClosest, lens: .ultraWide, lensPosition: 0, focus: .lockedClosest, continuousAF: false, restriction: "near"))
check("self-check: ultra wide plan needs the ultra wide", MacroRules.selfCheckOK(plan: .ultraWide, lens: .ultraWide, lensPosition: 0.3, focus: nil, continuousAF: true, restriction: "near")
      && !MacroRules.selfCheckOK(plan: .ultraWide, lens: .wide, lensPosition: 0.3, focus: nil, continuousAF: true, restriction: "near"))
check("unreported distance", MacroLog.mm(nil) == "not reported")
let applied = FocusRangeLog.applied(chosen: .far, effective: .far, mode: .noScope, macroOn: false, supported: true, readBack: "far", reason: "set by test")
check("range line with read-back", applied == "[FOCUS_RANGE] set by test: chosen far, applied far in noScope, camera restriction now far (a hint to autofocus)", applied)
let unsupported = FocusRangeLog.applied(chosen: .far, effective: .far, mode: .noScope, macroOn: false, supported: false, readBack: "unsupported", reason: "camera start")
check("range line when not supported", unsupported.hasSuffix("not supported by this camera (autofocus searches the full range)"), unsupported)

// MARK: Source scan

let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
func source(_ name: String) -> String { (try? String(contentsOfFile: "\(dir)/\(name)", encoding: .utf8)) ?? "" }
let model = source("CameraModel.swift"), camera = source("MacroCamera.swift"), panel = source("ControlPanel.swift")
let catalog = source("Localizable.xcstrings")
check("source: the lens lock takes Macro", model.contains("ScopeModeRules.lensLocked(mode: mode, running: running, macro: self.macroLensHeld)"))
check("source: a switch to Scope ends Macro", model.contains("if macroOn { endMacroForModeSwitch(to: mode) }"))
check("source: Macro and the range saved and restored", model.contains("s.macro = macroOn ? true : nil") && model.contains("setMacro(s.macro == true, source: from)") && model.contains("setFocusRange(FocusRange.from(s.focusRange), source: from)"))
check("source: setMacro refuses Scope", camera.contains("guard MacroRules.allowed(scopeMode) else"))
check("source: the restriction is set only where supported", camera.contains("guard d.isAutoFocusRangeRestrictionSupported else { return \"unsupported\" }"))
check("source: capability from the camera's own lenses (minimumFocusDistance, autofocus)", camera.contains("$0.minimumFocusDistance") && camera.contains("isFocusModeSupported(.autoFocus)"))
check("source: Macro button and range in No scope only", panel.contains("let macro = state.macro, ScopeMode.from(state.scopeMode) == .noScope {") && panel.contains("\"macroButton\"") && panel.contains("\"focusRangePicker\""))
check("source: remote commands handled", model.contains("case .setMacro(let on): setMacro(on, source: source)") && model.contains("case .setFocusRange(let raw): setFocusRange(raw: raw, source: source)"))
// The fallback message in the catalog, translated to Czech.
var czech = false
if let data = catalog.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
   let strings = json["strings"] as? [String: Any],
   let entry = strings["Macro: closest focus of the main lens (this phone has no macro lens)"] as? [String: Any],
   let locs = entry["localizations"] as? [String: Any], let cs = locs["cs"] as? [String: Any],
   let unit = cs["stringUnit"] as? [String: Any], unit["state"] as? String == "translated" { czech = true }
check("the fallback message has Czech", czech)

print(failures == 0 ? "MacroCheck: all passed" : "MacroCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
