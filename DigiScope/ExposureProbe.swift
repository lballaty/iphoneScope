//
// File: DigiScope/ExposureProbe.swift
// Description: Low-light investigation (2026-12-11, operator: "the regular camera could see much better in the dark
//              than through the app"). For users: a warning when a manual or locked exposure is far darker
//              than the camera's meter (the root cause found: a daylight manual exposure restored at dusk).
//              Diagnostics only:
//              - at camera start, the active format's real limits (ISO, exposure, frame rates, low-light boost,
//                binning) and the best on offer among all formats;
//              - an exposure line every 10 s with the load line: what auto exposure actually chose (mode, shutter,
//                ISO, EV, how far it is from its target, its ceiling, the frame durations, boost) and the live
//                picture's brightness;
//              - with -diagExposureProbe YES, a scripted run that changes one thing at a time and takes one photo
//                per step: S0 as found, S1 Auto EV 0, S1b/S1c RAW off/on, S2 + longer auto-exposure ceiling and
//                frame duration,
//                S3 + low-light boost (if supported). It resets what it changed at the end; the settings test's
//                backup/restore (run around it) puts the user's settings back.
//              The saved photos are kept by capture diagnostics (Documents/Diagnostics/<id>-saved.heic) for
//              brightness and noise measurement on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-logging): brought to main for build 3 (live brightness from
//              the picture checks; the warning shares one note with the very-dark check, DeviceWarnings.swift)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//              the camera's live white-balance gains and max in the exposure line (out-of-range gains crashed build 8)
//

import AVFoundation

extension CameraModel {
    /// The longest auto-exposure ceiling the probe tries (seconds): long enough to show whether the ceiling is
    /// what keeps the live picture dark, short enough to keep a usable (if slow) live view.
    static let probeCeiling = 0.25

    static func seconds(_ t: CMTime) -> String {
        guard t.isValid, t.seconds > 0 else { return "default" }
        return t.seconds >= 1 ? String(format: "%.2f s", t.seconds) : String(format: "1/%.0f s", 1 / t.seconds)
    }

    /// Lines describing the active format and the best values on offer (any queue; reads only).
    static func formatReport(_ d: AVCaptureDevice) -> [String] {
        let f = d.activeFormat
        let dims = f.formatDescription.dimensions
        let rates = f.videoSupportedFrameRateRanges.map { String(format: "%.0f-%.0f fps", $0.minFrameRate, $0.maxFrameRate) }
        var lines = [String(format: "exposure: active format %dx%d, ISO %.0f-%.0f, exposure %@-%@, frame rates %@, binned %@, low-light boost %@, auto frame rate %@, %d formats on offer",
                            dims.width, dims.height, f.minISO, f.maxISO, seconds(f.minExposureDuration), seconds(f.maxExposureDuration),
                            rates.joined(separator: ", "), f.isVideoBinned ? "yes" : "no",
                            d.isLowLightBoostSupported ? "supported" : "not supported",
                            f.isAutoVideoFrameRateSupported ? "supported" : "not supported", d.formats.count)]
        let maxISO = d.formats.map(\.maxISO).max() ?? 0
        let maxExposure = d.formats.map(\.maxExposureDuration.seconds).max() ?? 0
        let slowest = d.formats.flatMap { $0.videoSupportedFrameRateRanges.map(\.minFrameRate) }.min() ?? 0
        lines.append(String(format: "exposure: best on offer: ISO up to %.0f, exposure up to %@, frame rate down to %.1f fps; formats with ISO %.0f: %d",
                            maxISO, seconds(CMTime(seconds: maxExposure, preferredTimescale: 1_000_000)), slowest,
                            maxISO, d.formats.filter { $0.maxISO == maxISO }.count))
        return lines
    }

    /// One line: what the camera is actually doing now (sessionQueue) plus the live brightness.
    static func exposureState(_ d: AVCaptureDevice, brightness: Float?, why: String) -> String {
        let mode: String
        switch d.exposureMode {
        case .continuousAutoExposure: mode = "auto"
        case .autoExpose: mode = "auto once"
        case .locked: mode = "locked"
        case .custom: mode = "manual"
        @unknown default: mode = "unknown"
        }
        return String(format: "exposure %@: %@, shutter %@, ISO %.0f, EV %+.1f, off target %+.2f EV, AE ceiling %@, frame duration %@-%@, low-light boost %@, live brightness %@, white balance gains red %.4f green %.4f blue %.4f of max %.3f",
                      why, mode, seconds(d.exposureDuration), d.iso, d.exposureTargetBias, d.exposureTargetOffset,
                      seconds(d.activeMaxExposureDuration), seconds(d.activeVideoMinFrameDuration), seconds(d.activeVideoMaxFrameDuration),
                      d.isLowLightBoostSupported ? (d.isLowLightBoostEnabled ? "on" : (d.automaticallyEnablesLowLightBoostWhenAvailable ? "allowed, off" : "off")) : "n/a",
                      brightness.map { String(format: "%.3f", $0) } ?? "n/a",
                      d.deviceWhiteBalanceGains.redGain, d.deviceWhiteBalanceGains.greenGain, d.deviceWhiteBalanceGains.blueGain,
                      d.maxWhiteBalanceGain)
    }

    /// Logs the exposure line now (any thread; diagnostics only).
    func logExposureState(_ why: String) {
        guard CaptureDiagnostics.isEnabled else { return }
        let brightness = liveBrightness
        readDevice { d in CaptureDiagnostics.mark(Self.exposureState(d, brightness: brightness, why: why)) }
    }

    // MARK: - Exposure against the meter (for users)

    // Thresholds and timing: MeterWatch (PictureChecks.swift, tested on the Mac): more than 3 stops below the
    // meter for 2 s with manual or locked exposure warns; above −2 stops, or in auto, clears.

    /// Once a second (main): reads the camera's own exposure mode and its offset from the meter.
    func checkExposureAgainstMeter(_ now: Date) {
        guard now.timeIntervalSince(exposureCheckAt) >= 1 else { return }
        exposureCheckAt = now
        readDevice { d in
            let mode = d.exposureMode, offset = d.exposureTargetOffset
            let shutter = Self.seconds(d.exposureDuration), iso = d.iso
            DispatchQueue.main.async {
                self.updateExposureWarning(mode: mode, offset: offset, shutter: shutter, iso: iso, now: now)
            }
        }
    }

    private func updateExposureWarning(mode: AVCaptureDevice.ExposureMode, offset: Float, shutter: String,
                                       iso: Float, now: Date) {
        let fixed = mode == .custom || mode == .locked
        let change = meterWatch.update(fixed: fixed, offset: offset, at: now.timeIntervalSinceReferenceDate)
        if change.started {
            CaptureDiagnostics.mark(String(format: "exposure far below the meter: %@ %@ ISO %.0f, %.1f EV below",
                                           mode == .custom ? "manual" : "locked", shutter, iso, -offset))
        }
        if let stops = change.warnStops {
            MainActor.assumeIsolated { warningMonitor.exposureFarFromMeter(stopsBelow: stops, locked: mode == .locked) }
            // Self-check: the meter and the picture's own brightness must agree (logged once per launch).
            let brightness = liveLuma.withLock { $0 }
            if !meterSelfCheckLogged, MeterWatch.contradicts(stops: stops, brightness: brightness) {
                meterSelfCheckLogged = true
                CaptureDiagnostics.mark(String(format: "log self-check: meter says %d stops too dark but the picture is %.0f %% bright",
                                               stops, (brightness ?? 0) * 100), level: .error)
            }
        }
        if change.cleared {
            CaptureDiagnostics.mark(String(format: "exposure back near the meter (%@, %.1f EV)", fixed ? "manual/locked" : "auto", offset))
            MainActor.assumeIsolated { warningMonitor.exposureFarFromMeter(stopsBelow: nil, locked: false) }
        }
    }

    /// -diagExposureProbe YES: the scripted low-light run (main). See the file header.
    @MainActor
    func runExposureProbeIfAsked() async {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagExposureProbe") else { return }
        try? await Task.sleep(nanoseconds: 6_000_000_000)
        CaptureDiagnostics.mark("exposure probe: start (settings restored from the user's at launch)")
        setCaptureMode(.single)
        await probeStep("S0 as found")
        setAutoExposure()
        setExposureBias(0)
        await probeStep("S1 auto, EV 0")
        // Hypothesis 7: RAW turns off quality processing (iOS refuses it with Bayer RAW). Same exposure,
        // RAW off then on; the capture lines say which processing was asked for.
        let rawWas = rawEnabled
        setRaw(false)
        await probeStep("S1b auto, EV 0, RAW off")
        setRaw(true)
        await probeStep("S1c auto, EV 0, RAW on")
        setRaw(rawWas)
        withDevice { d in
            let ceiling = min(Self.probeCeiling, d.activeFormat.maxExposureDuration.seconds)
            let t = CMTime(seconds: ceiling, preferredTimescale: 1_000_000)
            // A frame must be at least as long as the exposure.
            let slowest = d.activeFormat.videoSupportedFrameRateRanges.map(\.minFrameRate).min() ?? 30
            let frame = CMTime(seconds: min(ceiling, 1 / max(slowest, 1)), preferredTimescale: 1_000_000)
            d.activeVideoMaxFrameDuration = frame
            d.activeMaxExposureDuration = t
            CaptureDiagnostics.mark("exposure probe: AE ceiling -> \(Self.seconds(t)), max frame duration -> \(Self.seconds(frame)) (format allows \(Self.seconds(d.activeFormat.maxExposureDuration)), slowest \(slowest) fps)")
        }
        await probeStep("S2 auto, EV 0, longer ceiling")
        var boost = false
        withDevice { d in
            if d.isLowLightBoostSupported {
                d.automaticallyEnablesLowLightBoostWhenAvailable = true
                boost = true
            }
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
        if boost {
            await probeStep("S3 auto, EV 0, longer ceiling, low-light boost allowed")
        } else {
            CaptureDiagnostics.mark("exposure probe: S3 skipped, low-light boost not supported on this format")
        }
        withDevice { d in
            if d.isLowLightBoostSupported { d.automaticallyEnablesLowLightBoostWhenAvailable = false }
            d.activeMaxExposureDuration = .invalid
            d.activeVideoMaxFrameDuration = .invalid
        }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        logExposureState("probe end, defaults back")
        CaptureDiagnostics.mark("exposure probe: done (run -diagSettingsTest restore to put the user's settings back)")
    }

    /// Lets auto exposure settle, logs three exposure lines a second apart, takes one photo.
    @MainActor
    private func probeStep(_ name: String) async {
        CaptureDiagnostics.mark("exposure probe: \(name)")
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        for i in 1...3 {
            logExposureState("\(name) #\(i)")
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        shutter(delay: 0)
        try? await Task.sleep(nanoseconds: 4_000_000_000)
    }
}
