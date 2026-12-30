//
// File: DigiScope/ExposureResponse.swift
// Description: How fast the camera answers an exposure change (operator 2026-12-30 16:50 on the iPhone 13, full-screen
//              drags: "super slow to react"). Always on: for each burst of exposure commands (a full-screen drag, an
//              Exposure-tab slider move, from this phone or the remote) one log line [EXPOSURE_RESPONSE] says how many
//              commands came and over how long, after how many ms the camera's first frame with each value arrived
//              (AVFoundation's completion handler), and how the camera's exposure (shutter × ISO, the picture's
//              brightness before any processing) moved: by how many stops, and how long after the last command it settled
//              within 1/6 stop of where it ended (auto exposure ramps to a new compensation over several frames; a custom
//              exposure is taken within a frame or two). The camera's values are read every 50 ms on a queue of their own,
//              only while a burst is followed (at most 6 s), never on the camera's session queue. Wording and arithmetic:
//              ExposureResponseSummary.swift.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fsdragfix)
// Created: 2026-12-30
//

import AVFoundation
import QuartzCore

/// Follows one burst of exposure commands at a time (any thread; its own lock and queue).
final class ExposureResponseTracer: @unchecked Sendable {
    /// The burst ends this long after its last command.
    static let quietSeconds = 1.5
    /// A burst is followed for at most this long.
    static let maxSeconds = 6.0
    static let sampleInterval = 0.05

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "exposure-response", qos: .utility)
    private var timer: DispatchSourceTimer?
    private weak var device: AVCaptureDevice?
    private var active = false
    private var first: CFTimeInterval = 0
    private var last: CFTimeInterval = 0
    private var commands = 0
    private var kinds: [String] = []
    private var appliedMs: [Double] = []
    private var samples: [(t: CFTimeInterval, product: Double)] = []

    /// An exposure command was handed to the camera now (`kind` for the log, e.g. "compensation").
    /// Returns true when it starts a new burst (the caller then attaches the camera in use).
    @discardableResult
    func command(_ kind: String) -> Bool {
        let now = CACurrentMediaTime()
        lock.lock(); defer { lock.unlock() }
        let starts = !active
        if starts {
            active = true
            first = now
            commands = 0
            kinds = []
            appliedMs = []
            samples = []
        }
        last = now
        commands += 1
        if !kinds.contains(kind) { kinds.append(kind) }
        return starts
    }

    /// The camera in use (session queue, right after a burst starts): sampling begins.
    func attach(_ device: AVCaptureDevice?) {
        lock.lock()
        guard active, timer == nil, let device else { active = timer != nil; lock.unlock(); return }
        self.device = device
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: Self.sampleInterval)
        t.setEventHandler { [weak self] in self?.sample() }
        timer = t
        lock.unlock()
        t.resume()
    }

    /// The camera's completion handler: its first frame with a value sent at `sentAt` arrived.
    func applied(sentAt: CFTimeInterval) {
        let ms = (CACurrentMediaTime() - sentAt) * 1000
        lock.lock()
        if active { appliedMs.append(ms) }
        lock.unlock()
    }

    private func sample() {
        let now = CACurrentMediaTime()
        lock.lock()
        guard let d = device else { stopLocked(); lock.unlock(); return }
        samples.append((now, d.exposureDuration.seconds * Double(d.iso)))
        guard now - last >= Self.quietSeconds || now - first >= Self.maxSeconds else { lock.unlock(); return }
        let line = ExposureResponseSummary.line(commands: commands, kinds: kinds, spanMs: (last - first) * 1000,
                                                appliedMs: appliedMs, samples: samples.map { ($0.t - last, $0.product) })
        stopLocked()
        lock.unlock()
        CaptureDiagnostics.mark(line)
    }

    private func stopLocked() {
        timer?.cancel()
        timer = nil
        device = nil
        active = false
    }
}
