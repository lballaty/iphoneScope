//
// File: DigiScope/MeteringCapture.swift
// Description: The camera phone's side of the metering choice, exposure bracketing's setting and the zebra level
//              (Design/Metering.md, Design/Bracketing.md, Design/Zebras-And-Blinkies.md; rules in Metering.swift,
//              Bracketing.swift, ExposureAnalysis.swift ZebraLevel): the settings (set from either phone, saved per mode
//              and in configurations), the camera's exposure point of interest for Spot, the twice-a-second area
//              measurement on the ring check's grey copy, and the correction added to the person's EV
//              (CameraModel.meterBias). Every change and every correction is logged ([METERING], [BRACKET], [ZEBRA]).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30
//

import AVFoundation
import Foundation
import QuartzCore
import SwiftUI

extension MeteringMode {
    /// As shown (Expo tab's metering menu, both phones).
    var shownName: LocalizedStringResource {
        switch self {
        case .whole: return LocalizedStringResource("Whole picture", comment: "Metering: the whole image (inside the eyepiece circle in Scope)")
        case .centre: return LocalizedStringResource("Centre-weighted", comment: "Metering: mostly the middle of the picture")
        case .spot: return LocalizedStringResource("Spot (tap point)", comment: "Metering: a small spot where you tapped")
        case .highlights: return LocalizedStringResource("Protect highlights", comment: "Metering: darker so bright parts (white birds, the Moon) keep detail")
        }
    }
}

/// The ⋯ menu's zebra level row (both phones' Screen submenu): where the exposure warnings start marking.
enum ZebraLevelSetting {
    static func menuRow(level: Binding<Int>) -> HoldMenuItem {
        .choice(String(localized: "Zebra level", comment: "Menu: how bright a part must be before the exposure warnings mark it"),
                image: "line.diagonal",
                options: ZebraLevel.choices.map { l in
                    (l == 100 ? String(localized: "Pure white only", comment: "Zebra level 100 %: only fully blown parts are marked")
                              : String(localized: "\(l) %", comment: "Zebra level: percent of full brightness"), l)
                },
                selected: level)
    }
}

extension BracketSettings {
    /// "Off", "3 photos", "5 photos" (the Shoot tab's More… card).
    static func shownShots(_ n: Int) -> LocalizedStringResource {
        n == 0 ? LocalizedStringResource("Off", comment: "Exposure bracketing: off")
               : LocalizedStringResource("\(n) photos", comment: "Exposure bracketing: photos per press (plural)")
    }

    /// "Focus, 5 photos": a focus bracket's choice in the same Bracket menu (E14).
    static func shownFocusShots(_ n: Int) -> LocalizedStringResource {
        LocalizedStringResource("Focus, \(n) photos", comment: "Bracket menu: a focus bracket of this many photos, near to far (plural)")
    }
}

extension CameraModel {
    // MARK: Metering

    /// From either phone (RemoteCommand.setMetering): a raw value ("whole", "centre", "spot", "highlights").
    func setMetering(raw: String, source: String) {
        guard let asked = MeteringMode(rawValue: raw) else {
            CaptureDiagnostics.mark("metering: unknown value \"\(raw)\" ignored (asked by \(source)) [METERING]", level: .warning)
            return
        }
        setMetering(asked, source: source)
    }

    /// Main. Sets the metering choice; saved with the mode's camera settings by the settings saver.
    func setMetering(_ asked: MeteringMode, source: String) {
        guard asked != metering else { return }
        let old = metering
        metering = asked
        meteringWatch.setMode(asked)
        let spot = spotPoint
        frameQueue.async {
            self.frameMetering = asked
            self.frameSpot = spot
            if !asked.needsBlownShare { self.frameBlown = nil }
        }
        var notes: [String] = []
        if isManualExposure { notes.append("exposure is manual: used when back in auto") }
        if isExposureLocked { notes.append("exposure is locked: used once unlocked") }
        if asked == .whole { notes.append(scopeMode == .scope ? "the image inside the eyepiece circle" : "the phone's own metering") }
        if asked == .spot { notes.append(String(format: "camera meters at %.2f,%.2f of the picture", spot.x, spot.y)) }
        CaptureDiagnostics.mark(MeteringLog.changed(from: old, to: asked, scopeMode: scopeMode.recordName, source: source,
                                                    note: notes.joined(separator: "; ")))
        if asked == .spot || old == .spot { applySpotPoint(asked == .spot ? "Spot chosen" : "Spot left") }
        updateMetering(area: nil, blown: nil)
    }

    /// Main. A tap or hold that meters at `point` (the camera's point of interest): Spot's point from now on.
    func noteSpot(_ point: CGPoint) {
        let p = Metering.uprightPoint(deviceX: Double(point.x), deviceY: Double(point.y))
        spotPoint = p
        frameQueue.async { self.frameSpot = p }
    }

    /// Main. Spot: the camera's auto exposure meters at the spot (exposure point of interest, continuous auto exposure);
    /// leaving Spot puts the point back in the centre. A locked or manual exposure is not touched (a tap or Unlock moves
    /// the point itself).
    func applySpotPoint(_ why: String) {
        guard !isManualExposure, !isExposureLocked else { return }
        let spot = metering == .spot ? spotPoint : (x: 0.5, y: 0.5)
        let device = Metering.devicePoint(uprightX: spot.x, uprightY: spot.y)
        withDevice { d in
            guard d.isExposurePointOfInterestSupported, d.exposureMode == .continuousAutoExposure else {
                CaptureDiagnostics.mark("metering: point of interest not set (\(why)): camera exposure \(d.exposureMode == .continuousAutoExposure ? "has no point of interest" : "not continuous auto") [METERING]")
                return
            }
            d.exposurePointOfInterest = CGPoint(x: device.x, y: device.y)
            d.exposureMode = .continuousAutoExposure   // the point takes effect when the mode is set again
            CaptureDiagnostics.mark(String(format: "metering: exposure point of interest %.2f,%.2f (picture %.2f,%.2f), %@ [METERING]",
                                           device.x, device.y, spot.x, spot.y, why))
        }
    }

    /// Frame queue, twice a second (CameraModel's frame loop): Centre-weighted and Spot measure their area in the ring
    /// check's grey copy, halved to the ring's 120 px (inside the eyepiece circle when one is seen); Protect highlights
    /// takes the latest blown share. Handed to the main queue.
    func meterFrame(_ luma: LumaImage?) {
        let mode = frameMetering
        var area: Metering.Reading?
        if mode.needsAreaMeasure, let luma {
            let half = LiveLuma.halved(luma)
            let circle = frameRing.map { Metering.Circle(centreX: $0.centreX, centreY: $0.centreY, radius: $0.radius) }
            area = Metering.measure(mode, luma: half.pixels, width: half.width, height: half.height, circle: circle, spot: frameSpot)
        }
        let blown = mode.needsBlownShare ? frameBlown : nil
        guard area != nil || blown != nil else { return }
        DispatchQueue.main.async { self.updateMetering(area: area, blown: blown) }
    }

    /// Main. The metering choice's correction from its parts (MeteringWatch), sent to the camera when it changes.
    func updateMetering(area: Metering.Reading?, blown: Double?) {
        let auto = !isManualExposure && !isExposureLocked
        if metering == .spot, let area { lastSpotReading = area }
        let out = meteringWatch.update(ringBias: ringWatch.bias, area: area, blown: blown, autoExposure: auto,
                                       now: CACurrentMediaTime())
        for line in out.lines { CaptureDiagnostics.mark(line) }
        if out.biasChanged {
            meterBias = Float(meteringWatch.bias)
            setExposureBias(exposureBias)
        }
    }

    // MARK: Bracketing (the capture itself is CameraModel.runBracket)

    /// Main. Sets the bracket (Single's drive option); saved with the mode's camera settings.
    func setBracket(_ asked: BracketSettings, source: String) {
        let b = asked.clamped
        guard b != bracket else { return }
        let old = bracket
        bracket = b
        var note = ""
        if b.isOn && captureMode != .single { note = "; used in Single (\(captureMode.rawValue) now)" }
        if b.isOn && rawEnabled { note += "; bracket photos are taken without RAW" }
        CaptureDiagnostics.mark("bracket: \(old.summary) → \(b.summary) (asked by \(source))\(note) [BRACKET]")
    }

    // MARK: Zebras

    /// Main: this phone's zebra level (the ⋯ menu), for the exposure warnings' marking.
    func setZebraLevel(_ level: Int, source: String) {
        let l = ZebraLevel.from(level)
        frameQueue.async { self.frameZebraLevel = l }
        CaptureDiagnostics.mark("zebras: level \(l) % (marked from \(ZebraLevel.threshold(l)) of 255, solid from \(ZebraLevel.solid(l))) (asked by \(source)) [ZEBRA]")
    }
}
