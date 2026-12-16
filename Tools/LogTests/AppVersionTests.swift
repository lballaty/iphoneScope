//
// File: Tools/LogTests/AppVersionTests.swift
// Description: Mac regression test for DigiScope/AppVersion.swift (compiled with it by run.sh). The defect it guards
//              (operator 2026-12-16): the app had no way to show which version was installed. Checks the About and
//              log texts from an Info.plist with and without the build date stamp: a missing or blank stamp reads
//              "date unknown", never an invented date, and only the build phase's exact form passes isStampForm.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-16)
// Created: 2026-12-16
//

import Foundation

@main
struct AppVersionTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func main() {
        let stamped = AppVersion(info: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "5",
                                        AppVersion.buildDateKey: "2026-12-16 21:40 UTC"])
        check("version and build read", stamped.version == "1.0" && stamped.build == "5", "\(stamped)")
        check("short form as App Store Connect shows it", stamped.short == "1.0 (5)", stamped.short)
        check("log form carries the date", stamped.logText == "1.0 (5), built 2026-12-16 21:40 UTC", stamped.logText)

        let unstamped = AppVersion(info: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "5"])
        check("no stamp: no date", unstamped.buildDate == nil)
        check("no stamp: log says date unknown", unstamped.logText == "1.0 (5), built date unknown", unstamped.logText)

        let blank = AppVersion(info: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "5", AppVersion.buildDateKey: "  "])
        check("blank stamp counts as none", blank.buildDate == nil)

        let empty = AppVersion(info: [:])
        check("empty Info.plist: question marks, not a crash", empty.short == "? (?)", empty.short)

        check("stamp form accepted", AppVersion.isStampForm("2026-12-16 21:40 UTC"))
        for bad in ["", "2026-12-16", "16 Dec 2026 21:40", "2026-12-16 21:40", "2026-12-16 21:40 CET"] {
            check("not the stamp form: \"\(bad)\"", !AppVersion.isStampForm(bad))
        }

        // The build phase's own command produces the accepted form (same date format string as the project).
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm 'UTC'"
        check("a stamp written now has the form", AppVersion.isStampForm(f.string(from: Date())))

        print(failures == 0 ? "app version: all PASS" : "app version: \(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
