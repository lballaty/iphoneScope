//
// File: DigiScope/LoupeScriptTest.swift
// Description: Diagnostics-only scripted test of the movable loupe on a real device, driving the same
//              functions the gestures call (drag, drag end, double-tap, focus tap) and checking where the
//              area and the focus point end up. Launch with -diagCapture YES and
//                -diagLoupeScript camera       camera phone's own loupe
//                -diagLoupeScript remote       remote's loupe (needs a connected camera phone)
//                -diagLoupeScript remote-hold  leaves the remote's loupe on at 0.300,0.700 (reconnect test)
//              Writes "loupe script: PASS/FAIL ..." lines to the diagnostics log; restores the loupe's
//              on/off and area at the end (except remote-hold, restored by the settings test restore).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-01)
// Created: 2026-12-11
//

import CoreGraphics
import Foundation

enum LoupeScriptTest {
    /// What the screen under test lets the script do; each mirrors one gesture.
    struct Driver {
        var phone: String
        var isLoupeOn: () -> Bool
        var setLoupe: (Bool) -> Void
        var area: () -> LoupeArea
        var setArea: (LoupeArea) -> Void
        /// A drag step, in the unit that phone's gesture uses (camera: points; remote: fraction).
        var drag: (CGSize) -> Void
        var dragEnded: () -> Void
        var doubleTap: () -> Void
        /// A tap at a point of the loupe view (0...1); returns the picture point focused, if any.
        var tap: (CGPoint) -> CGPoint?
        /// One drag step that moves the area by +0.01 of the frame each way, in the drag's unit.
        var stepForHundredth: CGSize
    }

    static var mode: String? {
        CaptureDiagnostics.isEnabled ? UserDefaults.standard.string(forKey: "diagLoupeScript") : nil
    }

    private static var ran = false

    /// Runs once per launch when the mode names this phone ("camera", "remote", "remote-hold").
    static func runIfRequested(_ d: Driver, phone: String) {
        guard let mode, mode.hasPrefix(phone), !ran else { return }
        ran = true
        let hold = mode == "remote-hold"
        let savedOn = d.isLoupeOn(), savedArea = d.area()
        var failures: [String] = []
        func mark(_ s: String) { CaptureDiagnostics.mark("loupe script (\(d.phone)): \(s)") }
        func check(_ name: String, _ ok: Bool, _ detail: String) {
            mark("\(ok ? "ok" : "FAIL") \(name): \(detail)")
            if !ok { failures.append(name) }
        }
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.002 }
        mark("start (\(mode)); found loupe \(savedOn ? "on" : "off") at \(savedArea.logText)")

        var steps: [(Double, () -> Void)] = []
        var t = 0.0
        func at(_ delay: Double, _ step: @escaping () -> Void) { t += delay; steps.append((t, step)) }

        if hold {
            at(0.5) { d.setArea(LoupeArea(x: 0.3, y: 0.7)); d.setLoupe(true); d.dragEnded() }
            at(1.0) {
                let a = d.area()
                check("hold area", near(a.x, 0.3) && near(a.y, 0.7), a.logText)
                mark(failures.isEmpty ? "PASS (holding loupe on at 0.300,0.700; relaunch the camera phone to test reconnect)"
                                      : "FAIL \(failures.count): \(failures.joined(separator: ", "))")
            }
        } else {
            at(0.5) { d.setArea(.centre); d.setLoupe(true) }
            // Ten drag steps that each move the area +0.01 (the finger goes left/up: the picture
            // follows it, so the area moves right/down).
            for _ in 0..<10 {
                at(0.05) { d.drag(d.stepForHundredth) }
            }
            at(0.3) {
                d.dragEnded()
                let a = d.area()
                check("drag moves area", near(a.x, 0.6) && near(a.y, 0.6), "\(a.logText), expected 0.600,0.600")
            }
            at(1.0) {
                // Middle of the loupe focuses on the area's centre; a corner point maps 1/8 away.
                let mid = d.tap(CGPoint(x: 0.5, y: 0.5))
                check("tap middle", mid.map { near($0.x, 0.6) && near($0.y, 0.6) } ?? false,
                      mid.map { String(format: "%.4f,%.4f", $0.x, $0.y) } ?? "nil")
            }
            at(1.5) {
                let p = d.tap(CGPoint(x: 0.75, y: 0.25))
                // Remote: exactly area + (p - 0.5) / 4. Camera phone: the screen's aspect differs from
                // the picture's, so only the direction and a loose size are checked there.
                let ok: Bool
                if let p {
                    ok = d.phone == "remote" ? (near(p.x, 0.6625) && near(p.y, 0.5375))
                                             : (p.x > 0.6 && p.y < 0.6 && p.x < 0.75 && p.y > 0.45)
                } else { ok = false }
                check("tap off-centre", ok, p.map { String(format: "%.4f,%.4f", $0.x, $0.y) } ?? "nil")
            }
            // A long drag is clamped at the frame's edge.
            for _ in 0..<10 {
                at(0.05) { d.drag(CGSize(width: -d.stepForHundredth.width * 10, height: -d.stepForHundredth.height * 10)) }
            }
            at(0.3) {
                d.dragEnded()
                let a = d.area()
                check("clamped at edge", near(a.x, 0.125) && near(a.y, 0.125), a.logText)
            }
            at(1.0) {
                d.doubleTap()
                let a = d.area()
                check("double-tap centres", a.isCentre, a.logText)
            }
            at(1.0) {
                d.setArea(savedArea)
                d.dragEnded()
                d.setLoupe(savedOn)
                mark("restored loupe \(savedOn ? "on" : "off") at \(savedArea.logText)")
                mark(failures.isEmpty ? "PASS (all checks)" : "FAIL \(failures.count): \(failures.joined(separator: ", "))")
            }
        }
        for (delay, step) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: step)
        }
    }
}
