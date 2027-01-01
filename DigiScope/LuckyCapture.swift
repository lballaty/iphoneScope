//
// File: DigiScope/LuckyCapture.swift
// Description: Lucky mode on the camera phone (Moon and planets). One shutter press takes the target's
//              number of frames from the live video stream at its full rate (about 30 a second), scores each
//              as it arrives (LuckyImaging.measure), keeps only the best few in memory, then aligns and
//              averages them, applies the picture adjustments and saves one photo with the setup recorded.
//              Focus, exposure and white balance are held for the run, as for Stack.
//              Every run logs: the frame rate reached, frames skipped because scoring was still busy, frames
//              with nothing bright in them, the scores, the alignment, the time taken and the outcome. These
//              numbers answer whether the video stream or fast photos give more usable frames on a device.
//              Self-checks (logged "SELF-CHECK"): the run reached its frames or its time limit, brightness
//              was kept by the averaging, and at least one frame was usable.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): setup record (mode Lucky,
//               target, best used of scored) and location stamped on the result, with a read-back self-check
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
//               blocked while mounting mode is on (MountingCapture.swift)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               "Saved Lucky: best N of M" and the setup record's target name no longer name the Moon or a planet
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): one phone hold for the Lucky run's frames and crop
//              (Design/Phone-Hold.md)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a08f7c27d5a372940): the save message's "No telescope eyepiece seen" note in Scope
//

import AVFoundation
import CoreImage
import ImageIO
import os

extension CameraModel {
    /// Lucky: frames from the live stream, the best kept, aligned, averaged, saved as one photo.
    @MainActor
    func runLucky(trigger: SetupTrigger? = nil) async {
        if mountingBlocks(.lucky, source: trigger.flatMap(Self.captureSource(of:))) { return }
        // Test mode only (-diagCapture YES): -diagLuckyTarget moon|planet and -diagLuckyFrames N for this run,
        // never saved as the user's choice.
        let target = CaptureDiagnostics.luckyTarget ?? luckyTarget
        let frames = CaptureDiagnostics.luckyFrames ?? target.frameCount
        // One phone hold for the frames' turn and the crop (Design/Phone-Hold.md); a Repeat run already keeps its own.
        refreshHold()
        let ownHoldRun = holdForRun.withLock { $0 } == nil
        if ownHoldRun { beginHoldRun("Lucky") }
        defer { if ownHoldRun { endHoldRun() } }
        var plan = LuckyRunner.Plan(target: target, frames: frames,
                                    keep: LuckyImaging.keepCount(of: frames, fraction: target.keepFraction),
                                    orientation: luckyOrientation())
        plan.spares = LuckyRunner.spareCount(keep: plan.keep)
        plan.testDisc = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagLuckyTestDisc")
        if plan.testDisc { CaptureDiagnostics.mark("lucky: test disc drawn into every frame (-diagLuckyTestDisc, test mode)") }
        let shutterText = exposureDuration > 0 ? String(format: "1/%.0f s", 1 / exposureDuration) : "?"
        // The stored value and the shown name (E30): "target Moon (Whole picture)".
        CaptureDiagnostics.mark(String(format: "lucky start: target %@ (%@), %d frames, keep %d (+%d spare), shutter %@, ISO %.0f, zoom %.2f, focus %@",
                                       target.rawValue, target.recordName, plan.frames, plan.keep, plan.spares, shutterText, iso, zoom,
                                       isFocusLocked ? String(format: "locked %.3f", lensPosition) : "auto"))
        // Air moves in hundredths of a second: longer shutters blur every frame the same way.
        if exposureDuration > LuckyImaging.longestUsefulShutter {
            CaptureDiagnostics.mark("lucky warning: shutter \(shutterText) is long for lucky imaging (1/100 s or faster recommended)", level: .warning)
            show("Lucky works best at 1/100 s or faster (now \(shutterText))")
        }
        warningMonitor.checkStorage()
        let held = await holdCameraSettings()
        CaptureDiagnostics.mark("lucky: settings held")
        // The setup record and location as the frames are taken (settings held), stamped on the result (build 5).
        var setup = recordSetupInPhotos ? setupRecord(mode: .lucky, trigger: trigger) : nil
        setup?.target = target.recordName
        // The press's position; a fresh fix the press asked for ("When I move") is bound when the result is saved.
        let geoShot = captureGeo.shotGeo()
        // Photos' aspect ratio as at the press: the combined photo is cropped when it is saved (AspectRatioCapture.swift).
        let crop = aspectCropAtPress("lucky")

        let summary: LuckyRunner.Summary = await withCheckedContinuation { continuation in
            lucky.start(plan, progress: { [weak self] n in self?.burstProgress = n }) { continuation.resume(returning: $0) }
            // Time limit: twice the time the frames need at 30 a second, plus 10 s.
            let limit = Double(plan.frames) / 30 * 2 + 10
            DispatchQueue.main.asyncAfter(deadline: .now() + limit) { [weak self] in
                guard let self, self.lucky.isActive else { return }
                self.lucky.finish(reason: String(format: "time limit %.0f s", limit))
            }
        }
        restoreCameraSettings(held)
        burstProgress = nil
        logLuckyFrames(summary)

        guard !summary.kept.isEmpty else {
            let why = summary.unmeasured.max { $0.value < $1.value }?.key ?? "no frames arrived"
            CaptureDiagnostics.mark("lucky failed: no usable frame (\(why)); SELF-CHECK FAIL: at least one usable frame", level: .error)
            show("Lucky: nothing to stack – centre the subject and check exposure")
            return
        }
        show("Lining up \(summary.kept.count) sharpest of \(summary.measured)…")
        let settings = picture
        let sink = reviewSink
        let record = luckyRecord(summary)
        let context = luckyContext
        let combineStarted = Date()
        let gyroAlign = CaptureDiagnostics.luckyGyroAlign
        let made = await Task.detached(priority: .userInitiated) { () -> (data: Data?, result: LuckyImaging.Result?, brightness: (Double, Double)?) in
            // The kept frames, then the spares that may stand in for kept ones that don't line up (plan B6).
            let all = summary.kept + summary.spares
            guard let result = LuckyImaging.combine(all.map(\.image), measures: all.map(\.measure), context: context,
                                                    spares: summary.spares.count, attitudes: all.map(\.attitude),
                                                    times: all.map(\.time), useMotionSensor: gyroAlign)
            else { return (nil, nil, nil) }
            let brightness = LuckyImaging.brightnessCheck(result, frames: all.map(\.image), context: context)
            let adjusted = PictureFilter.apply(result.image, settings: settings, context: context)
            let data = LuckyImaging.encodeHEIC(adjusted, record: record, context: context)
            if let data, let review = PhotoTools.reviewPayload(data, context: context) { sink?(review) }
            return (data, result, brightness)
        }.value
        let combineSeconds = Date().timeIntervalSince(combineStarted)
        guard let data = made.data, let result = made.result else {
            CaptureDiagnostics.mark(String(format: "lucky failed: %d kept frames could not be combined or encoded (%.1f s)",
                                           summary.kept.count, combineSeconds), level: .error)
            show("Lucky failed: the frames could not be combined")
            return
        }
        let shifts = result.shifts.map { hypot($0.x, $0.y) }
        CaptureDiagnostics.mark(String(format: "lucky combined: used %d of %d, rejected %d (alignment), from spares %d of %d, by drift line %d, off the drift line %d, by motion sensor %d%@, largest shift %.1f px, %@, %.1f s",
                                       result.used.count, summary.kept.count, result.rejected.count, result.fromSpares,
                                       summary.spares.count, result.byDrift, result.offLine, result.byMotion,
                                       gyroAlign ? " (switch on)" : " (off)", shifts.max() ?? 0,
                                       result.circle.map { String(format: "inside the eyepiece circle r %.0f px", $0.radius) } ?? "whole frame (no ring)",
                                       combineSeconds))
        if let d = result.drift {
            CaptureDiagnostics.mark(String(format: "lucky drift line: %.1f, %.1f px/s from %d frames, spread %.1f px",
                                           d.v.x, d.v.y, d.samples, d.spread))
        }
        // One line per frame tried, for Tools/AstroMeasurements/plot-alignment-log.py (shift against time; the drift
        // line and the motion sensor's prediction beside each measured shift).
        for r in result.records { CaptureDiagnostics.mark("lucky align \(r.line)") }
        CaptureDiagnostics.mark("lucky align summary: fine window \(result.windowPlacement); \(FrameAlignment.Record.psrMargin(result.records))")
        let withAttitude = (summary.kept + summary.spares).filter { $0.attitude != nil }.count
        if let m = result.motion {
            CaptureDiagnostics.mark(String(format: "lucky motion model: from %d lined-up frames, fit within %.1f px (frames with attitude %d)",
                                           m.samples, m.residual, withAttitude))
        } else {
            CaptureDiagnostics.mark("lucky motion model: none (frames with attitude \(withAttitude); needs \(AlignmentFallback.MotionModel.minimumSamples) lined-up frames that turned, and a fit within \(Int(AlignmentFallback.MotionModel.maxResidual)) px)")
        }
        if let (stack, frames) = made.brightness {
            let ok = frames > 0 && abs(stack / frames - 1) < 0.05
            CaptureDiagnostics.mark(String(format: "lucky SELF-CHECK %@: brightness kept by averaging (stack %.4f, frames %.4f)",
                                           ok ? "PASS" : "FAIL", stack, frames), level: ok ? .info : .error)
        }
        setup?.framesTaken = summary.measured
        setup?.framesUsed = result.used.count
        let stamped = await stampCombined(data, record: setup, geo: captureGeo.resolve(geoShot), label: "lucky", crop: crop)
        let saved = stamped.photo.processed ?? data
        let saveError = await PhotoLibrary.save([stamped.photo])
        CaptureDiagnostics.mark(saveError == nil ? "lucky saved (\(saved.count) bytes)" : "lucky save failed: \(saveError ?? "")",
                                level: saveError == nil ? .info : .error)
        if let saveError {
            warningMonitor.saveFailed("Lucky photo not saved – \(Self.shownReason(saveError))")
        } else {
            // The whole picture for a timelapse (only the photo is cropped to the aspect ratio).
            collectTimelapseFrame(data)
            let few = FewFramesLinedUp.isFew(used: result.used.count, intended: summary.kept.count)
            if few {
                CaptureDiagnostics.mark("lucky WARNING: only \(result.used.count) of \(summary.kept.count) sharpest frames lined up (the view moved or too little detail); person told",
                                        level: .warning)
            }
            let text: LocalizedStringResource = few
                ? "Saved Lucky from only \(result.used.count) of \(summary.kept.count) frames: the view moved. Hold the scope still (timer Steady)."
                : "Saved Lucky: best \(result.used.count) of \(summary.measured)"
            if let problem = stamped.problem { show("\(text) – setup not recorded: \(problem)") } else {
                // Lined up over the whole frame in Scope with no eyepiece circle seen this session: the save message
                // says so (operator 2027-01-01; FocusWarningCamera.swift).
                showSaved(text, noTelescope: noTelescopeSaveNote(wholeFrame: result.circle == nil), label: "lucky")
            }
        }
    }

    /// The run's frame numbers, one line (and the self-check on the frame count).
    private func logLuckyFrames(_ s: LuckyRunner.Summary) {
        let q = s.qualities.sorted()
        let spread = q.isEmpty ? "none" : String(format: "best %.2f, median %.2f, worst %.2f, kept down to %.2f",
                                                  q.last!, q[q.count / 2], q.first!, s.kept.last?.measure.quality ?? 0)
        let unmeasured = s.unmeasured.isEmpty ? "none" : s.unmeasured.map { "\($0.value) \($0.key)" }.joined(separator: ", ")
        CaptureDiagnostics.mark(String(format: "lucky frames: %@ after %.1f s; received %d (%.1f/s), scored %d (%.1f/s usable), copied %d (only frames that would be kept), skipped while scoring %d, dropped by the camera %d, unusable: %@; scores %@; object %.0f px%@",
                                       s.stopReason, s.seconds, s.received, s.receivedPerSecond, s.measured, s.usablePerSecond,
                                       s.copied, s.skippedBusy, s.droppedByCamera, unmeasured, spread, s.kept.first?.measure.objectSide ?? 0,
                                       s.kept.first?.measure.filled == true ? " (fills the frame)" : ""))
        let reached = s.stopReason == "all frames taken"
        CaptureDiagnostics.mark("lucky SELF-CHECK \(reached ? "PASS" : "FAIL"): \(s.plan.frames) frames handled (\(s.stopReason))",
                                level: reached ? .info : .warning)
    }

    /// What the photo records about how it was made.
    private func luckyRecord(_ s: LuckyRunner.Summary) -> LuckyImaging.Record {
        LuckyImaging.Record(target: s.plan.target, kept: s.kept.count, scored: s.measured,
                            exposureSeconds: exposureDuration, iso: iso, zoom: Double(zoom),
                            lensPosition: isFocusLocked ? lensPosition : nil,
                            configuration: setups.selectedConfiguration, taken: s.started)
    }
}

extension CaptureDiagnostics {
    /// -diagLuckyTarget moon|planet (test mode only).
    static var luckyTarget: LuckyImaging.Target? {
        guard isEnabled, let v = UserDefaults.standard.string(forKey: "diagLuckyTarget") else { return nil }
        return LuckyImaging.Target(rawValue: v.capitalized)
    }

    /// -diagLuckyGyroAlign YES (test mode only): the motion sensor's predictions may line frames up (off by default:
    /// research review 2026-12-27). Its predictions are logged either way.
    static var luckyGyroAlign: Bool { isEnabled && UserDefaults.standard.bool(forKey: "diagLuckyGyroAlign") }

    /// -diagLuckyFrames N (test mode only; 10...2000).
    static var luckyFrames: Int? {
        guard isEnabled else { return nil }
        let n = UserDefaults.standard.integer(forKey: "diagLuckyFrames")
        return n > 0 ? min(2000, max(10, n)) : nil
    }
}
