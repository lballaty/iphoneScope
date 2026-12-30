//
// File: DigiScope/MacroRules.swift
// Description: Macro where possible (release plan J16, operator HIGH 2026-12-30) and the autofocus range limit (J17,
//              research R6). Pure (Foundation only), so Tools/Macro/MacroCheck checks them on the Mac:
//                - MacroRules.capability: from the back camera's lenses as the phone reports them at run time (lens kind,
//                  closest focus in mm, autofocus or not), never from a model list: an ultra wide that autofocuses at
//                  closeFocusMaxMM or closer is a macro lens (iPhone 13 Pro and later Pro, iPhone 16 and later); any
//                  other phone gets "the main lens at its closest focus" with peaking;
//                - MacroRules.allowed: No scope only (one lens is a core rule of Scope; the lens is never switched there);
//                - MacroRules.ultraWideZoom: the digital crop that frames the ultra wide like the main lens (as Apple's
//                  Camera does), clamped to the camera's zoom range;
//                - FocusRange: Full / Near / Far, the range in effect per mode and with Macro, iOS's restriction name;
//                - MacroLog / FocusRangeLog: the always-on log lines, each with a code ("[MACRO]", "[FOCUS_RANGE]").
//              Same names, numbers and log lines as Android (MacroRules.kt). Design/Macro.md, Design/Focus-Range-Limit.md.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
// Created: 2026-12-30
//

import Foundation

// MARK: - Macro

enum MacroRules {
    /// An ultra wide counts as a macro lens when it autofocuses and its closest focus is this close or closer (mm). Apple
    /// reports 20 mm-class values for the iPhone 13 Pro's ultra wide and 100-200 mm for main lenses; a fixed-focus ultra
    /// wide (iPhone 11-13, 15) has no autofocus, so it never counts, whatever distance it reports.
    static let closeFocusMaxMM = 50.0

    /// One back lens as the camera reports it. `minFocusMM` <= 0: not reported (AVCaptureDevice.minimumFocusDistance
    /// is -1 when unknown).
    struct Lens: Equatable {
        var kind: ScopeLens.Kind
        var minFocusMM: Double
        var autofocus: Bool
    }

    /// How Macro is done on this phone.
    enum Plan: String, Codable, Equatable {
        /// The ultra wide at close focus, cropped to frame like the main lens.
        case ultraWide
        /// No macro lens: the main lens at its closest focus, with peaking.
        case mainClosest
    }

    struct Capability: Equatable {
        var plan: Plan
        /// The ultra wide's closest focus (mm) when it has one that was reported.
        var ultraWideMinMM: Double?
        /// The main lens's closest focus (mm) when reported.
        var mainMinMM: Double?
        /// Why the ultra wide is not used (log only): "no ultra wide", "ultra wide is fixed focus",
        /// "ultra wide focuses only to 120 mm"; nil when it is.
        var whyNotUltraWide: String?
    }

    /// The plan from the lenses the camera reports (run time, no model list).
    static func capability(lenses: [Lens]) -> Capability {
        let main = lenses.first { $0.kind == .wide }
        let mainMM = main.flatMap { $0.minFocusMM > 0 ? $0.minFocusMM : nil }
        guard let uw = lenses.first(where: { $0.kind == .ultraWide }) else {
            return Capability(plan: .mainClosest, ultraWideMinMM: nil, mainMinMM: mainMM, whyNotUltraWide: "no ultra wide")
        }
        let uwMM = uw.minFocusMM > 0 ? uw.minFocusMM : nil
        guard uw.autofocus else {
            return Capability(plan: .mainClosest, ultraWideMinMM: uwMM, mainMinMM: mainMM, whyNotUltraWide: "ultra wide is fixed focus")
        }
        guard let mm = uwMM else {
            return Capability(plan: .mainClosest, ultraWideMinMM: nil, mainMinMM: mainMM, whyNotUltraWide: "ultra wide closest focus not reported")
        }
        guard mm <= closeFocusMaxMM else {
            return Capability(plan: .mainClosest, ultraWideMinMM: mm, mainMinMM: mainMM,
                              whyNotUltraWide: String(format: "ultra wide focuses only to %.0f mm", mm))
        }
        // Closer than the main lens too (a main lens that already focuses closer gives nothing new).
        if let mainMM, mm >= mainMM {
            return Capability(plan: .mainClosest, ultraWideMinMM: mm, mainMinMM: mainMM,
                              whyNotUltraWide: String(format: "ultra wide (%.0f mm) no closer than the main lens (%.0f mm)", mm, mainMM))
        }
        return Capability(plan: .ultraWide, ultraWideMinMM: mm, mainMinMM: mainMM, whyNotUltraWide: nil)
    }

    /// Macro is a No scope setting only: Scope keeps its one lens and its focus rule.
    static func allowed(_ mode: ScopeMode) -> Bool { mode == .noScope }

    /// The camera's zoom that frames the ultra wide like the main lens at `userZoom` (1x = the main lens's framing), as
    /// Apple's Camera crops its macro picture. `wideFactor`: the camera's zoom of the main lens (2 on a triple camera).
    /// Never below the ultra wide's full picture (1) nor above the camera's maximum.
    static func ultraWideZoom(userZoom: Double, wideFactor: Double, maxDeviceZoom: Double) -> Double {
        let wanted = max(userZoom, 1) * max(wideFactor, 1)
        return max(1, min(wanted, max(maxDeviceZoom, 1)))
    }

    /// The main lens's closest position (AVCaptureDevice lensPosition 0 = closest).
    static let closestLensPosition: Float = 0

    /// How the main-lens plan reaches close focus.
    enum MainFocus: String, Equatable {
        /// Focus locked at the closest position.
        case lockedClosest
        /// The camera cannot lock a lens position (a virtual camera such as the iPhone 12/13's Back Dual Wide, device run
        /// 2026-12-30): continuous autofocus limited to Near is the closest focus helper there.
        case autofocusNear
    }

    static func mainClosestFocus(lensLockSupported: Bool) -> MainFocus { lensLockSupported ? .lockedClosest : .autofocusNear }

    /// The self-check's verdict from what the device reads back. Ultra wide plan: the ultra wide streams. Main-lens plan:
    /// the main lens streams, and either the lens is at its closest (locked), or autofocus is continuous with the Near
    /// restriction (or the camera takes no restriction).
    static func selfCheckOK(plan: Plan, lens: ScopeLens.Kind, lensPosition: Float, focus: MainFocus?, continuousAF: Bool,
                            restriction: String) -> Bool {
        switch plan {
        case .ultraWide: return lens == .ultraWide
        case .mainClosest:
            guard lens == .wide else { return false }
            switch focus ?? .lockedClosest {
            case .lockedClosest: return lensPosition <= 0.02
            case .autofocusNear: return continuousAF && (restriction == "near" || restriction == "unsupported")
            }
        }
    }

    /// The plan's word in the state and the log.
    static func planWord(_ plan: Plan) -> String { plan.rawValue }
}

// MARK: - Focus range limit (R6)

enum FocusRange: String, CaseIterable, Codable {
    case full, near, far

    /// A stored or sent value; nil or unknown reads as full (no limit, today's behaviour).
    static func from(_ raw: String?) -> FocusRange { raw.flatMap(FocusRange.init(rawValue:)) ?? .full }

    /// The setting is offered in No scope only (Scope holds focus at infinity, ScopeFocusRule).
    static func offered(_ mode: ScopeMode) -> Bool { mode == .noScope }

    /// The range the camera is given: Scope none (its focus is at infinity); No scope with Macro on, near (a close
    /// subject); otherwise the person's choice.
    static func effective(chosen: FocusRange, mode: ScopeMode, macroOn: Bool) -> FocusRange {
        guard mode == .noScope else { return .full }
        return macroOn ? .near : chosen
    }

    /// iOS: AVCaptureDevice.AutoFocusRangeRestriction's name for the range (".none", ".near", ".far"). Apple: autofocus
    /// "primarily" searches that range, so it is a hint (developers report it can still settle outside it).
    var iosRestriction: String {
        switch self {
        case .full: return "none"
        case .near: return "near"
        case .far: return "far"
        }
    }

    /// English, for the setup record and the log.
    var recordName: String {
        switch self {
        case .full: return "Full"
        case .near: return "Near"
        case .far: return "Far"
        }
    }

    // Android's app-side limit (Camera2 has no range restriction; MacroRules.kt applies it, numbers shared here so both
    // design notes quote one source). Diopters = 1 / metres.
    /// Far: autofocus that settles nearer than 3 m (above this many diopters) is clamped back to 3 m.
    static let farNearestDiopters = 1.0 / 3.0
    /// Near: autofocus that settles further than 1 m (below this many diopters) is clamped back to 1 m.
    static let nearFurthestDiopters = 1.0
}

// MARK: - Log lines

enum MacroLog {
    static func capability(_ c: MacroRules.Capability, device: String) -> String {
        "[MACRO] capability on \(device): \(c.plan.rawValue) (ultra wide closest \(mm(c.ultraWideMinMM)), main closest \(mm(c.mainMinMM))"
            + (c.whyNotUltraWide.map { "; \($0)" } ?? "") + ")"
    }

    static func onUltraWide(minMM: Double?, deviceZoom: Double, userZoom: Double, lens: String, range: String) -> String {
        String(format: "[MACRO] on: ultra wide at close focus (closest %@), crop %.2fx (user zoom %.2f), lens now %@, lens locked, autofocus continuous, range %@",
               mm(minMM), deviceZoom, userZoom, lens, range)
    }

    static func onMainClosest(minMM: Double?, why: String?, focus: MacroRules.MainFocus, peakingTurnedOn: Bool) -> String {
        let how = focus == .lockedClosest
            ? String(format: "lens %.3f locked", MacroRules.closestLensPosition)
            : "autofocus limited to near (this camera cannot lock a lens position)"
        return String(format: "[MACRO] on: closest focus of the main lens (closest %@; this phone has no macro lens%@), %@, peaking %@",
                      mm(minMM), why.map { ": \($0)" } ?? "", how, peakingTurnedOn ? "turned on" : "already on")
    }

    static func off(plan: MacroRules.Plan, reason: String, focusBack: String) -> String {
        "[MACRO] off (\(reason)): was \(plan.rawValue), focus back to \(focusBack), lens switching back to the usual rule"
    }

    static func refused(reason: String, by source: String) -> String {
        "[MACRO] refused (\(reason)), asked by \(source)"
    }

    static func selfCheck(plan: MacroRules.Plan, lens: String, deviceZoom: Double, lensPosition: Float, ok: Bool) -> String {
        String(format: "[MACRO] self-check %@: plan %@, lens %@, camera zoom %.2f, lens position %.3f",
               ok ? "PASS" : "FAIL", plan.rawValue, lens, deviceZoom, lensPosition)
    }

    static func mm(_ v: Double?) -> String { v.map { String(format: "%.0f mm", $0) } ?? "not reported" }
}

enum FocusRangeLog {
    /// Each apply, with what the camera now says (iOS reads the restriction back).
    static func applied(chosen: FocusRange, effective: FocusRange, mode: ScopeMode, macroOn: Bool, supported: Bool,
                        readBack: String, reason: String) -> String {
        "[FOCUS_RANGE] \(reason): chosen \(chosen.rawValue), applied \(effective.rawValue) in \(mode.rawValue)"
            + (macroOn ? " (Macro on)" : "")
            + (supported ? ", camera restriction now \(readBack) (a hint to autofocus)" : ", not supported by this camera (autofocus searches the full range)")
    }

    static func chosen(_ r: FocusRange, mode: ScopeMode, by source: String) -> String {
        "[FOCUS_RANGE] set to \(r.rawValue) in \(mode.rawValue), asked by \(source)"
    }

    static func refused(_ r: FocusRange, reason: String, by source: String) -> String {
        "[FOCUS_RANGE] \(r.rawValue) refused (\(reason)), asked by \(source)"
    }
}
