//
// File: Tools/LogTests/ListLineCacheTests.swift
// Description: Mac test of the list-line cache (DigiScope/ListLineCache.swift, compiled with this file by run.sh) that
//              keeps the saved configurations' summaries between camera-screen updates. Build 13 CPU reports
//              (2026-12-31, iPhone 12): every screen update rebuilt every configuration's ~15 localized texts. Replays
//              200 screen updates over an unchanged library: the lines must be made once; a changed configuration, an
//              added one and a language change must make them again; and a source scan of DigiScope/Setups.swift keeps
//              setupsState on the cache (no shownSummary per update). PASS/FAIL per case; exit status 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes)
// Created: 2026-12-31
//

import Foundation

@main
struct ListLineCacheTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    struct Config: Equatable { var name: String; var zoom: Double }

    static func main() {
        let cache = ListLineCache<Config>()
        var library = (0..<12).map { Config(name: "setup \($0)", zoom: Double($0)) }
        var made = 0
        let make: (Config) -> String = { made += 1; return "\($0.name) zoom \($0.zoom)" }

        var logged = 0
        for _ in 0..<200 {
            let got = cache.lines(for: library, language: "cs", make: make)
            if got.made != nil { logged += 1 }
        }
        check("200 screen updates, unchanged library: lines made once", made == 12, "\(made) summaries made")
        check("the log line comes once (when made)", logged == 1, "\(logged)")
        check("lines in order", cache.lines(for: library, language: "cs", make: make).lines.last == "setup 11 zoom 11.0")

        library[3].zoom = 7.5
        var got = cache.lines(for: library, language: "cs", make: make)
        check("a changed configuration: made again", got.made != nil && got.lines[3] == "setup 3 zoom 7.5", got.lines[3])
        check("made counts up", got.made?.count == 2, "\(got.made?.count ?? -1)")

        library.append(Config(name: "new", zoom: 1))
        got = cache.lines(for: library, language: "cs", make: make)
        check("an added configuration: made again, one line each", got.made != nil && got.lines.count == 13)

        got = cache.lines(for: library, language: "en", make: make)
        check("a language change: made again", got.made != nil)
        got = cache.lines(for: library, language: "en", make: make)
        check("then kept", got.made == nil)
        got = cache.lines(for: [], language: "en", make: make)
        check("an empty library: no lines", got.lines.isEmpty)

        // Source scan: setupsState uses the cache.
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let setups = here.appendingPathComponent("../../DigiScope/Setups.swift").standardizedFileURL
        if let text = try? String(contentsOf: setups, encoding: .utf8), let start = text.range(of: "var setupsState: SetupsState {") {
            let body = String(text[start.lowerBound...].prefix(2500))
            check("setupsState takes the summaries from the cache", body.contains("SetupsSummaryCache.summaries("))
            check("setupsState makes no summary itself", !body.contains(".shownSummary"))
        } else {
            check("Setups.swift readable with setupsState", false, setups.path)
        }

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
