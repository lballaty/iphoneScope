//
// File: Tools/StabilizeMeasurements/FrameBurstCheck/Stubs.swift
// Description: Minimal stand-ins for the app types DigiScope/FrameBurst.swift uses (CaptureDiagnostics.mark,
//              CapturedPhoto), so FrameBurst.swift builds and runs on a Mac without the app's UIKit files.
//              Log lines go to `marks` for the check to inspect. Not in the app.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, build 4)
// Created: 2026-12-12
//

import Foundation
import os

enum DiagLevel { case info, warning, error }

enum CaptureDiagnostics {
    static let lines = OSAllocatedUnfairLock<[String]>(initialState: [])
    static func mark(_ event: String, level: DiagLevel? = nil) { lines.withLock { $0.append(event) } }
}

struct CapturedPhoto {
    var processed: Data?
    var raw: Data?
    var motionPeak: Double = 0
    var pictureSpeed: Float?
    var exposureSeconds: Double = 0
}
