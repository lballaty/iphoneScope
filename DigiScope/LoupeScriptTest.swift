//
// File: DigiScope/LoupeScriptTest.swift
// Description: Diagnostics-only scripted test of the movable loupe on a real device, driving the same
//              functions the gestures call (drag, drag end, double-tap, focus tap) and checking where the
//              area and the focus point end up. Launch with -diagCapture YES and
//                -diagLoupeScript camera       camera phone's own loupe
//                -diagLoupeScript remote       remote's loupe (needs a connected camera phone)
//                -diagLoupeScript remote-hold  leaves the remote's loupe on at 0.300,0.700 (reconnect test)
//                -diagLoupeScript remote-restore  puts back what remote-hold found
//              Writes "loupe script: PASS/FAIL ..." lines to the diagnostics log; puts the loupe's saved
//              keys back exactly as found at the end (a key that was absent is removed again).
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
        /// How far (in picture units) a tap moves per 1.0 of the loupe view from its middle.
        var tapScale: CGSize
        /// This phone's saved loupe keys (on/off, area): put back exactly as found at the end,
        /// including removing a key that was not there, so the device is left as it was.
        var savedKeys: [String]
    }

    /// Where remote-hold keeps the found values for remote-restore.
    private static let foundKey = "diagLoupeScriptFound"

    private static func snapshot(_ keys: [String]) -> [String: Any] {
        let defaults = UserDefaults.standard
        var present: [String: Any] = [:]
        var absent: [String] = []
        for key in keys {
            // persistentDomain: the app's own saved values, not launch arguments.
            if let value = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key] {
                present[key] = value
            } else {
                absent.append(key)
            }
        }
        return ["present": present, "absent": absent]
    }

    private static func restore(_ snap: [String: Any]) -> String {
        let defaults = UserDefaults.standard
        var done: [String] = []
        for (key, value) in snap["present"] as? [String: Any] ?? [:] {
            defaults.set(value, forKey: key)
            done.append("\(key)=\(value)")
        }
        for key in snap["absent"] as? [String] ?? [] {
            defaults.removeObject(forKey: key)
            done.append("\(key) removed")
        }
        return done.sorted().joined(separator: ", ")
    }

    /// The same snapshot and exact put-back, for other device tests (ControlsTest).
    static func snapshotKeys(_ keys: [String]) -> [String: Any] { snapshot(keys) }
    static func restoreKeys(_ snap: [String: Any]) -> String { restore(snap) }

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
        let found = snapshot(d.savedKeys)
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

        if mode == "remote-restore" {
            at(0.5) {
                guard let held = UserDefaults.standard.dictionary(forKey: foundKey) else {
                    mark("FAIL nothing to restore (no remote-hold run before)")
                    return
                }
                let present = held["present"] as? [String: Any] ?? [:]
                d.setArea(LoupeArea(text: present[d.savedKeys.last ?? ""] as? String ?? ""))
                d.setLoupe(present[d.savedKeys.first ?? ""] as? Bool ?? false)
                mark("restored as found before remote-hold: \(restore(held))")
                UserDefaults.standard.removeObject(forKey: foundKey)
                mark("PASS (restored)")
            }
        } else if hold {
            at(0.5) {
                if UserDefaults.standard.dictionary(forKey: foundKey) == nil {
                    UserDefaults.standard.set(found, forKey: foundKey)
                }
                d.setArea(LoupeArea(x: 0.3, y: 0.7)); d.setLoupe(true); d.dragEnded()
            }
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
                // Exactly area + (tap - 0.5) × tapScale (remote: 1/4; camera phone: 1/4 measured
                // against the picture fitted in its preview, whose size depends on the layout: the
                // old loose limit x < 0.75 failed with a short preview, device suite 2026-12-11 21:37).
                let ex = 0.6 + 0.25 * d.tapScale.width, ey = 0.6 - 0.25 * d.tapScale.height
                let ok = p.map { near($0.x, ex) && near($0.y, ey) } ?? false
                check("tap off-centre", ok, (p.map { String(format: "%.4f,%.4f", $0.x, $0.y) } ?? "nil")
                      + String(format: " (expected %.4f,%.4f)", ex, ey))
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
                mark("restored loupe \(savedOn ? "on" : "off") at \(savedArea.logText); saved keys as found: \(restore(found))")
                mark(failures.isEmpty ? "PASS (all checks)" : "FAIL \(failures.count): \(failures.joined(separator: ", "))")
            }
        }
        for (delay, step) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: step)
        }
    }
}
