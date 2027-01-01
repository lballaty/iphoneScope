//
// File: DigiScope/TipsView.swift
// Description: The "!" on the live picture (plan E16; rules in Tips.swift): top right of the photo, shown once a tip has
//              applied for 3 s; a tap opens a small card with the tip, "Don't show this tip" and OK. The switch for all
//              tips is ⋯ → Screen and power → Tips (each phone its own, on by default). Camera phone and remote (the
//              remote judges from the camera phone's state and the picture it receives). Always-on log: the "!"
//              appearing and going (which tip), the card opened, a tip turned off, the switch changing.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
// Created: 2026-12-27
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate 2 fixes): the "!" keeps clear of No scope's level line (Tips.badgePlace); where it went is
//               logged, an ERROR when no place is clear
//

import Combine
import SwiftUI

enum TipsSetting {
    static func log(_ on: Bool, phone: String) {
        CaptureDiagnostics.mark("tips switched \(on ? "on" : "off") (\(phone))")
    }

    /// The ⋯ menu's row (in Screen and power).
    static func menuRow(isOn: Binding<Bool>) -> HoldMenuItem {
        .toggle(String(localized: "Tips", comment: "⋯ menu switch: the small ! on the picture that offers a tip (e.g. try Stack when it is dark)"),
                image: "exclamationmark.circle", isOn: isOn)
    }

    static func cardText(_ tip: Tip) -> LocalizedStringResource {
        switch tip {
        case .shake:
            return LocalizedStringResource("The picture is shaking. Use the Steady timer, which waits until it stops, or take the photo from a remote so you don't touch the phone.",
                                           comment: "Tip card: the camera is shaking")
        case .highlights:
            return LocalizedStringResource("Part of the picture is pure white and will have no detail. Turn on Exposure warnings to see where, and make the picture a little darker on the Exposure tab.",
                                           comment: "Tip card: highlights are blown out")
        case .dark:
            return LocalizedStringResource("It's dark, so a single photo will be grainy. Try Stack: it combines several photos into one cleaner photo.",
                                           comment: "Tip card: dark scene in Single mode, suggests Stack")
        }
    }
}

struct TipOverlay: View {
    let inputs: TipInputs
    let pictureRect: CGRect
    let histogramHeight: CGFloat
    /// "camera phone" or "remote", for the log.
    let phone: String
    /// No scope's level line is drawn across the picture's middle: the "!" keeps clear of it (Tips.badgePlace).
    var levelShown = false

    @AppStorage(Tips.enabledKey) private var enabled = true
    @AppStorage(Tips.offKey) private var offStored = ""
    @State private var candidate: Tip?
    @State private var since: Date?
    @State private var shown: Tip?
    @State private var card = false
    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var badge: (center: CGPoint, place: String?) {
        Tips.badgePlace(picture: pictureRect, histogramHeight: histogramHeight, levelShown: levelShown)
    }

    /// Always-on: where the "!" went when it shows or moves; an error when no place is clear of the level line.
    private func logPlace(_ place: String) {
        guard !place.isEmpty, let tip = shown else { return }
        let r = Tips.badgeRect(badge.center)
        let geometry = "badge [\(Int(r.minX)),\(Int(r.minY)) 44x44] on a \(Int(pictureRect.width))x\(Int(pictureRect.height)) pt picture, histogram \(Int(histogramHeight)) pt, level line \(levelShown ? "on" : "off")"
        if place == "overlapping" {
            CaptureDiagnostics.mark("tip badge ERROR: \(tip.rawValue) (\(phone)) covers the level line, no clear place: \(geometry)", level: .error)
        } else {
            CaptureDiagnostics.mark("tip badge: \(tip.rawValue) (\(phone)) at \(place), \(geometry)")
        }
    }

    var body: some View {
        ZStack {
            if let tip = shown {
                Button {
                    card = true
                    CaptureDiagnostics.mark("tip card opened: \(tip.rawValue) (\(phone))")
                } label: {
                    Image(systemName: "exclamationmark")
                        .font(.footnote.weight(.bold))
                        .frame(width: 28, height: 28)
                        .foregroundStyle(.themeWarning)
                        .background(.themeChip, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Tip", comment: "VoiceOver: the ! button on the picture that opens a tip"))
                .accessibilityIdentifier("tip.badge")
                .popover(isPresented: $card) { TipCard(tip: tip, phone: phone, close: { card = false }) }
                .position(badge.center)
            }
        }
        .onChange(of: shown != nil ? badge.place ?? "overlapping" : "") { _, place in logPlace(place) }
        // A short exposure can start and finish between timer ticks. Reset the hold on entry
        // and start a fresh one on exit, even if the same tip still applies afterwards.
        .onChange(of: inputs.excluded) { _, _ in update(Date()) }
        .onReceive(tick) { now in update(now) }
        .onChange(of: enabled) { _, on in TipsSetting.log(on, phone: phone); update(Date()) }
    }

    private func update(_ now: Date) {
        let applies = Tips.applicable(inputs, enabled: enabled, off: Tips.off(from: offStored))
        let next = Tips.settle(now: now, applies: applies, candidate: candidate, since: since)
        candidate = next.candidate
        since = next.since
        guard next.shown != shown else { return }
        if let tip = next.shown {
            let mean = inputs.meanBrightness.map { String(format: "%.3f", $0) } ?? "unknown"
            let clipped = inputs.clippedFraction.map { String(format: "%.3f", $0) } ?? "unknown"
            CaptureDiagnostics.mark("tip shown: \(tip.rawValue) (\(phone); ISO \(Int(inputs.iso)), single \(inputs.singleMode), shaking \(inputs.shaking), mean \(mean), clipped \(clipped))")
        } else if let old = shown {
            CaptureDiagnostics.mark("tip gone: \(old.rawValue) (\(phone))")
            card = false
        }
        shown = next.shown
    }
}

private struct TipCard: View {
    let tip: Tip
    let phone: String
    let close: () -> Void
    @AppStorage(Tips.offKey) private var offStored = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(TipsSetting.cardText(tip))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("tip.text")
            HStack {
                Button {
                    var off = Tips.off(from: offStored)
                    off.insert(tip)
                    offStored = Tips.stored(off)
                    CaptureDiagnostics.mark("tip turned off: \(tip.rawValue) (\(phone)); off now: \(offStored)")
                    close()
                } label: {
                    Text("Don't show this tip", comment: "Tip card: turn this one tip off for good")
                }
                .accessibilityIdentifier("tip.off")
                Spacer(minLength: 12)
                Button(action: close) { Text("OK", comment: "Tip card: close") }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("tip.ok")
            }
            .font(.subheadline)
        }
        .padding(16)
        .frame(idealWidth: 280, maxWidth: 280)
        .presentationCompactAdaptation(.popover)
    }
}
