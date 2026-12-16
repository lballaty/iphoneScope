//
// File: DigiScope/DiagnosticsText.swift
// Description: Text rules of the always-on log, free of UIKit so they can be tested on the Mac
//              (Tools/LogTests/run.sh). The log holds only what is needed to find and fix a fault
//              (operator, 2026-12-11), so text the user typed never reaches it in any form:
//              - User text (framing and configuration names, field values and labels): text between
//                private-use markers (CaptureDiagnostics.userText) or in curly quotes (“…”, used only for
//                names the user typed) becomes "‹text N›", N numbered in the order first seen in this launch
//                (no hash, no length). The summary uses the same numbers, so a line can be matched to its
//                setup without the name. In "setups:" lines, straight-quoted text is treated the same way
//                (safety net: a framing name once reached the log in straight quotes, device test 2026-12-11).
//              - Self-checks (operator rule 2026-12-11: every defect leaves a lasting log): a save line
//                without a capture ID, and a "setups:" line with straight-quoted text, each give an error
//                line "log self-check: …" naming the code path, so a tester's Send diagnostics shows it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
//

import Foundation
import os

enum DiagnosticsText {
    /// Marker around user-typed text (names, notes) inside a log message.
    static let userTextMark: Character = "\u{E000}"

    /// Lines that report a save; each must name its capture.
    static let saveLinePrefixes = ["photos saved", "photo save FAILED", "video saved to Photos", "video save FAILED",
                                   "save done", "save queued"]

    /// The default field labels are the app's own words, not typed text.
    static let appWords: Set<String> = ["Scope", "Eyepiece", "Magnification", "Adapter", "Notes"]

    /// Numbers given to user texts in this launch (in memory only, never written).
    private static let numbers = OSAllocatedUnfairLock<[String: Int]>(initialState: [:])

    static func userText(_ text: String) -> String {
        "\(userTextMark)\(text)\(userTextMark)"
    }

    /// Comma-separated marked user texts (never an array's description, whose strings are in straight quotes).
    static func userTextList(_ texts: [String]) -> String {
        texts.map(userText).joined(separator: ", ")
    }

    /// "‹text N›" for a user text: the same N for the same text during this launch.
    static func tag(_ text: String) -> String {
        if appWords.contains(text) { return text }
        if text.isEmpty { return "‹empty›" }
        let n = numbers.withLock { map -> Int in
            if let n = map[text] { return n }
            let n = map.count + 1
            map[text] = n
            return n
        }
        return "‹text \(n)›"
    }

    /// Always-on log form (see the file header). Test-mode "touch:" lines quote control labels
    /// (the app's own words), so their quotes are kept.
    static func redactUserText(_ event: String) -> String {
        // Test-mode touch lines name a setups button by its configuration ("Load <name>").
        if event.hasPrefix("touch: button “Load "), let open = event.range(of: "“Load "),
           let close = event.range(of: "”", range: open.upperBound..<event.endIndex) {
            return String(event[..<open.upperBound]) + tag(String(event[open.upperBound..<close.lowerBound]))
                + String(event[close.lowerBound...])
        }
        let curly = !event.hasPrefix("touch:")
        // "setup recorded:" lines carry the photo's caption (build 4): its names are marked, but a
        // straight-quoted name that slipped through is replaced too.
        let straight = event.hasPrefix("setups:") || event.hasPrefix("setup recorded:")
        guard event.contains(userTextMark) || (curly && event.contains("“")) || (straight && event.contains("\"")) else {
            return event
        }
        var out = ""
        var closing: Character?
        var current = ""
        for ch in event {
            if let close = closing {
                if ch == close {
                    out += tag(current)
                    current = ""
                    closing = nil
                } else {
                    current.append(ch)
                }
            } else if ch == userTextMark {
                closing = userTextMark
            } else if ch == "“" && curly {
                closing = "”"
            } else if ch == "\"" && straight {
                closing = "\""
            } else {
                out.append(ch)
            }
        }
        if closing != nil { out += tag(current) }
        return out
    }

    /// Test-mode log and os_log form: markers removed, text kept.
    static func plainUserText(_ event: String) -> String {
        event.contains(userTextMark) ? event.replacingOccurrences(of: String(userTextMark), with: "") : event
    }

    /// The problem with a log line as it is about to be written (before redaction), or nil.
    static func selfCheck(event: String, capture: String?) -> String? {
        if capture == nil, saveLinePrefixes.contains(where: { event.hasPrefix($0) }) {
            return "save line without a capture ID: \(event.prefix(80))"
        }
        if event.hasPrefix("setups:"), event.contains("\"") {
            return "setups line with text in straight quotes (user text not marked; replaced anyway)"
        }
        // Build 4 (worker-steady): the "setup recorded" line logged the caption with the typed framing
        // and configuration names in straight quotes. Its names must now be marked: "\u{E000}name\u{E000}".
        if event.hasPrefix("setup recorded:"), hasUnmarkedQuote(event) {
            return "setup recorded line with a name not marked as user text (replaced anyway)"
        }
        return nil
    }

    /// A straight-quoted text that is not marked user text: a quote followed by anything but a marker
    /// (opening) where the quotes come in pairs. Empty quotes are fine.
    static func hasUnmarkedQuote(_ event: String) -> Bool {
        let chars = Array(event)
        var open = false
        for (i, ch) in chars.enumerated() where ch == "\"" {
            if !open {
                let next = i + 1 < chars.count ? chars[i + 1] : "\""
                if next != userTextMark && next != "\"" { return true }
            }
            open.toggle()
        }
        return false
    }
}
