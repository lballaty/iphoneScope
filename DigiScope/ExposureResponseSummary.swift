//
// File: DigiScope/ExposureResponseSummary.swift
// Description: The [EXPOSURE_RESPONSE] log line's arithmetic (ExposureResponse.swift follows the camera; this file only
//              words what it saw). Pure Foundation, checked on a Mac by Tools/FullScreenGestures/FullScreenGestureCheck:
//              median and longest wait for the camera's first frame with each value, how far the exposure (shutter × ISO)
//              moved in stops, and when it settled within 1/6 stop of where it ended.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fsdragfix)
// Created: 2026-12-30
//

import Foundation

enum ExposureResponseSummary {
    /// The log line. `samples`: seconds after the last command, shutter × ISO.
    static func line(commands: Int, kinds: [String], spanMs: Double, appliedMs: [Double],
                     samples: [(after: Double, product: Double)]) -> String {
        var parts = ["exposure response: \(commands) command\(commands == 1 ? "" : "s") (\(kinds.joined(separator: ", "))) over \(Int(spanMs)) ms"]
        if appliedMs.isEmpty {
            parts.append("camera frame confirmation: none")
        } else {
            let sorted = appliedMs.sorted()
            parts.append("camera frame with the value after median \(Int(sorted[sorted.count / 2])) ms, max \(Int(sorted.last!)) ms")
        }
        let valid = samples.filter { $0.product > 0 }
        if let start = valid.first, let end = valid.last {
            let stops = log2(end.product / start.product)
            var text = String(format: "exposure %@ by %+.1f stops", abs(stops) < 0.05 ? "unchanged" : "moved", stops)
            if let settled = settleSeconds(valid) {
                text += String(format: ", settled %.0f ms after the last command", max(0, settled) * 1000)
            } else {
                text += ", still moving at the end"
            }
            parts.append(text)
        } else {
            parts.append("exposure not read")
        }
        return parts.joined(separator: "; ") + " [EXPOSURE_RESPONSE]"
    }

    /// When the exposure came within 1/6 stop of its final value and stayed there (seconds after the last command;
    /// negative = before it). Nil when only the last sample is within (still moving at the end).
    static func settleSeconds(_ samples: [(after: Double, product: Double)]) -> Double? {
        guard let end = samples.last?.product, end > 0 else { return nil }
        var settledIndex: Int?
        for (i, s) in samples.enumerated() {
            if abs(log2(s.product / end)) <= 1.0 / 6 {
                if settledIndex == nil { settledIndex = i }
            } else {
                settledIndex = nil
            }
        }
        guard let i = settledIndex else { return nil }
        if samples.count > 1, i == samples.count - 1 { return nil }
        return samples[i].after
    }
}
