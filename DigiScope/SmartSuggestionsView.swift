//
// File: DigiScope/SmartSuggestionsView.swift
// Description: The smart-suggestion chip (plan E29; rules in SmartSuggestions.swift, camera side in
//              SmartSuggestionsCamera.swift, Design/Smart-Suggestions.md): bottom centre of the live picture, at most
//              360 pt wide, one or two lines of reason with the real value, the action button and × (not now). A tap on
//              the reason opens a small card with one more sentence, "Don't suggest this again" and OK. Shown on the
//              camera phone and on the iPhone/iPad/Mac remote from the camera phone's state; every answer goes to the
//              camera phone as .suggestion, which carries it out. The switch is ⋯ → Screen and power → Picture aids → Suggestions (each
//              phone its own, on by default; the remote's hides the chip there). Logged: the chip drawn (which phone).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
// Created: 2026-12-31
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): No telescope seen texts and the Switch to No scope button
//

import SwiftUI

enum SuggestionsSetting {
    /// The ⋯ menu's row (in Screen and power → Picture aids, after Tips).
    static func menuRow(isOn: Binding<Bool>) -> HoldMenuItem {
        .toggle(String(localized: "Suggestions", comment: "⋯ menu switch: smart suggestions, a small chip that offers a better way to take the picture (e.g. Burst when hand-held)"),
                image: "lightbulb", isOn: isOn)
    }
}

enum SuggestionText {
    static func zoomText(_ zoom: Double) -> String {
        zoom.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }

    /// The chip's reason, with the real values.
    static func reason(_ c: ShownSuggestion) -> String {
        switch c.kind {
        case .power:
            if let b = c.battery, b <= SmartSuggestions.lowBattery {
                let pct = (Double(b) / 100).formatted(.percent)
                return String(localized: "Battery \(pct): the power saver makes it last longer.",
                              comment: "Suggestion chip: low battery during a heavy mode; the value is the battery, e.g. 15 %")
            }
            if c.hot {
                return String(localized: "The phone is hot: the power saver lets it cool.", comment: "Suggestion chip: hot phone during a heavy mode")
            }
            return String(localized: "Low Power Mode is on: the power saver uses less.", comment: "Suggestion chip: iOS Low Power Mode during a heavy mode")
        case .handheldShake:
            return c.mode == SuggestionInputs.Mode.lucky.rawValue
                ? String(localized: "Hand-held: Lucky needs a steady mount. Burst keeps the sharpest.", comment: "Suggestion chip: Lucky while hand-held")
                : String(localized: "Hand-held: this will blur. Burst keeps the sharpest.", comment: "Suggestion chip: Stack or a slow shutter while hand-held")
        case .lowLightHandheld:
            let shutter = SmartSuggestions.shutterText(c.shutter ?? SmartSuggestions.defaultHandheld)
            return String(localized: "Dim and hand-held: \(shutter) with ISO Auto keeps it sharp.",
                          comment: "Suggestion chip: dark scene while hand-held; the value is a shutter speed, e.g. 1/125 s")
        case .lowLightMounted:
            return c.action == .longStack
                ? String(localized: "Very dark, and the phone is still: a 50-frame stack gathers more light.", comment: "Suggestion chip: very dark scene on a still mount in Stack")
                : String(localized: "Dim, and the phone is still: Stack combines frames into a cleaner photo.", comment: "Suggestion chip: dark scene on a still mount")
        case .shimmer:
            let zoom = zoomText(c.zoom)
            return String(localized: "The air is shimmering at \(zoom): Lucky keeps the steadiest moments.",
                          comment: "Suggestion chip: heat shimmer at high zoom; the value is the zoom, e.g. 4×")
        case .backlit:
            return c.action == .bracket
                ? String(localized: "Bright background, dark subject: a 3-photo bracket keeps both.", comment: "Suggestion chip: backlit scene on a still mount")
                : String(localized: "Bright background, dark subject: Protect highlights keeps the bright parts.", comment: "Suggestion chip: backlit scene")
        case .noTelescope:
            return String(localized: "No telescope seen: focus is fixed at infinity.",
                          comment: "Suggestion chip: Scope mode in daylight and no eyepiece circle seen for about 20 s")
        }
    }

    static func actionLabel(_ a: SuggestionAction) -> String {
        switch a {
        case .powerSaver: String(localized: "Power saver", comment: "Suggestion chip button: turn the Field power saver on")
        case .burst: String(localized: "Use Burst", comment: "Suggestion chip button: switch to Burst")
        case .isoAuto: String(localized: "ISO Auto")
        case .stack: String(localized: "Use Stack", comment: "Suggestion chip button: switch to Stack")
        case .longStack: String(localized: "Stack 50", comment: "Suggestion chip button: Stack with 50 frames")
        case .lucky: String(localized: "Use Lucky", comment: "Suggestion chip button: switch to Lucky")
        case .protectHighlights: String(localized: "Protect", comment: "Suggestion chip button: metering Protect highlights")
        case .bracket: String(localized: "Bracket")
        case .noScope: String(localized: "Switch to No scope", comment: "Suggestion chip button: switch the mode to No scope (phone used without a telescope)")
        }
    }

    /// One more sentence in the chip's card: why it was suggested.
    static func why(_ k: Suggestion) -> String {
        switch k {
        case .power: String(localized: "Suggested because the battery is low, Low Power Mode is on or the phone is hot, in a mode that works the phone hard.", comment: "Suggestion card: why")
        case .handheldShake: String(localized: "Suggested because the phone has been moving for the last 5 seconds, so each frame of a stack or a slow shutter blurs.", comment: "Suggestion card: why")
        case .lowLightHandheld: String(localized: "Suggested because it is dim and the phone is hand-held: ISO Auto raises the ISO, up to its ceiling, instead of slowing the shutter.", comment: "Suggestion card: why")
        case .lowLightMounted: String(localized: "Suggested because it is dim and the phone has been still for the last 5 seconds.", comment: "Suggestion card: why")
        case .shimmer: String(localized: "Suggested because parts of the picture wobble against each other: heat shimmer. Lucky takes many short frames and keeps the sharpest.", comment: "Suggestion card: why")
        case .backlit: String(localized: "Suggested because part of the picture is pure white while most of it is dark.", comment: "Suggestion card: why")
        case .noTelescope: String(localized: "Suggested because for about 20 seconds the picture has been bright with no dark eyepiece circle around it. No scope focuses automatically.", comment: "Suggestion card: why")
        }
    }
}

/// The chip over the live picture: bottom centre, clear of the edges; drawn only while a chip is shown.
struct SuggestionOverlay: View {
    let chip: ShownSuggestion?
    let pictureRect: CGRect
    /// Space kept free at the bottom of the picture (full-screen buttons).
    var bottomInset: CGFloat = 8
    /// "camera phone" or "remote", for the log.
    let phone: String
    let answer: (ShownSuggestion, SuggestionAnswer) -> Void

    var body: some View {
        if let chip, pictureRect.width > 60 {
            VStack {
                Spacer(minLength: 0)
                SuggestionChip(chip: chip, phone: phone, narrow: SuggestionChipLayout.narrow(picture: pictureRect.width),
                               answer: { answer(chip, $0) })
                    .frame(width: SuggestionChipLayout.width(picture: pictureRect.width))
                    .padding(.bottom, bottomInset)
            }
            .frame(width: pictureRect.width, height: pictureRect.height)
            .position(x: pictureRect.midX, y: pictureRect.midY)
        }
    }
}

enum SuggestionChipLayout {
    /// The picture's width less 8 pt each side, at most 360 pt (SmartSuggestionsCheck measures the texts at 320 pt).
    static func width(picture: CGFloat) -> CGFloat { min(360, max(0, picture - 16)) }
    /// A narrow picture (the 320 pt phone's photo is about 187 pt wide, iPhone 12 layout matrix 2027-01-01: the reason cut
    /// after two lines and the button to "Switc…"): × beside the reason, no ⓘ (the reason still opens the card), up to
    /// seven lines of reason (the longest English one takes 7 at 97 pt), and the action button the chip's full width below.
    static let narrowBelow: CGFloat = 276
    static func narrow(picture: CGFloat) -> Bool { width(picture: picture) < narrowBelow }
}

private struct SuggestionChip: View {
    let chip: ShownSuggestion
    let phone: String
    var narrow = false
    let answer: (SuggestionAnswer) -> Void
    @State private var card = false

    private var reason: some View {
        Button { card = true } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: SuggestionText.reason(chip))
                    .font(.footnote)
                    .foregroundStyle(.themeText)
                    .multilineTextAlignment(.leading)
                    .lineLimit(narrow ? 7 : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("suggestion.text")
                if !narrow {
                    Image(systemName: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.themeDim)
                        .frame(width: 20)
                }
            }
            .padding(.top, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $card) {
            SuggestionCard(chip: chip, close: { card = false }, neverAgain: { card = false; answer(.neverAgain) })
        }
    }

    private var action: some View {
        Button { answer(.accept) } label: {
            Text(verbatim: SuggestionText.actionLabel(chip.action))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .frame(maxWidth: narrow ? .infinity : nil)
                .foregroundStyle(.themeBackground)
                .background(.themeAction, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("suggestion.action")
    }

    private var dismiss: some View {
        Button { answer(.dismiss) } label: {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.themeText)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Not now"))
        .accessibilityIdentifier("suggestion.dismiss")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if narrow {
                HStack(alignment: .top, spacing: 6) {
                    reason
                    dismiss
                }
                action.padding(.bottom, 8)
            } else {
                reason
                HStack(spacing: 8) {
                    action
                    Spacer(minLength: 8)
                    dismiss
                }
            }
        }
        .padding(.horizontal, 12)
        .background(.themeChip, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Suggestion", comment: "VoiceOver: the smart-suggestion chip on the picture"))
        .accessibilityIdentifier("suggestion.chip")
        // A prompt the person answers (or that goes in 12 s), exempt from the 5 % overlay rule like an opened card.
        .photoOverlay("suggestion chip", userOpened: true)
        .task(id: chip.at) {
            CaptureDiagnostics.mark("SUGGEST_CHIP drawn kind=\(chip.kind.rawValue) action=\(chip.action.rawValue) (\(phone))")
        }
    }
}

private struct SuggestionCard: View {
    let chip: ShownSuggestion
    let close: () -> Void
    let neverAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: SuggestionText.why(chip.kind))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("suggestion.why")
            HStack {
                Button(action: neverAgain) {
                    Text("Don't suggest this again", comment: "Suggestion card: turn this kind of suggestion off for good")
                }
                .accessibilityIdentifier("suggestion.never")
                Spacer(minLength: 12)
                Button(action: close) { Text("OK", comment: "Tip card: close") }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("suggestion.ok")
            }
            .font(.subheadline)
        }
        .padding(16)
        .frame(idealWidth: 280, maxWidth: 280)
        .presentationCompactAdaptation(.popover)
    }
}
