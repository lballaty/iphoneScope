//
// File: DigiScope/CameraPictureChecks.swift
// Description: The camera phone's live-picture checks (decisions in PictureChecks.swift), each with an always-on
//              log line and, where the user can act, a compact note on both phones (DeviceWarningMonitor):
//              - "picture very dark: …" (warning) after 2 s below 6 % brightness, naming the settings that explain it;
//                note "Picture very dark – EV −3, exposure locked" only when a setting explains it (a dark night
//                scene at auto exposure and EV 0 is logged, not nagged about). "picture brightness back …" when it clears.
//              - "live picture slow: N fps for 2 s …" (warning) with the shutter time and thermal state; the load line
//                (test mode, every 10 s) carries the measured live frame rate.
//              - "long shutter …" with note "Long shutter (1/2 s) – live picture updates slowly" at 1/4 s or longer.
//              - "focus: lens moved while locked …" (warning) with old and new positions, when the lens moves while
//                focus is locked and the app did not ask for it in the last 1.5 s.
//              Test switches (with -diagCapture YES), 4 s after the camera runs (Tools/DeviceTests/picture-checks.sh):
//              -diagPictureCheck dark  manual exposure at the shortest shutter and lowest ISO (a black picture);
//              -diagPictureCheck long  manual exposure at 1/2 s (long-shutter note, slow live picture);
//              -diagNudgeLens YES      locks focus at 5 s, then moves the lens without the app's request at 8 s.
//              They change saved settings: the device test backs them up before and restores them after.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): the latest brightness grid kept for smart suggestions
//

import AVFoundation
import CoreVideo
import Foundation
import QuartzCore

extension CameraModel {
    /// Brightness is measured this often (frameQueue).
    static let lumaInterval = 0.5

    // MARK: Frames (frameQueue)

    /// Every live frame: counts the frame rate; twice a second, measures the brightness.
    func checkPicture(_ sampleBuffer: CMSampleBuffer) {
        let t = CACurrentMediaTime()
        if let result = frameRateWatch.frame(at: t) {
            liveFrameRate = result.rate
            if let slow = result.changed {
                let rate = result.rate
                DispatchQueue.main.async { self.liveFrameRateChanged(slow: slow, rate: rate) }
            }
        }
        guard t - lastLumaCheck >= Self.lumaInterval, let pb = CMSampleBufferGetImageBuffer(sampleBuffer),
              let light = Self.sampleLight(pb) else { return }
        let mean = light.mean
        lastLumaCheck = t
        // Smart suggestions read the latest reading (no extra pixel reads; SmartSuggestionsCamera.swift).
        suggestionLight.withLock { $0 = light }
        if Tips.lightChanged(from: lastTipLight, to: light) {
            lastTipLight = light
            DispatchQueue.main.async { self.tipLight = light }
        }
        lastLuma = mean
        liveLuma.withLock { $0 = mean }
        if let dark = darkWatch.update(mean: mean, at: t) {
            DispatchQueue.main.async { self.pictureDarkChanged(dark, mean: mean) }
        } else if darkWatch.isDark {
            // Still dark: the settings that explain it may have changed (device test 2026-12-12 00:50: a night
            // scene was already dark at auto exposure, so a manual 1/71429 s set afterwards never got its note).
            DispatchQueue.main.async { self.recheckDarkCause(mean: mean) }
        }
    }

    /// Mean brightness of a pixel buffer (0–1), from a 16 × 12 grid: the Y plane of the camera's
    /// 4:2:0 frames, or the green of BGRA.
    static func sampleLight(_ pb: CVPixelBuffer) -> PictureChecks.Light? {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let format = CVPixelBufferGetPixelFormatType(pb)
        if CVPixelBufferIsPlanar(pb) {
            guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return nil }
            return PictureChecks.sampleLight(base: base, width: CVPixelBufferGetWidthOfPlane(pb, 0),
                                          height: CVPixelBufferGetHeightOfPlane(pb, 0),
                                          bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(pb, 0),
                                          fullRange: format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        }
        guard format == kCVPixelFormatType_32BGRA, let base = CVPixelBufferGetBaseAddress(pb) else { return nil }
        return PictureChecks.sampleLight(base: base, width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb),
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(pb), bytesPerSample: 4, sampleOffset: 1)
    }

    // MARK: Notes (main)

    private func pictureDarkChanged(_ dark: Bool, mean: Double) {
        pictureIsDark = dark
        let percent = Int((mean * 100).rounded())
        guard dark else {
            darkCauseShown = nil
            CaptureDiagnostics.mark("picture brightness back to normal (\(percent) % mean)")
            MainActor.assumeIsolated { warningMonitor.pictureDark(nil) }
            return
        }
        logDark(mean: mean, changed: false)
    }

    /// Main, while the picture stays dark: logs and updates the note only when the explaining settings change.
    private func recheckDarkCause(mean: Double) {
        guard pictureIsDark, currentDarkCause() != darkCauseShown else { return }
        logDark(mean: mean, changed: true)
    }

    private func currentDarkCause() -> String {
        PictureChecks.darkCause(bias: exposureBias, exposureLocked: isExposureLocked,
                                manual: isManualExposure, duration: exposureDuration, iso: iso).joined(separator: ", ")
    }

    /// PictureChecks.darkCause on screen, in the phone's language and number format (the log keeps darkCause).
    private func shownDarkCause() -> LocalizedStringResource {
        var parts: [String] = []
        if exposureBias <= -0.5 {
            parts.append(String(localized: "EV \(ShownNumber.signed(Double(exposureBias), decimals: 1))", comment: "Dark picture cause: exposure compensation"))
        }
        if isManualExposure {
            parts.append(String(localized: "manual \(PictureChecks.shutterText(exposureDuration)) ISO \(Int(iso.rounded()))",
                                comment: "Dark picture cause: manual exposure, shutter and ISO"))
        } else if isExposureLocked {
            parts.append(String(localized: "exposure locked", comment: "Dark picture cause"))
        }
        return "\(parts.joined(separator: ", "))"
    }

    private func logDark(mean: Double, changed: Bool) {
        let percent = Int((mean * 100).rounded())
        let cause = PictureChecks.darkCause(bias: exposureBias, exposureLocked: isExposureLocked,
                                            manual: isManualExposure, duration: exposureDuration, iso: iso)
        darkCauseShown = cause.joined(separator: ", ")
        let exposure = "shutter \(PictureChecks.shutterText(exposureDuration)), ISO \(Int(iso.rounded())), EV \(String(format: "%.1f", exposureBias))"
        CaptureDiagnostics.mark("picture very dark: \(percent) % mean brightness"
                                + (changed ? ", settings changed while dark; " : " for \(Int(DarkPictureWatch.darkFor)) s; ")
                                + (cause.isEmpty ? "no setting explains it (auto exposure, EV 0): the scene is dark"
                                                 : "likely cause: \(cause.joined(separator: ", "))")
                                + "; \(exposure)\(screenDark ? "; camera phone screen is off" : "")",
                                level: .warning)
        let shown = shownDarkCause()
        MainActor.assumeIsolated { warningMonitor.pictureDark(cause.isEmpty ? nil : shown) }
    }

    private func liveFrameRateChanged(slow: Bool, rate: Double) {
        liveSlow = (slow, rate)
        let shutter = deviceExposure.withLock { $0 }
        if slow {
            let thermal = DiagnosticsLog.thermalName(ProcessInfo.processInfo.thermalState)
            let reason = LongShutter.isLong(shutter) ? "long shutter (each frame waits for the exposure)"
                : ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue ? "phone hot"
                : "phone busy"
            CaptureDiagnostics.mark(String(format: "live picture slow: %.1f fps for %d s (below %.0f); shutter %@, thermal %@: %@",
                                           rate, FrameRateWatch.slowFor, FrameRateWatch.slowBelow,
                                           PictureChecks.shutterText(shutter), thermal, reason),
                                    level: .warning)
        } else {
            CaptureDiagnostics.mark(String(format: "live picture back to %.1f fps", rate))
        }
        updateSlowNote()
    }

    /// The device's exposure duration changed (any thread).
    func deviceExposureChanged(_ seconds: Double) {
        let wasLong = LongShutter.isLong(deviceExposure.withLock { value -> Double in
            defer { value = seconds }
            return value
        })
        guard LongShutter.isLong(seconds) != wasLong else { return }
        DispatchQueue.main.async {
            CaptureDiagnostics.mark(LongShutter.isLong(seconds)
                ? "long shutter \(PictureChecks.shutterText(seconds)): live picture updates slowly (note shown)"
                : "shutter back to \(PictureChecks.shutterText(seconds)): live picture at normal speed")
            self.updateSlowNote()
        }
    }

    /// One note for a slow live picture: the long shutter if that is the reason, else the frame rate.
    private func updateSlowNote() {
        let shutter = deviceExposure.withLock { $0 }
        let text: LocalizedStringResource?
        if LongShutter.isLong(shutter) {
            text = "Long shutter (\(PictureChecks.shutterText(shutter))) – live picture updates slowly"
        } else if liveSlow.slow {
            text = "Live picture slow (\(Int(liveSlow.rate.rounded())) fps) – phone busy or hot"
        } else {
            text = nil
        }
        MainActor.assumeIsolated { warningMonitor.liveViewSlow(text) }
    }

    // MARK: Lens (any thread)

    /// The app is about to move the lens (a lens position or autofocus): expected for 1.5 s.
    func noteLensRequest() {
        lensWatch.withLock { $0.requested(at: CACurrentMediaTime()) }
    }

    /// Lens position changed (KVO).
    func lensMoved(_ device: AVCaptureDevice) {
        let lens = device.lensPosition
        let locked = device.focusMode == .locked
        guard let move = lensWatch.withLock({ $0.moved(to: lens, locked: locked, at: CACurrentMediaTime()) }) else { return }
        CaptureDiagnostics.mark(String(format: "focus: lens moved while locked, %.3f -> %.3f, not asked by the app in the last %.1f s",
                                       move.old, move.new, LensLockWatch.requestGrace),
                                level: .warning)
    }

    /// Focus mode changed (KVO): locking sets the position the lens should keep.
    func focusModeChanged(_ device: AVCaptureDevice) {
        let lens = device.lensPosition
        let locked = device.focusMode == .locked
        lensWatch.withLock { locked ? $0.locked(at: lens) : $0.unlocked() }
    }

    /// Test mode: -diagPictureCheck dark|long (see the file header).
    func schedulePictureCheckTestIfRequested() {
        guard CaptureDiagnostics.isEnabled, let which = UserDefaults.standard.string(forKey: "diagPictureCheck") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            switch which {
            case "dark":
                CaptureDiagnostics.mark("picture check test: manual exposure at the shortest shutter and lowest ISO")
                self.handle(.setManualExposure(duration: self.minDuration, iso: self.minISO))
            case "long":
                CaptureDiagnostics.mark("picture check test: manual exposure at 1/2 s")
                self.handle(.setManualExposure(duration: min(0.5, self.maxDuration), iso: self.minISO))
            default:
                CaptureDiagnostics.mark("picture check test: unknown -diagPictureCheck \(which)")
            }
        }
    }

    /// Test mode: -diagNudgeLens YES (see the file header).
    func scheduleLensNudgeTestIfRequested() {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagNudgeLens") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            CaptureDiagnostics.mark("lens nudge test: locking focus where the lens is")
            self.withDevice { d in
                guard d.isLockingFocusWithCustomLensPositionSupported else { return }
                self.noteLensRequest()
                d.setFocusModeLocked(lensPosition: d.lensPosition) { _ in
                    self.lensWatch.withLock { $0.locked(at: d.lensPosition) }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            self.withDevice { d in
                let target: Float = d.lensPosition > 0.5 ? d.lensPosition - 0.2 : d.lensPosition + 0.2
                CaptureDiagnostics.mark(String(format: "lens nudge test: moving the lens to %.3f without the app's request", target))
                d.setFocusModeLocked(lensPosition: target, completionHandler: nil)
            }
        }
    }
}
