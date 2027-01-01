//
// File: DigiScope/ModeFlipProbe.swift
// Description: Test launches only (-diagCapture YES -diagModeFlipDuringSave YES; Tools/DeviceTests/savelock.sh): while
//              photos are being saved, the camera screen switches the shooting mode Burst <-> Single 30 times a second
//              from SwiftUI on the main thread, the way a tap on the mode buttons during a save did when build 12 froze
//              (operator's iPhone 13, 2027-01-01 14:04:39 UTC: main thread in the mode setter waiting for PhotoNaming's
//              lock, held by the Burst save while its UserDefaults write waited for SwiftUI). Between saves the mode goes
//              back to Burst, so the next auto-shoot takes a Burst. Logged after each save run:
//              "[MODE_FLIP_PROBE] 41 mode switches while saving (total 230)". Also, in every test launch, removes the
//              test counter key a -diagNameCounterStore launch left (PhotoNaming.tidyTestStore).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, photo-save deadlock)
// Created: 2027-01-01
//

import Combine
import SwiftUI

struct ModeFlipProbe: ViewModifier {
    /// Read on each tick, not observed: the probe adds no redraws of its own.
    let camera: CameraModel
    @State private var switches = 0
    @State private var total = 0

    static let enabled = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagModeFlipDuringSave")

    @ViewBuilder
    func body(content: Content) -> some View {
        if Self.enabled {
            content
                .onAppear {
                    PhotoNaming.tidyTestStore()
                    CaptureDiagnostics.mark("[MODE_FLIP_PROBE] on: Burst <-> Single 30 times a second while photos are saved")
                }
                .onReceive(Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()) { _ in tick() }
        } else {
            content.onAppear { PhotoNaming.tidyTestStore() }
        }
    }

    private func tick() {
        if camera.pendingSaves > 0 && !camera.isCapturing {
            camera.captureMode = camera.captureMode == .burst ? .single : .burst
            switches += 1
        } else if switches > 0 {
            total += switches
            CaptureDiagnostics.mark("[MODE_FLIP_PROBE] \(switches) mode switches while saving (total \(total))")
            switches = 0
            if camera.captureMode != .burst { camera.captureMode = .burst }
        }
    }
}
