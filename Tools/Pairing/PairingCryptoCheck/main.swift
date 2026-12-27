//
// File: Tools/Pairing/PairingCryptoCheck/main.swift
// Description: Checks the pairing cryptography (DigiScope/PairingCrypto.swift) on a Mac: an honest pairing gives both
//              sides the same code and the same key; a device in the middle (its own keys) gives different codes and
//              keys; a wrong or swapped commitment is caught; connection proofs check out only with the right key,
//              role, IDs and numbers; a replayed proof fails against new numbers. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/PairingCryptoCheck Tools/Pairing/PairingCryptoCheck/main.swift \
//                     DigiScope/PairingCrypto.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-18
//

import CryptoKit
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label)\(detail.isEmpty ? "" : ": \(detail)")"); failures += 1 }
}
func raw(_ k: SymmetricKey) -> Data { k.withUnsafeBytes { Data($0) } }

let remoteID = "remote-install-A", cameraID = "camera-install-B"

// An honest pairing: both sides compute from what they sent and received.
let rKey = PairingCrypto.ephemeralKey(), cKey = PairingCrypto.ephemeralKey()
let rPub = rKey.publicKey.x963Representation, cPub = cKey.publicKey.x963Representation
let rNonce = PairingCrypto.nonce(), cNonce = PairingCrypto.nonce()
let commit = PairingCrypto.commitment(cameraPublicKey: cPub, cameraNonce: cNonce)
check("commitment opens with the revealed number", PairingCrypto.commitmentMatches(commit, cameraPublicKey: cPub, cameraNonce: cNonce))
check("commitment refuses another number", !PairingCrypto.commitmentMatches(commit, cameraPublicKey: cPub, cameraNonce: PairingCrypto.nonce()))
check("commitment refuses another public key", !PairingCrypto.commitmentMatches(commit, cameraPublicKey: rPub, cameraNonce: cNonce))
let t = PairingCrypto.transcript(remoteID: remoteID, cameraID: cameraID, remotePublicKey: rPub, cameraPublicKey: cPub,
                                 remoteNonce: rNonce, cameraNonce: cNonce)
let code = PairingCrypto.code(transcript: t)
check("code is 4 digits", code.count == 4 && code.allSatisfy(\.isNumber), code)
// Fixed test vector (Design/Pairing.md), for the Android build to match: IDs BEEF0002 / CAFE0001, public keys 04 then 64 x 11
// (remote) and 04 then 64 x 22 (camera), nonces 32 x 33 (remote) and 32 x 44 (camera).
let vector = PairingCrypto.transcript(remoteID: "BEEF0002", cameraID: "CAFE0001",
                                      remotePublicKey: Data([4] + [UInt8](repeating: 0x11, count: 64)),
                                      cameraPublicKey: Data([4] + [UInt8](repeating: 0x22, count: 64)),
                                      remoteNonce: Data(repeating: 0x33, count: 32), cameraNonce: Data(repeating: 0x44, count: 32))
check("test vector code is 5817", PairingCrypto.code(transcript: vector) == "5817", PairingCrypto.code(transcript: vector))
let remoteSide = PairingCrypto.pairingKey(own: rKey, otherPublicKey: cPub, transcript: t)
let cameraSide = PairingCrypto.pairingKey(own: cKey, otherPublicKey: rPub, transcript: t)
check("both sides derive a key", remoteSide != nil && cameraSide != nil)
if let r = remoteSide, let c = cameraSide {
    check("both sides derive the same key", raw(r) == raw(c))
    check("key is 32 bytes", raw(r).count == 32)
    check("key label matches on both sides", PairingCrypto.keyLabel(r) == PairingCrypto.keyLabel(c))
}
check("unreadable public key gives no key", PairingCrypto.pairingKey(own: rKey, otherPublicKey: Data([4, 1, 2, 3]), transcript: t) == nil)

// A device in the middle with its own keys: each honest side sees a different code and gets a different key.
let mKey = PairingCrypto.ephemeralKey(), mPub = mKey.publicKey.x963Representation
let tRemote = PairingCrypto.transcript(remoteID: remoteID, cameraID: cameraID, remotePublicKey: rPub, cameraPublicKey: mPub,
                                       remoteNonce: rNonce, cameraNonce: cNonce)
let tCamera = PairingCrypto.transcript(remoteID: remoteID, cameraID: cameraID, remotePublicKey: mPub, cameraPublicKey: cPub,
                                       remoteNonce: rNonce, cameraNonce: cNonce)
check("device in the middle: the two codes differ", PairingCrypto.code(transcript: tRemote) != PairingCrypto.code(transcript: tCamera))
if let a = PairingCrypto.pairingKey(own: rKey, otherPublicKey: mPub, transcript: tRemote),
   let b = PairingCrypto.pairingKey(own: cKey, otherPublicKey: mPub, transcript: tCamera) {
    check("device in the middle: the two keys differ", raw(a) != raw(b))
}
// Codes spread: 2,000 exchanges, few repeats (a fixed or narrow code would repeat a lot).
var seen = Set<String>()
for _ in 0..<2000 {
    seen.insert(PairingCrypto.code(transcript: PairingCrypto.transcript(remoteID: remoteID, cameraID: cameraID, remotePublicKey: rPub,
                                                                       cameraPublicKey: cPub, remoteNonce: PairingCrypto.nonce(), cameraNonce: cNonce)))
}
check("codes spread over 10,000 values (about 1,810 different expected in 2,000)", seen.count >= 1700, "\(seen.count) different codes in 2000")

// Connection proofs.
if let key = cameraSide, let other = PairingCrypto.pairingKey(own: mKey, otherPublicKey: rPub, transcript: t) {
    let n1 = PairingCrypto.nonce(), n2 = PairingCrypto.nonce()
    let camProof = PairingCrypto.proof(key: key, role: .camera, remoteID: remoteID, cameraID: cameraID, remoteNonce: n1, cameraNonce: n2)
    func valid(_ p: Data, key k: SymmetricKey = key, role: PairingCrypto.Role = .camera, remote: String = remoteID, camera: String = cameraID,
               r: Data = n1, c: Data = n2) -> Bool {
        PairingCrypto.proofIsValid(p, key: k, role: role, remoteID: remote, cameraID: camera, remoteNonce: r, cameraNonce: c)
    }
    check("proof checks out with the right key", valid(camProof))
    check("proof fails with another key", !valid(camProof, key: other))
    check("camera's proof does not pass as the remote's", !valid(camProof, role: .remote))
    check("proof fails for another remote", !valid(camProof, remote: "remote-install-C"))
    check("proof fails for another camera", !valid(camProof, camera: "camera-install-D"))
    check("replayed proof fails against a new number", !valid(camProof, r: PairingCrypto.nonce()))
    check("short number refused", !valid(camProof, r: Data([1, 2, 3])))
    check("truncated proof refused", !valid(camProof.prefix(16)))
}

print(failures == 0 ? "PairingCryptoCheck: all passed" : "PairingCryptoCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
