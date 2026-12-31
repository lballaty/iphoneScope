//
// File: DigiScope/SlowShutter.swift
// Description: The camera phone's slow shutter (J3, Design/Slow-Shutter.md) and Auto ISO (J14, Design/Shutter-Priority.md):
//              - the live view's exposure for the user's manual shutter (SlowShutterRules.live: never slower than 1/15 s,
//                ISO raised), logged [SLOW_SHUTTER] when it changes;
//              - the press's still: AVCapturePhotoBracketSettings with one AVCaptureManualExposureBracketedStillImageSettings
//                (duration, ISO), so the session's own exposure (the live view) is never changed; the delivered photo's
//                EXIF exposure is read back and logged "kept" or "CLAMPED" with the processing asked;
//              - Long exposure beyond the camera's longest (frames at that longest, averaged by the long stack);
//              - the Auto ISO loop: every 0.5 s from exposureTargetOffset, within the ISO ceiling, logged [AUTO_ISO]
//                on every change; costs two property reads a second, no per-frame work.
//              Rules in SlowShutterRules.swift (checked on a Mac: Tools/SlowShutter/SlowShutterCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-aba36dea75a6f7f1f): a delivery with no photo data is named as such (not "unreadable metadata")
//

import AVFoundation
import Foundation
import ImageIO
import os

/// What the session queue needs at a press (set on main, read on the session queue).
struct SlowStillRequest: Equatable {
    /// The user's manual shutter and ISO (the photo's).
    var duration: Double
    var iso: Double
    /// False in auto exposure and in Video: the camera's own exposure is the photo's.
    var active: Bool
}

/// A Long exposure at the press (beyond the camera's longest shutter): frames at that longest, averaged.
struct LongExposurePlan: Equatable {
    var frames: Int
    var frameDuration: Double
    var frameISO: Double
    /// The shutter the user asked for (the total shown).
    var total: Double
    var darkerStops: Double

    var logText: String {
        String(format: "Long exposure %@ s: %d × %@ s at ISO %.0f%@", SlowShutterRules.secondsText(total), frames,
               SlowShutterRules.secondsText(frameDuration), frameISO,
               darkerStops > 0.05 ? String(format: " (%.1f stops darker: ISO range)", darkerStops) : "")
    }
}

/// The still actually asked for at a press, for the delivery check.
struct SlowStillAsk {
    var duration: Double
    var iso: Double
    var plan: String
    var prioritization: String
}

extension CameraModel {
    // MARK: The live view (main)

    /// The live view's exposure for the manual shutter `duration` at `iso`, published for the screens and the remote,
    /// and handed to the session queue for the press. Video keeps the old rule (the device runs at the shutter asked,
    /// within the camera's range, as video frames are the recording).
    func slowShutterLive(duration: Double, iso: Float) -> SlowShutterRules.Live {
        let video = captureMode == .video
        let live = video
            ? SlowShutterRules.Live(duration: min(duration, deviceMaxDuration), iso: Double(iso), darkerStops: 0, split: false)
            : SlowShutterRules.live(photoDuration: duration, photoISO: Double(iso), minISO: Double(minISO), maxISO: Double(maxISO))
        slowStill.withLock { $0 = SlowStillRequest(duration: duration, iso: Double(iso), active: !video) }
        let shown: SlowShutterRules.Live? = live.split ? live : nil
        if shown != liveExposure {
            liveExposure = shown
            CaptureDiagnostics.mark(live.split ? SlowShutterRules.liveLine(photoDuration: duration, photoISO: Double(iso), live: live)
                                               : "[SLOW_SHUTTER] live view is the photo's exposure (\(SlowShutterRules.secondsText(duration)) s ISO \(Int(iso)))")
        }
        return live
    }

    /// isManualExposure changed (any path): off in auto, and the Auto ISO loop follows.
    func manualExposureModeChanged() {
        if !isManualExposure { slowShutterOff() }
        updateAutoISOLoop()
    }

    /// Auto exposure (or the camera stopped): the press takes the camera's own exposure.
    func slowShutterOff() {
        slowStill.withLock { $0.active = false }
        if liveExposure != nil {
            liveExposure = nil
            CaptureDiagnostics.mark("[SLOW_SHUTTER] off (auto exposure)")
        }
    }

    /// A Single press's Long exposure, or nil when the shutter is within the camera's longest (main).
    func longExposurePlan() -> LongExposurePlan? {
        let request = slowStill.withLock { $0 }
        guard request.active, isManualExposure,
              case let .stack(frames, frameDuration, frameISO, darker) = SlowShutterRules.still(
                duration: request.duration, iso: request.iso, deviceMax: deviceMaxDuration,
                minISO: Double(minISO), maxISO: Double(maxISO)) else { return nil }
        return LongExposurePlan(frames: frames, frameDuration: frameDuration, frameISO: frameISO, total: request.duration,
                                darkerStops: darker)
    }

    // MARK: The press (session queue)

    /// The bracketed still for the press, or nil when the camera's own exposure is the photo's (auto, Video, 1/15 s or
    /// faster) or the output cannot take one (then logged, and the photo is the live view's exposure).
    nonisolated static func slowStillSettings(request: SlowStillRequest, output: AVCapturePhotoOutput, device: AVCaptureDevice,
                                              codec: AVVideoCodecType, rawFormat: OSType?) -> (settings: AVCapturePhotoSettings, ask: SlowStillAsk)? {
        guard request.active else { return nil }
        let f = device.activeFormat
        let deviceMax = f.maxExposureDuration.seconds
        let plan = SlowShutterRules.still(duration: request.duration, iso: request.iso, deviceMax: deviceMax,
                                          minISO: Double(f.minISO), maxISO: Double(f.maxISO))
        let duration: Double, iso: Double
        switch plan {
        case .live: return nil
        case let .single(d, i): duration = d; iso = i
        case let .stack(_, d, i, _): duration = d; iso = i
        }
        guard output.maxBracketedCapturePhotoCount >= 1, device.isExposureModeSupported(.custom) else {
            CaptureDiagnostics.mark("[SLOW_SHUTTER] NOT POSSIBLE: this camera takes no bracketed manual still (max bracket \(output.maxBracketedCapturePhotoCount), custom exposure \(device.isExposureModeSupported(.custom))); the photo is the live view's exposure",
                                    level: .warning)
            return nil
        }
        // Clamped to the camera in use (a value outside activeFormat raises an exception that cannot be caught).
        let safeDuration = max(f.minExposureDuration.seconds, min(deviceMax, duration))
        let safeISO = Float(max(Double(f.minISO), min(Double(f.maxISO), iso)))
        let manual = AVCaptureManualExposureBracketedStillImageSettings.manualExposureSettings(
            exposureDuration: CMTime(seconds: safeDuration, preferredTimescale: 1_000_000), iso: safeISO)
        let settings: AVCapturePhotoBracketSettings
        if let rawFormat {
            settings = AVCapturePhotoBracketSettings(rawPixelFormatType: rawFormat, processedFormat: [AVVideoCodecKey: codec],
                                                     bracketedSettings: [manual])
        } else {
            settings = AVCapturePhotoBracketSettings(rawPixelFormatType: 0, processedFormat: [AVVideoCodecKey: codec],
                                                     bracketedSettings: [manual])
        }
        settings.flashMode = .off
        // Decision (Design/Slow-Shutter.md): speed. A single long exposure gains nothing from the multi-frame
        // processing, and RAW takes no prioritization at all.
        var asked = "none (RAW)"
        if rawFormat == nil {
            settings.photoQualityPrioritization = .speed
            asked = "speed"
        }
        if output.isLensStabilizationDuringBracketedCaptureSupported { settings.isLensStabilizationEnabled = false }
        return (settings, SlowStillAsk(duration: safeDuration, iso: Double(safeISO), plan: plan.name, prioritization: asked))
    }

    /// The delivered photo's exposure from its EXIF, against what was asked; one [SLOW_SHUTTER] line (any queue).
    nonisolated static func logSlowDelivery(_ data: Data?, ask: SlowStillAsk, maxQuality: String, id: Int64) {
        guard let data else {
            // Build 13 iPhone 12 run 2026-12-31: the photo was kept as a bracket part, so the still had no photo at all.
            CaptureDiagnostics.mark("[SLOW_SHUTTER] capture \(id): delivered NO PHOTO DATA (asked \(SlowShutterRules.secondsText(ask.duration)) s ISO \(Int(ask.iso))); see [PHOTO_PART] for where the camera's photo went",
                                    level: .error)
            return
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            CaptureDiagnostics.mark("[SLOW_SHUTTER] capture \(id): delivered without readable metadata (asked \(SlowShutterRules.secondsText(ask.duration)) s ISO \(Int(ask.iso)))", level: .warning)
            return
        }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let exposure = exif?[kCGImagePropertyExifExposureTime] as? Double ?? 0
        let iso = (exif?[kCGImagePropertyExifISOSpeedRatings] as? [Double])?.first ?? 0
        let width = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        let kept = SlowShutterRules.kept(asked: ask.duration, delivered: exposure)
        CaptureDiagnostics.mark(String(format: "[SLOW_SHUTTER] capture %lld delivered: EXIF %.4f s ISO %.0f, asked %.4f s ISO %.0f (%@): %@; %dx%d, processing asked %@ (output max %@)",
                                       id, exposure, iso, ask.duration, ask.iso, ask.plan, kept ? "kept" : "CLAMPED",
                                       width, height, ask.prioritization, maxQuality),
                                level: kept ? .info : .warning)
    }

    // MARK: Exposing indicator (main)

    /// Shows "Exposing N s" on both phones while a slow still is exposing (a one-second countdown, no per-frame work).
    func beginExposing(_ seconds: Double) {
        exposingTask?.cancel()
        exposingSeconds = Int(seconds.rounded(.up))
        exposingTask = Task { @MainActor [weak self] in
            var left = seconds
            while left > 0 {
                try? await Task.sleep(for: .seconds(min(1, left)))
                if Task.isCancelled { return }
                left -= 1
                self?.exposingSeconds = left > 0 ? Int(left.rounded(.up)) : nil
            }
        }
    }

    func endExposing() {
        exposingTask?.cancel()
        exposingTask = nil
        if exposingSeconds != nil { exposingSeconds = nil }
    }

    // MARK: Auto ISO (main)

    func setISOAuto(_ on: Bool) {
        CaptureDiagnostics.mark("[AUTO_ISO] ISO Auto \(on ? "on" : "off"), was \(isoAuto ? "on" : "off"), ceiling \(SlowShutterRules.ceilingText(isoCeiling)) (from the \(commandSource))")
        isoAuto = on
        if on && !isManualExposure { setManualExposure(duration: exposureDuration, iso: iso) }
        updateAutoISOLoop()
    }

    func setISOCeiling(_ ceiling: Double?) {
        let valid = SlowShutterRules.isoCeilings.contains { $0 == ceiling } ? ceiling : SlowShutterRules.defaultCeiling
        CaptureDiagnostics.mark("[AUTO_ISO] ISO ceiling \(SlowShutterRules.ceilingText(valid)), was \(SlowShutterRules.ceilingText(isoCeiling)) (from the \(commandSource))")
        isoCeiling = valid
        // At once: an ISO now above the new ceiling comes down without waiting for the light to change.
        if isoAuto, isManualExposure, let top = valid, Double(iso) > top {
            setManualExposure(duration: exposureDuration, iso: Float(top), fromAutoISO: true)
        }
    }

    /// Runs the loop only while ISO Auto is on in manual exposure.
    func updateAutoISOLoop() {
        let run = isoAuto && isManualExposure
        if run, autoISOTimer == nil {
            autoISOTimer = Timer.scheduledTimer(withTimeInterval: SlowShutterRules.autoISOInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.autoISOTick() }
            }
            CaptureDiagnostics.mark("[AUTO_ISO] loop started (every \(SlowShutterRules.autoISOInterval) s, dead band ±\(String(format: "%.2f", SlowShutterRules.autoISODeadBand)) EV)")
        } else if !run, let timer = autoISOTimer {
            timer.invalidate()
            autoISOTimer = nil
            autoISOShort = nil
            CaptureDiagnostics.mark("[AUTO_ISO] loop stopped")
        }
    }

    /// One tick: the camera's metered offset (it keeps metering in custom exposure, compensation included) to the
    /// next ISO. Logged only when the ISO changes.
    private func autoISOTick() {
        // Not while a slow still is exposing (the live view may be paused; its metering is not today's light).
        guard isoAuto, isManualExposure, exposingSeconds == nil else { return }
        let duration = exposureDuration
        let ceiling = isoCeiling
        let (lo, hi) = (Double(minISO), Double(maxISO))
        readDevice { [weak self] d in
            let offset = Double(d.exposureTargetOffset)
            let liveISO = Double(d.iso), liveDuration = d.exposureDuration.seconds
            guard let next = SlowShutterRules.autoISO(offset: offset, liveISO: liveISO, liveDuration: liveDuration,
                                                      photoDuration: duration, ceiling: ceiling, minISO: lo, maxISO: hi) else { return }
            DispatchQueue.main.async {
                guard let self, self.isoAuto, self.isManualExposure else { return }
                let short = abs(next.shortStops) > 0.05 ? next.shortStops : nil
                if short != self.autoISOShort { self.autoISOShort = short }
                guard abs(next.photoISO - Double(self.iso)) >= 0.5 else { return }
                CaptureDiagnostics.mark(SlowShutterRules.autoISOLine(next, offset: offset, liveDuration: min(duration, SlowShutterRules.liveSlowest),
                                                                     photoDuration: duration, ceiling: ceiling, path: "app loop"))
                self.setManualExposure(duration: duration, iso: Float(next.photoISO), fromAutoISO: true)
            }
        }
    }

    // MARK: Device test (test mode only)

    /// -diagManualShutter S [-diagManualISO I] [-diagISOAuto YES] (Tools/DeviceTests/slowshutter.sh): manual exposure at S
    /// seconds once the saved settings are back. Saved like a person's change, so only inside a settings backup/restore.
    func slowShutterTestAfterRestore() {
        let d = UserDefaults.standard
        guard CaptureDiagnostics.isEnabled, d.double(forKey: "diagManualShutter") > 0 else { return }
        let shutter = d.double(forKey: "diagManualShutter")
        let asked = d.double(forKey: "diagManualISO")
        if d.object(forKey: "diagISOAuto") != nil { setISOAuto(d.bool(forKey: "diagISOAuto")) }
        setManualExposure(duration: shutter, iso: asked > 0 ? Float(asked) : nil)
        CaptureDiagnostics.mark(String(format: "[SLOW_SHUTTER] test: manual %@ s ISO %.0f (-diagManualShutter), live view %@ s ISO %.0f, camera's longest %.3f s",
                                       SlowShutterRules.secondsText(exposureDuration), iso,
                                       SlowShutterRules.secondsText(liveExposure?.duration ?? exposureDuration),
                                       liveExposure?.iso ?? Double(iso), deviceMaxDuration))
    }

    // MARK: Remote state

    var slowShutterState: SlowShutterState {
        SlowShutterState(deviceMaxDuration: deviceMaxDuration,
                         liveDuration: liveExposure?.duration ?? exposureDuration,
                         liveISO: Float(liveExposure?.iso ?? Double(iso)),
                         liveDarkerStops: liveExposure.map { $0.darkerStops > 0.05 ? $0.darkerStops : 0 },
                         isoAuto: isoAuto, isoCeiling: isoCeiling ?? 0, autoISOShortStops: autoISOShort,
                         exposingSeconds: exposingSeconds, longExposureFrames: longExposureFrames)
    }
}
