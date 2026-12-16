//
// File: DigiScope/MotionMonitor.swift
// Description: One continuous motion-sensor feed (device motion, ~30 Hz) while the camera runs.
//              Used for the shake meter, shoot-when-steady, and the peak movement during each
//              capture ("moved during the shot", and ranking burst/stack frames).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): north-referenced attitude and the camera's aim while
//              "Record location and direction" is on (CaptureGeo)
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

    /// The latest camera aim (any thread), nil before the first sample.
    var aim: CaptureGeo.Aim? {
        lock.lock()
        defer { lock.unlock() }
        return latestAim
    }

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
        lock.lock(); latestAim = nil; lock.unlock()
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
            start()
        }
        return chosen
    }

    /// Called on the main queue with every sample: rotation rate (rad/s), user acceleration (g).
    var onSample: ((Double, Double) -> Void)?

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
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
            let axis = CaptureGeo.cameraAxis(m31: m.m31, m32: m.m32, m33: m.m33)
            var aim = CaptureGeo.Aim(elevationDeg: axis.elevationDeg, time: Date())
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
            self.lock.lock(); self.latestAim = aim; self.lock.unlock()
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
