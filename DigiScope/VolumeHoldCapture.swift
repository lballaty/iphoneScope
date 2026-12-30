//
// File: DigiScope/VolumeHoldCapture.swift
// Description: Volume-up hold to lock on the camera phone (plan J6; rules in VolumeHold.swift, Design/Volume-Hold-Lock.md).
//              iOS sends volume up as the capture event's secondary action (AVCaptureEventInteraction): began starts a
//              0.5 s timer, which toggles the AE/AF lock if the button is still down; ended takes the photo when the
//              press was shorter (the shutter already acted on ended before J6, so a clicker's photo comes no later);
//              cancelled does nothing. The lock shows with the existing yellow "AE/AF LOCK" label. Every press is
//              logged with its length in ms and what came of it ([VOLUME_HOLD]).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)
// Created: 2026-12-30
//

import Foundation
import CoreGraphics

extension CameraModel {
    /// Toggles the hold's AE/AF lock from volume up (the lock at the picture's centre, or back to auto by what it locked).
    func volumeHoldToggleLock(_ what: String, heldSeconds: Double) {
        let before = aeafLock?.rawValue
        let step = VolumeHold.toggle(currentLock: before)
        switch step {
        case .lock:
            lockAEAF(atDevicePoint: CGPoint(x: 0.5, y: 0.5))
        case .unlockBoth:
            unlock()
            show("Focus and exposure unlocked")
        case .autoFocus:
            autoFocusOnly()
            show("Focus unlocked")
        case .autoExposure:
            setAutoExposure()
            show("Exposure unlocked")
        }
        CaptureDiagnostics.mark(VolumeHold.logLine(what, heldSeconds: heldSeconds,
                                                   outcome: "\(step.rawValue); lock was \(before ?? "none"), now \(aeafLock?.rawValue ?? "none")"))
    }
}

/// One volume-up press at a time: when it began, and whether its hold already acted.
@MainActor
final class VolumeHoldTracker {
    private var began: Date?
    private var fired = false
    private var timer: Task<Void, Never>?

    /// Volume up went down. Returns false when the press does not wait for a hold (then the caller does what it always did).
    func began(enabled: Bool, mounting: Bool, onHold: @escaping @MainActor (Double) -> Void) -> Bool {
        guard VolumeHold.armsHold(enabled: enabled, mounting: mounting) else { return false }
        timer?.cancel()
        let start = Date()
        began = start
        fired = false
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(VolumeHold.holdSeconds))
            guard let self, !Task.isCancelled, self.began == start else { return }
            self.fired = true
            onHold(Date().timeIntervalSince(start))
        }
        return true
    }

    /// Volume up came up (or was cancelled: then nil). Returns what the release does and how long the press lasted;
    /// nil when no armed press was under way.
    func ended(cancelled: Bool) -> (release: VolumeHold.Release?, heldSeconds: Double)? {
        guard let start = began else { return nil }
        timer?.cancel(); timer = nil
        began = nil
        let held = Date().timeIntervalSince(start)
        if cancelled { return (nil, held) }
        return (VolumeHold.release(heldSeconds: held, holdFired: fired), held)
    }
}
