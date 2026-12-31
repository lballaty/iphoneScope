//
// File: DigiScope/LongStackCapture.swift
// Description: Long astro stacks on the camera phone (build 5): Stack with 50, 100, 200 or 300 frames. Each frame (up
//              to 1 s, the iPhone's limit) is combined as it arrives into one running mean (StarStack.RunningMean), so
//              memory does not grow with the frame count; the next frame is taken while the previous one is combined.
//              Each frame has the dark frames subtracted when they match, then is aligned on the stars (matched to the
//              previous frame, chained to the first), or, when the first frame has too few stars (night scene), by
//              picture onto the first frame.
//              Stops, keeping what was combined: the shutter (either phone), all frames taken, 10 frames in a row whose
//              stars could not be matched (the stars have left the view), the phone critically hot, or the battery at
//              Repeat's battery-stop level. Every stop is logged with its reason.
//              Logged: the start (frames, shutter, ISO, dark frames, temperature, battery), one line per frame (stars,
//              matches, fit error, turn, shift, or why it was skipped), the outcome. Self-checks: frames combined plus
//              skipped equal frames taken; the result's brightness is that of the frames combined; the shutter
//              stops a running stack without the "start anyway?" question.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): stop-without-question self-check
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): setup record and location
//               stamped on the result (mode LongStack, frames combined of taken), with a read-back self-check
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J3): Long exposure (a Single press beyond the camera's longest shutter)
//               runs as a long stack of frames at that longest (runLongStack longExposure:)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): the running mean shown as it builds up (LiveComposite.swift), at
//               most once a second, rendered on the stacker's queue; Stop and keep ends it like the shutter
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
//               blocked while mounting mode is on (MountingCapture.swift)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import CoreImage
import Foundation
import UIKit
import os

/// Combines long-stack frames on its own queue, one at a time. Unchecked Sendable: every mutable member is used only
/// on `queue` (serial); the rest is set once in init.
final class LongStacker: @unchecked Sendable {
    enum Alignment: String {
        case stars = "on the stars"
        case picture = "by picture (night scene)"
        /// No stars and no detail (a black or flat first frame): combined as taken, as on a tripod.
        case asTaken = "not at all: no detail to line up, combined as taken (tripod)"
    }

    struct Outcome {
        var combined = 0
        var skipped: [String: Int] = [:]
        var skippedInARow = 0
        /// How frames are lined up, decided by the first frame.
        var alignment: Alignment?
        /// Mean brightness of each combined frame (after alignment), for the self-check.
        var frameMeans: [Double] = []
    }

    private let queue = DispatchQueue(label: "DigiScope.longstack", qos: .userInitiated)
    private let context: CIContext
    private let dark: (master: CIImage, info: DarkFrameInfo)?
    private let exposure: Double
    private let iso: Float
    // Queue only.
    private var mean: RunningMean?
    private var first: CIImage?
    private var previousStars: [Star] = []
    private var chain = CGAffineTransform.identity
    private var outcome = Outcome()
    private var darkUsed: Bool?

    init(context: CIContext, dark: (master: CIImage, info: DarkFrameInfo)?, exposure: Double, iso: Float) {
        self.context = context
        self.dark = dark
        self.exposure = exposure
        self.iso = iso
    }

    /// Combines one frame (photo data); calls back with the log line for it.
    func add(_ data: Data, number: Int) async -> String {
        await withCheckedContinuation { continuation in
            queue.async {
                let line = autoreleasepool { self.combine(data, number: number) }
                continuation.resume(returning: line)
            }
        }
    }

    private func skip(_ reason: String, _ number: Int) -> String {
        outcome.skipped[reason, default: 0] += 1
        outcome.skippedInARow += 1
        return "long stack frame \(number): skipped (\(reason))"
    }

    private func combine(_ data: Data, number: Int) -> String {
        guard let decoded = PhotoTools.uprightImage(data) else { return skip("could not be read", number) }
        var image = decoded
        if let dark {
            let w = Int(decoded.extent.width), h = Int(decoded.extent.height)
            let fits = DarkFrames.matches(dark.info, exposureSeconds: exposure, iso: iso, width: w, height: h)
            if darkUsed == nil {
                darkUsed = fits
                CaptureDiagnostics.mark(fits ? "long stack: dark frames subtracted from every frame (\(dark.info.summary))"
                                        : "long stack: dark frames not used (kept \(dark.info.summary); frames \(String(format: "1/%.0f s", 1 / exposure)) ISO \(Int(iso)) \(w)x\(h))")
            }
            if fits { image = DarkFrames.subtract(dark.master, from: decoded) }
        }
        let extent = image.extent
        guard let first else {
            // The first frame decides how the rest are aligned.
            let stars = StarField.detect(image, context: context)
            let detail = StarField.detail(image, context: context)
            outcome.alignment = stars.count >= StarField.minStarsForStarAlignment ? .stars
                : detail >= StarField.minDetail ? .picture : .asTaken
            previousStars = stars
            self.first = image
            mean = RunningMean(extent: extent)
            guard let mean else { return skip("no memory for the stack", number) }
            mean.add(image)
            outcome.combined = 1
            outcome.skippedInARow = 0
            outcome.frameMeans.append(DarkFrames.measure(image.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: context).mean)
            return String(format: "long stack frame %d: first frame, %d stars, detail %.4f → aligned %@",
                          number, stars.count, detail, outcome.alignment?.rawValue ?? "?")
        }
        guard extent == first.extent, let mean else { return skip("size differs from the first frame (phone turned?)", number) }
        var detail: String
        switch outcome.alignment {
        case .stars?:
            let stars = StarField.detect(image, context: context)
            // Not matched: the next frame is compared with the last frame that was.
            guard let m = StarField.match(stars, to: previousStars) else {
                return skip("\(stars.count) stars, too few matched", number)
            }
            chain = m.transform.concatenating(chain)
            previousStars = stars
            let turn = atan2(Double(chain.b), Double(chain.a)) * 180 / .pi
            detail = String(format: "%d stars, %d matched, fit %.2f px, turn %.2f deg, shift (%.1f, %.1f)",
                            stars.count, m.matched, m.rms, turn, chain.tx, chain.ty)
        case .picture?:
            guard let shift = StarField.pictureShift(of: image, onto: first, context: context) else {
                return skip("picture could not be lined up", number)
            }
            chain = CGAffineTransform(translationX: shift.x, y: shift.y)
            detail = String(format: "by picture, shift (%.1f, %.1f)", shift.x, shift.y)
        case .asTaken?, nil:
            chain = .identity
            detail = "combined as taken"
        }
        let onto = image.transformed(by: chain).clampedToExtent().cropped(to: extent)
        mean.add(onto)
        outcome.combined += 1
        outcome.skippedInARow = 0
        outcome.frameMeans.append(DarkFrames.measure(onto.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: context).mean)
        return "long stack frame \(number): \(detail)"
    }

    /// Combines one frame and, when the live preview is due (J18, LiveComposite.swift), renders the running mean at
    /// preview size on this queue, so it never races the accumulator.
    func add(_ data: Data, number: Int, composite: LiveCompositeSession) async -> String {
        await withCheckedContinuation { continuation in
            queue.async {
                let line = autoreleasepool { () -> String in
                    let before = self.outcome.combined
                    let line = self.combine(data, number: number)
                    if self.outcome.combined > before, let mean = self.mean,
                       composite.frameCombined(total: self.outcome.combined) {
                        composite.render(mean.image, context: self.context)
                    }
                    return line
                }
                continuation.resume(returning: line)
            }
        }
    }

    /// The state so far (queue-safe).
    func snapshot() async -> Outcome {
        await withCheckedContinuation { c in queue.async { c.resume(returning: self.outcome) } }
    }

    /// The combined picture (nil if nothing combined), and its mean brightness for the self-check.
    func result() async -> (image: CIImage, mean: Double)? {
        await withCheckedContinuation { c in
            queue.async {
                guard let mean = self.mean, mean.count > 0 else { return c.resume(returning: nil) }
                // Rendered out of the accumulator, so it no longer depends on the buffer.
                let e = mean.extent
                guard let cg = self.context.createCGImage(mean.image, from: e, format: .RGBAh,
                                                           colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)) else {
                    return c.resume(returning: nil)
                }
                let image = CIImage(cgImage: cg)
                let m = DarkFrames.measure(image.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: self.context).mean
                c.resume(returning: (image, m))
            }
        }
    }
}

extension CameraModel {
    /// Frame counts offered for Stack: 12 is today's Stack; more is a long stack.
    static let stackFrameChoices = [12, 50, 100, 200, 300]
    /// This many frames in a row without matched stars: the stars have left the view.
    static let longStackMaxSkippedInARow = 10

    /// The shutter (either phone) during a long stack: stop it, keeping what was combined.
    @MainActor
    func stopLongStack(reason: String) {
        guard isLongStacking, longStackStopReason == nil else { return }
        longStackStopReason = reason
        CaptureDiagnostics.mark("long stack: stop asked (\(reason))")
    }

    /// `longExposure` (J3, Design/Slow-Shutter.md): a Single press beyond the camera's longest shutter, made as this
    /// stack of `frames` at that longest (each frame a bracketed still at the raised ISO, SlowShutter.swift).
    @MainActor
    func runLongStack(trigger: SetupTrigger? = nil, longExposure: LongExposurePlan? = nil) async {
        if mountingBlocks(.longStack, source: trigger.flatMap(Self.captureSource(of:))) { return }
        // Test mode only: -diagStackFrames N and -diagStackBatteryStop P for this launch (never saved).
        let total = longExposure?.frames ?? CaptureDiagnostics.stackFrames ?? stackFrames
        let batteryStop = CaptureDiagnostics.stackBatteryStop ?? repeatSettings.batteryStop
        let frameDuration = longExposure?.frameDuration ?? exposureDuration
        let frameISO = longExposure.map { Float($0.frameISO) } ?? iso
        let shutterText = "\(SlowShutterRules.secondsText(frameDuration)) s"
        if let longExposure {
            CaptureDiagnostics.mark("[SLOW_SHUTTER] \(longExposure.logText), total \(SlowShutterRules.secondsText(Double(total) * frameDuration)) s")
            longExposureFrames = total
        }
        defer { if longExposure != nil { longExposureFrames = nil } }
        let thermal = { CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState }
        // The battery is read here, not only during Repeat (device slot 2026-12-12: "battery unknown", so the
        // battery stop never acted outside Repeat).
        UIDevice.current.isBatteryMonitoringEnabled = true
        updateBattery()
        CaptureDiagnostics.mark("long stack start\(longExposure != nil ? " (Long exposure)" : ""): \(total) frames, \(shutterText) ISO \(Int(frameISO)), exposure \(isManualExposure ? "manual" : "auto (held)"), dark frames \(darkFrame?.summary ?? "none kept"), thermal \(DiagnosticsLog.thermalName(thermal())), battery \(batteryPercent.map { "\($0)%" } ?? "unknown"), battery stop \(batteryStop)%")
        warningMonitor.checkStorage()
        // J15 (Design/RAW-And-High-Resolution.md): with RAW on, the combined result is saved as a 16-bit TIFF too, for a
        // long stack from Stack's frame count and for a slow-shutter Long exposure alike (both run here).
        let wantsTIFF = rawPlanNow(.longStack).stackTIFF
        // Every frame at one phone hold, and the dark master turned to it (Design/Phone-Hold.md, audit D3); a Repeat run
        // already keeps its own.
        let ownHoldRun = holdForRun.withLock { $0 } == nil
        if ownHoldRun { beginHoldRun("long stack") }
        defer { if ownHoldRun { endHoldRun() } }
        let stacker = LongStacker(context: luckyContext, dark: darkForStack(), exposure: frameDuration, iso: frameISO)
        let held = await holdCameraSettings()
        // The setup record and location as the frames are taken (settings held), stamped on the result (build 5).
        var setup = recordSetupInPhotos ? setupRecord(mode: .longStack, trigger: trigger) : nil
        // The press's position; a fresh fix the press asked for ("When I move") is bound when the result is saved.
        let geoShot = captureGeo.shotGeo()
        // Photos' aspect ratio as at the press: the combined photo is cropped when it is saved (AspectRatioCapture.swift).
        let crop = aspectCropAtPress("long stack")
        isLongStacking = true
        longStackStopReason = nil
        // Self-check: a shutter press now stops the stack, and must not be held up by the "start anyway?"
        // question even when the phone has a red warning (Build 5 integration 2026-12-14: it asked, and a
        // "no" left the stack running).
        var hotState = snapshot
        hotState.warnings = [DeviceWarning(id: "thermal", level: .red, text: "test", symbol: "thermometer", dismissible: false)]
        let asked = hotState.preflightQuestion(for: hotState.shutterCommand(delay: 0))
        CaptureDiagnostics.mark(asked == nil
                                ? "long stack SELF-CHECK PASS: the shutter stops it without a start question"
                                : "long stack SELF-CHECK FAIL: the shutter would ask \"\(asked ?? "")\" before stopping it",
                                level: asked == nil ? .info : .error)
        defer {
            isLongStacking = false
            longStackStopReason = nil
            burstProgress = nil
        }
        // Watch it build up (J18): the running mean on screen and on the remote, about once a second.
        let composite = beginLiveComposite(longExposure != nil ? .longExposure : .longStack)
        var firstData: Data?
        var taken = 0
        var combining: Task<String, Never>?
        var hotLogged = false
        // `reason` in English for the log; `shownReason` the same on screen, in the phone's language.
        var reason = "all frames taken"
        var shownReason: LocalizedStringResource = "all frames taken"
        for i in 1...total {
            if let asked = longStackStopReason {
                reason = asked
                shownReason = LocalizedStringResource("stopped with the shutter", comment: "Why a long stack stopped")
                break
            }
            let t = thermal()
            if t == .critical {
                reason = "phone too hot (thermal critical)"
                shownReason = LocalizedStringResource("phone too hot", comment: "Why a long stack stopped")
                break
            }
            if t == .serious, !hotLogged {
                hotLogged = true
                CaptureDiagnostics.mark("long stack: phone hot (thermal serious) at frame \(i); continuing, stops if critical", level: .warning)
            }
            updateBattery()
            if let b = batteryPercent, b <= batteryStop {
                reason = "battery at \(b)% (stop at \(batteryStop)%)"
                shownReason = LocalizedStringResource("battery at \(b)% (stop at \(batteryStop)%)", comment: "Why a long stack stopped")
                break
            }
            let sofar = await stacker.snapshot()
            if sofar.skippedInARow >= Self.longStackMaxSkippedInARow {
                // Say what happened for the way frames are lined up (it said "stars left the view" for night scenes).
                let n = Self.longStackMaxSkippedInARow
                reason = sofar.alignment == .stars
                    ? "stars left the view (\(n) frames in a row not matched)"
                    : "the scene could not be lined up (\(n) frames in a row)"
                shownReason = sofar.alignment == .stars
                    ? LocalizedStringResource("stars left the view (\(n) frames in a row not matched)", comment: "Why a long stack stopped")
                    : LocalizedStringResource("the scene could not be lined up (\(n) frames in a row)", comment: "Why a long stack stopped")
                break
            }
            burstProgress = i
            let shot: CapturedPhoto
            do {
                shot = try await takePhoto(raw: false, fast: true)
            } catch {
                reason = "frame \(i) failed: \(error.localizedDescription)"
                shownReason = LocalizedStringResource("frame \(i) failed: \(error.localizedDescription)",
                                                      comment: "Why a long stack stopped; the argument is the system's error text")
                CaptureDiagnostics.mark("long stack: \(reason)", level: .error)
                break
            }
            taken += 1
            guard let data = shot.processed else { continue }
            if firstData == nil { firstData = data }
            // One frame combined while the next is taken; never more (memory).
            if let previous = combining { CaptureDiagnostics.mark(await previous.value) }
            combining = Task { await stacker.add(data, number: i, composite: composite) }
        }
        if let previous = combining { CaptureDiagnostics.mark(await previous.value) }
        restoreCameraSettings(held)
        burstProgress = nil
        let outcome = await stacker.snapshot()
        let skipped = outcome.skipped.values.reduce(0, +)
        CaptureDiagnostics.mark("long stack stopped: \(reason); taken \(taken), combined \(outcome.combined), skipped \(skipped)\(outcome.skipped.isEmpty ? "" : " (\(outcome.skipped.map { "\($0.value) \($0.key)" }.joined(separator: ", ")))")")
        let counted = outcome.combined + skipped == taken
        CaptureDiagnostics.mark("long stack SELF-CHECK \(counted ? "PASS" : "FAIL"): combined \(outcome.combined) + skipped \(skipped) = taken \(taken)",
                                level: counted ? .info : .error)
        let combinedResult = firstData == nil ? nil : await stacker.result()
        // The live preview ends with the frames (the result is combined and saved next); its self-checks.
        endLiveComposite(composite, resultMean: combinedResult?.mean)
        guard let firstData, let result = combinedResult else {
            show("Stack: nothing combined (\(shownReason))")
            return
        }
        let expected = outcome.frameMeans.isEmpty ? 0 : outcome.frameMeans.reduce(0, +) / Double(outcome.frameMeans.count)
        // Within 5%, with a floor for black frames (0 against 0 failed on the device, 2026-12-12).
        let kept = abs(result.mean - expected) <= max(0.05 * expected, 0.002)
        CaptureDiagnostics.mark(String(format: "long stack SELF-CHECK %@: brightness kept by the running mean (%.4f, frames %.4f)",
                                       kept ? "PASS" : "FAIL", result.mean, expected), level: kept ? .info : .error)
        show("Combining \(outcome.combined) frames…")
        let settings = picture
        let context = luckyContext
        let sink = reviewSink
        let made = await Task.detached(priority: .userInitiated) { () -> (data: Data?, tiff: Data?) in
            let adjusted = PictureFilter.apply(result.image, settings: settings, context: context)
            let data = PhotoTools.encode(adjusted, likeOriginal: firstData, context: context)
            if let data, let review = PhotoTools.reviewPayload(data, context: context) { sink?(review) }
            // The 16-bit TIFF from the same floating-point result (whole, like RAW).
            let started = CACurrentMediaTime()
            let tiff = wantsTIFF ? StackTIFF.encode(adjusted, likeOriginal: firstData, context: context) : nil
            if wantsTIFF {
                CaptureDiagnostics.mark(tiff.map { String(format: "long stack 16-bit TIFF: %@ in %.0f ms", LargeFileGuard.megabytes(Int64($0.count)),
                                                          (CACurrentMediaTime() - started) * 1000) } ?? "long stack 16-bit TIFF could not be made",
                                        level: tiff == nil ? .error : .info)
            }
            return (data, tiff)
        }.value
        let data = made.data
        guard let data else {
            CaptureDiagnostics.mark("long stack failed: the result could not be encoded", level: .error)
            show("Stack failed: the result could not be saved")
            return
        }
        setup?.framesTaken = taken
        setup?.framesUsed = outcome.combined
        let stamped = await stampCombined(data, record: setup, geo: captureGeo.resolve(geoShot), label: "long stack", crop: crop)
        let saveError = await PhotoLibrary.save([stamped.photo])
        CaptureDiagnostics.mark(saveError == nil ? "stack saved (long, \(outcome.combined) frames)" : "stack save failed: \(saveError ?? "")",
                                level: saveError == nil ? .info : .error)
        if saveError == nil, let tiff = made.tiff {
            await saveStackTIFF(tiff, photoName: stamped.photo.photoName, geo: stamped.photo.geo)
        }
        if let saveError {
            warningMonitor.saveFailed("Stack photo not saved – \(Self.shownReason(saveError))")
        } else {
            // The whole picture for a timelapse (only the photo is cropped to the aspect ratio).
            collectTimelapseFrame(data)
            let seconds = SlowShutterRules.secondsText(Double(outcome.combined) * frameDuration)
            let text: LocalizedStringResource = longExposure != nil
                ? (reason == "all frames taken"
                   ? LocalizedStringResource("Saved long exposure \(seconds) s (\(outcome.combined) frames)",
                                             comment: "A long exposure was saved: total seconds and frames combined")
                   : LocalizedStringResource("Saved long exposure \(seconds) s (\(outcome.combined) frames) – stopped: \(shownReason)",
                                             comment: "A long exposure was saved early: total seconds, frames combined, why it stopped"))
                : reason == "all frames taken" ? "Saved stack of \(outcome.combined)"
                : "Saved stack of \(outcome.combined) – stopped: \(shownReason)"
            if let problem = stamped.problem { show("\(text) – setup not recorded: \(problem)") } else { show(text) }
        }
    }
}

extension CaptureDiagnostics {
    /// -diagStackFrames N (test mode): a long stack of N frames (10...300) for this launch.
    static var stackFrames: Int? {
        guard isEnabled else { return nil }
        let n = UserDefaults.standard.integer(forKey: "diagStackFrames")
        return n > 0 ? min(300, max(10, n)) : nil
    }

    /// -diagStackBatteryStop P (test mode): the long stack's battery stop for this launch.
    static var stackBatteryStop: Int? {
        guard isEnabled, UserDefaults.standard.object(forKey: "diagStackBatteryStop") != nil else { return nil }
        return UserDefaults.standard.integer(forKey: "diagStackBatteryStop")
    }
}
