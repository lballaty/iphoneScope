//
// File: DigiScope/Connector/ConnectorSwitch.swift
// Description: The Assistants switch's rules, kept apart from SwiftUI so the Mac checks can run them
//              (Tools/LocalConnector/ConnectorCheck):
//              - ConnectorSwitch.initial: Assistants is OFF until the person turns it on (operator 2026-12-27: "assistant
//                can be off by default but it should be clear to the user that it is available and how to turn it
//                on"). A choice made on the Assistants screen ("connectorEnabled") stands. With no choice made, it
//                stays on only for someone who already used it ("connectorUsed": an assistant's request reached the app,
//                or setup text was copied); everyone else starts off. Each outcome has a reason for the log.
//              - ConnectorListenGate: listens on the app-group socket only while the switch is on, and stops at once
//                when it is turned off. Nothing listens while off, so no program on the Mac can reach justScope.
//              Pure Foundation.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, assistants-off-by-default)
// Created: 2026-12-27
//

import Foundation

enum ConnectorSwitch {
    static let enabledKey = "connectorEnabled"
    /// Set once an assistant's request reached the app or setup text was copied; never cleared.
    static let usedKey = "connectorUsed"

    struct Start: Equatable {
        let on: Bool
        let reason: String
    }

    /// Whether Assistants starts on. `explicit` is the person's own choice on the Assistants screen, if any.
    static func initial(explicit: Bool?, used: Bool) -> Start {
        if let explicit {
            return Start(on: explicit, reason: explicit ? "on (turned on on the Assistants screen)" : "off (turned off on the Assistants screen)")
        }
        if used {
            return Start(on: true, reason: "on (kept: an assistant was set up or used before Assistants became off by default)")
        }
        return Start(on: false, reason: "off by default (never set up; turn on under ⋯ → Assistants…)")
    }

    /// Reads the stored values.
    static func initial(_ d: UserDefaults) -> Start {
        initial(explicit: d.object(forKey: enabledKey) as? Bool, used: d.bool(forKey: usedKey))
    }
}

/// Starts and stops a listener with the switch. `makeHost` builds the socket host for a path; `start`/`stop` are the
/// host's own. Not thread-safe: call from one thread (the app's main actor).
final class ConnectorListenGate<Host> {
    private let makeHost: () -> Host
    private let start: (Host) throws -> Void
    private let stop: (Host) -> Void
    private(set) var host: Host?

    init(makeHost: @escaping () -> Host, start: @escaping (Host) throws -> Void, stop: @escaping (Host) -> Void) {
        self.makeHost = makeHost
        self.start = start
        self.stop = stop
    }

    var isListening: Bool { host != nil }

    /// Listens when `on` and not already listening; stops when off. Throws what the host's start throws.
    func apply(on: Bool) throws {
        if on {
            guard host == nil else { return }
            let h = makeHost()
            try start(h)
            host = h
        } else if let h = host {
            stop(h)
            host = nil
        }
    }
}
