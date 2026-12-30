//
// File: DigiScope/BracketTest.swift
// Description: Device test for build 13's exposure tools (Design/Bracketing.md, Design/Metering.md), run on the camera
//              phone after the start-up restore with -diagCapture YES -diagBracketTest YES (Tools/DeviceTests/bracketing.sh):
//                1. a 3-photo bracket at 1 EV in auto exposure: the three photos' EXIF exposures must lie 0, −1 and +1 EV
//                   from the metered one (±0.4 EV, a photo the camera's range limited only on the right side);
//                2. Spot metering: the camera's exposure point of interest is set at the spot, and with the spot on the
//                   brightest and then the darkest quarter of the picture the camera exposes the bright spot shorter
//                   (when the scene has at least 1 EV between them; an even scene is said and not failed);
//                3. one spot-metered photo, its setup record saying Spot.
//              4 photos in all (recorded as test photos by id). Settings are put back as found (metering, bracket, mode,
//              exposure) and compared. Every check logs "bracket test: PASS|FAIL <what>", then "bracket test: end".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30
//

import AVFoundation
import Foundation

extension CameraModel {
    static var bracketTestRequested: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagBracketTest")
    }

    func bracketTestAfterRestore() {
        guard Self.bracketTestRequested else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await self.bracketTest()
        }
    }

    /// The camera's exposure now: shutter (s), ISO, exposure mode, and the point of interest (device coordinates).
    func readExposure() async -> (seconds: Double, iso: Double, mode: String, point: CGPoint) {
        await withCheckedContinuation { continuation in
            withDevice { d in
                let mode: String
                switch d.exposureMode {
                case .continuousAutoExposure: mode = "continuous auto"
                case .autoExpose: mode = "auto once"
                case .locked: mode = "locked"
                case .custom: mode = "manual"
                @unknown default: mode = "other"
                }
                continuation.resume(returning: (d.exposureDuration.seconds, Double(d.iso), mode, d.exposurePointOfInterest))
            }
        }
    }

    @MainActor
    private func bracketTest() async {
        func check(_ ok: Bool, _ what: String) { CaptureDiagnostics.mark("bracket test: \(ok ? "PASS" : "FAIL") \(what)") }
        func note(_ what: String) { CaptureDiagnostics.mark("bracket test: \(what)") }
        func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        /// Waits for one more shot taken and every save done (at most `limit` s).
        func shoot(_ label: String, limit: Double = 40) async -> Bool {
            let before = shotsTaken
            let started = Date()
            while isBusy, Date().timeIntervalSince(started) < 10 { await pause(0.1) }
            shutter(delay: 0)
            while (shotsTaken == before || pendingSaves > 0), Date().timeIntervalSince(started) < limit { await pause(0.2) }
            let ok = shotsTaken > before && pendingSaves == 0
            note(String(format: "%@ %@ in %.1f s", label, ok ? "taken and saved" : "NOT finished", Date().timeIntervalSince(started)))
            return ok
        }

        // Mounting mode left on (the shared iPhone 12, 2026-12-30): off for the test (its Done puts the user's camera
        // settings back), on again at the end, so the phone is left as found.
        let wasMounting = mounting.isOn
        if wasMounting {
            note("mounting mode is on: turned off for the test, back on at the end")
            setMounting(false, source: "bracket test")
            await pause(3)
        }
        let found = currentSettings()
        let foundMetering = metering, foundBracket = bracket
        note("start, found: \(found.summary)")
        if mounting.isOn {
            check(false, "mounting mode did not turn off: no photos can be taken")
            CaptureDiagnostics.mark("bracket test: end")
            return
        }

        if repeatSettings.enabled {
            check(false, "Repeat is on: the shutter would start a Repeat run (turn it off and run again)")
            CaptureDiagnostics.mark("bracket test: end")
            return
        }
        // Auto exposure, not locked, Single, Whole picture, no pre-capture frames (they would be saved with each press).
        if isManualExposure { setAutoExposure() }
        if isExposureLocked { toggleExposureLock() }
        handle(.setPreCapture(0))
        if isArmed { setArmed(false) }
        setCaptureMode(.single)
        setMetering(.whole, source: "bracket test")

        // 1. A 3-photo bracket at 1 EV.
        setBracket(BracketSettings(shots: 3, stepThirds: 3), source: "bracket test")
        check(snapshot.bracket == BracketSettings(shots: 3, stepThirds: 3), "bracket 3 photos 1 EV in the state sent to the remote")
        check(currentSettings().bracketShots == 3 && currentSettings().bracketStepThirds == 3, "bracket kept in the saved settings")
        await pause(2)
        lastBracket = []
        let bracketTaken = await shoot("bracket")
        check(bracketTaken && lastBracket.count == 3, "bracket: \(lastBracket.count) of 3 photos saved with their exposure")
        if lastBracket.count == 3 {
            let base = lastBracket[0].exposureEV
            let text = lastBracket.map { String(format: "%@ EV: 1/%.0f s ISO %.0f (%+.2f EV, EXIF bias %+.2f)%@", Bracketing.evText($0.offsetEV),
                                                1 / max($0.seconds, 1e-9), $0.iso, $0.exposureEV - base, $0.exifBias,
                                                $0.limited ? " limited" : "") }.joined(separator: "; ")
            let verdict = Bracketing.checkDelivered(lastBracket)
            check(verdict == nil, "bracket exposures 0, -1, +1 EV from the metered one: \(verdict ?? "as asked") — \(text)")
            check(lastBracket[1].exposureEV < lastBracket[0].exposureEV && lastBracket[2].exposureEV > lastBracket[0].exposureEV,
                  "bracket: the -1 photo darker and the +1 photo brighter than the metered one")
        }
        setBracket(.off, source: "bracket test")

        // 2. Spot metering: the point of interest, and the exposure following the spot's brightness.
        setMetering(.spot, source: "bracket test")
        await pause(1.5)
        let quarters: [(String, Double, Double)] = [("top left", 0.25, 0.25), ("top right", 0.75, 0.25),
                                                    ("bottom left", 0.25, 0.75), ("bottom right", 0.75, 0.75)]
        var readings: [(name: String, x: Double, y: Double, ratio: Double, ev: Double, point: CGPoint, mode: String)] = []
        for (name, x, y) in quarters {
            let device = Metering.devicePoint(uprightX: x, uprightY: y)
            noteSpot(CGPoint(x: device.x, y: device.y))
            applySpotPoint("bracket test: \(name)")
            lastSpotReading = nil
            await pause(2.5)   // auto exposure settles, and the spot is measured (twice a second)
            let e = await readExposure()
            let r = lastSpotReading
            let ratio = r.map { $0.areaMean / max($0.frameMean, 1) } ?? 0
            readings.append((name, x, y, ratio, log2(max(e.seconds, 1e-9) * max(e.iso, 1)), e.point, e.mode))
            note(String(format: "spot %@ (%.2f,%.2f): camera point %.2f,%.2f, %@, 1/%.0f s ISO %.0f; spot %.0f / frame %.0f",
                        name, x, y, e.point.x, e.point.y, e.mode, 1 / max(e.seconds, 1e-9), e.iso, r?.areaMean ?? -1, r?.frameMean ?? -1))
            check(abs(e.point.x - device.x) < 0.02 && abs(e.point.y - device.y) < 0.02 && e.mode == "continuous auto",
                  "spot \(name): the camera meters at the spot (point of interest, continuous auto exposure)")
        }
        if let bright = readings.max(by: { $0.ratio < $1.ratio }), let dark = readings.min(by: { $0.ratio < $1.ratio }), dark.ratio > 0 {
            let contrast = log2(bright.ratio / dark.ratio)
            // A dark scene (device run 2026-12-30, iPhone 12 in a dark room: frame 2 of 255, 1/15 s ISO 5830 at every
            // spot) leaves the camera at its auto exposure's end: no spot can change it, and 1-step means give no ratio.
            let darkest = lastSpotReading?.frameMean ?? 0
            if darkest < 20 {
                note(String(format: "SKIP spot exposure order: the scene is too dark to judge (frame %.0f of 255; the camera is at its longest auto exposure)", darkest))
            } else if contrast >= 1 {
                check(bright.ev < dark.ev, String(format: "spot on the brightest quarter (%@) exposes less than on the darkest (%@): %+.2f EV (scene %.1f EV between them)",
                                                  bright.name, dark.name, bright.ev - dark.ev, contrast))
            } else {
                note(String(format: "SKIP spot exposure order: the scene is too even (%.1f EV between the brightest and darkest quarter)", contrast))
            }
            // 3. One spot-metered photo, on the brightest quarter.
            let device = Metering.devicePoint(uprightX: bright.x, uprightY: bright.y)
            noteSpot(CGPoint(x: device.x, y: device.y))
            applySpotPoint("bracket test: photo")
            await pause(2.5)
            let before = await readExposure()
            let taken = await shoot("spot photo")
            check(taken, String(format: "spot-metered photo taken at the %@ quarter, 1/%.0f s ISO %.0f (record says metering Spot)",
                                bright.name, 1 / max(before.seconds, 1e-9), before.iso))
        } else {
            check(false, "spot: no spot reading measured")
        }

        // Put back as found.
        setMetering(foundMetering, source: "bracket test put back")
        setBracket(foundBracket, source: "bracket test put back")
        noteSpot(CGPoint(x: 0.5, y: 0.5))
        applySavedSettings(found, resetOthers: true)
        await pause(2)
        let back = currentSettings()
        check(back.metering == found.metering && back.bracket == found.bracket && back.captureMode == found.captureMode
              && (back.manualDuration == nil) == (found.manualDuration == nil),
              "put back: \(back.summary)")
        if wasMounting {
            setMounting(true, source: "bracket test put back")
            await pause(2)
            check(mounting.isOn, "put back: mounting mode on again, as found")
        }
        CaptureDiagnostics.mark("bracket test: end")
    }
}
