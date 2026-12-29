// File: Tools/MacTests/NWLinkLoopback/stubs.swift
// Description: Mac stand-ins for the app types NWLink.swift uses (LinkTuning, CaptureDiagnostics, LinkAttemptLog),
//              so the real NWLink.swift can be exercised on loopback with a test-only Bonjour type.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-11
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): stand-ins for the app's test-only wait for the preferred camera (LinkTuning.waitForPreferred)
import Foundation
import MultipeerConnectivity
enum LinkTuning {
    static var inviteTimeout = 10.0
    static var networkServiceType = ProcessInfo.processInfo.environment["JUSTSCOPE_LOOPBACK_TYPE"]
        ?? "_js" + UUID().uuidString.prefix(8).lowercased() + "._tcp"
    static let answerWait = 2.0
    static let silentSkip = 30.0
    /// Set by the test (the app reads -diagLinkPreferCamera); the app's last-camera memory is not used here.
    static var preferredCameraForTest: String?
    /// Same rule as the app's LinkTuning.pick, minus the stored last camera.
    static func pick(_ cameras: [(name: String, id: String?)]) -> Int? {
        guard !cameras.isEmpty else { return nil }
        if let wanted = preferredCameraForTest, let i = cameras.firstIndex(where: { $0.name == wanted }) { return i }
        return cameras.count - 1
    }
    /// Same rule as the app's test-only wait (LinkAttempts.swift LinkTuning.waitForPreferred).
    static let preferredWait = 8.0
    static func waitForPreferred(inView: [String], lookingFor seconds: TimeInterval) -> Bool {
        guard let wanted = preferredCameraForTest, !inView.contains(wanted) else { return false }
        return seconds < preferredWait
    }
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
    private let searchStarted = Date()
    var searchAge: TimeInterval { Date().timeIntervalSince(searchStarted) }
    var preferredWaitLogged = false
    func begin(peer: String, detail: String) { number += 1; CaptureDiagnostics.mark("link \(side) attempt \(number): \(detail) \(peer)") }
    func stateChanged(_ s: MCSessionState, peer: String) { CaptureDiagnostics.mark("link \(side) attempt \(number): \(peer) state \(s.rawValue)") }
    func end(_ r: String) { CaptureDiagnostics.mark("link \(side) attempt \(number): ended – \(r)") }
}
