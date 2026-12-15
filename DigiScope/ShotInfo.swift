//
// File: DigiScope/ShotInfo.swift
// Description: The link's photo-record messages (ShotRecords.swift keeps the records on the camera phone): ShotInfo
//              (in RemoteState.lastShot: the shot's own settings as it was taken, its motion and, for a burst or
//              stack, each frame's score and whether it was kept), FrameInfo, ShotRequest and ShotReply. Foundation
//              only, so the Mac connector compiles this same file instead of a copy.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12 (moved out of ShotRecords.swift for the Mac connector)
//

import Foundation

/// One frame of a burst or stack: its rank score (sharpness, halved when the phone moved) and whether it was used.
struct FrameInfo: Codable, Equatable {
    var frame: Int
    var score: Float
    var motionPeak: Double
    var kept: Bool
}

/// A photo as it was taken (wire type; RemoteState.lastShot and ShotReply.info).
struct ShotInfo: Codable, Equatable {
    /// The camera's shot count (1 = the first in this launch).
    var number: Int
    /// UTC time the shutter fired (ISO 8601).
    var time: String
    var mode: String
    var exposure: String
    var shutterSeconds: Double
    var iso: Float
    var exposureBias: Float
    var lensPosition: Float
    var focusLocked: Bool
    var whiteBalance: String
    var temperature: Float
    var zoom: Double
    var raw: Bool
    var picture: String
    /// Highest rotation of the phone during the shot (rad/s; for a burst or stack, the highest frame's).
    var motionPeak: Double?
    var moved: Bool?
    /// Burst or stack: every frame with its score and whether it was kept.
    var frames: [FrameInfo]?
    /// The review exists for this shot (the photo was processed).
    var hasReview: Bool

    /// One line for logs and answers.
    var summary: String {
        var parts = ["photo \(number) (\(mode)) at \(time)",
                     "\(exposure) \(shutterSeconds >= 1 ? String(format: "%.1f s", shutterSeconds) : String(format: "1/%.0f s", 1 / max(shutterSeconds, 1e-6))) ISO \(Int(iso)) EV \(String(format: "%+.1f", exposureBias))",
                     String(format: "focus %@ lens %.3f", focusLocked ? "locked" : "auto", lensPosition),
                     "white balance \(whiteBalance) \(Int(temperature)) K", String(format: "zoom %.2f×", zoom),
                     "RAW \(raw ? "on" : "off")", "picture \(picture)"]
        if let motionPeak { parts.append(String(format: "motion peak %.3f rad/s%@", motionPeak, moved == true ? " (moved during the shot)" : "")) }
        if let frames {
            let kept = frames.filter(\.kept).count
            parts.append("\(frames.count) frames, \(kept) kept (scores \(frames.map { String(format: "%.0f", $0.score) }.joined(separator: " ")))")
        }
        return parts.joined(separator: ", ")
    }
}

/// The answer to a shot request.
struct ShotReply: Codable {
    var info: ShotInfo?
    /// Why there is nothing (only the last 5 are kept; none taken yet; …).
    var error: String?
    /// Burst or stack frames when asked: small JPEGs (base64), in frame order.
    var frameThumbnails: [String]?
}

struct ShotRequest: Codable {
    /// 0 = the newest photo, 1 = the one before, …
    var back: Int
    var frames: Bool
}

