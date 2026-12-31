//
// File: DigiScope/MotionMonitor.swift
// Description: One continuous motion-sensor feed (device motion, ~30 Hz) while the camera runs.
//              Used for the shake meter, shoot-when-steady, and the peak movement during each
//              capture ("moved during the shot", and ranking burst/stack frames).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): north-referenced attitude and the camera's aim while
//              "Record location and direction" is on (CaptureGeo)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, scope aim): the
//              scope's aim when calibrated (ScopeAim), the last second of attitudes for calibrating, the calibration
//              dropped when the phone is handled (over 1.5 rad/s)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopemode): rollDeg from gravity for No scope's level line (E23)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopeui): pitchDeg (the camera's front/back tilt, ScopePitch) from the same gravity reading
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopelevelcal): scopePitchDeg (the scope's elevation while a calibration is in use) from the same
//              gravity reading and the calibrated axis (ScopePitch.scopeDegrees)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): rollDeg nil while the phone lies nearly flat (PhoneHold.levelRoll, audit
//              D6), also No scope's photo hold (Design/Phone-Hold.md)
//

import CoreMotion
import Foundation

// ShakeLevel (the green / amber / red dot) is in ImageMotionMeter.swift, which also uses it and
// has to build on a Mac (CoreMotion doesn't).

final class MotionMonitor {
    /// Still: rotation and acceleration below these (rad/s, g). Same as shoot-when-steady.
    static let stillRotation = 0.02
    static let stillAcceleration = 0.015
    /// Settling: rotation below this; above it the phone is shaking.
    static let settlingRotation = 0.08
    /// A capture whose peak rotation exceeds this is reported as "moved during the shot".
    static let movedRotation = 0.04

    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 1
        q.name = "DigiScope.motion"
        return q
    }()
    private let lock = NSLock()
    /// Peak rotation per open capture window (guarded by lock).
    private var peaks: [Int: Double] = [:]
    private var nextToken = 0

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    /// Reference frame for the attitude: arbitrary (default, no compass), or north-referenced while
    /// "Record location and direction" is on (true north needs location access; magnetic otherwise).
    enum Reference: Equatable { case none, magneticNorth, trueNorth }
    private var reference = Reference.none
    /// Latest camera aim (guarded by lock): elevation always, direction only in a north frame.
    private var latestAim: CaptureGeo.Aim?
    /// The scope's axis in the phone's frame after a calibration on this mounting (guarded by lock); while set the aim
    /// is the scope's, not the phone camera's (ScopeAim, CaptureGeo.swift).
    private var calibration: AimCalibration?
    /// The last second of phone→world matrices with their time (guarded by lock), for calibrating.
    private var recentAttitudes: [(time: Date, r: [Double])] = []
    /// Rotation above this (rad/s) means the phone was handled (re-seated in the adapter): the calibration is dropped.
    /// The eyepiece ring's limit (EyepieceRing.moveLimit); slow scope pans stay well below.
    static let reseatRotation = 1.5
    /// Called on the main queue when a large movement dropped the calibration, with the rotation (rad/s).
    var onCalibrationDropped: ((Double) -> Void)?

    /// The scope-aim calibration in use (any thread); set nil to clear.
    var aimCalibration: AimCalibration? {
        get { lock.lock(); defer { lock.unlock() }; return calibration }
        set { lock.lock(); calibration = newValue; if newValue == nil { latestScopePitchDeg = nil }; lock.unlock() }
    }

    /// The attitude reference in use (any thread).
    var currentReference: Reference { lock.lock(); defer { lock.unlock() }; return referenceLocked }
    private var referenceLocked = Reference.none

    /// Phone→world matrices of the last `ScopeAim.window` seconds (any thread), oldest first.
    func recentMatrices(now: Date = Date()) -> [[Double]] {
        lock.lock()
        defer { lock.unlock() }
        return recentAttitudes.filter { now.timeIntervalSince($0.time) <= ScopeAim.window }.map(\.r)
    }

    /// The latest phone→world matrix (any thread; row-major, 9 values), nil before the first sample or after the
    /// reference changed. Lucky records it with each frame to line up frames by the motion sensor (plan B6).
    var latestMatrix: [Double]? {
        lock.lock()
        defer { lock.unlock() }
        return recentAttitudes.last?.r
    }

    /// The latest camera aim (any thread), nil before the first sample.
    var aim: CaptureGeo.Aim? {
        lock.lock()
        defer { lock.unlock() }
        return latestAim
    }

    /// The phone's tilt about the screen's axis from gravity (degrees, 0 = held level upright; any thread), for No
    /// scope's level line (E23, Design/Scope-Modes.md) and No scope's photo hold (PhoneHold). From the readings already
    /// taken: no extra sensor work. Nil while the phone lies nearly flat (PhoneHold.levelRoll, audit D6).
    var rollDeg: Double? {
        lock.lock()
        defer { lock.unlock() }
        return latestRollDeg
    }
    private var latestRollDeg: Double?

    /// The back camera's elevation from the same gravity reading (degrees, 0 = pointing level, + up; any thread), for
    /// No scope's front/back tilt beside the level line (ScopePitch). No extra sensor work.
    var pitchDeg: Double? {
        lock.lock()
        defer { lock.unlock() }
        return latestPitchDeg
    }
    private var latestPitchDeg: Double?

    /// The scope's elevation from the same gravity reading while a scope calibration is in use (degrees, + up; nil
    /// without one: never calibrated, cleared, dropped when the phone was handled, or No scope). Any thread.
    var scopePitchDeg: Double? {
        lock.lock()
        defer { lock.unlock() }
        return latestScopePitchDeg
    }
    private var latestScopePitchDeg: Double?

    /// Switches the attitude reference (main). Restarts the feed if it is running; returns the frame in
    /// use (a north frame the phone does not offer falls back: true -> magnetic -> none).
    @discardableResult
    func setReference(_ wanted: Reference) -> Reference {
        let available = CMMotionManager.availableAttitudeReferenceFrames()
        var chosen = wanted
        if chosen == .trueNorth && !available.contains(.xTrueNorthZVertical) { chosen = .magneticNorth }
        if chosen == .magneticNorth && !available.contains(.xMagneticNorthZVertical) { chosen = .none }
        guard chosen != reference else { return chosen }
        reference = chosen
        // Matrices in the old frame do not mix with the new one.
        lock.lock(); latestAim = nil; recentAttitudes = []; referenceLocked = chosen; lock.unlock()
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
            start()
        }
        return chosen
    }

    /// Called on the main queue with every sample: rotation rate (rad/s), user acceleration (g).
    var onSample: ((Double, Double) -> Void)?

    /// Samples per second (PowerSaverPolicy: 30, or 15 with Field power saver). Changed while running too.
    private(set) var rate = PowerSaverPolicy.motionRate

    func setRate(_ perSecond: Double) {
        guard perSecond > 0, perSecond != rate else { return }
        rate = perSecond
        manager.deviceMotionUpdateInterval = 1.0 / perSecond
        CaptureDiagnostics.mark(String(format: "motion sensors: %.0f readings a second", perSecond))
    }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / rate
        let frame: CMAttitudeReferenceFrame
        switch reference {
        case .none: frame = .xArbitraryZVertical
        case .magneticNorth: frame = .xMagneticNorthZVertical
        case .trueNorth: frame = .xTrueNorthZVertical
        }
        let referenceLetter: String? = reference == .trueNorth ? "T" : reference == .magneticNorth ? "M" : nil
        manager.startDeviceMotionUpdates(using: frame, to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            // The camera's aim: elevation from any frame (z is always vertical), direction only from a
            // north-referenced one.
            let m = data.attitude.rotationMatrix
            let now = Date()
            let world = ScopeAim.phoneToWorld(m11: m.m11, m12: m.m12, m13: m.m13, m21: m.m21, m22: m.m22, m23: m.m23,
                                          m31: m.m31, m32: m.m32, m33: m.m33)
            let rr = data.rotationRate
            let rotationNow = sqrt(rr.x * rr.x + rr.y * rr.y + rr.z * rr.z)
            self.lock.lock()
            self.recentAttitudes.append((now, world))
            self.recentAttitudes.removeAll { now.timeIntervalSince($0.time) > ScopeAim.window }
            // Handled (re-seated): the scope's axis in the phone's frame is no longer known.
            var dropped = false
            if self.calibration != nil && rotationNow > Self.reseatRotation { self.calibration = nil; dropped = true }
            let cal = self.calibration
            self.lock.unlock()
            if dropped { DispatchQueue.main.async { self.onCalibrationDropped?(rotationNow) } }
            // The scope's axis when calibrated on this mounting, else the phone camera's.
            let axis: (elevationDeg: Double, headingDeg: Double)
            if let cal {
                let s = ScopeAim.scopeAngles(world, cal)
                axis = (s.elevationDeg, s.bearingDeg)
            } else {
                axis = CaptureGeo.cameraAxis(m31: m.m31, m32: m.m32, m33: m.m33)
            }
            var aim = CaptureGeo.Aim(elevationDeg: axis.elevationDeg, time: now, scopeCalibration: cal)
            if let referenceLetter {
                aim.headingDeg = axis.headingDeg
                aim.headingReference = referenceLetter
                switch data.magneticField.accuracy {
                case .high: aim.headingCalibration = "high"
                case .medium: aim.headingCalibration = "medium"
                case .low: aim.headingCalibration = "low"
                default: aim.headingCalibration = "uncalibrated"
                }
            }
            let g = data.gravity
            // Nil while the phone lies nearly flat (no horizon: the line spun, audit D6; Android's 0.85 cutoff), which
            // also keeps No scope's hold as it was (PhoneHold.updated).
            let roll = PhoneHold.levelRoll(gx: g.x, gy: g.y, gz: g.z)
            let pitch = ScopePitch.degrees(gx: g.x, gy: g.y, gz: g.z)
            // The scope's own elevation while calibrated: one dot product with the calibrated axis.
            let scopePitch = cal.flatMap { ScopePitch.scopeDegrees(gx: g.x, gy: g.y, gz: g.z, axis: [$0.x, $0.y, $0.z]) }
            self.lock.lock()
            self.latestAim = aim; self.latestRollDeg = roll; self.latestPitchDeg = pitch; self.latestScopePitchDeg = scopePitch
            self.lock.unlock()
            let r = data.rotationRate, a = data.userAcceleration
            let rotation = sqrt(r.x * r.x + r.y * r.y + r.z * r.z)
            let acceleration = sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
            self.lock.lock()
            for key in self.peaks.keys {
                self.peaks[key] = max(self.peaks[key] ?? 0, rotation)
            }
            self.lock.unlock()
            DispatchQueue.main.async { self.onSample?(rotation, acceleration) }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }

    /// Starts recording the peak rotation (any thread). Pass the token to endPeak.
    func beginPeak() -> Int {
        lock.lock()
        defer { lock.unlock() }
        nextToken += 1
        peaks[nextToken] = 0
        return nextToken
    }

    /// Peak rotation (rad/s) since beginPeak; 0 if no sample arrived (any thread).
    func endPeak(_ token: Int) -> Double {
        lock.lock()
        defer { lock.unlock() }
        return peaks.removeValue(forKey: token) ?? 0
    }
}
