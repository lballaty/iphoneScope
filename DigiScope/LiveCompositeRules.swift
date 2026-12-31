//
// File: DigiScope/LiveCompositeRules.swift
// Description: Watch a long exposure build up (J18, research R9; Design/Live-Long-Exposure.md): the rules, Foundation
//              only, so they run on a Mac (Tools/LiveComposite/LiveCompositeCheck) and match the Android
//              LiveCompositeRules.kt number for number. Which runs show a running result and with which blend, when the
//              preview is rendered (at most once a second, only when a new frame was combined), its size, the label's
//              time text, and the refresh-gap tracker behind the "no more than one render a second" self-check.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18)
// Created: 2026-12-30
//

import Foundation

enum LiveCompositeRules {
    /// The runs that show their result building up.
    enum Kind: String, Codable, CaseIterable {
        case longExposure, stack, longStack, starTrails

        var blend: Blend { self == .starTrails ? .lighten : .mean }
        /// For the log (the screen uses localized texts).
        var logName: String {
            switch self {
            case .longExposure: return "Long exposure"
            case .stack: return "Stack (12 frames)"
            case .longStack: return "long stack"
            case .starTrails: return "star trails"
            }
        }
    }

    enum Blend: String, Codable {
        /// The running mean: Long exposure (the ND look) and Stack.
        case mean
        /// The brightest each pixel has been: star trails (the live composite).
        case lighten
    }

    /// At most one preview render this often (seconds).
    static let refreshSeconds = 1.0
    /// Timers and frame arrival jitter: a render this much early still counts as on time.
    static let tolerance = 0.02
    /// The self-check: no two renders closer than this.
    static let shortestAllowedGap = 0.98
    /// The preview's long side, pixels (never enlarged).
    static let previewLongSide = 960.0
    /// JPEG quality of the preview sent to the remote.
    static let remoteJPEGQuality = 0.5

    /// Whether to render now: something new was combined and, unless this is the first render, a second has passed.
    static func shouldRefresh(now: Double, lastRefresh: Double?, newFramesSinceLast: Int) -> Bool {
        guard newFramesSinceLast > 0 else { return false }
        guard let lastRefresh else { return true }
        return now - lastRefresh >= refreshSeconds - tolerance
    }

    /// The preview size for a picture of `width` x `height` (long side 960 px at most, rounded, at least 1).
    static func previewSize(width: Double, height: Double) -> (width: Int, height: Int) {
        let long = max(width, height)
        guard long > 0 else { return (0, 0) }
        let scale = min(1, previewLongSide / long)
        return (max(1, Int((width * scale).rounded())), max(1, Int((height * scale).rounded())))
    }

    /// The scale that takes a picture to its preview size.
    static func previewScale(width: Double, height: Double) -> Double {
        let long = max(width, height)
        return long > 0 ? min(1, previewLongSide / long) : 1
    }

    /// Elapsed time for the label: "m:ss", "h:mm:ss" from one hour.
    static func elapsedText(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        let h = s / 3600, m = (s % 3600) / 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }

    /// Bytes of one RGBA8 preview picture (for the log and the design note's cost).
    static func previewBytes(width: Int, height: Int) -> Int { width * height * 4 }

    /// Refresh gaps of one run, for the end line and the self-check.
    struct Tracker {
        private(set) var refreshes = 0
        private(set) var last: Double?
        private(set) var shortestGap: Double?
        private(set) var totalRenderMS = 0.0

        /// Records a render at `time` that took `renderMS`; returns the gap since the previous one.
        @discardableResult
        mutating func record(at time: Double, renderMS: Double) -> Double? {
            let gap = last.map { time - $0 }
            if let gap { shortestGap = min(shortestGap ?? gap, gap) }
            last = time
            refreshes += 1
            totalRenderMS += renderMS
            return gap
        }

        var averageRenderMS: Double { refreshes > 0 ? totalRenderMS / Double(refreshes) : 0 }
        /// No two renders closer than `shortestAllowedGap` (fewer than two renders pass).
        var cadenceKept: Bool { (shortestGap ?? .infinity) >= LiveCompositeRules.shortestAllowedGap }
    }

    /// The preview shows what will be saved: its mean within this of the result's mean (mean runs).
    static let previewMeanTolerance = 0.03
}

/// The state the remote gets while a run builds up (optional in the state, so older remotes ignore it).
struct LiveCompositeState: Codable, Equatable {
    var kind: LiveCompositeRules.Kind
    var blend: LiveCompositeRules.Blend
    var frames: Int
    var elapsedSeconds: Double
}
