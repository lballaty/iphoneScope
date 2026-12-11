//
// File: DigiScope/AFHangTest.swift
// Description: Diagnostics only (-diagCapture YES -diagAFHangTest YES on the camera phone): isolates why a
//              single-shot autofocus sometimes never finishes. Device suite 2026-12-11, settings test set B:
//              AF centre asked in the same instant as setZoom(1.7) and a switch from manual to auto exposure
//              started a scan that was still "adjusting" 10 s later; every AF asked on its own finished in
//              1–2.5 s. Runs AF centre 3 times each: alone, with a zoom change, with a manual→auto exposure
//              change, and with both, all through handle() like the buttons. Logs per trial whether focus
//              locked by itself (< 6 s) or only through the recovery (6 s ask again, 12 s hold), and a
//              summary line "af hang test: summary: …". Device settings are put back by the settings
//              test's restore (Tools/DeviceTests/af-hang.sh does the backup and restore).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
// Created: 2026-12-11
//

import Foundation

extension CameraModel {
    static var afHangTestRequested: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagAFHangTest")
    }

    @MainActor
    func runAFHangTest() async {
        func log(_ text: String) { CaptureDiagnostics.mark("af hang test: \(text)") }
        func sleep(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        let variants = ["alone", "with zoom change", "with exposure change", "with zoom and exposure change"]
        var natural: [String: Int] = [:], recovered: [String: Int] = [:], never: [String: Int] = [:]
        log("start: \(variants.count) variants × 3, AF centre each time (zoom now \(String(format: "%.2f", Double(zoom))))")
        var zoomUp = zoom < 1.5
        for round in 1...3 {
            for variant in variants {
                // From continuous autofocus, as after "Auto".
                handle(.unlock)
                let changesExposure = variant.contains("exposure")
                if changesExposure {
                    // Manual first (as the settings test's set A left it), switched back below.
                    handle(.setManualExposure(duration: exposureDuration, iso: iso))
                }
                await sleep(2.5)
                let start = Date()
                if variant.contains("zoom") {
                    handle(.setZoom(zoomUp ? 1.7 : 1.0))
                    zoomUp.toggle()
                }
                if changesExposure { handle(.autoExposure) }
                handle(.focusAndLockCentre)
                var lockedAfter: Double?
                while Date().timeIntervalSince(start) < 14 {
                    await sleep(0.1)
                    if isFocusLocked { lockedAfter = Date().timeIntervalSince(start); break }
                }
                let key = variant
                if let t = lockedAfter, t < 6 {
                    natural[key, default: 0] += 1
                    log(String(format: "round %d, %@: locked by itself after %.1f s", round, variant, t))
                } else if let t = lockedAfter {
                    recovered[key, default: 0] += 1
                    log(String(format: "round %d, %@: AUTOFOCUS HUNG – locked only by the recovery after %.1f s", round, variant, t))
                } else {
                    never[key, default: 0] += 1
                    log("round \(round), \(variant): AUTOFOCUS HUNG – not locked within 14 s")
                }
            }
        }
        handle(.unlock)
        let summary = variants.map { v in "\(v) \(natural[v] ?? 0)/3 by itself, \(recovered[v] ?? 0) recovered, \(never[v] ?? 0) never" }
        log("summary: " + summary.joined(separator: "; "))
        log("done")
    }
}
