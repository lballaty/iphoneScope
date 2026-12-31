//
// File: DigiScope/SlowShutterRules.swift
// Description: The rules for a slow shutter with a smooth live view (J3, Design/Slow-Shutter.md) and shutter priority with
//              Auto ISO (J14, Design/Shutter-Priority.md). Pure Foundation, checked on a Mac (Tools/SlowShutter/
//              SlowShutterCheck) and the same on Android (SlowShutterRules.kt, SlowShutterRulesTest):
//              - the live view never runs slower than 1/15 s; a slower photo shutter is matched by a higher live ISO;
//              - the press takes the photo shutter once (a still request), or beyond the camera's longest shutter a
//                Long exposure of n frames at that longest, averaged, each frame's ISO raised to keep the brightness;
//              - Auto ISO: the ISO that brings the metered offset to zero within the ceiling, with a dead band and a
//                step limit; the ISO ceiling and Slowest (auto shutter limit) lists;
//              - where a delivered photo goes: only an exposure bracket's request keeps bracketed photos apart (the slow
//                still is a one-photo bracket and is the photo itself; build 13 fix 2026-12-31).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
// Created: 2026-12-30
//

import Foundation

enum SlowShutterRules {
    /// The live view's slowest shutter (operator 2026-12-30): longer frames make it a slide show.
    static let liveSlowest = 1.0 / 15
    /// The longest shutter offered; beyond the camera's own longest it is a Long exposure.
    static let longestOffered = 30.0
    /// Stops beyond 1 s, 1/3 stop apart (seconds).
    static let longStops: [Double] = [1.3, 1.6, 2, 2.5, 3.2, 4, 5, 6, 8, 10, 13, 15, 20, 25, 30]
    /// A delivered photo within this fraction of the asked shutter "kept" it.
    static let keptTolerance = 0.03

    // MARK: Live view

    struct Live: Equatable {
        var duration: Double
        var iso: Double
        /// The live view is darker than the photo by this many stops (the ISO range stopped it); 0 normally.
        var darkerStops: Double
        /// True when the photo's shutter is slower than the live view's.
        var split: Bool
    }

    /// The live view's exposure for a photo shutter `photoDuration` at `photoISO`: the same when it is 1/15 s or faster,
    /// else 1/15 s at an ISO raised by the same stops, within the camera's ISO range.
    static func live(photoDuration: Double, photoISO: Double, minISO: Double, maxISO: Double) -> Live {
        guard photoDuration > liveSlowest * 1.001 else {
            return Live(duration: photoDuration, iso: photoISO, darkerStops: 0, split: false)
        }
        let wanted = photoISO * photoDuration / liveSlowest
        let iso = min(maxISO, max(minISO, wanted))
        return Live(duration: liveSlowest, iso: iso, darkerStops: max(0, log2(wanted / iso)), split: true)
    }

    // MARK: The press

    enum Still: Equatable {
        /// The camera's own exposure is the photo's (1/15 s or faster).
        case live
        /// One still request at this shutter and ISO.
        case single(duration: Double, iso: Double)
        /// A Long exposure: `frames` at `frameDuration`, each at `iso`, averaged; `darkerStops` > 0 when the ISO range
        /// stopped the match.
        case stack(frames: Int, frameDuration: Double, iso: Double, darkerStops: Double)

        var name: String {
            switch self {
            case .live: return "live"
            case .single: return "single"
            case .stack: return "long exposure"
            }
        }
    }

    /// How a press takes a photo at `duration`, `iso` on a camera whose longest shutter is `deviceMax`.
    static func still(duration: Double, iso: Double, deviceMax: Double, minISO: Double, maxISO: Double) -> Still {
        guard duration > liveSlowest * 1.001 else { return .live }
        guard deviceMax > 0, duration > deviceMax * 1.001 else {
            return .single(duration: min(duration, deviceMax > 0 ? deviceMax : duration), iso: min(maxISO, max(minISO, iso)))
        }
        let n = stackFrames(total: duration, frame: deviceMax)
        // Averaged frames: each frame alone must have the photo's brightness (ISO × shutter), so its ISO rises by
        // S / deviceMax; the n frames together gather the light of n × deviceMax ≥ S seconds.
        let wanted = iso * duration / deviceMax
        let frameISO = min(maxISO, max(minISO, wanted))
        return .stack(frames: n, frameDuration: deviceMax, iso: frameISO, darkerStops: max(0, log2(wanted / frameISO)))
    }

    /// Frames of `frame` seconds that make at least `total` seconds (a hair over a whole number does not add a frame).
    static func stackFrames(total: Double, frame: Double) -> Int {
        guard frame > 0, total > 0 else { return 1 }
        return max(1, Int((total / frame - 0.001).rounded(.up)))
    }

    /// True when the delivered exposure kept the asked one.
    static func kept(asked: Double, delivered: Double) -> Bool {
        asked > 0 && abs(delivered - asked) <= asked * keptTolerance
    }

    // MARK: Where a delivered photo goes (PhotoCaptureProcessor)

    /// Where one delivered part of a capture is kept.
    enum PhotoPart: String, Equatable {
        /// The RAW file.
        case raw
        /// The photo itself (CapturedPhoto.processed): what Single, Stack frames, long stacks and the slow still save.
        case processed
        /// One photo of an exposure bracket (CapturedPhoto.bracketParts; Design/Bracketing.md).
        case bracketPart
    }

    /// The slow still is a one-photo AVCapturePhotoBracketSettings, so iOS delivers it as a bracketed photo too; only a
    /// request the exposure bracket made keeps bracketed photos apart. Every other bracketed photo is the photo itself.
    /// (Build 13 iPhone 12 run 2026-12-31: the bracketing merge kept every bracketed photo apart, so the slow still and
    /// every long-stack frame came with no photo: "delivered without readable metadata", Photos error -1, combined 0.)
    static func photoPart(isRaw: Bool, bracketed: Bool, requestIsExposureBracket: Bool) -> PhotoPart {
        if isRaw { return .raw }
        return bracketed && requestIsExposureBracket ? .bracketPart : .processed
    }

    // MARK: Shutter stops

    /// The manual shutter stops offered: the 1/3-stop list up to 1 s, then the long stops up to `longestOffered`; within
    /// the camera's fastest, and (`longExposure` false) no slower than its longest.
    static func photoStops(base: [Double], minDuration: Double, deviceMax: Double, longExposure: Bool) -> [Double] {
        let all = base + longStops.filter { $0 > (base.last ?? 0) * 1.001 }
        let slowest = longExposure ? longestOffered : deviceMax
        return all.filter { $0 >= minDuration * 0.999 && $0 <= slowest * 1.001 }
    }

    // MARK: Auto ISO (shutter priority)

    /// ISO ceilings offered (nil = Max, the camera's highest); the default.
    static let isoCeilings: [Double?] = [400, 800, 1600, 3200, nil]
    static let defaultCeiling: Double? = 1600
    /// The loop's tick, dead band and largest step (EV).
    static let autoISOInterval = 0.5
    static let autoISODeadBand = 1.0 / 6
    static let autoISOMaxStep = 1.5

    struct AutoISO: Equatable {
        var photoISO: Double
        var liveISO: Double
        /// The photo is darker (> 0) or brighter (< 0) than metered by this many stops (ceiling or lowest ISO).
        var shortStops: Double
        var correction: Double
    }

    /// The next ISO from the metered offset (EV, positive = brighter than the target), or nil inside the dead band.
    /// `liveISO`/`liveDuration`: what the live view runs at now; `photoDuration`: the user's shutter.
    static func autoISO(offset: Double, liveISO: Double, liveDuration: Double, photoDuration: Double,
                        ceiling: Double?, minISO: Double, maxISO: Double) -> AutoISO? {
        guard offset.isFinite, liveISO > 0, liveDuration > 0, photoDuration > 0 else { return nil }
        let c = -offset
        guard abs(c) >= autoISODeadBand else { return nil }
        let step = min(autoISOMaxStep, max(-autoISOMaxStep, c))
        let product = liveISO * liveDuration * pow(2, step)
        let top = min(maxISO, ceiling ?? maxISO)
        let photoISO = min(max(minISO, top), max(minISO, product / photoDuration))
        let live = min(maxISO, max(minISO, photoISO * photoDuration / liveDuration))
        return AutoISO(photoISO: photoISO, liveISO: live, shortStops: log2(product / (photoISO * photoDuration)),
                       correction: step)
    }

    /// The metered offset from a live frame's mean luma (0...1, gamma-encoded): Android without a priority mode.
    static func offsetFromLuma(_ meanY: Double) -> Double {
        let linear = pow(max(1e-4, min(1, meanY)), 2.2)
        return min(4, max(-4, log2(linear / 0.18)))
    }

    /// Auto exposure's longest shutter (Slowest): nil = Any, then 1/15 … 1/2000 s.
    static let slowestChoices: [Double?] = [nil, 1.0 / 15, 1.0 / 30, 1.0 / 60, 1.0 / 125, 1.0 / 250, 1.0 / 500, 1.0 / 1000, 1.0 / 2000]

    // MARK: Texts (numbers only) and log lines

    /// "1/500", "0.5", "8" (seconds, without the unit).
    static func secondsText(_ s: Double) -> String {
        guard s > 0 else { return "–" }
        if s < 0.3 { return "1/\(Int((1 / s).rounded()))" }
        let text = String(format: "%.1f", s)
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }

    static func ceilingText(_ c: Double?) -> String { c.map { String(Int($0)) } ?? "Max" }

    static func liveLine(photoDuration: Double, photoISO: Double, live: Live) -> String {
        String(format: "[SLOW_SHUTTER] live view %@ s ISO %.0f for photo %@ s ISO %.0f%@",
               secondsText(live.duration), live.iso, secondsText(photoDuration), photoISO,
               live.darkerStops > 0.05 ? String(format: " (live view %.1f stops darker: ISO range)", live.darkerStops) : "")
    }

    static func autoISOLine(_ a: AutoISO, offset: Double, liveDuration: Double, photoDuration: Double, ceiling: Double?,
                            path: String) -> String {
        String(format: "[AUTO_ISO] metered %+.2f EV, step %+.2f EV: photo %@ s ISO %.0f, live %@ s ISO %.0f, ceiling %@, short %+.2f stops (%@)",
               offset, a.correction, secondsText(photoDuration), a.photoISO, secondsText(liveDuration), a.liveISO,
               ceilingText(ceiling), a.shortStops, path)
    }
}
