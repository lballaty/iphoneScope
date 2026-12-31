//
// File: DigiScope/PhoneHoldCapture.swift
// Description: The camera phone's side of the phone hold (Design/Phone-Hold.md; rules in PhoneHold.swift): the hold
//              tracked from each motion reading the app already takes (No scope; nothing extra per frame), the Scope
//              hold from the mount's scope level calibration, the -diagFakeHold test switch, the hold every capture path
//              reads (photos, Lucky, live-picture photos, video and pre-roll), a multi-frame run keeping the hold it
//              started with, the icons' turn on the camera screen and the hold sent to the remotes (No scope only).
//              Each press logs the hold and its source ([PHONE_HOLD]); a No scope hold change is logged once.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3)
// Created: 2026-12-31
//

import Foundation
import ImageIO
import os

extension CameraModel {
    /// Diagnostics only (-diagFakeHold 0|90|180|270, with -diagCapture YES): the hold for every press in both modes,
    /// so device tests take "sideways" photos without a person turning the phone.
    static let fakeHold: Int? = CaptureDiagnostics.isEnabled
        ? PhoneHold.parseFake(UserDefaults.standard.string(forKey: PhoneHold.fakeKey)) : nil

    /// Main, with each motion reading (about 30 a second; a few comparisons, no allocation) and at each press: the
    /// No scope hold from the reading, then the hold in use for this mode, the icons' turn and the remote's hold.
    func refreshHold() {
        let isScope = scopeMode == .scope
        let roll = motionMonitor.rollDeg
        if !isScope, let roll {
            let next = PhoneHold.updated(noScopeHold, rollDeg: roll)
            if next != noScopeHold, let next {
                if noScopeHold != nil || Self.fakeHold != nil {
                    CaptureDiagnostics.mark(PhoneHold.changeLogText(from: noScopeHold, to: next, rollDeg: roll))
                }
                noScopeHold = next
            }
        }
        let calibration = isScope ? captureGeo.aimCalibration : nil
        let decision = PhoneHold.decide(isScope: isScope, fake: Self.fakeHold, calibrationHoldDeg: calibration?.holdDeg,
                                        calibrated: calibration != nil, live: noScopeHold, flatNow: roll == nil,
                                        coordinator: rotationCoordinator.map { Double($0.videoRotationAngleForHorizonLevelCapture) })
        holdNow.withLock { $0 = decision }
        // Icons and the remote's picture turn only for a hold the motion sensor (or the test switch) measured: without
        // a sensor (a Mac's camera reports a sideways angle) or before the first reading they stay upright.
        let measured = !isScope && decision.source != .noSensor
        let turn = measured ? PhoneHold.iconTurn(decision.angle) : 0
        if iconTurn != turn { iconTurn = turn }
        let sent: Int? = measured ? decision.angle : nil
        if remoteHold != sent { remoteHold = sent }
    }

    /// Main: a mode switch starts No scope's hold afresh (the next reading sets it) and logs the hold now.
    func holdModeChanged(_ reason: String) {
        noScopeHold = nil
        refreshHold()
        let d = holdNow.withLock { $0 }
        CaptureDiagnostics.mark("phone hold: \(d.angle)° (\(PhoneHold.name(d.angle))) from \(d.source.rawValue) after \(reason) [PHONE_HOLD]")
    }

    /// The hold a capture uses now (any queue): a run's own hold while one runs, else the hold in use.
    nonisolated var captureHoldAngle: Int {
        holdForRun.withLock { $0 } ?? holdNow.withLock { $0.angle }
    }

    /// Main, at each press (every press path asks for its aspect crop, video at its start, dark frames at theirs):
    /// refreshes the hold and writes the PHONE_HOLD line. Returns the hold.
    @discardableResult
    func logHoldAtPress(_ label: String) -> Int {
        refreshHold()
        let d = holdNow.withLock { $0 }
        let run = holdForRun.withLock { $0 }
        var line = PhoneHold.pressLogText(d, isScope: scopeMode == .scope, label: label)
        if let run, run != d.angle { line += " (the run keeps \(run)°)" }
        CaptureDiagnostics.mark(line)
        return run ?? d.angle
    }

    /// A multi-frame run keeps the hold it starts with (main). Pair with endHoldRun.
    func beginHoldRun(_ label: String) {
        let angle = captureHoldAngle
        holdForRun.withLock { $0 = angle }
        CaptureDiagnostics.mark("phone hold: \(label) keeps \(angle)° (\(PhoneHold.name(angle))) for every frame [PHONE_HOLD]")
    }

    func endHoldRun() {
        holdForRun.withLock { $0 = nil }
    }

    /// The EXIF orientation that turns a live-picture frame (sensor landscape) to the hold: Lucky, pre-capture,
    /// sharpest before the press, high-speed burst.
    nonisolated func frameOrientation(_ angle: Int) -> CGImagePropertyOrientation {
        CGImagePropertyOrientation(rawValue: PhoneHold.exifOrientation(angle)) ?? .right
    }
}
