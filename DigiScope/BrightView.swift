//
// File: DigiScope/BrightView.swift
// Description: Bright view (build 5): brightens the live pictures on both phones by +1 to +4 stops, so a dim night
//              scene, a faint planet or the Milky Way can be framed. On-screen only: photos and videos are never
//              touched (the capture paths do not call this; the Mac check confirms the picture adjustments alone
//              give the same result with or without it). Applied in linear light (Core Image's exposure filter),
//              so +1 stop doubles the light, as a longer exposure would.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import CoreImage

enum BrightView {
    /// Stops offered (0 = off).
    static let range = 0...4

    static func clamped(_ stops: Int) -> Int { min(max(stops, range.lowerBound), range.upperBound) }

    /// The live frame brightened by `stops` (0: unchanged, the same image).
    static func apply(_ image: CIImage, stops: Int) -> CIImage {
        let s = clamped(stops)
        guard s > 0 else { return image }
        return image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: Double(s)])
    }

    /// "Bright +2" for chips and logs; nil when off.
    /// The chip's text on screen ("Bright +2"), in the phone's language; `label` stays English for the log.
    static func shownLabel(_ stops: Int) -> LocalizedStringResource {
        let s = clamped(stops)
        return s > 0 ? LocalizedStringResource("Bright +\(s)", comment: "Bright view chip: screen brightened by this many stops")
            : LocalizedStringResource("off", comment: "Bright view: off")
    }

    static func label(_ stops: Int) -> String? {
        let s = clamped(stops)
        return s > 0 ? "Bright +\(s)" : nil
    }
}
