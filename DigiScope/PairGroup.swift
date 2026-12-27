//
// File: DigiScope/PairGroup.swift
// Description: Test pair groups (diagnostics only, -diagPairGroup <token>): two device test runs at once on one network
//              (operator 2026-12-27: "if we get the pairing in soonest we can work faster at testing simultaneous
//              devices in parallel"). Each run gives its two devices the same random token. Then:
//              - its test key comes from the token, so only same-group devices prove a pairing;
//              - a camera advertises a short tag of the token, and a remote skips cameras with another tag (or none);
//              - a remote's invitation carries its tag, and a grouped camera declines one without its tag.
//              Without a token, today's test behaviour (one fixed test key) is unchanged, and normal installs never
//              read any of this. Pure functions (no app state), checked by Tools/Pairing/PairGroupCheck.
//              Logged by the callers: the tag only (6 hex characters), never the token.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairgroups)
// Created: 2026-12-27
//

import CryptoKit
import Foundation

enum PairGroup {
    /// The discovery-info / TXT-record key a grouped camera advertises its tag under.
    static let discoveryKey = "g"
    private static let contextSeparator = "\n"
    private static let contextTagPrefix = "g="

    /// A short public tag of a group token: the first 3 bytes of SHA-256, as 6 hex characters.
    static func tag(_ token: String) -> String {
        SHA256.hash(data: Data("justScope pair group tag|\(token)".utf8)).prefix(3).map { String(format: "%02x", $0) }.joined()
    }

    /// The key every test device counts as paired with: the fixed test key without a token (unchanged since
    /// 2026-12-27), or one derived from the token, so different groups never prove each other's pairing.
    static func testKey(token: String?) -> SymmetricKey {
        let base = "justScope test pairing, test runs only"
        guard let token, !token.isEmpty else { return SymmetricKey(data: SHA256.hash(data: Data(base.utf8))) }
        return SymmetricKey(data: SHA256.hash(data: Data("\(base)|group|\(token)".utf8)))
    }

    /// May a device in group `mine` connect with one in group `theirs`? A device without a group behaves as before
    /// (true); a grouped device only with the same group (a device without a tag is another run or a user's phone).
    static func sameGroup(mine: String?, theirs: String?) -> Bool {
        guard let mine else { return true }
        return theirs == mine
    }

    /// A remote's invitation context: its install ID, plus its tag on a second line when it has a group.
    static func inviteContext(installID: String, tag: String?) -> Data {
        guard let tag else { return Data(installID.utf8) }
        return Data("\(installID)\(contextSeparator)\(contextTagPrefix)\(tag)".utf8)
    }

    /// Reads an invitation context: the install ID (nil if none) and the tag (nil if the remote has no group).
    static func parseInviteContext(_ data: Data?) -> (id: String?, tag: String?) {
        guard let data, let text = String(data: data, encoding: .utf8) else { return (nil, nil) }
        let lines = text.components(separatedBy: contextSeparator)
        let tag = lines.dropFirst().first { $0.hasPrefix(contextTagPrefix) }.map { String($0.dropFirst(contextTagPrefix.count)) }
        return (lines.first.flatMap { $0.isEmpty ? nil : $0 }, tag)
    }
}
