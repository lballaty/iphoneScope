//
// File: DigiScope/DarkFrameCapture.swift
// Description: Dark frames on the camera phone (build 5). "Take dark frames" (Shoot panel, Stack mode, either phone)
//              takes DarkFrames.frameCount photos at the manual shutter and ISO with focus and colour held, averages
//              them and keeps the master unless it is too bright (scope not capped). Stack subtracts the master from
//              each frame when the shutter, ISO and size match, and logs either way. Manual exposure is required:
//              with auto exposure, capping the scope would change the exposure the dark frames are meant to match.
//              Logged: start (shutter, ISO), each refusal with its reason, the master's numbers, every Stack's
//              dark-frame decision. Self-checks: "dark SELF-CHECK" on the master's brightness (capped), and after a
//              subtraction that the frames got darker by about the master's average.
//              Test mode: -diagDarkTest YES runs the whole path once after launch (manual 1/30 s ISO 400 for this
//              launch, dark frames as the room is, then accepted anyway, then a Stack), for Tools/DeviceTests/dark.sh.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
//               blocked while mounting mode is on (MountingCapture.swift)
//

import CoreImage
import Foundation

extension CameraModel {
    /// Takes and keeps a master dark (see file description). `acceptAnyway`: test mode only.
    @MainActor
    func takeDarkFrames(acceptAnyway: Bool = false) async {
        if mountingBlocks(.darkFrames) { return }
        guard case .running = status, !isBusy, !isRecording, !isRepeating else {
            CaptureDiagnostics.mark("dark frames not taken: camera busy or not running")
            show("Dark frames: the camera is busy")
            return
        }
        guard isManualExposure else {
            CaptureDiagnostics.mark("dark frames not taken: exposure is automatic (manual shutter and ISO needed)", level: .warning)
            show("Dark frames need a manual shutter and ISO (Exposure → Manual), as for the stack")
            return
        }
        let shutter = exposureDuration, sensitivity = iso
        CaptureDiagnostics.mark(String(format: "dark frames start: %d frames at 1/%.0f s ISO %.0f%@", DarkFrames.frameCount,
                                       1 / shutter, sensitivity, acceptAnyway ? " (test: accepted whatever the brightness)" : ""))
        isCapturing = true
        defer { isCapturing = false; darkProgress = nil }
        let held = await holdCameraSettings()
        // Each shot's file carries the current Flip picture in its orientation; the master is undone back to the
        // camera's own orientation below, so it fits a stack taken with any flip (review E13 2026-12-27).
        let shotFlip = currentPhotoFlip()
        var shots: [Data] = []
        do {
            for i in 1...DarkFrames.frameCount {
                darkProgress = i
                if let data = try await takePhoto(raw: false, fast: true).processed { shots.append(data) }
            }
        } catch {
            restoreCameraSettings(held)
            CaptureDiagnostics.mark("dark frames failed: \(error.localizedDescription)", level: .error)
            show("Dark frames failed: \(error.localizedDescription)")
            return
        }
        restoreCameraSettings(held)
        let context = luckyContext
        let made = await Task.detached(priority: .userInitiated) { () -> (CIImage, Double, Int, Int, Int)? in
            let images = shots.compactMap { PhotoTools.uprightImage($0) }.map { shotFlip.applied(to: $0) }
            guard images.count == shots.count, let master = DarkFrames.master(images) else { return nil }
            let m = DarkFrames.measure(master, context: context)
            return (master, m.mean, m.hotPixels, Int(master.extent.width), Int(master.extent.height))
        }.value
        guard let (master, mean, hotPixels, width, height) = made else {
            CaptureDiagnostics.mark("dark frames failed: \(shots.count) frames could not be combined", level: .error)
            show("Dark frames failed: the frames could not be combined")
            return
        }
        if let problem = DarkFrames.problem(mean: mean), !acceptAnyway {
            CaptureDiagnostics.mark("dark SELF-CHECK FAIL: \(problem); not kept", level: .warning)
            show("Not kept: too bright for a dark frame (average \(ShownNumber.fixed(mean, decimals: 3)), at most \(ShownNumber.fixed(DarkFrames.maxMean, decimals: 2))): cap the scope and try again")
            return
        }
        CaptureDiagnostics.mark(String(format: "dark SELF-CHECK %@: average %.4f (at most %.2f with the scope capped)",
                                       mean <= DarkFrames.maxMean ? "PASS" : "SKIPPED (test accepts it)", mean, DarkFrames.maxMean))
        let info = DarkFrameInfo(exposureSeconds: shutter, iso: sensitivity, width: width, height: height,
                                 frames: shots.count, mean: mean, hotPixels: hotPixels, taken: Date())
        do {
            try DarkFrames.save(master, info: info, context: context, in: DarkFrames.folder())
            darkFrame = info
            CaptureDiagnostics.mark("dark frames kept: \(info.summary), \(width)x\(height), average \(String(format: "%.4f", mean))")
            show("Dark frames kept: \(info.shownSummary)")
        } catch {
            CaptureDiagnostics.mark("dark frames not kept: \(error.localizedDescription)", level: .error)
            show("Dark frames could not be kept: \(error.localizedDescription)")
        }
    }

    @MainActor
    func removeDarkFrames() {
        guard let dir = try? DarkFrames.folder() else { return }
        DarkFrames.remove(in: dir)
        darkFrame = nil
        CaptureDiagnostics.mark("dark frames removed (asked by \(commandSource))")
        show("Dark frames removed")
    }

    /// The kept master and its description, for a Stack about to be combined (main).
    func darkForStack() -> (master: CIImage, info: DarkFrameInfo)? {
        guard darkFrame != nil, let dir = try? DarkFrames.folder(), let kept = DarkFrames.load(from: dir) else { return nil }
        // The master is kept in the camera's own orientation (no flip); the stack's frames are taken now, with the
        // current Flip picture, so the master gets the same flip before it is subtracted (review E13 2026-12-27).
        let flip = currentPhotoFlip()
        if flip != .off { CaptureDiagnostics.mark("dark frames: master flipped to match the stack (\(flip.logName))") }
        return (flip.applied(to: kept.master), kept.info)
    }

    /// Stack frames with the master subtracted when it matches; the log line says what was done.
    static func applyDark(_ images: [CIImage], dark: (master: CIImage, info: DarkFrameInfo)?, exposure: Double, iso: Float,
                          context: CIContext) -> [CIImage] {
        guard let first = images.first else { return images }
        guard let dark else {
            CaptureDiagnostics.mark("stack: no dark frames kept")
            return images
        }
        let w = Int(first.extent.width), h = Int(first.extent.height)
        guard DarkFrames.matches(dark.info, exposureSeconds: exposure, iso: iso, width: w, height: h) else {
            CaptureDiagnostics.mark(String(format: "stack: dark frames not used (kept %@ %dx%d; this stack 1/%.0f s ISO %.0f %dx%d)",
                                           dark.info.summary, dark.info.width, dark.info.height, 1 / exposure, iso, w, h))
            return images
        }
        let out = images.map { DarkFrames.subtract(dark.master, from: $0) }
        // Self-check: the first frame got darker by about the master's average (allowing for black clamping).
        let before = DarkFrames.measure(first, context: context).mean, after = DarkFrames.measure(out[0], context: context).mean
        let drop = before - after
        let ok = drop >= 0 && drop <= dark.info.mean * 1.2 + 0.002
        CaptureDiagnostics.mark(String(format: "stack: dark frames subtracted (%@); dark SELF-CHECK %@: first frame %.4f -> %.4f (master %.4f)",
                                       dark.info.summary, ok ? "PASS" : "FAIL", before, after, dark.info.mean), level: ok ? .info : .error)
        return out
    }

    /// Test mode (-diagDarkTest YES): the whole dark-frame path once, 6 s after the camera is ready.
    @MainActor
    func runDarkSelfTestIfRequested() {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagDarkTest") else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            // The user's own dark frames and camera settings, put back at the end (devices are returned as found;
            // the test's manual 1/30 s ISO 400 once carried into the next test parts, device slot 2026-12-12).
            // As kept on disk (camera orientation, no flip): darkForStack() gives it the current flip for a stack, and
            // putting that back would bake the flip into the master (review E13 2026-12-27).
            let found = darkFrame == nil ? nil : (try? DarkFrames.folder()).flatMap { DarkFrames.load(from: $0) }
            let foundSettings = currentSettings()
            CaptureDiagnostics.mark("dark test: manual 1/30 s ISO 400 for this launch, Stack mode; dark frames found: \(found?.info.summary ?? "none")")
            setManualExposure(duration: 1.0 / 30, iso: 400)
            setCaptureMode(.stack)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await takeDarkFrames()
            await takeDarkFrames(acceptAnyway: true)
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            handle(.shutter(delay: 0), from: "dark test")
            // Wait for the stack to be taken and saved (at most 60 s), then put the dark frames back as found.
            for _ in 0..<120 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if !isBusy, pendingSaves == 0 { break }
            }
            if let found, let dir = try? DarkFrames.folder() {
                try? DarkFrames.save(found.master, info: found.info, context: luckyContext, in: dir)
                darkFrame = found.info
            } else {
                removeDarkFrames()
            }
            applySavedSettings(foundSettings, resetOthers: true)
            CaptureDiagnostics.mark("dark test done: dark frames put back as found (\(darkFrame?.summary ?? "none")); camera settings put back: \(foundSettings.summary)")
        }
    }
}
