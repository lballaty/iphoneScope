//
// File: DigiScope/VolumeHold.swift
// Description: Volume-up hold to lock (plan J6, research R5; Design/Volume-Hold-Lock.md). A short press of volume up
//              stays the shutter (a Bluetooth clicker sends volume up: it keeps working); holding volume up for 0.5 s
//              toggles the focus and exposure lock (the same AE/AF lock as the hold on the live picture, at the
//              picture's centre). Volume down and Camera Control are unchanged. The rules here are pure (Foundation
//              only) so Tools/VolumeHold/VolumeHoldCheck checks them on a Mac; the same rules on Android
//              (VolumeHold.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 merge): SideButtonsChoice, Shoot → More…'s one "Side buttons" row (Off / Photo / Photo + hold lock)
//

import Foundation

enum VolumeHold {
    /// The hold that toggles the lock, as every other hold in the app (Design/Press-And-Hold.md).
    static let holdSeconds = 0.5
    /// "Hold volume up to lock focus and exposure" (this phone's setting, on by default).
    static let enabledKey = "volumeUpHoldLock"

    /// What the end of a volume-up press does.
    enum Release: String, Equatable {
        /// Shorter than the hold: the photo, exactly as a press did before.
        case shutter
        /// The hold already toggled the lock while the button was down: nothing more.
        case nothingHoldDone = "nothing (the hold already toggled the lock)"
        /// Held past the hold but the hold's timer had not run yet (a busy main thread): the lock now.
        case toggleLockLate = "lock toggled at release (the hold's timer had not run)"
    }

    /// Whether a press of volume up waits for a hold: the setting is on and mounting mode is off (in mounting mode the
    /// press goes where it always went, which logs it as ignored). With false the press is exactly as before.
    static func armsHold(enabled: Bool, mounting: Bool) -> Bool { enabled && !mounting }

    /// The end of a press that waited for a hold.
    static func release(heldSeconds: Double, holdFired: Bool) -> Release {
        if holdFired { return .nothingHoldDone }
        return heldSeconds >= holdSeconds ? .toggleLockLate : .shutter
    }

    /// What toggling does, from the lock now on (HoldLockPlan's raw value, nil: none).
    enum Step: String, Equatable {
        /// No lock: AE/AF lock at the picture's centre (in manual focus or exposure only the automatic one).
        case lock = "lock at the centre"
        /// Focus and exposure locked: both back to continuous auto.
        case unlockBoth = "unlock: focus and exposure back to auto"
        /// Focus only was locked (exposure manual): focus back to auto, the manual exposure kept.
        case autoFocus = "unlock: focus back to auto, manual exposure kept"
        /// Exposure only was locked (focus manual or held by the focus helper): exposure back to auto, the focus kept.
        case autoExposure = "unlock: exposure back to auto, focus kept"
    }

    static func toggle(currentLock: String?) -> Step {
        switch currentLock {
        case "both": return .unlockBoth
        case "focusOnly": return .autoFocus
        case "exposureOnly": return .autoExposure
        default: return .lock
        }
    }

    /// The always-on log line, with the press's length in milliseconds.
    static func logLine(_ what: String, heldSeconds: Double, outcome: String) -> String {
        "side button: volume up \(what) after \(Int((heldSeconds * 1000).rounded())) ms [VOLUME_HOLD] – \(outcome)"
    }
}

/// Shoot → More… "Side buttons": Off / Photo / Photo + hold lock, one row for the two settings ("Side buttons take a
/// photo" and VolumeHold.enabledKey); build 13 layout fix after J6 (two switches did not fit the More… card at 320 pt on
/// Android). The same as Android's SideButtonsChoice.
enum SideButtonsChoice {
    static func index(sideButtons: Bool, volumeHold: Bool) -> Int {
        !sideButtons ? 0 : (!volumeHold ? 1 : 2)
    }

    /// The two settings for a choice; Off keeps the hold setting as it was, for when the buttons come back on.
    static func settings(_ index: Int, volumeHoldNow: Bool) -> (sideButtons: Bool, volumeHold: Bool) {
        switch index {
        case 0: return (false, volumeHoldNow)
        case 1: return (true, false)
        default: return (true, true)
        }
    }
}
