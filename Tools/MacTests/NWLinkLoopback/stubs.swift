// File: Tools/MacTests/NWLinkLoopback/stubs.swift
// Description: Mac stand-ins for the app types NWLink.swift uses (LinkTuning, CaptureDiagnostics, LinkAttemptLog),
//              so the real NWLink.swift can be exercised on loopback with a test-only Bonjour type.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-11
import Foundation
import MultipeerConnectivity
enum LinkTuning {
    static var inviteTimeout = 10.0
    static var networkServiceType = "_dscope-test._tcp"
}
enum CaptureDiagnostics {
    static let lock = NSLock()
    static var lines: [String] = []
    static func mark(_ s: String) {
        lock.lock(); lines.append(s); lock.unlock()
        print(String(format: "%.3f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000)), s)
    }
}
final class LinkAttemptLog {
    private(set) var number = 0
    let side: String
    init(side: String) { self.side = side }
    func begin(peer: String, detail: String) { number += 1; CaptureDiagnostics.mark("link \(side) attempt \(number): \(detail) \(peer)") }
    func stateChanged(_ s: MCSessionState, peer: String) { CaptureDiagnostics.mark("link \(side) attempt \(number): \(peer) state \(s.rawValue)") }
    func end(_ r: String) { CaptureDiagnostics.mark("link \(side) attempt \(number): ended – \(r)") }
}
