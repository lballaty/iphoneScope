//
// File: DigiScope/FeedbackMail.swift
// Description: The pure parts of "Send feedback" (build 10; operator 2026-12-26: "a way for users to ask for enhancements
//              and send feedback ... in the apps via email similar to how we do the diagnostics"): the three kinds
//              (Idea, Problem, Praise), the e-mail subject ("justScope idea" / "justScope problem" / "justScope
//              feedback"), the message body (the note, then the App and Device lines as the diagnostics summary
//              writes them) and the log text, which names the kind and the note's length but never its words.
//              Foundation only, so Tools/Feedback/FeedbackMailCheck checks it on a Mac. The screen and the sending
//              are in FeedbackSend.swift; Android's counterpart is FeedbackNote in FeedbackSend.kt.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, send-feedback)
// Created: 2026-12-26
//

import Foundation

/// What the person wants to tell us; the first thing the feedback screen asks.
enum FeedbackKind: String, CaseIterable, Identifiable {
    case idea, problem, praise

    var id: String { rawValue }

    /// The subject's last word. Praise goes out as "feedback" (the spec agreed with the controller, 2026-12-26).
    var subjectWord: String {
        switch self {
        case .idea: "idea"
        case .problem: "problem"
        case .praise: "feedback"
        }
    }

    /// The kind as support reads it in the body (English, like the diagnostics summary).
    var bodyName: String {
        switch self {
        case .idea: "Idea"
        case .problem: "Problem"
        case .praise: "Praise"
        }
    }
}

enum FeedbackMail {
    /// The note as sent: surrounding spaces and empty lines removed.
    static func clean(_ note: String) -> String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// "justScope idea", "justScope problem", "justScope feedback". Fixed English, so support can sort its mail.
    static func subject(_ kind: FeedbackKind, appName: String = "justScope") -> String {
        "\(appName) \(kind.subjectWord)"
    }

    /// The message: the note (or "(no note)"), then below a rule the kind and the App and Device lines in the
    /// diagnostics summary's own form (DiagnosticsSender.baseSummary: "App: 1.0 (10), built …", "Device: iPhone13,2,
    /// iOS 26.2"). No log and no file go with it.
    static func body(kind: FeedbackKind, note: String, appVersion: String, deviceModel: String, systemVersion: String,
                     appName: String = "justScope") -> String {
        let text = clean(note)
        return """
            \(text.isEmpty ? "(no note)" : text)

            ---
            \(appName) feedback: \(kind.bodyName)
            App: \(appVersion)
            Device: \(deviceModel), iOS \(systemVersion)
            """
    }

    /// The text beside the share sheet when Mail is not set up: the address on top, since no app fills it in from here.
    static func shareText(kind: FeedbackKind, note: String, appVersion: String, deviceModel: String, systemVersion: String,
                          address: String, appName: String = "justScope") -> String {
        "To: \(address)\n\n" + body(kind: kind, note: note, appVersion: appVersion, deviceModel: deviceModel,
                                    systemVersion: systemVersion, appName: appName)
    }

    /// For the always-on log: the kind and the note's length only, never the note's words.
    static func logText(kind: FeedbackKind, note: String) -> String {
        "kind \(kind.rawValue), note of \(clean(note).count) characters"
    }
}
