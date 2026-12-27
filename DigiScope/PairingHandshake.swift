//
// File: DigiScope/PairingHandshake.swift
// Description: The pairing and connection handshake between a remote and a camera phone, as two state machines (one
//              per side) that take messages and the user's taps and return what to do: send a message, show the code,
//              keep a new pairing, let the connection through, or refuse it. No I/O, no clock, no logging of secrets:
//              RemoteLink moves the messages over either link (Multipeer or Network.framework), keeps pairings in the
//              Keychain (PairingStore) and times out a handshake that stalls. Pure CryptoKit + Foundation, tested on a
//              Mac with both sides wired together, including a device in the middle and a stranger
//              (Tools/Pairing/PairingHandshakeCheck). Cryptography: PairingCrypto.swift.
//
//              Connecting (the remote holds a key for this camera):
//                remote → hello(id, name, nonce)      camera → challenge(id, name, nonce, proof) or notPaired
//                remote → proof(proof)                camera → ok          (both now let everything through)
//              Pairing (the user tapped Pair next to the camera on the remote):
//                remote → pairStart(id, name, pub)    camera → pairCommit(id, name, pub, commit)
//                remote → pairNonce(nonce)            camera → pairReveal(nonce)
//                both show the code; each side's Pair tap sends pairConfirm; when a side has its own tap and the
//                other's pairConfirm it keeps the key and lets the connection through.
//              Either side may send denied(reason) or pairCancel; the connection is then closed by RemoteLink.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-18
//

import CryptoKit
import Foundation

/// One handshake message. Sent as JSON after RemoteLink's `auth` kind byte.
struct AuthMessage: Codable, Equatable {
    enum Kind: String, Codable {
        case hello, challenge, notPaired, proof, ok, denied
        case pairStart, pairCommit, pairNonce, pairReveal, pairConfirm, pairCancel
    }
    var kind: Kind
    var version: Int?
    var id: String?
    var name: String?
    var nonce: Data?
    var proof: Data?
    var publicKey: Data?
    var commitment: Data?
    var reason: AuthRefusal?

    init(_ kind: Kind, version: Int? = nil, id: String? = nil, name: String? = nil, nonce: Data? = nil, proof: Data? = nil,
         publicKey: Data? = nil, commitment: Data? = nil, reason: AuthRefusal? = nil) {
        self.kind = kind; self.version = version; self.id = id; self.name = name; self.nonce = nonce; self.proof = proof
        self.publicKey = publicKey; self.commitment = commitment; self.reason = reason
    }

    var encoded: Data { (try? JSONEncoder().encode(self)) ?? Data() }
    static func decode(_ data: Data) -> AuthMessage? { try? JSONDecoder().decode(AuthMessage.self, from: data) }
}

/// Why a connection or pairing was refused; shown to the user in plain words by the screens.
enum AuthRefusal: String, Codable, Equatable {
    /// The camera holds no pairing for this remote.
    case notPaired
    /// A proof did not check out: one side has an old or different key (paired again with someone else, or forgotten).
    case wrongKey
    /// The other device runs a different handshake version: update justScope on both.
    case otherVersion
    /// The user tapped Don't pair, or closed the code.
    case declined
    /// The camera phone already has a remote, or is pairing with another.
    case busy
    /// A message arrived out of order or unreadable.
    case broken
    /// The other device did not finish in time (no answer, or the code was not answered).
    case noAnswer
}

/// What a side asks RemoteLink to do.
enum AuthAction: Equatable {
    case send(AuthMessage)
    /// Show the 4-digit code and ask the user to compare (the other device's name).
    case showCode(String, peerName: String)
    /// Keep this pairing (Keychain), then the connection is let through.
    case keepPairing(peerID: String, peerName: String, key: Data)
    /// The other device proved it holds the key: let everything through.
    case authenticated(peerID: String, peerName: String)
    /// Refused (sent or received); close the connection and tell the user why.
    case refused(AuthRefusal, sent: Bool)
}

/// The camera phone's side of one connection.
final class CameraHandshake {
    let cameraID: String
    let cameraName: String
    private let keyFor: (String) -> SymmetricKey?
    private let mayPair: (String) -> Bool

    private enum State {
        case waiting
        case challenged(remoteID: String, remoteName: String, remoteNonce: Data, cameraNonce: Data, key: SymmetricKey)
        case committed(remoteID: String, remoteName: String, own: P256.KeyAgreement.PrivateKey, remotePub: Data, cameraNonce: Data)
        case comparing(remoteID: String, remoteName: String, key: SymmetricKey, userConfirmed: Bool, peerConfirmed: Bool)
        case done
    }
    private var state = State.waiting

    /// `keyFor`: the kept pairing key for a remote ID, if any. `mayPair`: whether to offer pairing to this remote now
    /// (false while another remote is connected, or soon after the user declined this one).
    init(cameraID: String, cameraName: String, keyFor: @escaping (String) -> SymmetricKey?, mayPair: @escaping (String) -> Bool) {
        self.cameraID = cameraID; self.cameraName = cameraName; self.keyFor = keyFor; self.mayPair = mayPair
    }

    var isDone: Bool { if case .done = state { return true }; return false }

    private func refuse(_ reason: AuthRefusal) -> [AuthAction] {
        state = .done
        return [.send(AuthMessage(.denied, reason: reason)), .refused(reason, sent: true)]
    }

    func receive(_ m: AuthMessage) -> [AuthAction] {
        // Finished (let through or refused): a message the other side sent before it knew is ignored.
        if isDone { return [] }
        switch (state, m.kind) {
        case (_, .denied):
            state = .done
            return [.refused(m.reason ?? .broken, sent: false)]
        case (_, .pairCancel):
            state = .done
            return [.refused(.declined, sent: false)]
        case (.waiting, .hello):
            guard m.version == PairingCrypto.version else { return refuse(.otherVersion) }
            guard let remoteID = m.id, !remoteID.isEmpty, let nonce = m.nonce, nonce.count == PairingCrypto.nonceLength else { return refuse(.broken) }
            guard let key = keyFor(remoteID) else {
                state = .done
                return [.send(AuthMessage(.notPaired, id: cameraID, name: cameraName)), .refused(.notPaired, sent: true)]
            }
            let cameraNonce = PairingCrypto.nonce()
            state = .challenged(remoteID: remoteID, remoteName: m.name ?? "remote", remoteNonce: nonce, cameraNonce: cameraNonce, key: key)
            let proof = PairingCrypto.proof(key: key, role: .camera, remoteID: remoteID, cameraID: cameraID, remoteNonce: nonce, cameraNonce: cameraNonce)
            return [.send(AuthMessage(.challenge, id: cameraID, name: cameraName, nonce: cameraNonce, proof: proof))]
        case (.challenged(let remoteID, let remoteName, let remoteNonce, let cameraNonce, let key), .proof):
            guard let proof = m.proof, PairingCrypto.proofIsValid(proof, key: key, role: .remote, remoteID: remoteID, cameraID: cameraID,
                                                                    remoteNonce: remoteNonce, cameraNonce: cameraNonce) else { return refuse(.wrongKey) }
            state = .done
            return [.send(AuthMessage(.ok)), .authenticated(peerID: remoteID, peerName: remoteName)]
        case (.waiting, .pairStart):
            guard m.version == PairingCrypto.version else { return refuse(.otherVersion) }
            guard let remoteID = m.id, !remoteID.isEmpty, let remotePub = m.publicKey else { return refuse(.broken) }
            guard mayPair(remoteID) else { return refuse(.busy) }
            let own = PairingCrypto.ephemeralKey()
            let ownPub = own.publicKey.x963Representation
            let cameraNonce = PairingCrypto.nonce()
            state = .committed(remoteID: remoteID, remoteName: m.name ?? "remote", own: own, remotePub: remotePub, cameraNonce: cameraNonce)
            return [.send(AuthMessage(.pairCommit, version: PairingCrypto.version, id: cameraID, name: cameraName, publicKey: ownPub,
                                      commitment: PairingCrypto.commitment(cameraPublicKey: ownPub, cameraNonce: cameraNonce)))]
        case (.committed(let remoteID, let remoteName, let own, let remotePub, let cameraNonce), .pairNonce):
            guard let remoteNonce = m.nonce, remoteNonce.count == PairingCrypto.nonceLength else { return refuse(.broken) }
            let t = PairingCrypto.transcript(remoteID: remoteID, cameraID: cameraID, remotePublicKey: remotePub,
                                             cameraPublicKey: own.publicKey.x963Representation, remoteNonce: remoteNonce, cameraNonce: cameraNonce)
            guard let key = PairingCrypto.pairingKey(own: own, otherPublicKey: remotePub, transcript: t) else { return refuse(.broken) }
            state = .comparing(remoteID: remoteID, remoteName: remoteName, key: key, userConfirmed: false, peerConfirmed: false)
            return [.send(AuthMessage(.pairReveal, nonce: cameraNonce)), .showCode(PairingCrypto.code(transcript: t), peerName: remoteName)]
        case (.comparing(let remoteID, let remoteName, let key, let userConfirmed, _), .pairConfirm):
            state = .comparing(remoteID: remoteID, remoteName: remoteName, key: key, userConfirmed: userConfirmed, peerConfirmed: true)
            return finishIfBothConfirmed()
        default:
            return refuse(.broken)
        }
    }

    /// The user tapped Pair (true) or Don't pair (false) on the code.
    func userAnswered(pair: Bool) -> [AuthAction] {
        guard case .comparing(let remoteID, let remoteName, let key, _, let peerConfirmed) = state else { return [] }
        guard pair else {
            state = .done
            return [.send(AuthMessage(.pairCancel)), .refused(.declined, sent: true)]
        }
        state = .comparing(remoteID: remoteID, remoteName: remoteName, key: key, userConfirmed: true, peerConfirmed: peerConfirmed)
        return [.send(AuthMessage(.pairConfirm))] + finishIfBothConfirmed()
    }

    private func finishIfBothConfirmed() -> [AuthAction] {
        guard case .comparing(let remoteID, let remoteName, let key, true, true) = state else { return [] }
        state = .done
        return [.keepPairing(peerID: remoteID, peerName: remoteName, key: key.withUnsafeBytes { Data($0) }),
                .authenticated(peerID: remoteID, peerName: remoteName)]
    }
}

/// The remote's side of one connection.
final class RemoteHandshake {
    let remoteID: String
    let remoteName: String
    private let keyFor: (String) -> SymmetricKey?

    private enum State {
        case idle
        case helloSent(nonce: Data)
        case proofSent(cameraID: String, cameraName: String)
        case pairStarted(own: P256.KeyAgreement.PrivateKey)
        case nonceSent(own: P256.KeyAgreement.PrivateKey, cameraID: String, cameraName: String, cameraPub: Data, commitment: Data, remoteNonce: Data)
        case comparing(cameraID: String, cameraName: String, key: SymmetricKey, userConfirmed: Bool, peerConfirmed: Bool)
        case done
    }
    private var state = State.idle

    init(remoteID: String, remoteName: String, keyFor: @escaping (String) -> SymmetricKey?) {
        self.remoteID = remoteID; self.remoteName = remoteName; self.keyFor = keyFor
    }

    var isDone: Bool { if case .done = state { return true }; return false }

    /// Opens a connection to a camera this remote is paired with.
    func connect() -> [AuthAction] {
        let nonce = PairingCrypto.nonce()
        state = .helloSent(nonce: nonce)
        return [.send(AuthMessage(.hello, version: PairingCrypto.version, id: remoteID, name: remoteName, nonce: nonce))]
    }

    /// Opens a pairing (the user tapped Pair next to this camera).
    func pair() -> [AuthAction] {
        let own = PairingCrypto.ephemeralKey()
        state = .pairStarted(own: own)
        return [.send(AuthMessage(.pairStart, version: PairingCrypto.version, id: remoteID, name: remoteName, publicKey: own.publicKey.x963Representation))]
    }

    private func refuse(_ reason: AuthRefusal) -> [AuthAction] {
        state = .done
        return [.send(AuthMessage(.denied, reason: reason)), .refused(reason, sent: true)]
    }

    func receive(_ m: AuthMessage) -> [AuthAction] {
        // Finished (let through or refused): a message the other side sent before it knew is ignored.
        if isDone { return [] }
        switch (state, m.kind) {
        case (_, .denied):
            state = .done
            return [.refused(m.reason ?? .broken, sent: false)]
        case (_, .pairCancel):
            state = .done
            return [.refused(.declined, sent: false)]
        case (.helloSent, .notPaired):
            state = .done
            return [.refused(.notPaired, sent: false)]
        case (.helloSent(let remoteNonce), .challenge):
            guard let cameraID = m.id, let cameraNonce = m.nonce, let proof = m.proof else { return refuse(.broken) }
            // The camera must prove it holds this remote's key for that camera, before the remote proves anything.
            guard let key = keyFor(cameraID),
                  PairingCrypto.proofIsValid(proof, key: key, role: .camera, remoteID: remoteID, cameraID: cameraID,
                                             remoteNonce: remoteNonce, cameraNonce: cameraNonce) else { return refuse(.wrongKey) }
            state = .proofSent(cameraID: cameraID, cameraName: m.name ?? "camera phone")
            return [.send(AuthMessage(.proof, proof: PairingCrypto.proof(key: key, role: .remote, remoteID: remoteID, cameraID: cameraID,
                                                                         remoteNonce: remoteNonce, cameraNonce: cameraNonce)))]
        case (.proofSent(let cameraID, let cameraName), .ok):
            state = .done
            return [.authenticated(peerID: cameraID, peerName: cameraName)]
        case (.pairStarted(let own), .pairCommit):
            guard m.version == PairingCrypto.version else { return refuse(.otherVersion) }
            guard let cameraID = m.id, !cameraID.isEmpty, let cameraPub = m.publicKey, let commitment = m.commitment else { return refuse(.broken) }
            let remoteNonce = PairingCrypto.nonce()
            state = .nonceSent(own: own, cameraID: cameraID, cameraName: m.name ?? "camera phone", cameraPub: cameraPub,
                               commitment: commitment, remoteNonce: remoteNonce)
            return [.send(AuthMessage(.pairNonce, nonce: remoteNonce))]
        case (.nonceSent(let own, let cameraID, let cameraName, let cameraPub, let commitment, let remoteNonce), .pairReveal):
            guard let cameraNonce = m.nonce, cameraNonce.count == PairingCrypto.nonceLength,
                  PairingCrypto.commitmentMatches(commitment, cameraPublicKey: cameraPub, cameraNonce: cameraNonce) else { return refuse(.broken) }
            let t = PairingCrypto.transcript(remoteID: remoteID, cameraID: cameraID, remotePublicKey: own.publicKey.x963Representation,
                                             cameraPublicKey: cameraPub, remoteNonce: remoteNonce, cameraNonce: cameraNonce)
            guard let key = PairingCrypto.pairingKey(own: own, otherPublicKey: cameraPub, transcript: t) else { return refuse(.broken) }
            state = .comparing(cameraID: cameraID, cameraName: cameraName, key: key, userConfirmed: false, peerConfirmed: false)
            return [.showCode(PairingCrypto.code(transcript: t), peerName: cameraName)]
        case (.comparing(let cameraID, let cameraName, let key, let userConfirmed, _), .pairConfirm):
            state = .comparing(cameraID: cameraID, cameraName: cameraName, key: key, userConfirmed: userConfirmed, peerConfirmed: true)
            return finishIfBothConfirmed()
        default:
            return refuse(.broken)
        }
    }

    /// The user tapped Pair (true) or Cancel (false) on the code.
    func userAnswered(pair: Bool) -> [AuthAction] {
        guard case .comparing(let cameraID, let cameraName, let key, _, let peerConfirmed) = state else { return [] }
        guard pair else {
            state = .done
            return [.send(AuthMessage(.pairCancel)), .refused(.declined, sent: true)]
        }
        state = .comparing(cameraID: cameraID, cameraName: cameraName, key: key, userConfirmed: true, peerConfirmed: peerConfirmed)
        return [.send(AuthMessage(.pairConfirm))] + finishIfBothConfirmed()
    }

    private func finishIfBothConfirmed() -> [AuthAction] {
        guard case .comparing(let cameraID, let cameraName, let key, true, true) = state else { return [] }
        state = .done
        return [.keepPairing(peerID: cameraID, peerName: cameraName, key: key.withUnsafeBytes { Data($0) }),
                .authenticated(peerID: cameraID, peerName: cameraName)]
    }
}
