//
// File: Tools/Pairing/PairingHandshakeCheck/main.swift
// Description: Checks the pairing and connection handshake (DigiScope/PairingHandshake.swift) on a Mac with both sides
//              wired together: pairing (both taps needed; same code, same key; Don't pair; busy camera; other
//              version), connecting with the kept keys, a stranger (not paired), a forgotten or different key on
//              either side, a replayed proof, messages out of order, and a device in the middle during pairing (the
//              two codes differ). Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/PairingHandshakeCheck Tools/Pairing/PairingHandshakeCheck/main.swift \
//                     DigiScope/PairingHandshake.swift DigiScope/PairingCrypto.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-18
//

import CryptoKit
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label)\(detail().isEmpty ? "" : ": \(detail())")"); failures += 1 }
}

/// Each side's kept pairings (peer ID → key), as the Keychain would hold them.
final class Keys {
    var byID: [String: SymmetricKey] = [:]
    func key(_ id: String) -> SymmetricKey? { byID[id] }
}

/// What each side did, for the checks.
struct Outcome {
    var codes: [String] = []
    var kept: [(id: String, key: Data)] = []
    var authenticated: String?
    var refused: AuthRefusal?
    var sentCount = 0
}

/// Runs messages between the two sides until neither has anything to send. `tap` answers each side's code.
final class Wire {
    let camera: CameraHandshake, remote: RemoteHandshake
    let cameraKeys: Keys, remoteKeys: Keys
    var cam = Outcome(), rem = Outcome()
    var cameraTaps: Bool?, remoteTaps: Bool?
    /// Every message the remote sent, in order (for the replay check).
    var remoteSent: [AuthMessage] = []
    private var toCamera: [AuthMessage] = [], toRemote: [AuthMessage] = []

    init(camera: CameraHandshake, remote: RemoteHandshake, cameraKeys: Keys, remoteKeys: Keys, cameraTaps: Bool? = true, remoteTaps: Bool? = true) {
        self.camera = camera; self.remote = remote; self.cameraKeys = cameraKeys; self.remoteKeys = remoteKeys
        self.cameraTaps = cameraTaps; self.remoteTaps = remoteTaps
    }

    func apply(_ actions: [AuthAction], camera isCamera: Bool) {
        for a in actions {
            switch a {
            case .send(let m):
                if isCamera { toRemote.append(m); cam.sentCount += 1 } else { toCamera.append(m); remoteSent.append(m); rem.sentCount += 1 }
            case .showCode(let code, _):
                if isCamera { cam.codes.append(code) } else { rem.codes.append(code) }
            case .keepPairing(let id, _, let key):
                if isCamera { cam.kept.append((id, key)); cameraKeys.byID[id] = SymmetricKey(data: key) }
                else { rem.kept.append((id, key)); remoteKeys.byID[id] = SymmetricKey(data: key) }
            case .authenticated(let id, _):
                if isCamera { cam.authenticated = id } else { rem.authenticated = id }
            case .refused(let r, _):
                if isCamera { cam.refused = r } else { rem.refused = r }
            }
        }
    }

    /// Delivers everything; a side that shows a code answers with its tap (nil = never answers).
    func run(_ first: [AuthAction]) {
        apply(first, camera: false)
        var rounds = 0
        while (!toCamera.isEmpty || !toRemote.isEmpty) && rounds < 100 {
            rounds += 1
            if !toCamera.isEmpty {
                let m = toCamera.removeFirst()
                let before = cam.codes.count
                apply(camera.receive(m), camera: true)
                if cam.codes.count > before, let tap = cameraTaps { apply(camera.userAnswered(pair: tap), camera: true) }
            }
            if !toRemote.isEmpty {
                let m = toRemote.removeFirst()
                let before = rem.codes.count
                apply(remote.receive(m), camera: false)
                if rem.codes.count > before, let tap = remoteTaps { apply(remote.userAnswered(pair: tap), camera: false) }
            }
        }
    }
}

let cameraID = "cam12345", remoteID = "rem67890"
func makeCamera(_ keys: Keys, mayPair: Bool = true) -> CameraHandshake {
    CameraHandshake(cameraID: cameraID, cameraName: "iPhone 12", keyFor: keys.key, mayPair: { _ in mayPair })
}
func makeRemote(_ keys: Keys, id: String = remoteID) -> RemoteHandshake {
    RemoteHandshake(remoteID: id, remoteName: "iPad Air", keyFor: keys.key)
}

// 1. Pairing, both users tap Pair.
let camKeys = Keys(), remKeys = Keys()
var w = Wire(camera: makeCamera(camKeys), remote: makeRemote(remKeys), cameraKeys: camKeys, remoteKeys: remKeys)
w.run(w.remote.pair())
check("pairing: both sides show a code", w.cam.codes.count == 1 && w.rem.codes.count == 1)
check("pairing: the two codes are the same", w.cam.codes == w.rem.codes, "\(w.cam.codes) vs \(w.rem.codes)")
check("pairing: both keep a pairing for the other", w.cam.kept.first?.id == remoteID && w.rem.kept.first?.id == cameraID)
check("pairing: both keep the same key", w.cam.kept.first?.key == w.rem.kept.first?.key && w.cam.kept.first?.key.count == 32)
check("pairing: the connection is let through on both sides", w.cam.authenticated == remoteID && w.rem.authenticated == cameraID)

// 2. Connecting later with the kept keys.
w = Wire(camera: makeCamera(camKeys), remote: makeRemote(remKeys), cameraKeys: camKeys, remoteKeys: remKeys)
w.run(w.remote.connect())
check("connect: both let the connection through", w.cam.authenticated == remoteID && w.rem.authenticated == cameraID)
check("connect: nothing refused", w.cam.refused == nil && w.rem.refused == nil)
let goodProof = w.remoteSent.first { $0.kind == .proof }

// 3. Replay: the remote's proof from that connection, sent again on a new one.
let replayCamera = makeCamera(camKeys)
let hello = AuthMessage(.hello, version: PairingCrypto.version, id: remoteID, name: "iPad Air", nonce: w.remoteSent.first!.nonce)
_ = replayCamera.receive(hello)
var replay = replayCamera.receive(goodProof!)
check("replayed proof refused", replay.contains(.refused(.wrongKey, sent: true)) && !replay.contains { if case .authenticated = $0 { return true }; return false })

// 4. A stranger: a remote the camera never paired with, holding a key of its own.
let strangerKeys = Keys(); strangerKeys.byID[cameraID] = SymmetricKey(size: .bits256)
w = Wire(camera: makeCamera(camKeys), remote: makeRemote(strangerKeys, id: "stranger1"), cameraKeys: camKeys, remoteKeys: strangerKeys)
w.run(w.remote.connect())
check("stranger: told not paired", w.rem.refused == .notPaired)
check("stranger: never let through", w.cam.authenticated == nil && w.rem.authenticated == nil)
check("stranger: camera sent only the refusal", w.cam.sentCount == 1)

// 5. Same remote ID but a different key (the camera paired again, or someone copies the ID).
let otherKeys = Keys(); otherKeys.byID[cameraID] = SymmetricKey(size: .bits256)
w = Wire(camera: makeCamera(camKeys), remote: makeRemote(otherKeys), cameraKeys: camKeys, remoteKeys: otherKeys)
w.run(w.remote.connect())
check("different key: refused before the remote proves anything", w.rem.refused == .wrongKey && w.cam.refused == .wrongKey)
check("different key: never let through", w.cam.authenticated == nil && w.rem.authenticated == nil)

// 6. The camera forgot the remote.
w = Wire(camera: makeCamera(Keys()), remote: makeRemote(remKeys), cameraKeys: Keys(), remoteKeys: remKeys)
w.run(w.remote.connect())
check("camera forgot: remote told not paired", w.rem.refused == .notPaired && w.rem.authenticated == nil)

// 7. Pairing declined on the camera, and on the remote.
for (label, camTap, remTap) in [("camera", false, true), ("remote", true, false)] {
    let ck = Keys(), rk = Keys()
    let p = Wire(camera: makeCamera(ck), remote: makeRemote(rk), cameraKeys: ck, remoteKeys: rk, cameraTaps: camTap, remoteTaps: remTap)
    p.run(p.remote.pair())
    check("declined on the \(label): nothing kept", p.cam.kept.isEmpty && p.rem.kept.isEmpty && ck.byID.isEmpty && rk.byID.isEmpty)
    check("declined on the \(label): not let through", p.cam.authenticated == nil && p.rem.authenticated == nil)
    check("declined on the \(label): both know", p.cam.refused == .declined && p.rem.refused == .declined)
}

// 8. Only one tap: the remote taps Pair, the camera's user never answers.
let ck8 = Keys(), rk8 = Keys()
let one = Wire(camera: makeCamera(ck8), remote: makeRemote(rk8), cameraKeys: ck8, remoteKeys: rk8, cameraTaps: nil, remoteTaps: true)
one.run(one.remote.pair())
check("one tap only: nothing kept and not let through", one.cam.kept.isEmpty && one.rem.kept.isEmpty && one.cam.authenticated == nil && one.rem.authenticated == nil)
let late = one.camera.userAnswered(pair: true)
check("the camera's tap then completes it", late.contains { if case .keepPairing = $0 { return true }; return false })

// 9. Busy camera, other version, out of order.
let ck9 = Keys(), rk9 = Keys()
let busy = Wire(camera: makeCamera(ck9, mayPair: false), remote: makeRemote(rk9), cameraKeys: ck9, remoteKeys: rk9)
busy.run(busy.remote.pair())
check("busy camera: pairing refused as busy", busy.rem.refused == .busy && busy.cam.codes.isEmpty)
let old = makeCamera(camKeys).receive(AuthMessage(.hello, version: 99, id: remoteID, nonce: PairingCrypto.nonce()))
check("other version refused", old.contains(.refused(.otherVersion, sent: true)))
let early = makeCamera(camKeys).receive(AuthMessage(.proof, proof: Data(count: 32)))
check("proof before hello refused", early.contains(.refused(.broken, sent: true)))
let short = makeCamera(camKeys).receive(AuthMessage(.hello, version: PairingCrypto.version, id: remoteID, nonce: Data([1, 2])))
check("short number refused", short.contains(.refused(.broken, sent: true)))
check("message survives JSON", AuthMessage.decode(goodProof!.encoded) == goodProof)
check("unreadable message gives nil", AuthMessage.decode(Data("{".utf8)) == nil)

// 10. A device in the middle during pairing: it pairs with each side using its own keys and relays.
let mc = Keys(), mr = Keys()
let realCamera = makeCamera(mc), realRemote = makeRemote(mr)
let fakeCamera = CameraHandshake(cameraID: cameraID, cameraName: "iPhone 12", keyFor: { _ in nil }, mayPair: { _ in true })
let fakeRemote = RemoteHandshake(remoteID: remoteID, remoteName: "iPad Air", keyFor: { _ in nil })
let left = Wire(camera: fakeCamera, remote: realRemote, cameraKeys: Keys(), remoteKeys: mr, cameraTaps: true, remoteTaps: nil)
let right = Wire(camera: realCamera, remote: fakeRemote, cameraKeys: mc, remoteKeys: Keys(), cameraTaps: nil, remoteTaps: true)
left.run(realRemote.pair())
right.run(fakeRemote.pair())
check("device in the middle: the remote's and the camera's codes differ",
      left.rem.codes.count == 1 && right.cam.codes.count == 1 && left.rem.codes != right.cam.codes, "\(left.rem.codes) vs \(right.cam.codes)")

print(failures == 0 ? "PairingHandshakeCheck: all passed" : "PairingHandshakeCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
