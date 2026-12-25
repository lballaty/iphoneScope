//
// File: DigiScope/AppVersion.swift
// Description: The version, build number, build date and source revision shown in About and diagnostics.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-16)
// Created: 2026-12-16
//

import Foundation

struct AppVersion: Equatable {
    /// Info.plist keys written by the "Stamp build metadata" build phase.
    static let buildDateKey = "JustScopeBuildDate"
    static let revisionKey = "JustScopeRevision"

    var version: String
    var build: String
    /// "2026-12-16 21:40 UTC", or nil when the build was not stamped.
    var buildDate: String?
    var revision: String?

    static let current = AppVersion(info: Bundle.main.infoDictionary ?? [:])

    init(version: String, build: String, buildDate: String?, revision: String? = nil) {
        self.version = version
        self.build = build
        self.buildDate = buildDate
        self.revision = revision
    }

    init(info: [String: Any]) {
        version = info["CFBundleShortVersionString"] as? String ?? "?"
        build = info["CFBundleVersion"] as? String ?? "?"
        let date = (info[Self.buildDateKey] as? String)?.trimmingCharacters(in: .whitespaces)
        buildDate = (date?.isEmpty ?? true) ? nil : date
        let revision = (info[Self.revisionKey] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.revision = (revision?.isEmpty ?? true) ? nil : revision
    }

    /// "1.0 (5)": the form App Store Connect and TestFlight use.
    var short: String { "\(version) (\(build))" }

    /// "1.0 (5), built 2026-12-16 21:40 UTC": the log's form (English, like every log line).
    var logText: String {
        let text = "\(short), built \(buildDate ?? "date unknown")"
        guard let revision else { return text }
        return "\(text), revision \(revision)"
    }

    /// True when the stamp has the build phase's form "YYYY-MM-DD HH:MM UTC" (the About UI test checks this).
    static func isStampForm(_ text: String) -> Bool {
        text.range(of: #"^\d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC$"#, options: .regularExpression) != nil
    }
}
