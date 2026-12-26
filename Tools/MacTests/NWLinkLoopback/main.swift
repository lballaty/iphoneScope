// File: Tools/MacTests/NWLinkLoopback/main.swift
// Description: Loopback test of NWLink.swift on the Mac: connect, messages both ways, a 3 MB file with SHA-256
//              check, a second remote turned away with the busy message, the same remote replacing its stale link.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-11
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): the remote waits for the test's camera before joining another (LinkTuning.waitForPreferred)
import Foundation
import CryptoKit
var results: [String] = []
func check(_ ok: Bool, _ what: String) { results.append("\(ok ? "PASS" : "FAIL") \(what)"); print("==", ok ? "PASS" : "FAIL", what) }
func wait(_ seconds: Double, until: () -> Bool = { false }) {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end, !until() { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
}
final class Box { var connected: String?; var messages: [Data] = []; var files: [(String, String)] = []; var disconnects = 0 }
func make(_ role: NWLink.Role, _ name: String, _ id: String, _ box: Box) -> NWLink {
    let link = NWLink(role: role, name: name, installID: id, attempts: LinkAttemptLog(side: role == .camera ? "camera" : "remote"))
    link.onConnected = { name, _ in box.connected = name }
    link.onDisconnected = { _ in box.connected = nil; box.disconnects += 1 }
    link.onMessage = { data, _ in DispatchQueue.main.async { box.messages.append(data) } }
    link.onFileReceived = { name, url, error in
        let hash = url.flatMap { try? Data(contentsOf: $0) }.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() } ?? "error \(String(describing: error))"
        DispatchQueue.main.async { box.files.append((name, hash)) }
    }
    link.busyMessage = { busy in Data([1]) + Data("busy:\(busy)".utf8) }
    return link
}
let camBox = Box(), r1Box = Box(), r2Box = Box()
let camera = make(.camera, "Test Camera", "cam00001", camBox)
camera.start()
let start = Date()
var r1 = make(.remote, "Test Remote 1", "rem00001", r1Box)
r1.start()
wait(15) { r1Box.connected != nil && camBox.connected != nil }
check(r1Box.connected == "Test Camera" && camBox.connected == "Test Remote 1", String(format: "remote 1 connected in %.2f s", Date().timeIntervalSince(start)))
r1.send(message: Data([1]) + Data("hello camera".utf8))
camera.send(message: Data([2]) + Data("frame".utf8))
wait(3) { !camBox.messages.isEmpty && !r1Box.messages.isEmpty }
check(camBox.messages.first == Data([1]) + Data("hello camera".utf8), "message remote → camera intact")
check(r1Box.messages.first == Data([2]) + Data("frame".utf8), "message camera → remote intact")
let payload = Data((0..<(3 << 20)).map { UInt8(truncatingIfNeeded: $0 &* 2654435761 >> 7) })
let url = FileManager.default.temporaryDirectory.appendingPathComponent("nwtest-\(UUID().uuidString).bin")
try! payload.write(to: url)
let expected = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
var sent: Error?? = .none
let fileStart = Date()
camera.sendFile(at: url, name: "xfer|ID|photo|photo|0|1|heic") { sent = .some($0) }
wait(20) { !r1Box.files.isEmpty }
check(r1Box.files.first?.0 == "xfer|ID|photo|photo|0|1|heic" && r1Box.files.first?.1 == expected,
      String(format: "3 MB file arrived with matching SHA-256 in %.2f s", Date().timeIntervalSince(fileStart)))
wait(2) { sent != nil }
check(sent != nil && sent! == nil, "sender's completion reported success")
// A second remote is turned away and told who has the camera.
let r2 = make(.remote, "Test Remote 2", "rem00002", r2Box)
r2.start()
wait(10) { r2Box.messages.contains { String(data: $0.dropFirst(), encoding: .utf8)?.hasPrefix("busy:") == true } }
check(r2Box.messages.contains { String(data: $0.dropFirst(), encoding: .utf8) == "busy:Test Remote 1" }, "second remote told the camera is busy with Test Remote 1")
check(camBox.connected == "Test Remote 1", "camera still with remote 1")
r2.stop()
// Remote 1 restarts (same install ID) while the camera still holds its old connection: replaces it.
r1.stop()
let r1Again = make(.remote, "Test Remote 1", "rem00001", r1Box)
r1Box.connected = nil
let again = Date()
r1Again.start()
wait(15) { r1Box.connected != nil }
check(r1Box.connected == "Test Camera", String(format: "remote 1 back in %.2f s", Date().timeIntervalSince(again)))
check(CaptureDiagnostics.lines.contains { $0.contains("replaces its stale connection") } || camBox.disconnects > 0, "camera replaced or dropped the stale connection")
r1Again.stop()
// A camera that never answers (a Bonjour record pointing at an unreachable address), tried first on purpose: the
// remote gives up on it after LinkTuning.answerWait and connects to the real camera (lead NEXT 2026-12-12 01:08).
let decoy = Process()
decoy.executableURL = URL(fileURLWithPath: "/usr/bin/dns-sd")
decoy.arguments = ["-P", "Decoy Camera", LinkTuning.networkServiceType, "local", "9", "decoy-camera.local", "192.0.2.1", "id=decoy001"]
decoy.standardOutput = FileHandle.nullDevice
try? decoy.run()
wait(2)
LinkTuning.preferredCameraForTest = "Decoy Camera"
let r3Box = Box()
let r3 = make(.remote, "Test Remote 3", "rem00003", r3Box)
let decoyStart = Date()
r3.start()
wait(8) { r3Box.connected != nil }
let decoyTime = Date().timeIntervalSince(decoyStart)
check(CaptureDiagnostics.lines.contains { $0.contains("camera Decoy Camera didn't answer in 2 s; trying Test Camera") },
      "remote gave up on the silent decoy after 2 s")
check(r3Box.connected == "Test Camera" && decoyTime < 3.5, String(format: "remote connected to the real camera %.2f s after starting (limit 3.5 s)", decoyTime))
r3.stop(); decoy.terminate()
// The test's camera not in view (yet): the remote waits up to LinkTuning.preferredWait for it before joining another
// (test only; the iPad Air's device tests joined another worker's camera phone, 2026-12-26), and says so once.
LinkTuning.preferredCameraForTest = "Bench Camera"
let r4Box = Box()
let r4 = make(.remote, "Test Remote 4", "rem00004", r4Box)
let benchStart = Date()
r4.start()
wait(3) { r4Box.connected != nil }
check(r4Box.connected == nil, "remote did not join another camera while the test's camera was not in view (3 s)")
check(CaptureDiagnostics.lines.filter { $0.contains("waiting up to 8 s for the test's camera Bench Camera") }.count == 1, "the wait logged once")
wait(10) { r4Box.connected != nil }
let benchTime = Date().timeIntervalSince(benchStart)
check(r4Box.connected == "Test Camera" && benchTime >= 7.5 && benchTime < 11, String(format: "after the wait it joined the camera in view, %.2f s after starting (8 to 11 s)", benchTime))
r4.stop()
LinkTuning.preferredCameraForTest = nil
camera.stop()
try? FileManager.default.removeItem(at: url)
let failed = results.filter { $0.hasPrefix("FAIL") }
print(failed.isEmpty ? "NWLINK LOOPBACK: PASS \(results.count)/\(results.count)" : "NWLINK LOOPBACK: FAIL \(failed.count)/\(results.count)")
exit(failed.isEmpty ? 0 : 1)
