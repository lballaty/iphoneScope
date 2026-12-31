//
// File: DigiScope/LiveComposite.swift
// Description: Watch a long exposure build up (J18, research R9; Design/Live-Long-Exposure.md). While a Long exposure, a
//              Stack (12 frames or a long stack) or a star-trail Repeat run builds its picture, the result so far is
//              rendered at most once a second (LiveCompositeRules), from the accumulator the run already keeps
//              (RunningMean / RunningMax, StarStack.swift), at 960 px: shown over the live view on the camera phone with
//              the frame count and elapsed time and a "Stop and keep" button, and sent to the remote in place of the live
//              picture. Every render is logged with its time and gap; the run's end logs the cadence self-check and, for
//              mean runs, that the preview's brightness is the saved result's.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18)
// Created: 2026-12-30
//

import CoreImage
import ImageIO
import QuartzCore
import SwiftUI
import UIKit

/// What the camera phone's screen shows while a run builds up.
struct LiveCompositeFrame {
    var image: UIImage
    var state: LiveCompositeState
    /// When the run started (the on-screen clock ticks from it between renders).
    var started: Date
}

/// One run's live preview. Thread-safe: frames are combined on the run's own queue, the screen is updated on main.
final class LiveCompositeSession: @unchecked Sendable {
    let kind: LiveCompositeRules.Kind
    let started = Date()
    private let startedClock = CACurrentMediaTime()
    private let lock = NSLock()
    // Under `lock`.
    private var tracker = LiveCompositeRules.Tracker()
    private var newFrames = 0
    private var frames = 0
    private var stopAsked = false
    private(set) var lastPreviewMean: Double?
    private weak var camera: CameraModel?
    /// A run inside another (a Long exposure or Stack shot of a star-trail Repeat): the trail's session, shown again
    /// when this one ends (main).
    var outer: LiveCompositeSession?

    init(kind: LiveCompositeRules.Kind, camera: CameraModel) {
        self.kind = kind
        self.camera = camera
        CaptureDiagnostics.mark(String(format: "[LIVE_COMPOSITE] start: %@, blend %@, preview up to %.0f px, refresh every %.1f s",
                                       kind.logName, kind.blend.rawValue, LiveCompositeRules.previewLongSide, LiveCompositeRules.refreshSeconds))
    }

    /// A frame was combined (`total` so far): whether a render is due now. Any queue.
    func frameCombined(total: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        frames = total
        newFrames += 1
        return LiveCompositeRules.shouldRefresh(now: CACurrentMediaTime(), lastRefresh: tracker.last, newFramesSinceLast: newFrames)
    }

    /// Renders `image` (the accumulator's picture, on the queue that owns it) and shows it. Any queue.
    func render(_ image: CIImage, context: CIContext) {
        guard let out = LiveCompositeRender.preview(image, context: context) else {
            CaptureDiagnostics.mark("[LIVE_COMPOSITE] refresh FAILED: the preview could not be drawn (\(kind.logName))", level: .warning)
            return
        }
        lock.lock()
        let now = CACurrentMediaTime()
        let gap = tracker.record(at: now, renderMS: out.ms)
        newFrames = 0
        lastPreviewMean = out.mean
        let n = frames, k = tracker.refreshes
        lock.unlock()
        let elapsed = now - startedClock
        CaptureDiagnostics.mark(String(format: "[LIVE_COMPOSITE] refresh %d: frames %d, elapsed %.1f s, preview %dx%d, render %.1f ms, mean %.4f, gap %@",
                                       k, n, elapsed, out.cg.width, out.cg.height, out.ms, out.mean,
                                       gap.map { String(format: "%.2f s", $0) } ?? "first"))
        let state = LiveCompositeState(kind: kind, blend: kind.blend, frames: n, elapsedSeconds: elapsed)
        let jpeg: Data? = {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            return context.jpegRepresentation(of: CIImage(cgImage: out.cg), colorSpace: space,
                                              options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String):
                                                            LiveCompositeRules.remoteJPEGQuality])
        }()
        let image = UIImage(cgImage: out.cg)
        let started = self.started
        DispatchQueue.main.async { [weak self] in
            guard let self, let camera = self.camera, camera.liveCompositeSession === self else { return }
            camera.liveComposite = LiveCompositeFrame(image: image, state: state, started: started)
            if let jpeg { camera.sendLiveCompositeFrame(jpeg) }
        }
    }

    /// Stop and keep (once). Returns false when it was already asked.
    func askStop() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if stopAsked { return false }
        stopAsked = true
        return true
    }

    var isStopAsked: Bool { lock.lock(); defer { lock.unlock() }; return stopAsked }
    var framesSoFar: Int { lock.lock(); defer { lock.unlock() }; return frames }

    /// The run ended: the end line and the self-checks. `resultMean`: the saved result's mean (mean runs), when known.
    func finish(resultMean: Double?) {
        lock.lock()
        let t = tracker, n = frames, previewMean = lastPreviewMean
        lock.unlock()
        let elapsed = CACurrentMediaTime() - startedClock
        CaptureDiagnostics.mark(String(format: "[LIVE_COMPOSITE] end: %@, %d refreshes in %.1f s, frames %d, average render %.1f ms, shortest gap %@",
                                       kind.logName, t.refreshes, elapsed, n, t.averageRenderMS,
                                       t.shortestGap.map { String(format: "%.2f s", $0) } ?? "none"))
        let kept = t.cadenceKept
        CaptureDiagnostics.mark(String(format: "[LIVE_COMPOSITE] SELF-CHECK %@: no two refreshes closer than %.2f s (shortest %@)",
                                       kept ? "PASS" : "FAIL", LiveCompositeRules.shortestAllowedGap,
                                       t.shortestGap.map { String(format: "%.2f s", $0) } ?? "only one refresh"),
                                level: kept ? .info : .error)
        if kind.blend == .mean, let resultMean, let previewMean {
            // The last preview may be a frame or two behind the result; the tolerance covers that.
            let ok = abs(previewMean - resultMean) <= LiveCompositeRules.previewMeanTolerance
            CaptureDiagnostics.mark(String(format: "[LIVE_COMPOSITE] SELF-CHECK %@: preview mean %.4f within %.2f of the result's mean %.4f",
                                           ok ? "PASS" : "FAIL", previewMean, LiveCompositeRules.previewMeanTolerance, resultMean),
                                    level: ok ? .info : .error)
        }
    }
}

/// 12-frame Stack's preview (J18): its frames are combined only at the end, so each is decoded at preview size and
/// averaged here (the same RunningMean, 960 px: 11 MB). Its own serial queue; never more than this one buffer.
final class StackPreviewMean: @unchecked Sendable {
    private let queue = DispatchQueue(label: "DigiScope.stackpreview", qos: .utility)
    private let context: CIContext
    // Queue only.
    private var mean: RunningMean?
    private var added = 0

    init(context: CIContext) { self.context = context }

    func add(_ data: Data, composite: LiveCompositeSession) {
        queue.async {
            autoreleasepool {
                guard let small = LiveCompositeRender.decodeSmall(data) else {
                    CaptureDiagnostics.mark("[LIVE_COMPOSITE] stack frame could not be read at preview size; not shown", level: .warning)
                    return
                }
                if self.mean == nil { self.mean = RunningMean(extent: small.extent) }
                guard let mean = self.mean, small.extent == mean.extent else {
                    CaptureDiagnostics.mark("[LIVE_COMPOSITE] stack frame size differs from the first; not shown", level: .warning)
                    return
                }
                mean.add(small)
                self.added += 1
                if composite.frameCombined(total: self.added) { composite.render(mean.image, context: self.context) }
            }
        }
    }

    /// Waits for the frames already given (so the end line counts them).
    func drain() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in queue.async { c.resume() } }
    }
}

extension LiveCompositeState {
    /// The label: "Long exposure · frames: 8 · 0:08" (no count agreement, so one Czech form fits every number).
    func label(elapsed: Double) -> LocalizedStringResource {
        let time = LiveCompositeRules.elapsedText(elapsed)
        switch kind {
        case .longExposure:
            return LocalizedStringResource("Long exposure · frames: \(frames) · \(time)",
                                           comment: "A long exposure building up: frames combined so far, elapsed time m:ss")
        case .stack:
            return LocalizedStringResource("Stack · frames: \(frames) · \(time)",
                                           comment: "A Stack building up: frames taken so far, elapsed time m:ss")
        case .longStack:
            return LocalizedStringResource("Long stack · frames: \(frames) · \(time)",
                                           comment: "A long stack building up: frames combined so far, elapsed time m:ss")
        case .starTrails:
            return LocalizedStringResource("Star trails · photos: \(frames) · \(time)",
                                           comment: "Star trails building up: photos added so far, elapsed time m:ss")
        }
    }
}

extension CameraModel {
    /// Starts a run's live preview (main).
    @MainActor
    func beginLiveComposite(_ kind: LiveCompositeRules.Kind) -> LiveCompositeSession {
        let session = LiveCompositeSession(kind: kind, camera: self)
        session.outer = liveCompositeSession
        liveCompositeSession = session
        setLiveCompositeOnRemote(true)
        // Test mode only (Tools/DeviceTests/livelong.sh): -diagStopAndKeepAfter N presses Stop and keep N s into the run.
        let after = UserDefaults.standard.integer(forKey: "diagStopAndKeepAfter")
        if CaptureDiagnostics.isEnabled, after > 0 {
            Task { @MainActor [weak self, weak session] in
                try? await Task.sleep(nanoseconds: UInt64(after) * 1_000_000_000)
                guard let self, let session, self.liveCompositeSession === session else { return }
                self.stopAndKeepLiveComposite(source: "test (-diagStopAndKeepAfter \(after))")
            }
        }
        return session
    }

    /// Ends it (main): the live view and the live stream come back.
    @MainActor
    func endLiveComposite(_ session: LiveCompositeSession, resultMean: Double?) {
        session.finish(resultMean: resultMean)
        guard liveCompositeSession === session else { return }
        liveCompositeSession = session.outer
        session.outer = nil
        // Inside a star-trail run, its trail is shown again from its next photo.
        guard liveCompositeSession == nil else { return }
        liveComposite = nil
        setLiveCompositeOnRemote(false)
    }

    /// Stop and keep (the on-screen button, either phone): ends the run now and saves what has built up.
    @MainActor
    func stopAndKeepLiveComposite(source: String) {
        guard let session = liveCompositeSession else {
            CaptureDiagnostics.mark("[LIVE_COMPOSITE] stop and keep ignored: nothing building up (from \(source))")
            return
        }
        guard session.askStop() else { return }
        CaptureDiagnostics.mark("[LIVE_COMPOSITE] stop and keep asked (\(session.kind.logName), frames \(session.framesSoFar), from \(source))")
        switch session.kind {
        case .longExposure, .longStack:
            stopLongStack(reason: "stop and keep from the \(source)")
        case .stack:
            // Checked by runStack before each frame; at least 2 frames are combined.
            break
        case .starTrails:
            stopRepeat(reason: LocalizedStringResource("stopped: Stop and keep", comment: "Why a Repeat run with star trails ended"))
        }
    }
}

/// The label and Stop and keep over the picture (camera phone and remote).
struct LiveCompositeBadge: View {
    let state: LiveCompositeState
    /// When the state was made (camera: the run's start, so the clock ticks; remote: nil, the camera's elapsed is shown).
    var started: Date?
    let stop: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = started.map { context.date.timeIntervalSince($0) } ?? state.elapsedSeconds
                let shownLabel: LocalizedStringResource = state.label(elapsed: elapsed)
                Text(shownLabel)
                    .font(.footnote.weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(.themeText)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.themeChip, in: Capsule())
                    .accessibilityIdentifier("liveComposite.label")
            }
            Button(action: stop) {
                Label("Stop and keep", systemImage: "stop.circle")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(minHeight: 44)
                    .foregroundStyle(.themeInk(on: .error))
                    .background(.themeError, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("liveComposite.stop")
        }
        .padding(8)
    }
}
