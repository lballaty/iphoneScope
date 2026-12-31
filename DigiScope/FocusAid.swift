//
// File: DigiScope/FocusAid.swift
// Description: Focus aid on the camera phone (build 5): while a loupe is open (the remote's, or else this phone's),
//              the loupe's area of the live frame is measured 5 times a second (FocusMeter), smoothed, and the
//              reading with the best so far is published in the state, so both phones show it in the loupe
//              (FocusAidBadge). Tapping the number on either phone starts the best again (RemoteCommand.resetFocusBest).
//              Logged: on/off with the area and whose loupe, every reset with its reason and source, a reading every
//              5 s, and a self-check that a reading arrives within 3 s of the loupe opening.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): the reading logged on request
//               (RemoteCommand.logFocusReading), or "no reading" without a loupe
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the badge on the theme's chip, On at its best (Design/Themes.md)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis):
//              one measurement shared with the scope focus helper when both read the same area (research item 8)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): the badge shows the numbers only when the words do not fit its width
//

import CoreImage
import SwiftUI
import os

/// The camera phone's focus-aid state. Used only on the camera's frame queue, except `setLocalLoupe` and
/// `requestReset`, which may be called from any queue.
final class FocusAid {
    /// Readings a second.
    static let rate = 5.0
    /// A reading must arrive within this long of the loupe opening (self-check).
    static let firstReadingLimit = 3.0

    private let context = CIContext()
    private var tracker = FocusTracker()
    private var lastReading = Date.distantPast
    private var lastLogged = Date.distantPast
    private var activeSince: Date?
    private var firstReadingChecked = false
    private var lastWhose: String?
    /// A loupe is open and being measured (frame queue).
    var isOn: Bool { lastWhose != nil }
    private let local = OSAllocatedUnfairLock<(on: Bool, area: LoupeArea)>(initialState: (false, .centre))
    private let resetAsked = OSAllocatedUnfairLock<String?>(initialState: nil)
    private let logAsked = OSAllocatedUnfairLock<String?>(initialState: nil)

    /// Log the current reading at the next measurement, or say there is none (any queue); `source`: who asked.
    func requestLog(from source: String) {
        logAsked.withLock { $0 = source }
    }

    /// This phone's own loupe (from the camera screen; any queue).
    func setLocalLoupe(on: Bool, area: LoupeArea) {
        local.withLock { $0 = (on, area) }
    }

    /// Start the best again (any queue); `source`: who asked, for the log.
    func requestReset(from source: String) {
        resetAsked.withLock { $0 = source }
    }

    /// Frame queue: whether to measure this frame, and which area. The remote's loupe wins while it is on.
    /// `ignoringRate`: give the area even if a reading was taken within the last 1/rate s (the camera measures the
    /// focus aid together with the scope focus helper when both read the same area: one measurement serves both).
    func area(remoteLoupe: Bool, remoteArea: LoupeArea, now: Date, ignoringRate: Bool = false) -> (area: LoupeArea, whose: String)? {
        let mine = local.withLock { $0 }
        let pick: (LoupeArea, String)? = remoteLoupe ? (remoteArea, "remote's loupe") : (mine.on ? (mine.area, "camera phone's loupe") : nil)
        if pick?.1 != lastWhose {
            if let pick {
                CaptureDiagnostics.mark("focus aid on: \(pick.1) at \(pick.0.logText)")
                activeSince = now
                firstReadingChecked = false
            } else if let lastWhose {
                CaptureDiagnostics.mark("focus aid off (\(lastWhose) closed)")
                activeSince = nil
            }
            lastWhose = pick?.1
        }
        guard let pick else {
            if let source = logAsked.withLock({ value -> String? in defer { value = nil }; return value }) {
                CaptureDiagnostics.mark("focus aid: no reading (no loupe open; asked by \(source))")
            }
            return nil
        }
        if !firstReadingChecked, let since = activeSince, now.timeIntervalSince(since) > Self.firstReadingLimit {
            firstReadingChecked = true
            CaptureDiagnostics.mark(String(format: "focus aid SELF-CHECK FAIL: no reading %.0f s after the loupe opened", Self.firstReadingLimit), level: .error)
        }
        guard ignoringRate || now.timeIntervalSince(lastReading) >= 1 / Self.rate else { return nil }
        return pick
    }

    /// Frame queue: measures the area of a portrait frame. Returns the reading to publish (nil if unreadable).
    /// `meter`: measures a crop of the frame (the camera shares one measurement with the scope focus helper when both
    /// read the same area); by default this aid's own FocusMeter.measure.
    func measure(_ frame: CIImage, area: LoupeArea, whose: String, zoom: Double, now: Date,
                 meter: ((CGRect) -> FocusMeter.Sample?)? = nil) -> FocusReading? {
        lastReading = now
        if let source = resetAsked.withLock({ value -> String? in defer { value = nil }; return value }) {
            tracker.reset()
            CaptureDiagnostics.mark("focus aid: best started again (asked by \(source))")
        }
        let crop = area.cropRect(in: frame.extent).intersection(frame.extent)
        guard !crop.isEmpty, let m = meter?(crop) ?? FocusMeter.measure(frame.cropped(to: crop), context: context) else { return nil }
        let update = tracker.update(score: m.score, starSize: m.starSize, area: (area.x, area.y), zoom: zoom)
        if let reason = update.reset {
            CaptureDiagnostics.mark("focus aid: best started again (\(reason))")
        }
        if !firstReadingChecked, let since = activeSince {
            firstReadingChecked = true
            CaptureDiagnostics.mark(String(format: "focus aid SELF-CHECK PASS: first reading %.0f ms after the loupe opened (%@)",
                                           now.timeIntervalSince(since) * 1000, update.reading.text))
        }
        let asked = logAsked.withLock { value -> String? in defer { value = nil }; return value }
        if asked != nil || now.timeIntervalSince(lastLogged) >= 5 {
            lastLogged = now
            CaptureDiagnostics.mark(String(format: "focus aid: %@ (%@, area %@, zoom %.2f%@)", update.reading.text, whose, area.logText, zoom,
                                           asked.map { "; asked by \($0)" } ?? ""))
        }
        return update.reading
    }
}

/// The focus number shown in the loupe on either phone. Tap to start the best again.
struct FocusAidBadge: View {
    let reading: FocusReading
    let onReset: () -> Void

    var body: some View {
        Button(action: ControlProbe.action("Focus aid reset", onReset)) {
            HStack(spacing: 6) {
                Image(systemName: reading.atBest ? "scope" : "circle.dashed")
                // The words, else the numbers only where the width it is given is too small (beside the loupe's position
                // box on a 320 pt phone in Czech; build 13 layout matrix).
                ViewThatFits(in: .horizontal) {
                    Text(reading.shownText).monospacedDigit().lineLimit(1).fixedSize()
                    Text(verbatim: reading.shortText).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundStyle(reading.atBest ? .themeOn : .themeText)
            .background(.themeChip, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Focus aid")
        .accessibilityValue(Text(reading.shownText))
        .accessibilityHint("Tap to start the best value again")
    }
}
