//
// File: DigiScope/MotionMonitor.swift
// Description: One continuous motion-sensor feed (device motion, ~30 Hz) while the camera runs.
//              Used for the shake meter, shoot-when-steady, and the peak movement during each
//              capture ("moved during the shot", and ranking burst/stack frames).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
//

import CoreMotion
import Foundation

/// How much the phone (and scope) is moving, shown as a green / amber / red dot.
enum ShakeLevel: String, Codable {
    case still
    case settling
    case shaking
}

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

    /// Called on the main queue with every sample: rotation rate (rad/s), user acceleration (g).
    var onSample: ((Double, Double) -> Void)?

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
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
