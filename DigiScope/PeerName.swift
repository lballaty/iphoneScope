//
// File: DigiScope/PeerName.swift
// Description: The name this phone shows on the link (MultipeerConnectivity's MCPeerID display name and the
//              Network.framework prototype's Bonjour service name), made safe for both: at most 63 bytes of
//              UTF-8 (MCPeerID throws an uncatchable exception above that, and Bonjour names have the same
//              limit), cut only at a whole character, never empty. UIKit-free so the Mac test
//              (Tools/LogTests/PeerNameTests.swift) compiles it as it is.
//              Defect (lead-ec84fe status 2026-12-13 15:05): an iPad Pro simulator named with 70 bytes crashed at
//              MCPeerID creation in RemoteLink.swift. A later cap counted 60 *characters*, which still lets a name
//              with accented letters, curly apostrophes or emoji go past 63 bytes.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03)
// Created: 2026-12-14
//

import Foundation

enum PeerName {
    /// MCPeerID's documented limit for displayName, in UTF-8 bytes; Bonjour service names have the same limit.
    static let maxBytes = 63
    /// Used when nothing usable is left (an empty or whitespace-only name).
    static let fallback = "justScope"

    /// The name as given when it fits, else its longest whole-character prefix within maxBytes (trailing spaces
    /// trimmed). `shortened` is true when the name had to change.
    static func safe(_ raw: String) -> (name: String, shortened: Bool) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (fallback, true) }
        if trimmed.utf8.count <= maxBytes { return (trimmed, trimmed != raw) }
        var out = ""
        var bytes = 0
        for character in trimmed {
            let size = String(character).utf8.count
            if bytes + size > maxBytes { break }
            out.append(character)
            bytes += size
        }
        out = out.trimmingCharacters(in: .whitespaces)
        return (out.isEmpty ? fallback : out, true)
    }

    /// One log line for a shortened name: the original and what is used, with their byte counts.
    static func logText(original: String, used: String) -> String {
        "link: peer name shortened to fit \(maxBytes) bytes: \"\(original)\" (\(original.utf8.count) bytes) → \"\(used)\" (\(used.utf8.count) bytes)"
    }
}
