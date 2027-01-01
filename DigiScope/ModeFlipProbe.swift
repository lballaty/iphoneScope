//
// File: DigiScope/ModeFlipProbe.swift
// Description: Test launches only (-diagCapture YES -diagModeFlipDuringSave YES; Tools/DeviceTests/savelock.sh): while
//              photos are being saved, the camera screen switches the shooting mode Burst <-> Single 30 times a second
//              from inside a SwiftUI view update on the main thread, the way a tap on the mode buttons during a save did
//              when build 12 froze (operator's iPhone 13, 2027-01-01 14:04:39 UTC: the main thread, holding SwiftUI's
//              update lock, waited in the mode setter for PhotoNaming's lock, held by the Burst save while its
//              UserDefaults write waited for SwiftUI's lock). Each switch is made during a view's body evaluation (SwiftUI
//              holds its update lock there) after keeping the main thread there for -diagModeFlipHoldMs (default 15 ms),
//              so a save's counter write lands inside that window often; a timer-driven switch outside a view update did
//              not reproduce the freeze on build 12's code (device run 2027-01-01 20:26 UTC). Between saves the mode goes
//              back to Burst, so the next auto-shoot takes a Burst. Logged after each save run:
//              "[MODE_FLIP_PROBE] 41 mode switches while saving (total 230)". Also, in every test launch, removes the
//              test counter key a -diagNameCounterStore launch left (PhotoNaming.tidyTestStore).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, photo-save deadlock)
// Created: 2027-01-01
//

import Combine
import SwiftUI

struct ModeFlipProbe: ViewModifier {
    /// Read on each tick, not observed: the probe adds no redraws of its own beyond its own tick.
    let camera: CameraModel
    @State private var tick = 0
    @State private var counts = ModeFlipCounts()

    static let enabled = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagModeFlipDuringSave")
    static let holdSeconds: Double = {
        let ms = UserDefaults.standard.integer(forKey: "diagModeFlipHoldMs")
        return Double(ms > 0 ? ms : 15) / 1000
    }()

    @ViewBuilder
    func body(content: Content) -> some View {
        if Self.enabled {
            content
                .background(ModeFlipInsideUpdate(tick: tick, camera: camera, counts: counts))
                .onAppear {
                    PhotoNaming.tidyTestStore()
                    CaptureDiagnostics.mark(String(format: "[MODE_FLIP_PROBE] on: Burst <-> Single 30 times a second inside a view update (held %.0f ms) while photos are saved",
                                                   Self.holdSeconds * 1000))
                }
                .onReceive(Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()) { _ in
                    tick &+= 1
                    report()
                }
        } else {
            content.onAppear { PhotoNaming.tidyTestStore() }
        }
    }

    /// Outside the view update: after a save run, the count and the mode back to Burst.
    private func report() {
        guard !(camera.pendingSaves > 0 && !camera.isCapturing), counts.switches > 0 else { return }
        counts.total += counts.switches
        CaptureDiagnostics.mark("[MODE_FLIP_PROBE] \(counts.switches) mode switches while saving (total \(counts.total))")
        counts.switches = 0
        if camera.captureMode != .burst { camera.captureMode = .burst }
    }
}

/// Counts kept across view updates (a reference: the body below must not write view state).
final class ModeFlipCounts {
    var switches = 0
    var total = 0
}

/// Evaluated again on every tick; the switch happens inside its body, while SwiftUI holds its update lock.
private struct ModeFlipInsideUpdate: View {
    let tick: Int
    let camera: CameraModel
    let counts: ModeFlipCounts

    var body: some View {
        let _ = flip()
        Color.clear.frame(width: 0, height: 0)
    }

    private func flip() {
        guard camera.pendingSaves > 0 && !camera.isCapturing else { return }
        Thread.sleep(forTimeInterval: ModeFlipProbe.holdSeconds)
        camera.captureMode = camera.captureMode == .burst ? .single : .burst
        counts.switches += 1
    }
}
