//
// File: DigiScope/FrameBurst.swift
// Description: Fast shooting from the live frames (build 4, Design/Development-Plan.md "Fast shooting"):
//              - pre-capture: while it is on (0.5-2 s), the camera phone keeps the last moments of the live
//                picture in memory (10 frames a second, copies of the camera's frames), and a press (or the
//                motion trigger) saves them with the shot, so a take-off just before the press isn't missed;
//              - high-speed burst: Burst takes its frames from the live stream (every frame, ~30 a second, at
//                the live frames' resolution: 1504 x 1128 on an iPhone 12) instead of full-size photos, then
//                ranks and keeps them like Burst.
//              FrameCollector does the keeping on the camera's frame queue: an own pixel-buffer pool (the
//              camera's small pool must never run dry), a ring for pre-capture, a request for the burst, and
//              a 10 s log line with its cost (copies, time, memory) so heat and battery can be judged.
//              FrameSaving turns kept frames into upright HEIC photos for the save path.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, build 4)
// Created: 2026-12-12
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): live-frame photos carry EXIF GPS and direction (CaptureGeo)
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): preCapture(from:to:on:)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import CoreImage
import CoreMedia
import CoreVideo
import ImageIO
import QuartzCore
import os

/// The settings (camera phone; kept between launches). A launch argument with the same key
/// (`-preCaptureSeconds 1.5`, `-highSpeedBurst YES`) applies for that launch without being saved.
enum FrameBurstSettings {
    static let preCaptureKey = "preCaptureSeconds"
    static let highSpeedKey = "highSpeedBurst"
    /// Offered lengths (seconds); 0 = off.
    static let preCaptureChoices: [Double] = [0, 0.5, 1, 1.5, 2]
    /// Pre-capture frames per second: enough to catch a moment, a tenth of the memory of every frame.
    static let preCaptureRate = 10.0

    static func roundedPreCapture(_ seconds: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        let clamped = min(2, max(0, seconds))
        return preCaptureChoices.min { abs($0 - clamped) < abs($1 - clamped) } ?? 0
    }

    static var preCaptureSeconds: Double { roundedPreCapture(UserDefaults.standard.double(forKey: preCaptureKey)) }
    static var highSpeedBurst: Bool { UserDefaults.standard.bool(forKey: highSpeedKey) }

    // Launch arguments can override the active values for a device test without changing a setup.
    private static var savedPreferences: [String: Any] {
        guard let domain = Bundle.main.bundleIdentifier else { return [:] }
        return UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
    }

    static var savedPreCaptureSeconds: Double { roundedPreCapture(savedPreferences[preCaptureKey] as? Double ?? 0) }
    static var savedHighSpeedBurst: Bool { savedPreferences[highSpeedKey] as? Bool ?? false }
}

/// A live frame kept for saving.
struct KeptFrame {
    let buffer: CVPixelBuffer
    /// Presentation time (seconds, the camera's clock).
    let time: Double
    /// This frame's own exposure time (seconds), 0 if unknown.
    let exposure: Double
    /// The picture's latest measured speed when it was kept (photo px/s), nil if not measured.
    let pictureSpeed: Float?
}

/// Samples a stream against presentation-time deadlines. Carry the fractional interval across
/// frames so a 15 fps source can provide ten samples a second without duplicating frames.
struct FrameCadence {
    private var next = -Double.infinity
    private var last = -Double.infinity
    private var previousRate = 0.0

    mutating func take(_ time: Double, rate: Double) -> Bool {
        guard time.isFinite else { return false }
        let interval = 1 / rate
        if rate != previousRate || time < last || time - next >= interval {
            next = time
            previousRate = rate
        }
        last = time
        guard time + 0.005 >= next else { return false }
        next += interval
        return true
    }
}

/// Keeps live frames (frameQueue only, except the async requests).
final class FrameCollector {
    private var pool: CVPixelBufferPool?
    private var poolKey: (Int, Int, OSType)?
    private var ring: [KeptFrame] = []
    private var ringCadence = FrameCadence()
    private var burst: (count: Int, frames: [KeptFrame], done: ([KeptFrame]) -> Void)?
    /// Pool buffers allowed (beyond this a copy is refused and counted): 2 s of pre-capture at
    /// 10 a second plus a 30-frame burst, plus some kept frames still being saved.
    static let maximumBuffers = 80
    // 10 s statistics.
    private var copies = 0, copyTime = 0.0, refused = 0, statsSince: Double?

    /// frameQueue: offered every live frame. Keeps it for a burst being collected, or in the
    /// pre-capture ring when that is on and due.
    func offer(_ pixelBuffer: CVPixelBuffer, time: Double, exposure: () -> Double, pictureSpeed: Float?,
               preCaptureSeconds: Double) {
        let wantBurst = burst != nil
        let wantRing = preCaptureSeconds > 0 && ringCadence.take(time, rate: FrameBurstSettings.preCaptureRate)
        if preCaptureSeconds <= 0, !ring.isEmpty {
            ring.removeAll()
            ringCadence = FrameCadence()
        }
        guard wantBurst || wantRing else { return }
        guard let copy = copyOf(pixelBuffer) else { return }
        let frame = KeptFrame(buffer: copy, time: time, exposure: exposure(), pictureSpeed: pictureSpeed)
        if wantRing {
            ring.append(frame)
            ring.removeAll { time - $0.time > preCaptureSeconds + 0.001 }
        }
        if var b = burst {
            b.frames.append(frame)
            if b.frames.count >= b.count {
                burst = nil
                b.done(b.frames)
            } else {
                burst = b
            }
        }
    }

    /// The next `count` live frames (every frame), or what arrived within `timeout` seconds. `queue`:
    /// the frame queue.
    func collect(count: Int, timeout: Double, on queue: DispatchQueue) async -> [KeptFrame] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[KeptFrame], Never>) in
            queue.async {
                var finished = false
                let done: ([KeptFrame]) -> Void = { frames in
                    guard !finished else { return }
                    finished = true
                    continuation.resume(returning: frames)
                }
                self.burst = (count, [], done)
                queue.asyncAfter(deadline: .now() + timeout) {
                    guard let b = self.burst, !finished else { return }
                    self.burst = nil
                    CaptureDiagnostics.mark("high-speed burst: only \(b.frames.count) of \(count) frames within \(String(format: "%.1f", timeout)) s")
                    b.done(b.frames)
                }
            }
        }
    }

    /// The pre-capture frames within the window ending at the press, oldest first.
    func preCapture(before time: Double, duration: Double, on queue: DispatchQueue) async -> [KeptFrame] {
        await preCapture(from: time - duration, to: time, on: queue)
    }

    /// The kept frames from `earliest` to `time` (ShutterRules.preCaptureStart gives `earliest`, so a press
    /// never takes a frame an earlier press took).
    func preCapture(from earliest: Double, to time: Double, on queue: DispatchQueue) async -> [KeptFrame] {
        // The last ring update can precede the shutter by a frame interval.
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.ring.filter { $0.time >= earliest && $0.time <= time })
            }
        }
    }

    /// frameQueue: the 10 s line (nil when nothing was kept and pre-capture is off).
    func lineIfDue(now: Double, preCaptureSeconds: Double) -> String? {
        guard let since = statsSince else { statsSince = now; return nil }
        guard now - since >= 10 else { return nil }
        defer { copies = 0; copyTime = 0; refused = 0; statsSince = now }
        guard copies > 0 || refused > 0 || preCaptureSeconds > 0 else { return nil }
        let frameBytes = ring.first.map { CVPixelBufferGetDataSize($0.buffer) } ?? 0
        return String(format: "frames kept: %d copies in %.0f s, %.2f ms each%@; pre-capture %@, ring %d frames (%.0f MB)",
                      copies, now - since, copies > 0 ? copyTime / Double(copies) * 1000 : 0,
                      refused > 0 ? ", \(refused) NOT KEPT (buffer limit)" : "",
                      preCaptureSeconds > 0 ? String(format: "%.1f s", preCaptureSeconds) : "off",
                      ring.count, Double(frameBytes * ring.count) / 1_048_576)
    }

    /// A copy in our own pool, so the camera's buffers go straight back to it.
    private func copyOf(_ source: CVPixelBuffer) -> CVPixelBuffer? {
        let started = CACurrentMediaTime()
        let w = CVPixelBufferGetWidth(source), h = CVPixelBufferGetHeight(source)
        let format = CVPixelBufferGetPixelFormatType(source)
        if poolKey == nil || poolKey! != (w, h, format) {
            let attributes: [CFString: Any] = [kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h,
                                               kCVPixelBufferPixelFormatTypeKey: format,
                                               kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
            var created: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &created)
            pool = created
            poolKey = (w, h, format)
            ring.removeAll()
        }
        guard let pool else { refused += 1; return nil }
        var out: CVPixelBuffer?
        let aux = [kCVPixelBufferPoolAllocationThresholdKey: Self.maximumBuffers] as CFDictionary
        let status = CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, aux, &out)
        guard status == kCVReturnSuccess, let out else { refused += 1; return nil }
        CVPixelBufferLockBaseAddress(source, .readOnly)
        CVPixelBufferLockBaseAddress(out, [])
        defer {
            CVPixelBufferUnlockBaseAddress(out, [])
            CVPixelBufferUnlockBaseAddress(source, .readOnly)
        }
        let planes = max(1, CVPixelBufferGetPlaneCount(source))
        for p in 0..<planes {
            let planar = CVPixelBufferIsPlanar(source)
            guard let from = planar ? CVPixelBufferGetBaseAddressOfPlane(source, p) : CVPixelBufferGetBaseAddress(source),
                  let to = planar ? CVPixelBufferGetBaseAddressOfPlane(out, p) : CVPixelBufferGetBaseAddress(out) else { continue }
            let fromRow = planar ? CVPixelBufferGetBytesPerRowOfPlane(source, p) : CVPixelBufferGetBytesPerRow(source)
            let toRow = planar ? CVPixelBufferGetBytesPerRowOfPlane(out, p) : CVPixelBufferGetBytesPerRow(out)
            let rows = planar ? CVPixelBufferGetHeightOfPlane(source, p) : h
            let bytes = min(fromRow, toRow)
            if fromRow == toRow {
                memcpy(to, from, fromRow * rows)
            } else {
                for r in 0..<rows { memcpy(to + r * toRow, from + r * fromRow, bytes) }
            }
        }
        // Colour attachments (matrix, primaries), so the photo's colours match the live picture.
        CVBufferPropagateAttachments(source, out)
        copies += 1
        copyTime += CACurrentMediaTime() - started
        return out
    }
}

enum FrameSaving {
    /// A kept frame as a HEIC photo turned to the phone's hold (`orientation`: PhoneHold.exifOrientation; the
    /// portrait default turns the sensor's landscape frame a quarter clockwise, as the app shows it), with its
    /// exposure time in the EXIF, or nil. `geo`: where and which way at the press ("Record location and direction"),
    /// written as EXIF GPS. Design/Phone-Hold.md: pre-capture, sharpest before the press and high-speed burst follow
    /// the hold like every other photo (audit defect 1).
    static func photo(_ frame: KeptFrame, context: CIContext, geo: CaptureGeo? = nil,
                      orientation: CGImagePropertyOrientation = .right) -> CapturedPhoto? {
        let image = CIImage(cvPixelBuffer: frame.buffer).oriented(orientation)
        var properties: [String: Any] = [:]
        if frame.exposure > 0 { properties[kCGImagePropertyExifDictionary as String] = [kCGImagePropertyExifExposureTime as String: frame.exposure] }
        geo?.addGPS(to: &properties)
        let options: [CIImageRepresentationOption: Any] = [
            CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.9,
        ]
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let data = context.heifRepresentation(of: image.settingProperties(properties), format: .RGBA8,
                                                    colorSpace: space, options: options) else { return nil }
        var shot = CapturedPhoto(processed: data, raw: nil)
        shot.exposureSeconds = frame.exposure
        shot.pictureSpeed = frame.pictureSpeed
        shot.geo = geo
        return shot
    }

    /// The frame's exposure time from the sample's EXIF attachment (seconds), 0 if absent.
    static func exposure(of sampleBuffer: CMSampleBuffer) -> Double {
        guard let attachments = CMCopyDictionaryOfAttachments(allocator: nil, target: sampleBuffer,
                                                              attachmentMode: kCMAttachmentMode_ShouldPropagate) as? [String: Any],
              let exif = attachments[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let t = exif[kCGImagePropertyExifExposureTime as String] as? Double else { return 0 }
        return t
    }
}
