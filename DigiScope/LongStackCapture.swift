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
//              skipped equal frames taken; the result's brightness is that of the frames combined.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import CoreImage
import Foundation
import os

/// Combines long-stack frames on its own queue, one at a time. Unchecked Sendable: every mutable member is used only
/// on `queue` (serial); the rest is set once in init.
final class LongStacker: @unchecked Sendable {
    struct Outcome {
        var combined = 0
        var skipped: [String: Int] = [:]
        var skippedInARow = 0
        var byStars: Bool?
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
            outcome.byStars = stars.count >= StarField.minStarsForStarAlignment
            previousStars = stars
            self.first = image
            mean = RunningMean(extent: extent)
            guard let mean else { return skip("no memory for the stack", number) }
            mean.add(image)
            outcome.combined = 1
            outcome.skippedInARow = 0
            outcome.frameMeans.append(DarkFrames.measure(image.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: context).mean)
            return "long stack frame \(number): first frame, \(stars.count) stars → aligned \(outcome.byStars == true ? "on the stars" : "by picture (night scene)")"
        }
        guard extent == first.extent, let mean else { return skip("size differs from the first frame (phone turned?)", number) }
        var detail: String
        if outcome.byStars == true {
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
        } else {
            guard let shift = StarField.pictureShift(of: image, onto: first, context: context) else {
                return skip("picture could not be lined up", number)
            }
            chain = CGAffineTransform(translationX: shift.x, y: shift.y)
            detail = String(format: "by picture, shift (%.1f, %.1f)", shift.x, shift.y)
        }
        let onto = image.transformed(by: chain).clampedToExtent().cropped(to: extent)
        mean.add(onto)
        outcome.combined += 1
        outcome.skippedInARow = 0
        outcome.frameMeans.append(DarkFrames.measure(onto.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: context).mean)
        return "long stack frame \(number): \(detail)"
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

    @MainActor
    func runLongStack() async {
        // Test mode only: -diagStackFrames N and -diagStackBatteryStop P for this launch (never saved).
        let total = CaptureDiagnostics.stackFrames ?? stackFrames
        let batteryStop = CaptureDiagnostics.stackBatteryStop ?? repeatSettings.batteryStop
        let shutterText = exposureDuration >= 1 ? String(format: "%.0f s", exposureDuration) : String(format: "1/%.0f s", 1 / exposureDuration)
        let thermal = { CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState }
        CaptureDiagnostics.mark("long stack start: \(total) frames, \(shutterText) ISO \(Int(iso)), exposure \(isManualExposure ? "manual" : "auto (held)"), dark frames \(darkFrame?.summary ?? "none kept"), thermal \(DiagnosticsLog.thermalName(thermal())), battery \(batteryPercent.map { "\($0)%" } ?? "unknown"), battery stop \(batteryStop)%")
        warningMonitor.checkStorage()
        let stacker = LongStacker(context: luckyContext, dark: darkForStack(), exposure: exposureDuration, iso: iso)
        let held = await holdCameraSettings()
        isLongStacking = true
        longStackStopReason = nil
        defer {
            isLongStacking = false
            longStackStopReason = nil
            burstProgress = nil
        }
        var firstData: Data?
        var taken = 0
        var combining: Task<String, Never>?
        var hotLogged = false
        var reason = "all frames taken"
        for i in 1...total {
            if let asked = longStackStopReason { reason = asked; break }
            let t = thermal()
            if t == .critical { reason = "phone too hot (thermal critical)"; break }
            if t == .serious, !hotLogged {
                hotLogged = true
                CaptureDiagnostics.mark("long stack: phone hot (thermal serious) at frame \(i); continuing, stops if critical", level: .warning)
            }
            if let b = batteryPercent, b <= batteryStop {
                reason = "battery at \(b)% (stop at \(batteryStop)%)"
                break
            }
            if (await stacker.snapshot()).skippedInARow >= Self.longStackMaxSkippedInARow {
                reason = "stars left the view (\(Self.longStackMaxSkippedInARow) frames in a row not matched)"
                break
            }
            burstProgress = i
            let shot: CapturedPhoto
            do {
                shot = try await takePhoto(raw: false, fast: true)
            } catch {
                reason = "frame \(i) failed: \(error.localizedDescription)"
                CaptureDiagnostics.mark("long stack: \(reason)", level: .error)
                break
            }
            taken += 1
            guard let data = shot.processed else { continue }
            if firstData == nil { firstData = data }
            // One frame combined while the next is taken; never more (memory).
            if let previous = combining { CaptureDiagnostics.mark(await previous.value) }
            combining = Task { await stacker.add(data, number: i) }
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
        guard let firstData, let result = await stacker.result() else {
            show("Stack: nothing combined (\(reason))")
            return
        }
        let expected = outcome.frameMeans.isEmpty ? 0 : outcome.frameMeans.reduce(0, +) / Double(outcome.frameMeans.count)
        let kept = expected > 0 && abs(result.mean / expected - 1) < 0.05
        CaptureDiagnostics.mark(String(format: "long stack SELF-CHECK %@: brightness kept by the running mean (%.4f, frames %.4f)",
                                       kept ? "PASS" : "FAIL", result.mean, expected), level: kept ? .info : .error)
        show("Combining \(outcome.combined) frames…")
        let settings = picture
        let context = luckyContext
        let sink = reviewSink
        let data = await Task.detached(priority: .userInitiated) { () -> Data? in
            let adjusted = PictureFilter.apply(result.image, settings: settings, context: context)
            let data = PhotoTools.encode(adjusted, likeOriginal: firstData, context: context)
            if let data, let review = PhotoTools.reviewPayload(data, context: context) { sink?(review) }
            return data
        }.value
        guard let data else {
            CaptureDiagnostics.mark("long stack failed: the result could not be encoded", level: .error)
            show("Stack failed: the result could not be saved")
            return
        }
        let saveError = await PhotoLibrary.save([CapturedPhoto(processed: data, raw: nil)])
        CaptureDiagnostics.mark(saveError == nil ? "stack saved (long, \(outcome.combined) frames)" : "stack save failed: \(saveError ?? "")",
                                level: saveError == nil ? .info : .error)
        if let saveError {
            warningMonitor.saveFailed("Stack photo not saved – \(Self.reason(saveError))")
        } else {
            collectTimelapseFrame(data)
            show("Saved stack of \(outcome.combined)\(reason == "all frames taken" ? "" : " – stopped: \(reason)")")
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
