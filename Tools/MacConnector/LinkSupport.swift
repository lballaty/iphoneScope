// File: Tools/MacConnector/LinkSupport.swift
// Description: The Mac connector's versions of the app types DigiScope/NWLink.swift uses (CaptureDiagnostics,
//              LinkTuning, LinkAttemptLog), so the app's NWLink.swift is compiled unchanged. Logging goes to
//              standard error (standard output carries the MCP protocol); no device, camera or install ID is
//              ever written (NWLink itself logs none since feat/link d9a5c8c; this file adds none).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): stand-ins for the app's test-only wait for the preferred camera (LinkTuning.waitForPreferred)
import Foundation
import MultipeerConnectivity

enum CaptureDiagnostics {
    private static let lock = NSLock()
    /// Every line, kept for the loopback test.
    nonisolated(unsafe) private(set) static var lines: [String] = []
    nonisolated(unsafe) static var echo = true

    static func mark(_ event: String) {
        lock.lock()
        lines.append(event)
        if lines.count > 5000 { lines.removeFirst(1000) }
        lock.unlock()
        guard echo else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        FileHandle.standardError.write(Data("\(stamp) \(event)\n".utf8))
    }

    static func contains(_ text: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return lines.contains { $0.contains(text) }
    }
}

enum LinkTuning {
    static let inviteTimeout = 10.0
    /// The app's Network.framework service type (LinkAttempts.swift: LinkTuning.networkServiceType for the
    /// real service name "digiscope"). The loopback test sets its own, so it never meets the phones.
    nonisolated(unsafe) static var networkServiceType = "_digiscope-nw._tcp"
    static let answerWait = 2.0
    static let silentSkip = 30.0

    /// Which found camera to join: the app's rule (LinkAttempts.swift: LinkTuning.pick) without its stored
    /// last camera: the one found last.
    static func pick(_ cameras: [(name: String, id: String?)]) -> Int? {
        cameras.isEmpty ? nil : cameras.count - 1
    }

    /// The app's test-only wait for a preferred camera (LinkAttempts.swift): the connector names none, so never.
    static let preferredWait = 8.0
    static let preferredCameraForTest: String? = nil
    static func waitForPreferred(inView: [String], lookingFor seconds: TimeInterval) -> Bool { false }
}

final class LinkAttemptLog {
    private(set) var number = 0
    let side: String
    init(side: String) { self.side = side }
    private let searchStarted = Date()
    var searchAge: TimeInterval { Date().timeIntervalSince(searchStarted) }
    var preferredWaitLogged = false
    func begin(peer: String, detail: String) {
        number += 1
        CaptureDiagnostics.mark("link \(side) attempt \(number): \(detail) \(peer)")
    }
    func stateChanged(_ state: MCSessionState, peer: String) {
        CaptureDiagnostics.mark("link \(side) attempt \(number): \(peer) state \(state.rawValue)")
    }
    func end(_ result: String) {
        CaptureDiagnostics.mark("link \(side) attempt \(number): ended – \(result)")
    }
}
