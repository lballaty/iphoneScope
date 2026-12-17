//
// File: DigiScope/PhotoNamePattern.swift
// Description: The name every saved photo and video gets (operator 2026-12-17: "there is no option to name the photos
//              ... hard to tell which ones are which", and photos should be findable by searching for the pattern):
//              justScope_<date>_<time>_<session>_<mode>_<number>, with TEST_ in front for test runs, and the album
//              it goes into ("justScope", "justScope – <session>", or "justScope Tests"). Pure Foundation, so
//              Tools/PhotoNaming/PhotoNameCheck builds and checks it on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-17
//

import Foundation

enum PhotoNamePattern {
    static let product = "justScope"
    static let testPrefix = "TEST_"
    static let testAlbum = "justScope Tests"
    /// Longest session part in a name; the caption keeps the whole session name.
    static let maxSessionLength = 40

    /// The session name as a file-name part: spaces become "-", characters that file systems or the Photos export
    /// refuse are dropped, at most `maxSessionLength` characters, letters with accents kept (Photos and Finder show them).
    static func sessionPart(_ session: String) -> String {
        let refused = CharacterSet(charactersIn: "/\\:*?\"<>|_.,;'`").union(.controlCharacters).union(.newlines)
        var out = ""
        var lastWasDash = false
        for scalar in session.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars {
            if CharacterSet.whitespaces.contains(scalar) || scalar == "-" {
                if !lastWasDash, !out.isEmpty { out.append("-"); lastWasDash = true }
            } else if !refused.contains(scalar) {
                out.unicodeScalars.append(scalar)
                lastWasDash = false
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        if out.count > maxSessionLength {
            out = String(out.prefix(maxSessionLength))
            while out.hasSuffix("-") { out.removeLast() }
        }
        return out
    }

    /// e.g. justScope_2026-12-17_2245_Jupiter-17-Dec_Lucky_014 (no extension). Date and time in the phone's own time
    /// zone, as people read them; the session and mode parts are left out when empty.
    static func name(date: Date, timeZone: TimeZone = .current, session: String, mode: String?, number: Int, test: Bool) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        var parts = [product,
                     String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0),
                     String(format: "%02d%02d", c.hour ?? 0, c.minute ?? 0)]
        let s = sessionPart(session)
        if !s.isEmpty { parts.append(s) }
        if let mode, !mode.isEmpty { parts.append(mode) }
        parts.append(String(format: "%03d", number))
        return (test ? testPrefix : "") + parts.joined(separator: "_")
    }

    /// The day part of a name's counter: numbers start again at 1 each day.
    static func day(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The next number for `today`, from the stored "<day> <last number>" (nil or another day: 1).
    static func nextNumber(stored: String?, today: String) -> (number: Int, stored: String) {
        var number = 1
        if let stored, let space = stored.firstIndex(of: " "), stored[..<space] == today,
           let last = Int(stored[stored.index(after: space)...]) {
            number = last + 1
        }
        return (number, "\(today) \(number)")
    }

    /// The album for a photo: test photos always in "justScope Tests"; otherwise "justScope – <session>", or
    /// "justScope" when no session is set.
    static func album(session: String, test: Bool) -> String {
        if test { return testAlbum }
        let s = session.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? product : "\(product) – \(s)"
    }

    /// Whether a Photos album is one of the app's: "justScope", a session album "justScope – …", or the tests album.
    /// Review's "justScope album" shows the photos of all of them.
    static func isAppAlbum(_ title: String?) -> Bool {
        guard let title else { return false }
        return title == product || title == testAlbum || title.hasPrefix("\(product) – ")
    }

    /// Whether a name came from a test run (the remote reads it from the photo, so it files it in the same album).
    static func isTestName(_ name: String) -> Bool { name.hasPrefix(testPrefix) }

    /// The name with the session part replaced by "‹session›", for the always-on log (typed text never goes there).
    static func logText(_ name: String, session: String) -> String {
        let s = sessionPart(session)
        guard !s.isEmpty else { return name }
        return name.replacingOccurrences(of: "_\(s)_", with: "_‹session›_")
    }
}
