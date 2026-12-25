//
// File: DigiScope/WhiteBalanceGainLimits.swift
// Description: Keeps white-balance gains inside the range the camera accepts (1 ... maxWhiteBalanceGain) before they are
//              handed back to AVFoundation. temperatureAndTintValues(for:) and setWhiteBalanceModeLocked(with:) raise an
//              Objective-C exception (uncatchable in Swift, the app aborts) for any gain outside that range. The camera's
//              own live gains can be: build 1.1.0 (8) crashed ~4 s after every launch on an iPhone 13 (iOS 27.2.1,
//              2026-12-25 22:37) converting deviceWhiteBalanceGains in the gains observer. Pure, so it is checked on a
//              Mac (Tools/WhiteBalance/WhiteBalanceGainCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iPhone 13 crash)
// Created: 2026-12-25
//

import Foundation

enum WhiteBalanceGainLimits {
    struct Result: Equatable {
        var red: Float, green: Float, blue: Float
        /// True when any gain was moved (or was not a number): the caller logs it.
        var adjusted: Bool
    }

    /// Each gain limited to 1 ... maxGain; a gain that is not a number becomes 1. A maxGain below 1 (never seen; would
    /// make the range empty) is treated as 1.
    static func clamp(red: Float, green: Float, blue: Float, maxGain: Float) -> Result {
        let top = maxGain.isFinite ? max(1, maxGain) : 1
        func one(_ g: Float) -> Float { g.isNaN ? 1 : max(1, min(top, g)) }
        let r = one(red), g = one(green), b = one(blue)
        return Result(red: r, green: g, blue: b, adjusted: r != red || g != green || b != blue)
    }
}
