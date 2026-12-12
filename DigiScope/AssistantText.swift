//
// File: DigiScope/AssistantText.swift
// Description: The text rules of the Siri/Shortcuts requests, free of UIKit so they are tested on the Mac
//              (Tools/LogTests/AssistantTextTests.swift with DiagnosticsText.swift):
//              - the log lines of each request ("assistant: <request> asked by Siri/Shortcuts on the <phone>",
//                then "… done: <answer>" or "… not done: <reason>");
//              - names the user typed (configurations, framings) always in curly quotes, “Moon”: Siri says
//                them naturally and the always-on log replaces them with "‹text N›" (DiagnosticsText). Before
//                2026-12-12 the request lines named them bare ("load configuration (Moon)", "Saved: Moon,
//                Birds", "configuration Moon" in the status), so typed names reached the always-on log;
//              - matching a spoken name to a saved one: exact, then ignoring case, accents and spacing, then
//                a unique beginning.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
//

import Foundation

enum AssistantText {
    /// The source written in the logs for every assistant request.
    static let source = "Siri/Shortcuts"

    /// A name the user typed, as Siri says it and as the always-on log hides it.
    static func name(_ text: String) -> String { "“\(text)”" }

    /// Saved names for an answer: “Moon”, “Birds” (or "none").
    static func names(_ list: [String]) -> String {
        list.isEmpty ? "none" : list.map(name).joined(separator: ", ")
    }

    /// "load configuration (“Moon”)" or "status".
    static func request(_ action: String, _ detail: String) -> String {
        detail.isEmpty ? action : "\(action) (\(detail))"
    }

    static func askedLine(_ request: String, phone: String) -> String {
        "assistant: \(request) asked by \(source) on the \(phone)"
    }

    static func doneLine(_ request: String, answer: String) -> String {
        "assistant: \(request) done: \(answer)"
    }

    static func notDoneLine(_ request: String, reason: String) -> String {
        "assistant: \(request) not done: \(reason)"
    }
}

/// Matching a spoken name to a saved setup: exact first, then ignoring case, accents and spacing.
enum SetupNames {
    static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
    }

    static func match(_ asked: String, in names: [String]) -> String? {
        if names.contains(asked) { return asked }
        let k = key(asked)
        guard !k.isEmpty else { return nil }
        let same = names.filter { key($0) == k }
        if same.count == 1 { return same[0] }
        let starting = names.filter { key($0).hasPrefix(k) }
        return starting.count == 1 ? starting[0] : nil
    }
}
