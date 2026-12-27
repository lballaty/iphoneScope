//
// File: Tools/CameraControl/CameraControlCheck/main.swift
// Description: Mac check of the Camera Control button's rules (DigiScope/CameraControlMapping.swift, plan E15): the zoom
//              slider's range and clamping (capped at the app's 15× zoom limit), the focus slider on the lens's 1/255 steps, and changes refused while
//              mounting mode is on (both sliders) or while the scope focus assistant holds the lens (focus only).
//              The button itself needs an iPhone 16 or later, which the fleet does not have (2026-12-27).
//              Build and run: swiftc -o /tmp/cc-check Tools/CameraControl/CameraControlCheck/main.swift DigiScope/CameraControlMapping.swift
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, cameracontrol)
// Created: 2026-12-27
//

import Foundation

var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

print("== Camera Control rules")
let r = CameraControlMapping.zoomRange(deviceMax: 10)
gate(r.lowerBound == 1 && r.upperBound == 10, "zoom slider spans 1× to the camera's 10×")
// The app's zoom limit (review finding 2026-12-27): the slider must stop where the app stops, or its top end snaps back.
gate(CameraControlMapping.appMaxZoom(deviceMax: 25) == 15 && CameraControlMapping.appMaxZoom(deviceMax: 10) == 10,
     "the app's zoom limit is 15× or the camera's maximum, whichever is lower")
let big = CameraControlMapping.zoomRange(deviceMax: 25)
gate(big.lowerBound == 1 && big.upperBound == 15, "on a camera with 25× the slider spans 1× to the app's 15×, not 25×")
gate(Double(big.upperBound) == CameraControlMapping.appMaxZoom(deviceMax: 25),
     "the slider's top equals the app's zoom limit (CameraModel.maxZoom uses the same rule)")
gate(CameraControlMapping.zoom(from: 25, deviceMax: 25) == 15, "a slider value past 15× asks for 15×")
gate(CameraControlMapping.zoomRange(deviceMax: 1).upperBound > 1, "a camera without zoom still gets a usable range")
gate(CameraControlMapping.zoomRange(deviceMax: .nan).upperBound > 1, "a bad maximum doesn't break the range")
gate(CameraControlMapping.zoom(from: 25, deviceMax: 10) == 10 && CameraControlMapping.zoom(from: 0.3, deviceMax: 10) == 1,
     "zoom clamped to 1–10×")
gate(abs(CameraControlMapping.zoom(from: 3.25, deviceMax: 10) - 3.25) < 1e-6, "zoom inside the range passes unchanged")
gate(CameraControlMapping.zoom(from: .nan, deviceMax: 10) == 1, "a bad slider value gives 1×")
gate(CameraControlMapping.clamped(12, to: 1...10) == 10 && CameraControlMapping.clamped(0.5, to: 1...10) == 1
     && CameraControlMapping.clamped(.nan, to: 1...10) == 1, "a value shown on the button is kept inside its range")

let step = CameraControlMapping.focusStep
let lens = CameraControlMapping.lens(from: 0.5)
gate(abs(lens * 255 - (lens * 255).rounded()) < 1e-3, String(format: "focus lands on a lens step (0.5 → %.4f, step %.0f of 255)", lens, lens * 255))
gate(CameraControlMapping.lens(from: 1.4) == 1 && CameraControlMapping.lens(from: -0.2) == 0, "focus clamped to the lens's travel")
let onStep = 100 * step
gate(abs(CameraControlMapping.lens(from: onStep + step * 0.4) - onStep) < 1e-5, "less than half a step stays on the same lens step")
gate(abs(CameraControlMapping.lens(from: onStep + step) - onStep - step) < 1e-5, "one step on the slider is one lens step")

gate(CameraControlMapping.decide(mounting: false, scopeFocusRunning: false, control: "zoom") == .apply, "zoom applied normally")
gate(CameraControlMapping.decide(mounting: false, scopeFocusRunning: false, control: "focus") == .apply, "focus applied normally")
for c in CameraControlMapping.controls {
    if case .refused(let why) = CameraControlMapping.decide(mounting: true, scopeFocusRunning: false, control: c) {
        gate(why.contains("mounting"), "\(c) refused while mounting, reason logged: \(why)")
    } else { gate(false, "\(c) refused while mounting") }
}
if case .refused = CameraControlMapping.decide(mounting: false, scopeFocusRunning: true, control: "focus") {
    gate(true, "focus refused while the scope focus assistant holds the lens")
} else { gate(false, "focus refused while the scope focus assistant holds the lens") }
gate(CameraControlMapping.decide(mounting: false, scopeFocusRunning: true, control: "zoom") == .apply, "zoom still works during the scope focus assistant")

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
