//
// File: Tools/Pairing/PairGroupCheck/main.swift
// Description: Checks the test pair groups (DigiScope/PairGroup.swift) on a Mac: without a token the test key is the
//              fixed one from before; two tokens give two different keys and tags, and the same token the same ones;
//              a grouped device only accepts its own group's tag (not another's, not none), a device without a group
//              accepts anyone; the invitation context round-trips with and without a tag, and an older remote's
//              plain install ID reads as "no group". Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/PairGroupCheck Tools/Pairing/PairGroupCheck/main.swift DigiScope/PairGroup.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairgroups)
// Created: 2026-12-27
//

import CryptoKit
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label)\(detail.isEmpty ? "" : ": \(detail)")"); failures += 1 }
}
func raw(_ k: SymmetricKey) -> Data { k.withUnsafeBytes { Data($0) } }

// The key without a token is exactly the fixed test key used before groups (devices of older test builds still match).
let fixed = SymmetricKey(data: SHA256.hash(data: Data("justScope test pairing, test runs only".utf8)))
check("no token: the fixed test key", raw(PairGroup.testKey(token: nil)) == raw(fixed))
check("empty token: the fixed test key", raw(PairGroup.testKey(token: "")) == raw(fixed))

let a = "run-a-7f3c9e21", b = "run-b-0d44aa17"
check("a token gives another key than the fixed one", raw(PairGroup.testKey(token: a)) != raw(fixed))
check("two tokens give two keys", raw(PairGroup.testKey(token: a)) != raw(PairGroup.testKey(token: b)))
check("the same token gives the same key", raw(PairGroup.testKey(token: a)) == raw(PairGroup.testKey(token: a)))

let tagA = PairGroup.tag(a), tagB = PairGroup.tag(b)
check("tag is 6 hex characters", tagA.count == 6 && tagA.allSatisfy(\.isHexDigit), tagA)
check("two tokens give two tags", tagA != tagB)
check("the same token gives the same tag", tagA == PairGroup.tag(a))
check("the tag does not contain the token", !a.contains(tagA) && !tagA.contains(a))

// Who may connect with whom.
check("same group: yes", PairGroup.sameGroup(mine: tagA, theirs: tagA))
check("other group: no (the parallel run's camera is skipped)", !PairGroup.sameGroup(mine: tagA, theirs: tagB))
check("grouped device, other without a group: no (a user's phone or an ungrouped run)", !PairGroup.sameGroup(mine: tagA, theirs: nil))
check("device without a group: anyone, as before", PairGroup.sameGroup(mine: nil, theirs: tagB) && PairGroup.sameGroup(mine: nil, theirs: nil))

// Invitation context.
let install = "8C1F2A40-1B7E-4D1C-9A55-3E2B7C9D0F11"
let plain = PairGroup.parseInviteContext(PairGroup.inviteContext(installID: install, tag: nil))
check("context without a group: same bytes as before", PairGroup.inviteContext(installID: install, tag: nil) == Data(install.utf8))
check("context without a group reads back", plain.id == install && plain.tag == nil, "\(plain)")
let grouped = PairGroup.parseInviteContext(PairGroup.inviteContext(installID: install, tag: tagA))
check("context with a group reads back", grouped.id == install && grouped.tag == tagA, "\(grouped)")
let older = PairGroup.parseInviteContext(Data(install.utf8))
check("an older remote's context: its ID, no group", older.id == install && older.tag == nil)
let none = PairGroup.parseInviteContext(nil)
check("no context: nothing", none.id == nil && none.tag == nil)

print(failures == 0 ? "PairGroupCheck: all passed" : "PairGroupCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
