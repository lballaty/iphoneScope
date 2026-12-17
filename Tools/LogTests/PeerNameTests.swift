//
// File: Tools/LogTests/PeerNameTests.swift
// Description: Mac regression test for the link's peer name (DigiScope/PeerName.swift, compiled with this file by
//              run.sh). The defect: a simulator named with 70 bytes crashed the app at MCPeerID creation (lead-ec84fe
//              status 2026-12-13 15:05; MCPeerID allows 63 bytes of UTF-8). Each case builds a real MCPeerID from
//              the made-safe name, so on the old code (the raw name, or a 60-character cut) this test crashes or
//              fails exactly as the iPad did. Also: whole characters only (no broken accents or emoji), short
//              names untouched, empty names replaced, and the log line carrying both names and byte counts.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03)
// Created: 2026-12-14
//

import Foundation
import MultipeerConnectivity

@main
struct PeerNameTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    /// The crash fixture: the iPad Pro simulator's own name on 2026-12-13, 70 bytes.
    static let crashName = "iphonescope worker-d03fd7 capturelocation iPad Pro 12.9-inch (6th gen)"

    static func main() {
        check("fixture is the 70-byte crash name", crashName.utf8.count == 70, "\(crashName.utf8.count) bytes")

        let cases: [(String, String)] = [
            ("70-byte ASCII (the crash)", crashName),
            ("as the app names a simulator", "Simulator \(crashName)"),
            // 35 characters, 70 bytes: a 60-character cut keeps all 70 bytes.
            ("70 bytes of 2-byte letters", String(repeating: "é", count: 35)),
            ("curly apostrophe and emoji", "Libor’s iPad Pro 12.9-inch (6th generation) 🔭🌙 field test kit"),
            ("decomposed accents", String(repeating: "e\u{301}", count: 30)),
            ("flags (4-byte pairs)", String(repeating: "🇵🇹", count: 12)),
        ]
        for (label, raw) in cases {
            let safe = PeerName.safe(raw)
            check("\(label): at most 63 bytes", safe.name.utf8.count <= PeerName.maxBytes, "\(safe.name.utf8.count) bytes")
            check("\(label): a prefix of the name, whole characters", raw.hasPrefix(safe.name) && !safe.name.isEmpty, safe.name)
            check("\(label): reported as shortened", safe.shortened == (raw.utf8.count > PeerName.maxBytes))
            // The real thing: MCPeerID raises an uncatchable exception above 63 bytes (the crash). Reaching the
            // next line is the check.
            let peer = MCPeerID(displayName: safe.name)
            check("\(label): MCPeerID created", peer.displayName == safe.name)
        }

        check("short name untouched", PeerName.safe("iPhone 13") == ("iPhone 13", false))
        check("exactly 63 bytes untouched", PeerName.safe(String(repeating: "a", count: 63)).shortened == false)
        check("empty name replaced", PeerName.safe("   ").name == PeerName.fallback)
        let flags = PeerName.safe(String(repeating: "🇵🇹", count: 12)).name
        check("flags never split", flags.unicodeScalars.count % 2 == 0 && flags.count * 8 == flags.utf8.count, flags)

        let line = PeerName.logText(original: crashName, used: PeerName.safe(crashName).name)
        check("log line has the original and the name used, with bytes",
              line.contains(crashName) && line.contains("(70 bytes)") && line.contains("(63 bytes)"), line)

        print(failures == 0 ? "peer name: all PASS" : "peer name: \(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
