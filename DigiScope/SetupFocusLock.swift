//
// File: DigiScope/SetupFocusLock.swift
// Description: How the loaded-configuration check judges a focus lock on a camera that cannot hold a lens position.
//              Operator's iPhone 13, build 12, 2026-12-31 16:08:19 UTC: a configuration with focus locked at 1.0 and
//              the ultra wide was loaded in No scope; the camera (No scope's virtual camera) refused ("focus set to lens
//              1.0 refused: this camera can't lock a lens position"), the check logged "check FAIL – app: focus;
//              camera: focus auto" and told the user "the camera did not take focus – load it again", which can never
//              help on that camera. Now that case is not a failure: it is logged as [SETUP_FOCUS_UNSUPPORTED] and the
//              user is told focus stays automatic on this camera. Foundation only: Tools/Setups/SetupFocusLockCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//         worktree-agent-afcdf55e167454309, build 13 hot-phone crash log review)
// Created: 2026-12-31
//

import Foundation

enum SetupFocusLock {
    struct Verdict: Equatable {
        /// The camera-side failure to report ("camera: focus auto 0.0"), nil when there is none.
        var failure: String?
        /// The configuration locks the focus but this camera cannot hold a lens position: not a failure, said instead.
        var unsupported: Bool
    }

    /// `expectedLens`: the configuration's locked lens position (nil: focus automatic). The rest is the camera's readback.
    static func judge(expectedLens: Float?, canLockLens: Bool, focusLocked: Bool, lens: Float) -> Verdict {
        guard let expected = expectedLens else {
            return Verdict(failure: focusLocked ? "camera: focus still locked" : nil, unsupported: false)
        }
        if !canLockLens { return Verdict(failure: nil, unsupported: true) }
        let off = !focusLocked || abs(lens - expected) > 0.02
        return Verdict(failure: off ? "camera: focus \(focusLocked ? "locked" : "auto") \(lens)" : nil, unsupported: false)
    }

    /// The app-side differences without "focus" when the camera cannot hold a lens position (the app falls back to auto).
    static func appDifferences(_ differences: [String], unsupported: Bool) -> [String] {
        unsupported ? differences.filter { $0 != "focus" } : differences
    }

    /// The always-on line for the unsupported case.
    static func unsupportedLine(name: String, expectedLens: Float) -> String {
        String(format: "setups: configuration “%@”: focus lock %.3f not taken – this camera can't hold a lens position, focus stays automatic [SETUP_FOCUS_UNSUPPORTED]",
               name, expectedLens)
    }
}
