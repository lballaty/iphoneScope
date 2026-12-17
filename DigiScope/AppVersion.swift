//
// File: DigiScope/AppVersion.swift
// Description: Which build of justScope this is: version, build number and build date (UTC). The build date is
//              stamped into the built Info.plist at every build (key JustScopeBuildDate, the "Stamp build date" build
//              phase in the project). Shown by the About sheet (AboutView.swift) and heading the diagnostics log
//              (DiagnosticsLog.appVersion), so a sent log names the exact build. A build without the stamp says
//              "date unknown", never a made-up date. Plain Foundation, so Tools/LogTests checks it on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-16)
// Created: 2026-12-16
//

import Foundation

struct AppVersion: Equatable {
    /// Info.plist key written by the "Stamp build date" build phase.
    static let buildDateKey = "JustScopeBuildDate"

    var version: String
    var build: String
    /// "2026-12-16 21:40 UTC", or nil when the build was not stamped.
    var buildDate: String?

    static let current = AppVersion(info: Bundle.main.infoDictionary ?? [:])

    init(version: String, build: String, buildDate: String?) {
        self.version = version
        self.build = build
        self.buildDate = buildDate
    }

    init(info: [String: Any]) {
        version = info["CFBundleShortVersionString"] as? String ?? "?"
        build = info["CFBundleVersion"] as? String ?? "?"
        let date = (info[Self.buildDateKey] as? String)?.trimmingCharacters(in: .whitespaces)
        buildDate = (date?.isEmpty ?? true) ? nil : date
    }

    /// "1.0 (5)": the form App Store Connect and TestFlight use.
    var short: String { "\(version) (\(build))" }

    /// "1.0 (5), built 2026-12-16 21:40 UTC": the log's form (English, like every log line).
    var logText: String { "\(short), built \(buildDate ?? "date unknown")" }

    /// True when the stamp has the build phase's form "YYYY-MM-DD HH:MM UTC" (the About UI test checks this).
    static func isStampForm(_ text: String) -> Bool {
        text.range(of: #"^\d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC$"#, options: .regularExpression) != nil
    }
}
