//
// File: DigiScope/ShutterRules.swift
// Description: The camera phone's shutter rules for photo presses, UIKit-free so the Mac test
//              (Tools/LogTests/ShutterRulesTests.swift) runs the same code CameraModel runs:
//              - when a press is not taken (a timer counting, waiting for steady, Burst/Stack still taking its
//                frames, or full-size photos waiting to be saved up to the memory bound);
//              - which saves count toward that bound: full-size photos do; live frames kept for pre-capture do
//                not (they are already in memory, bounded by the frame ring, and each is saved once);
//              - the pre-capture window of a press: the last N seconds, never frames an earlier press took.
//              Defect (Astro device run 2026-12-14, lead-f0f2ba): with pre-capture 1 s on, the first Single press
//              queued 9 live frames as 9 photos, so the next 7 presses within 0.37 s were refused ("9 photos still
//              being saved"), against the rule that photo presses never wait (df1315b); and each press would have
//              saved the same second of frames again.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05)
// Created: 2026-12-14
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06): PreCaptureClaims (a window is
//               claimed before its frames are fetched: remote presses 1 ms apart took the same frames)
//

import Foundation

enum ShutterRules {
    /// What a save holds in memory.
    enum SaveKind {
        /// Full-size photos from the camera (Single, Burst, Stack, RAW).
        case photos
        /// Live frames already kept in the pre-capture ring.
        case preCaptureFrames
    }

    /// Why a photo press is not taken now; nil: it is taken. A Single press while the previous picture is still
    /// being taken starts another, overlapping capture (field test 2026-12-12); Burst and Stack finish their
    /// frames first. `heldPhotos` counts only the saves that hold the shutter (see `holdsShutter`).
    static func busyReason(countingDown: Bool, waitingForSteady: Bool, capturing: Bool, single: Bool,
                           heldPhotos: Int, limit: Int) -> String? {
        if countingDown { return "timer counting down" }
        if waitingForSteady { return "waiting for steady" }
        if capturing && !single { return "previous picture still being taken" }
        if heldPhotos >= limit { return "\(heldPhotos) photos still being saved" }
        return nil
    }

    /// How many of a save's items count toward the shutter's memory bound.
    static func holdsShutter(_ kind: SaveKind, items: Int) -> Int {
        switch kind {
        case .photos: return items
        case .preCaptureFrames: return 0
        }
    }

    /// The earliest frame time a press at `now` takes for pre-capture: the last `duration` seconds, but only frames
    /// after the newest one an earlier press already took (`previousEnd`), so rapid presses never save a frame twice.
    static func preCaptureStart(now: Double, duration: Double, previousEnd: Double?) -> Double {
        let window = now - duration
        guard let previousEnd else { return window }
        return max(window, previousEnd.nextUp)
    }

    /// The presses' pre-capture windows, claimed in one step (on the camera's main actor) before the frames are
    /// fetched. Final Build 5 device run 2026-12-15 (remote sweep): two presses arrived 1 ms apart and each fetched
    /// the ring before either had recorded what it took, so both saved the same 9 frames (21 frames for 8 presses).
    struct PreCaptureClaims {
        /// The end of the newest window handed out (the press time); nil before the first press.
        private(set) var claimedUpTo: Double?

        /// The window for a press at `now`: from the end of the last one handed out (or `duration` back) to `now`.
        /// Claimed at once, so a press that arrives while an earlier one is still fetching gets only later frames.
        mutating func claim(now: Double, duration: Double) -> (from: Double, to: Double) {
            let from = ShutterRules.preCaptureStart(now: now, duration: duration, previousEnd: claimedUpTo)
            claimedUpTo = max(claimedUpTo ?? now, now)
            return (from, now)
        }
    }
}
