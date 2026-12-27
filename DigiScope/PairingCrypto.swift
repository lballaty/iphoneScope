//
// File: DigiScope/PairingCrypto.swift
// Description: The cryptography of pairing a remote with a camera phone (operator 2026-12-17: "the user should decide
//              which phone to connect to … if a pair of devices is used by two different users they should never talk
//              to each other so there should be some kind of key exchanged between them"). Pure CryptoKit + Foundation,
//              tested on a Mac (Tools/Pairing/PairingCryptoCheck).
//
//              Pairing, once per pair (numeric comparison, as Bluetooth pairing does it):
//                1. remote → camera: its one-time P-256 public key.
//                2. camera → remote: its one-time public key and a commitment to a random number (SHA-256 of it).
//                3. remote → camera: its own random number.
//                4. camera → remote: its random number (the remote checks it against the commitment).
//                5. Both show the same 4-digit code, computed from both public keys and both random numbers. The user
//                   checks the two screens match and taps Pair on both. A device in the middle would have to fix its
//                   number before seeing the other one, so it matches by chance once in 10,000 (4 digits, operator 2026-12-27).
//                6. Each derives the shared pairing key (HKDF-SHA256 over the P-256 shared secret, salted with the
//                   whole exchange) and keeps it in the Keychain under the other device's ID.
//              Every connection after that: each side sends a fresh random number, and each proves it holds the key
//              with an HMAC-SHA256 over both numbers, both IDs and its role. Until both proofs check out, nothing but
//              these messages passes (RemoteLink). A device that is not paired gets "not paired" and nothing else.
//              Nothing here logs: keys, codes and numbers never go to the log.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-18
//

import CryptoKit
import Foundation

enum PairingCrypto {
    static let version = 1
    /// Random numbers (nonces) are 32 bytes.
    static let nonceLength = 32
    private static let keyInfo = Data("justScope pairing key v1".utf8)

    static func nonce() -> Data {
        var bytes = [UInt8](repeating: 0, count: nonceLength)
        var rng = SystemRandomNumberGenerator()
        for i in bytes.indices { bytes[i] = UInt8.random(in: .min ... .max, using: &rng) }
        return Data(bytes)
    }

    /// A new one-time key pair for one pairing attempt.
    static func ephemeralKey() -> P256.KeyAgreement.PrivateKey { P256.KeyAgreement.PrivateKey() }

    /// The camera's commitment to its random number (step 2), checked by the remote when it is revealed (step 4).
    static func commitment(cameraPublicKey: Data, cameraNonce: Data) -> Data {
        var h = SHA256()
        h.update(data: Data("commit".utf8))
        h.update(data: cameraPublicKey)
        h.update(data: cameraNonce)
        return Data(h.finalize())
    }

    static func commitmentMatches(_ commitment: Data, cameraPublicKey: Data, cameraNonce: Data) -> Bool {
        constantTimeEqual(commitment, Self.commitment(cameraPublicKey: cameraPublicKey, cameraNonce: cameraNonce))
    }

    /// The whole exchange, in one fixed order: what the code and the key are both bound to.
    static func transcript(remoteID: String, cameraID: String, remotePublicKey: Data, cameraPublicKey: Data,
                           remoteNonce: Data, cameraNonce: Data) -> Data {
        var d = Data("justScope pairing v\(version)".utf8)
        for part in [Data(remoteID.utf8), Data(cameraID.utf8), remotePublicKey, cameraPublicKey, remoteNonce, cameraNonce] {
            var n = UInt32(part.count).bigEndian
            d.append(Data(bytes: &n, count: 4))
            d.append(part)
        }
        return d
    }

    /// The 4-digit code both screens show (step 5), e.g. "0427". Four digits, not six (operator 2026-12-27: the camera's
    /// Allow prompt and the remote both show "the same 4-digit code"): a device in the middle still has to fix its number
    /// before it sees the other one, so it matches by chance once in 10,000 tries, and each failed try needs a person to
    /// tap Allow on a code that does not match.
    static let codeDigits = 4
    static func code(transcript: Data) -> String {
        let digest = Array(SHA256.hash(data: Data("code".utf8) + transcript))
        let value = (UInt32(digest[0]) << 24 | UInt32(digest[1]) << 16 | UInt32(digest[2]) << 8 | UInt32(digest[3])) % 10_000
        return String(format: "%04u", value)
    }

    /// The shared pairing key (step 6). Nil when the other side's public key is not a valid P-256 key.
    static func pairingKey(own: P256.KeyAgreement.PrivateKey, otherPublicKey: Data, transcript: Data) -> SymmetricKey? {
        guard let other = try? P256.KeyAgreement.PublicKey(x963Representation: otherPublicKey),
              let secret = try? own.sharedSecretFromKeyAgreement(with: other) else { return nil }
        return secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(SHA256.hash(data: transcript)),
                                              sharedInfo: keyInfo, outputByteCount: 32)
    }

    enum Role: String { case camera, remote }

    /// A connection's proof that `role` holds the pairing key, bound to both fresh numbers and both IDs.
    static func proof(key: SymmetricKey, role: Role, remoteID: String, cameraID: String,
                      remoteNonce: Data, cameraNonce: Data) -> Data {
        var m = Data("justScope connect v\(version) \(role.rawValue)".utf8)
        for part in [Data(remoteID.utf8), Data(cameraID.utf8), remoteNonce, cameraNonce] {
            var n = UInt32(part.count).bigEndian
            m.append(Data(bytes: &n, count: 4))
            m.append(part)
        }
        return Data(HMAC<SHA256>.authenticationCode(for: m, using: key))
    }

    static func proofIsValid(_ proof: Data, key: SymmetricKey, role: Role, remoteID: String, cameraID: String,
                             remoteNonce: Data, cameraNonce: Data) -> Bool {
        guard remoteNonce.count == nonceLength, cameraNonce.count == nonceLength else { return false }
        return constantTimeEqual(proof, Self.proof(key: key, role: role, remoteID: remoteID, cameraID: cameraID,
                                                   remoteNonce: remoteNonce, cameraNonce: cameraNonce))
    }

    /// A short, non-secret label for a key, so the log can show that both sides hold the same one.
    static func keyLabel(_ key: SymmetricKey) -> String {
        let digest = key.withUnsafeBytes { SHA256.hash(data: Data("label".utf8) + Data($0)) }
        return digest.prefix(3).map { String(format: "%02x", $0) }.joined()
    }

    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) { diff |= x ^ y }
        return diff == 0
    }
}
