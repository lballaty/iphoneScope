//
// File: Tools/StabilizeMeasurements/FrameBurstCheck/Stubs.swift
// Description: Minimal stand-ins for the app types DigiScope/FrameBurst.swift uses (CaptureDiagnostics.mark,
//              CapturedPhoto), so FrameBurst.swift builds and runs on a Mac without the app's UIKit files.
//              Log lines go to `marks` for the check to inspect. Not in the app.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, build 4)
// Created: 2026-12-12
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): CapturedPhoto.geo, so the
//               check builds again with FrameBurst.swift after capture location (build line in main.swift)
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
    /// Since capture location (feat/capturelocation 8159b00): FrameBurst sets it on live-frame photos.
    var geo: CaptureGeo?
}
