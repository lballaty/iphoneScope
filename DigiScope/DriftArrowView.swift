//
// File: DigiScope/DriftArrowView.swift
// Description: The drift arrow on the live picture (camera phone and remote; rules in DriftArrow.swift): a small badge
//              at the bottom middle of the photo with an arrow turned the way the subject drifts and the time until it
//              leaves the view ("Leaves view in 38 s", "… 4 min"; "Left view? Re-centre" once that time has run out).
//              It covers nothing in the middle of the picture, where the subject is. Shown while the phone's own switch
//              (⋯ → Screen and power → Drift arrow, on by default) is on and the camera phone measures a steady drift.
//              Always-on log: the switch changing, and the badge appearing and going on each phone's screen (the
//              camera phone's model logs the measurement itself).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker)
// Created: 2026-12-26
//

import SwiftUI

enum DriftArrowSetting {
    /// This phone's switch (each phone its own, as Grid).
    static let key = "driftArrow"

    static func log(_ on: Bool, phone: String) {
        CaptureDiagnostics.mark("drift arrow switched \(on ? "on" : "off") (\(phone))")
    }

    /// The ⋯ menu's row (in Screen and power).
    static func menuRow(isOn: Binding<Bool>) -> HoldMenuItem {
        .toggle(String(localized: "Drift arrow", comment: "⋯ menu switch: the arrow on the picture showing where the subject drifts"),
                image: "arrow.up.right", isOn: isOn)
    }
}

struct DriftArrowBadge: View {
    let reading: DriftArrowReading

    var body: some View {
        let recentre = reading.leavesIn <= 0
        HStack(spacing: 6) {
            Image(systemName: "arrow.right")
                .rotationEffect(.degrees(Double(reading.degrees)))
                .accessibilityHidden(true)
            // Already in the phone's language (String(localized:) in text(_:)). On a small photo (the More… card open
            // on a 320 pt phone: 166 pt wide) the full text was cut to "Leaves vie…" (iPhone 12, 2026-12-26): the
            // short form ("84 s", "Re-centre") then.
            ViewThatFits(in: .horizontal) {
                Text(verbatim: Self.text(reading)).monospacedDigit().lineLimit(1).fixedSize()
                Text(verbatim: Self.shortText(reading)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10).padding(.vertical, 5)
        .foregroundStyle(recentre ? .themeWarning : .themeText)
        .background(.themeChip, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Drift arrow", comment: "VoiceOver: the drift arrow badge on the picture"))
        .accessibilityValue(Text(verbatim: Self.spoken(reading)))
        .accessibilityIdentifier("driftArrow")
    }

    /// The badge's text, in the phone's language.
    static func text(_ r: DriftArrowReading) -> String {
        switch DriftArrow.label(leavesIn: r.leavesIn) {
        case .seconds(let s):
            return String(localized: "Leaves view in \(s) s", comment: "Drift arrow: seconds until the subject leaves the view")
        case .minutes(let m):
            return String(localized: "Leaves view in \(m) min", comment: "Drift arrow: minutes until the subject leaves the view")
        case .recentre:
            return String(localized: "Left view? Re-centre", comment: "Drift arrow: the time to leave the view has run out; aim at the subject again")
        }
    }

    /// The badge's short text, where the full one does not fit.
    static func shortText(_ r: DriftArrowReading) -> String {
        switch DriftArrow.label(leavesIn: r.leavesIn) {
        case .seconds(let s): return String(localized: "\(s) s", comment: "A duration in seconds")
        case .minutes(let m): return String(localized: "\(m) min", comment: "A duration in minutes")
        case .recentre:
            return String(localized: "Re-centre", comment: "Drift arrow, short: the time to leave the view has run out; aim at the subject again")
        }
    }

    /// For VoiceOver: the direction in words, then the text.
    static func spoken(_ r: DriftArrowReading) -> String {
        let direction: String
        switch DriftArrow.compass(r.degrees) {
        case .right: direction = String(localized: "Moving right", comment: "Drift arrow, VoiceOver: direction of the drift")
        case .downRight: direction = String(localized: "Moving down and right", comment: "Drift arrow, VoiceOver: direction of the drift")
        case .down: direction = String(localized: "Moving down", comment: "Drift arrow, VoiceOver: direction of the drift")
        case .downLeft: direction = String(localized: "Moving down and left", comment: "Drift arrow, VoiceOver: direction of the drift")
        case .left: direction = String(localized: "Moving left", comment: "Drift arrow, VoiceOver: direction of the drift")
        case .upLeft: direction = String(localized: "Moving up and left", comment: "Drift arrow, VoiceOver: direction of the drift")
        case .up: direction = String(localized: "Moving up", comment: "Drift arrow, VoiceOver: direction of the drift")
        case .upRight: direction = String(localized: "Moving up and right", comment: "Drift arrow, VoiceOver: direction of the drift")
        }
        return direction + ", " + text(r)
    }
}

/// The badge placed at the bottom middle of the photo, inside the photo's rectangle and above `bottomInset` (the
/// full-screen buttons). Fills its container (no touches), so it can always log the badge appearing and going.
struct DriftArrowOverlay: View {
    /// What to show; nil: nothing (switched off, or no steady drift).
    let reading: DriftArrowReading?
    /// The photo's rectangle and the space it lies in.
    let pictureRect: CGRect
    let containerSize: CGSize
    var bottomInset: CGFloat = 8
    /// Extra lift while the loupe is on (DriftArrow.loupeLift), clear of its position box and the focus aid.
    var lift: CGFloat = 0
    let phone: String

    var body: some View {
        let bottom = min(pictureRect.maxY, containerSize.height - bottomInset) - lift
        ZStack {
            if let reading, pictureRect.width > 0 {
                // Measured as the badge itself (its capsule), before the frames that place it: through the width limit
                // it was reported 304 pt wide, 8 % of a 320 pt photo (iPhone 12 run 2026-12-26).
                DriftArrowBadge(reading: reading)
                    .fixedSize(horizontal: false, vertical: true)
                    .photoOverlay("drift arrow", userOpened: true)
                    .frame(maxWidth: max(0, pictureRect.width - 16))
                    .frame(width: pictureRect.width, height: max(0, bottom - pictureRect.minY - 8), alignment: .bottom)
                    .position(x: pictureRect.midX, y: pictureRect.minY + max(0, bottom - pictureRect.minY - 8) / 2)
            }
        }
        // Takes whatever room it is given and never asks for more: a fixed frame of the last measured size held the
        // camera screen at the picture's old size when the More… card opened, and pushed the top bar and the card
        // off a 320 x 693 pt screen (layout matrix, iPhone 12, 2026-12-26: IOS-CAM-TAB-SHOOT-MORE and -COLOUR-MORE).
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .onAppear { if let reading { Self.logShown(reading, phone: phone) } }
        .onChange(of: reading != nil) { _, shown in
            if shown, let reading { Self.logShown(reading, phone: phone) } else if !shown {
                CaptureDiagnostics.mark("drift arrow off screen (\(phone))")
            }
        }
    }

    /// No quoted text in the line: the log hides quoted text as ‹text N› (first Mac run 2026-12-26), so the badge's words
    /// are described instead.
    private static func logShown(_ r: DriftArrowReading, phone: String) {
        let shows: String
        switch DriftArrow.label(leavesIn: r.leavesIn) {
        case .seconds(let s): shows = "leaves view in \(s) s"
        case .minutes(let m): shows = "leaves view in \(m) min"
        case .recentre: shows = "time run out: re-centre"
        }
        CaptureDiagnostics.mark("drift arrow on screen (\(phone)): heading \(r.degrees)° (\(DriftArrow.compass(r.degrees).rawValue)), \(shows)")
    }
}
