//
// File: DigiScope/PictureChecks.swift
// Description: The live-picture checks behind four always-on log lines and notes (lead additions 2026-12-11
//              18:17 and 18:24, after a night where the picture went black and smeared with nothing on screen
//              or in a log to say why). Free of UIKit so the decisions are tested on the Mac
//              (Tools/LogTests/run.sh):
//              - DarkPictureWatch: mean brightness of the live picture below 0.06 (0–1) for 2 s is "very dark";
//                back above 0.10 for 1 s clears it. darkCause names the settings that explain it.
//              - FrameRateWatch: live frames counted per second; below 5 fps for 2 s is "slow".
//              - LongShutter: a shutter of 1/4 s or longer makes the live picture update slowly.
//              - LensLockWatch: the lens moving while focus is locked, other than a move the app asked for in
//                the last 1.5 s, is an anomaly (logged as a warning with old and new positions).
//              - meanLuma: average of a sparse grid of 8-bit samples (the Y plane of the camera's frames).
//              - MeterWatch: manual or locked exposure far below the camera's meter (worker-steady's low-light
//                warning, ExposureProbe.swift), with its self-check against the measured brightness.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
//

import Foundation

enum PictureChecks {
    /// Average of a grid of `columns` × `rows` 8-bit samples (0–1). `fullRange` false: video range
    /// (16–235) is stretched to 0–1. Returns nil for an empty picture.
    static func meanLuma(base: UnsafeRawPointer, width: Int, height: Int, bytesPerRow: Int,
                         bytesPerSample: Int = 1, sampleOffset: Int = 0, fullRange: Bool = true,
                         columns: Int = 16, rows: Int = 12) -> Double? {
        sampleLight(base: base, width: width, height: height, bytesPerRow: bytesPerRow,
                    bytesPerSample: bytesPerSample, sampleOffset: sampleOffset, fullRange: fullRange,
                    columns: columns, rows: rows)?.mean
    }

    struct Light: Equatable, Sendable {
        let mean: Double
        let clipped: Double
    }

    /// Count samples at 250/255 or above in the same pass. Video-range white is 235, black is 16.
    static func sampleLight(base: UnsafeRawPointer, width: Int, height: Int, bytesPerRow: Int,
                         bytesPerSample: Int = 1, sampleOffset: Int = 0, fullRange: Bool = true,
                         columns: Int = 16, rows: Int = 12) -> Light? {
        guard width > 0, height > 0, columns > 0, rows > 0 else { return nil }
        let threshold = fullRange ? 250 : 231
        var clipped = 0
        var total = 0
        for r in 0..<rows {
            let y = (r * 2 + 1) * height / (rows * 2)
            let row = base + y * bytesPerRow
            for c in 0..<columns {
                let x = (c * 2 + 1) * width / (columns * 2)
                let sample = Int(row.load(fromByteOffset: x * bytesPerSample + sampleOffset, as: UInt8.self))
                total += sample
                if sample >= threshold { clipped += 1 }
            }
        }
        let mean = Double(total) / Double(columns * rows)
        let value = fullRange ? mean / 255 : (mean - 16) / 219
        return Light(mean: min(1, max(0, value)), clipped: Double(clipped) / Double(columns * rows))
    }

    /// The settings that explain a very dark picture, in the user's words ("EV −3, exposure locked").
    /// Empty when none do (auto exposure at EV 0: the scene itself is dark).
    static func darkCause(bias: Float, exposureLocked: Bool, manual: Bool, duration: Double, iso: Float) -> [String] {
        var parts: [String] = []
        if bias <= -0.5 { parts.append(String(format: "EV %@%.1f", bias < 0 ? "−" : "", abs(bias))) }
        if manual {
            parts.append("manual \(shutterText(duration)) ISO \(Int(iso.rounded()))")
        } else if exposureLocked {
            parts.append("exposure locked")
        }
        return parts
    }

    /// "1/250 s", "1/2 s", "1 s", "2.5 s".
    static func shutterText(_ seconds: Double) -> String {
        guard seconds > 0 else { return "? s" }
        if seconds >= 1 { return seconds == seconds.rounded() ? "\(Int(seconds)) s" : String(format: "%.1f s", seconds) }
        return "1/\(Int((1 / seconds).rounded())) s"
    }
}

/// Very dark live picture, with hysteresis.
struct DarkPictureWatch {
    static let darkBelow = 0.06
    static let clearAbove = 0.10
    static let darkFor = 2.0
    static let clearFor = 1.0

    private(set) var isDark = false
    private var since: Double?

    /// Feeds one measurement; returns the new state when it changes.
    mutating func update(mean: Double, at t: Double) -> Bool? {
        let leaning = isDark ? mean > Self.clearAbove : mean < Self.darkBelow
        guard leaning else {
            since = nil
            return nil
        }
        let start = since ?? t
        since = start
        guard t - start >= (isDark ? Self.clearFor : Self.darkFor) else { return nil }
        isDark.toggle()
        since = nil
        return isDark
    }
}

/// Live picture frame rate, counted per second.
struct FrameRateWatch {
    static let slowBelow = 5.0
    static let slowFor = 2

    private(set) var isSlow = false
    private(set) var lastRate = 0.0
    private var windowStart: Double?
    private var frames = 0
    private var slowSeconds = 0
    private var lastFrame: Double?
    /// No frame for this long is the camera paused (background, call), not a slow picture: counting starts again.
    /// Counted as slow, every return to the app showed "Live picture slow (0 fps)" (iPhone 13 outdoors 2026-12-26,
    /// 6 times, each at "app on screen").
    static let pauseGap = 1.5

    /// Counts one frame; once a second, returns (rate, new slow state when it changed).
    mutating func frame(at t: Double) -> (rate: Double, changed: Bool?)? {
        if let last = lastFrame, t - last >= Self.pauseGap {
            windowStart = nil
            slowSeconds = 0
        }
        lastFrame = t
        guard let start = windowStart else {
            windowStart = t
            frames = 0
            return nil
        }
        frames += 1
        let elapsed = t - start
        guard elapsed >= 1 else { return nil }
        let rate = Double(frames) / elapsed
        lastRate = rate
        windowStart = t
        frames = 0
        let slow = rate < Self.slowBelow
        slowSeconds = slow ? slowSeconds + Int(elapsed.rounded(.down)) : 0
        var changed: Bool?
        if slow, !isSlow, slowSeconds >= Self.slowFor {
            isSlow = true
            changed = true
        } else if !slow, isSlow {
            isSlow = false
            changed = false
        }
        return (rate, changed)
    }
}

enum LongShutter {
    static let threshold = 0.25

    static func isLong(_ seconds: Double) -> Bool { seconds >= threshold - 0.0001 }
}

/// The lens moving while focus is locked, other than by the app's own request.
struct LensLockWatch {
    static let requestGrace = 1.5
    static let tolerance: Float = 0.01

    private(set) var baseline: Float?
    private var lastRequest = -Double.infinity

    /// The app asked the lens to move (setFocusModeLocked, autofocus): moves in the next 1.5 s are expected.
    mutating func requested(at t: Double) { lastRequest = t }

    /// Focus became locked at `lens` (or a requested move finished there).
    mutating func locked(at lens: Float) { baseline = lens }

    mutating func unlocked() { baseline = nil }

    /// The lens is now at `lens`. Returns (old, new) when it moved while locked without a request.
    mutating func moved(to lens: Float, locked: Bool, at t: Double) -> (old: Float, new: Float)? {
        guard locked, let old = baseline else { return nil }
        if t - lastRequest < Self.requestGrace {
            baseline = lens
            return nil
        }
        guard abs(lens - old) > Self.tolerance else { return nil }
        baseline = lens
        return (old, lens)
    }
}

/// Manual or locked exposure far below the camera's meter (worker-steady ef9f8e4, brought to main 2026-12-12):
/// more than 3 stops below for 2 s warns; above −2 stops, or in auto, clears (hysteresis, so it doesn't flicker).
struct MeterWatch {
    static let farBelow: Float = 3
    static let clearAbove: Float = 2
    static let warnAfter = 2.0

    private(set) var farSince: Double?

    struct Change: Equatable {
        /// It has just gone far below (log the details).
        var started = false
        /// Show the warning with this many stops (rounded).
        var warnStops: Int?
        /// It was far below and is fine again (clear the warning).
        var cleared = false
    }

    /// Once a second: `fixed` is manual or locked exposure, `offset` the camera's exposureTargetOffset (EV).
    mutating func update(fixed: Bool, offset: Float, at t: Double) -> Change {
        var change = Change()
        if fixed && offset.isFinite && offset < -Self.farBelow {
            if farSince == nil {
                farSince = t
                change.started = true
            }
            if let since = farSince, t - since >= Self.warnAfter {
                change.warnStops = Int((-offset).rounded())
            }
        } else if !fixed || !offset.isFinite || offset > -Self.clearAbove {
            change.cleared = farSince != nil
            farSince = nil
        }
        return change
    }

    /// Self-check: the meter says the picture is 4+ stops too dark, yet the picture itself is bright (over 25 %
    /// mean): one of the two readings is wrong.
    static func contradicts(stops: Int, brightness: Double?) -> Bool {
        guard let brightness else { return false }
        return stops >= 4 && brightness > 0.25
    }
}
