//
// File: DigiScope/CameraControlMapping.swift
// Description: The rules for the Camera Control button (iPhone 16 and later, plan E15, operator 2026-12-27): its zoom
//              slider spans the app's zoom (1× to the camera's maximum, capped at the app's 15×, the same limit as
//              CameraModel.maxZoom), its focus slider moves the lens in the camera's own steps (1/255 of the travel,
//              the scope's fine focus), and nothing it does reaches the camera
//              while mounting mode is on or the scope focus assistant holds the lens. No camera code, so the Mac check
//              (Tools/CameraControl/CameraControlCheck) drives it. The shutter press needs nothing here: iOS sends the
//              Camera Control press as the same capture event as the volume buttons (onCameraCaptureEvent), which
//              already obeys mounting mode.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, cameracontrol)
// Created: 2026-12-27
//

import Foundation

enum CameraControlMapping {
    /// The lens moves in steps of 1/255 of its travel (CameraModel.setLensPosition): the focus slider uses the same.
    static let focusStep: Float = 1 / 255

    /// The app never zooms past 15×, whatever the camera offers (CameraModel's zoom limit).
    static let appZoomCap: Double = 15

    /// The app's largest zoom on a camera whose own maximum is `deviceMax` (CameraModel.maxZoom is set from this).
    static func appMaxZoom(deviceMax: Double) -> Double {
        min(deviceMax, appZoomCap)
    }

    /// The zoom slider's range: 1× to the app's largest zoom, so the whole slider travel is usable and nothing past
    /// the app's limit snaps back (never below 1.01×, so the slider has a range).
    static func zoomRange(deviceMax: Double) -> ClosedRange<Float> {
        let top = appMaxZoom(deviceMax: deviceMax)
        return 1...Float(max(1.01, top.isFinite ? top : 1.01))
    }

    /// `value` inside `range` (a slider refuses a value outside its range).
    static func clamped(_ value: Float, to range: ClosedRange<Float>) -> Float {
        min(range.upperBound, max(range.lowerBound, value.isFinite ? value : range.lowerBound))
    }

    /// The zoom a slider value asks for, inside the app's range.
    static func zoom(from value: Float, deviceMax: Double) -> Double {
        let r = zoomRange(deviceMax: deviceMax)
        return Double(min(r.upperBound, max(r.lowerBound, value.isFinite ? value : 1)))
    }

    /// The lens position a focus slider value asks for: inside 0...1, on the camera's own step.
    static func lens(from value: Float) -> Float {
        let v = min(1, max(0, value.isFinite ? value : 0))
        return (v / focusStep).rounded() * focusStep
    }

    /// What happens to a slider change.
    enum Decision: Equatable {
        case apply
        /// Refused, with the reason for the log.
        case refused(String)
    }

    static func decide(mounting: Bool, scopeFocusRunning: Bool, control: String) -> Decision {
        if mounting { return .refused("\(control) from Camera Control refused: mounting mode is on") }
        if scopeFocusRunning, control == "focus" {
            return .refused("focus from Camera Control refused: the scope focus assistant holds the lens")
        }
        return .apply
    }

    /// The controls offered on a phone that has Camera Control (log names; the order iOS shows them in).
    static let controls = ["zoom", "focus"]
}
