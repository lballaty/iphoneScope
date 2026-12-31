//
// File: DigiScope/FrameRateExposure.swift
// Description: The rule for changing the camera's frame durations safely in every exposure state (build 13 regression
//              crash 2026-12-31 03:12:45, iPhone 12: SIGABRT on the session queue in setActiveVideoMaxFrameDuration, which
//              re-applies a custom exposure internally and threw because the held ISO 5804 was above the new video
//              format's maximum 3168). With the exposure custom, the camera's held shutter and ISO are first brought inside
//              the format's ranges and no longer than the longest frame asked; the frame durations are then set with the
//              exposure automatic, and the custom exposure is put back with the safe values. Pure (Foundation only) so the
//              Mac check Tools/VideoSettings/FrameRateExposureCheck can test it; CameraModel.setFrameDurations uses it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes)
// Created: 2026-12-31
//

import Foundation

enum FrameRateExposure {
    /// The custom exposure the camera may hold while the frame durations change.
    struct Plan: Equatable {
        var duration: Double
        var iso: Float
        /// True when the held values had to change (logged, warning level).
        var changed: Bool
    }

    /// The held shutter `duration` and `iso` brought inside the format's ranges, and the shutter no longer than
    /// `longestFrame` (nil: the format's default, no extra bound). Never shorter than the format's shortest shutter.
    static func safe(duration: Double, iso: Float, minDuration: Double, maxDuration: Double, minISO: Float, maxISO: Float,
                     longestFrame: Double?) -> Plan {
        var top = maxDuration
        if let longestFrame, longestFrame > 0 { top = min(top, longestFrame) }
        top = max(top, minDuration)
        let d = duration.isFinite && duration > 0 ? max(minDuration, min(top, duration)) : minDuration
        let i = iso.isFinite ? max(minISO, min(maxISO, iso)) : minISO
        let changed = abs(d - duration) > 1e-9 || abs(i - iso) > 0.5
        return Plan(duration: d, iso: i, changed: changed)
    }

    /// True when the frame durations asked differ from the camera's (nil: the format's default), so nothing is touched
    /// (and the exposure not dropped to automatic for a moment) when the same rate is applied again.
    static func needsChange(currentMin: Double?, currentMax: Double?, askedMin: Double?, askedMax: Double?) -> Bool {
        func differs(_ a: Double?, _ b: Double?) -> Bool {
            switch (a, b) {
            case (nil, nil): return false
            case let (x?, y?): return abs(x - y) > 1e-7
            default: return true
            }
        }
        return differs(currentMin, askedMin) || differs(currentMax, askedMax)
    }

    /// The always-on log line for a frame-duration change ([FRAME_RATE_EXPOSURE]).
    static func logLine(reason: String, askedMin: Double?, askedMax: Double?, custom: Bool, held: (duration: Double, iso: Float)?,
                        plan: Plan?) -> String {
        func frame(_ s: Double?) -> String { s.map { String(format: "1/%.0f s", 1 / max($0, 1e-9)) } ?? "format default" }
        var text = "camera frame durations [FRAME_RATE_EXPOSURE]: shortest \(frame(askedMin)), longest \(frame(askedMax)) (\(reason))"
        if custom, let held, let plan {
            text += String(format: "; custom exposure held %@ ISO %.0f", SecondsText.text(held.duration), held.iso)
            text += plan.changed
                ? String(format: " -> %@ ISO %.0f to fit the format and frame", SecondsText.text(plan.duration), plan.iso)
                : " (fits)"
            text += ", exposure automatic while the frame changed"
        } else if custom, let held {
            text += String(format: "; custom exposure held %@ ISO %.0f fits, untouched", SecondsText.text(held.duration), held.iso)
        } else {
            text += "; exposure \(custom ? "custom" : "not custom"), untouched"
        }
        return text
    }

    /// Shutter times as the log writes them ("1/500 s", "2.0 s").
    enum SecondsText {
        static func text(_ s: Double) -> String {
            s >= 0.5 ? String(format: "%.1f s", s) : String(format: "1/%.0f s", 1 / max(s, 1e-9))
        }
    }
}
