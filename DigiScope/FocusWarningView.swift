//
// File: DigiScope/FocusWarningView.swift
// Description: The out-of-focus warning over the live picture (operator 2027-01-01, who wears glasses: "I may rely on the
//              tools more than what I see"; rules in FocusWarning.swift, camera side in FocusWarningCamera.swift,
//              Design/Focus-Warning.md): upper middle of the picture, a large high-contrast plate in the theme's warning
//              colour, a warning icon and "Out of focus" in bold title size, and one line saying why the camera cannot fix
//              it itself ("Focus fixed at infinity (Scope)" / "Focus locked"). Readable at a glance on a 320 pt phone, in
//              English and Czech. Shown on the camera phone and on the iPhone/iPad/Mac remote from the camera phone's
//              state; a tap hides it until the picture is sharp again (the camera phone decides; .dismissFocusWarning
//              from the remote). One haptic per episode: on the remote always, on the camera phone only while it is not
//              still (never shake a phone on a scope or tripod). Logged: drawn (which phone), the haptic.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940)
// Created: 2027-01-01
//

import SwiftUI
import UIKit

enum FocusWarningText {
    static var title: String { String(localized: "Out of focus", comment: "Out-of-focus warning over the live picture: the picture is blurred and the focus is fixed") }

    static func why(scope: Bool) -> String {
        scope ? String(localized: "Focus fixed at infinity (Scope)", comment: "Out-of-focus warning, second line: Scope mode keeps the focus at infinity")
              : String(localized: "Focus locked", comment: "Out-of-focus warning, second line: a manual focus or a focus lock")
    }
}

enum FocusWarningLayout {
    /// The plate's width: the picture's less 8 pt each side, at most 340 pt.
    static func width(picture: CGFloat) -> CGFloat { min(340, max(0, picture - 16)) }
}

/// The warning plate, at the top middle of `pictureRect` (drawn only while a warning is shown).
struct FocusWarningOverlay: View {
    let warning: FocusWarningInfo?
    let pictureRect: CGRect
    /// Space kept free at the top of the picture (a status row in full screen).
    var topInset: CGFloat = 8
    /// "camera phone" or "remote", for the log.
    let phone: String
    /// One haptic when it appears (FocusWarningView's rule is the caller's: remote always, camera phone when not still).
    var haptic: Bool
    let onTap: () -> Void
    var onDrawn: (Double) -> Void = { _ in }

    var body: some View {
        if let warning, pictureRect.width > 60 {
            VStack {
                FocusWarningPlate(warning: warning, phone: phone, haptic: haptic, onTap: onTap, onDrawn: onDrawn)
                    .frame(width: FocusWarningLayout.width(picture: pictureRect.width))
                    .padding(.top, topInset)
                Spacer(minLength: 0)
            }
            .frame(width: pictureRect.width, height: pictureRect.height)
            .position(x: pictureRect.midX, y: pictureRect.midY)
        }
    }
}

private struct FocusWarningPlate: View {
    let warning: FocusWarningInfo
    let phone: String
    let haptic: Bool
    let onTap: () -> Void
    let onDrawn: (Double) -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 8) {
                // Sized for the 320 pt phone's 187 pt photo too (iPhone 12 layout matrix 2027-01-01: at title2 the title
                // read "Out of fo…" / "Rozostř…" and the second line was cut): title3 heavy, shrinking to fit one line,
                // and the second line in as many lines as it needs (up to 3).
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2.weight(.bold))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: FocusWarningText.title)
                        .font(.title3.weight(.heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityIdentifier("focusWarning.title")
                    Text(verbatim: FocusWarningText.why(scope: warning.scope))
                        .font(.footnote.weight(.semibold))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("focusWarning.why")
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .foregroundStyle(.themeInk(on: .warning))
            .background(.themeWarning, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Warning: \(FocusWarningText.title). \(FocusWarningText.why(scope: warning.scope))",
                                 comment: "VoiceOver: the out-of-focus warning; the values are its two lines"))
        .accessibilityHint(Text("Tap to hide it until the picture is sharp again", comment: "VoiceOver: what a tap on the out-of-focus warning does"))
        .accessibilityIdentifier("focusWarning")
        // A warning the person must not miss (operator 2027-01-01); it goes with a tap or when the picture is sharp, so it is
        // exempt from the 5 % overlay rule like the suggestion chip.
        .photoOverlay("out-of-focus warning", userOpened: true)
        .task(id: warning.since) {
            CaptureDiagnostics.mark(String(format: "out-of-focus warning drawn [FOCUS_WARNING] (%@), edge width %.1f px%@", phone, warning.width,
                                           haptic ? ", haptic once" : ""))
            onDrawn(warning.since)
            if haptic { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        }
    }
}
