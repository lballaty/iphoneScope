//
// File: DigiScope/ShotRecords.swift
// Description: What the camera phone remembers about its last few photos, for an assistant's picture tools (the Mac
//              connector's latest_photo by index and burst_or_stack_frames; lead OK 2026-12-12 08:54). Additive and
//              optional on the link: a remote on an older build ignores it.
//              - ShotInfo (in RemoteState.lastShot): the shot's own settings as it was taken (shutter, ISO, EV, lens,
//                focus, white balance, zoom, RAW, picture adjustments), its motion peak and "moved during the shot",
//                and for a burst or stack each frame's sharpness score and whether it was kept.
//              - ShotHistory (camera phone, memory only): the last 5 shots with their review (overview + 100%
//                centre) and, for a burst or stack, a small thumbnail of each frame. Nothing is written to disk.
//              - A remote asks for one (message kind shotRequest: {"back": n, "frames": bool}; 0 = the newest) and
//                gets ShotReply (kind shotReply: [4-byte JSON length][JSON][review payload]). The camera logs
//                "photo N (… ) sent to the remote <name>"; no ID anywhere.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
//

import CoreImage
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

/// Camera phone: the last few shots (memory only). Any thread.
final class ShotHistory {
    static let shared = ShotHistory()
    static let keep = 5
    static let thumbnailSide: CGFloat = 320

    private struct Record {
        var info: ShotInfo
        var review: Data?
        var thumbnails: [Data] = []
    }

    private let lock = NSLock()
    private var records: [Record] = []
    /// Called on the main thread when the newest shot's info changes (CameraModel publishes it in its state).
    var onChange: ((ShotInfo) -> Void)?

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// A shot starts (main): its settings as they are now.
    func begin(number: Int, state s: RemoteState, picture: String) {
        let info = ShotInfo(number: number, time: Self.iso.string(from: Date()), mode: s.captureMode.rawValue,
                            exposure: s.isManualExposure ? "manual" : (s.isExposureLocked ? "auto, locked" : "auto"),
                            shutterSeconds: s.exposureDuration, iso: s.iso, exposureBias: s.exposureBias,
                            lensPosition: s.lensPosition, focusLocked: s.isFocusLocked,
                            whiteBalance: s.whiteBalance.rawValue.lowercased(), temperature: s.temperature,
                            zoom: s.zoom, raw: s.rawEnabled, picture: picture, motionPeak: nil, moved: nil,
                            frames: nil, hasReview: false)
        lock.lock()
        records.append(Record(info: info))
        if records.count > Self.keep { records.removeFirst(records.count - Self.keep) }
        lock.unlock()
        publish(info)
    }

    /// The newest shot's motion (single photo).
    func motion(peak: Double, moved: Bool) {
        updateNewest { $0.info.motionPeak = peak; $0.info.moved = moved }
    }

    /// The newest shot's frames (burst or stack): scores, motion and which were kept, plus thumbnails (any thread).
    func frames(_ frames: [FrameInfo], thumbnails: [Data]) {
        let peak = frames.map(\.motionPeak).max()
        updateNewest {
            $0.info.frames = frames
            $0.info.motionPeak = peak
            $0.info.moved = peak.map { $0 > MotionMonitor.movedRotation }
            $0.thumbnails = thumbnails
        }
        CaptureDiagnostics.mark("shot record: \(frames.count) frames scored, \(frames.filter(\.kept).count) kept")
    }

    /// The newest shot's review (any thread).
    func review(_ payload: Data) {
        updateNewest { $0.review = payload; $0.info.hasReview = true }
        if let info = newest { CaptureDiagnostics.mark("shot record: \(info.summary)") }
    }

    var newest: ShotInfo? {
        lock.lock(); defer { lock.unlock() }
        return records.last?.info
    }

    /// The reply to a request: [4-byte big-endian JSON length][ShotReply JSON][review payload or nothing].
    func reply(to requestData: Data) -> (data: Data, logText: String) {
        let request = (try? JSONDecoder().decode(ShotRequest.self, from: requestData)) ?? ShotRequest(back: 0, frames: false)
        lock.lock()
        let index = records.count - 1 - max(0, request.back)
        let record = records.indices.contains(index) ? records[index] : nil
        let count = records.count
        lock.unlock()
        var reply = ShotReply()
        var review = Data()
        let text: String
        if let record {
            reply.info = record.info
            review = record.review ?? Data()
            if request.frames, !record.thumbnails.isEmpty { reply.frameThumbnails = record.thumbnails.map { $0.base64EncodedString() } }
            let frames = reply.frameThumbnails.map { ", \($0.count) frame thumbnails" } ?? ""
            text = "photo \(record.info.number) (\(review.isEmpty ? "no review" : "review \(review.count / 1024) KB")\(frames))"
        } else {
            reply.error = count == 0 ? "No photo taken since justScope opened." : "Only the last \(count) photos are kept on the camera phone."
            text = "nothing for photo \(request.back + 1) back (\(count) kept)"
        }
        let json = (try? JSONEncoder().encode(reply)) ?? Data("{}".utf8)
        var length = UInt32(json.count).bigEndian
        var data = Data(bytes: &length, count: 4)
        data.append(json)
        data.append(review)
        return (data, text)
    }

    /// A frame thumbnail (JPEG, 320 px on the long side) from a captured photo; nil if it can't be read.
    static func thumbnail(_ photo: Data, context: CIContext) -> Data? {
        guard let image = PhotoTools.uprightImage(photo), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let e = image.extent
        let scale = min(1, thumbnailSide / max(e.width, e.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        return context.jpegRepresentation(of: small, colorSpace: space, options: [quality: 0.7])
    }

    private func updateNewest(_ change: (inout Record) -> Void) {
        lock.lock()
        guard !records.isEmpty else { lock.unlock(); return }
        change(&records[records.count - 1])
        let info = records[records.count - 1].info
        lock.unlock()
        publish(info)
    }

    private func publish(_ info: ShotInfo) {
        DispatchQueue.main.async { self.onChange?(info) }
    }
}
