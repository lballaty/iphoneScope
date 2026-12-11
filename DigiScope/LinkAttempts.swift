//
// File: DigiScope/LinkAttempts.swift
// Description: Connection diagnostics for the phone-to-phone link (RemoteLink): one record per
//              connection attempt (start, each state change with elapsed ms, why it ended), the
//              device's network state and its changes, and diagnostics-only launch switches for
//              testing why connecting without a shared Wi-Fi network was slow (field test 2026-12-11:
//              three invitations stuck "connecting" for 10 s each before the fourth worked).
//              Switches (only with -diagCapture YES; not saved):
//                -diagLinkInviteTimeout S          invitation timeout in seconds (default 10)
//                -diagLinkFreshSession YES|NO      a new link session for every attempt
//                -diagLinkEncryption required|optional|none
//                -diagLinkService NAME             simulator only: separate link name, away from real phones
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
//

import Foundation
import MultipeerConnectivity
import Network

/// Link settings, with the diagnostics-only overrides used to test one hypothesis at a time.
enum LinkTuning {
    static let defaultInviteTimeout = 10.0

    /// Bonjour service name; the default must match NSBonjourServices in DigiScope-Info.plist.
    /// -diagLinkService NAME (simulator only: 1–15 lowercase letters, digits, hyphens) keeps
    /// simulator link tests away from real phones (a simulator remote reached the real camera
    /// phone on the home Wi-Fi, 2026-12-11). Ignored on a device, where iOS allows only the
    /// names in Info.plist.
    static var serviceType: String {
        #if targetEnvironment(simulator)
        if CaptureDiagnostics.isEnabled,
           let name = UserDefaults.standard.string(forKey: "diagLinkService"),
           (1...15).contains(name.count),
           name.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }) {
            return name
        }
        #endif
        return "digiscope"
    }

    /// Invitation timeout (seconds). -diagLinkInviteTimeout S, 2...120.
    static var inviteTimeout: Double {
        // Launch arguments arrive as strings; double(forKey:) reads "30" as 30.
        let value = CaptureDiagnostics.isEnabled ? UserDefaults.standard.double(forKey: "diagLinkInviteTimeout") : 0
        guard value > 0 else { return defaultInviteTimeout }
        return min(max(value, 2), 120)
    }

    /// A new link session for every attempt (both sides), instead of reusing one that may hold a
    /// half-open connection from a failed attempt. -diagLinkFreshSession YES|NO.
    static var freshSessionPerAttempt: Bool {
        guard CaptureDiagnostics.isEnabled,
              UserDefaults.standard.object(forKey: "diagLinkFreshSession") != nil
        else { return false }
        return UserDefaults.standard.bool(forKey: "diagLinkFreshSession")
    }

    /// -diagLinkEncryption required|optional|none (default required). Both phones must allow the
    /// same level: "optional" works with either of the others.
    static var encryption: MCEncryptionPreference {
        guard CaptureDiagnostics.isEnabled,
              let value = UserDefaults.standard.string(forKey: "diagLinkEncryption")?.lowercased()
        else { return .required }
        switch value {
        case "none": return .none
        case "optional": return .optional
        default: return .required
        }
    }

    static var summary: String {
        let enc: String = {
            switch encryption {
            case .none: return "none"
            case .optional: return "optional"
            default: return "required"
            }
        }()
        return "invite timeout \(Int(inviteTimeout)) s, fresh session per attempt \(freshSessionPerAttempt ? "yes" : "no"), encryption \(enc)"
    }
}

/// One connection attempt, on either side, from invitation to connected or given up.
/// Main thread only.
final class LinkAttemptLog {
    private(set) var number = 0
    private var started: Date?
    private var peer = ""
    private var reachedConnecting = false
    /// When this device started looking (remote) or advertising (camera), for "connected N ms
    /// after starting"; reset when the link drops so the next reconnect is timed from the drop.
    private var searchStarted = Date()
    private var connectedSince: Date?
    private let side: String

    init(side: String) { self.side = side }

    var isActive: Bool { started != nil }

    private static func ms(since date: Date?) -> Int {
        guard let date else { return 0 }
        return Int(Date().timeIntervalSince(date) * 1000)
    }

    func searchStarting() {
        searchStarted = Date()
        number = 0
        started = nil
        connectedSince = nil
    }

    /// An invitation sent (remote) or accepted (camera).
    func begin(peer: String, detail: String) {
        if started != nil { end("replaced by a new attempt") }
        number += 1
        started = Date()
        self.peer = peer
        reachedConnecting = false
        CaptureDiagnostics.mark("link \(side) attempt \(number): \(detail) \(peer), \(Self.ms(since: searchStarted)) ms after \(side == "remote" ? "starting to look" : "the link was free"), network \(LinkNetwork.shared.summary), \(LinkTuning.summary)")
    }

    func stateChanged(_ state: MCSessionState, peer: String) {
        switch state {
        case .connecting:
            reachedConnecting = true
            CaptureDiagnostics.mark("link \(side) attempt \(number): \(peer) connecting +\(Self.ms(since: started)) ms")
        case .connected:
            CaptureDiagnostics.mark("link \(side) attempt \(number): \(peer) CONNECTED +\(Self.ms(since: started)) ms (\(Self.ms(since: searchStarted)) ms after \(side == "remote" ? "starting to look" : "the link was free"))")
            started = nil
            connectedSince = Date()
        case .notConnected:
            if started != nil {
                end(reachedConnecting
                    ? "stuck connecting, gave up (invite timeout \(Int(LinkTuning.inviteTimeout)) s)"
                    : "never started connecting (declined or the camera phone did not answer)")
            } else if let since = connectedSince {
                CaptureDiagnostics.mark("link \(side): \(peer) DROPPED after \(Int(Date().timeIntervalSince(since))) s connected, network \(LinkNetwork.shared.summary)")
                connectedSince = nil
                searchStarted = Date()
                number = 0
            }
        @unknown default:
            break
        }
    }

    /// The attempt ended without connecting, for a reason this side knows (timer, stop, …).
    func end(_ reason: String) {
        guard started != nil else { return }
        CaptureDiagnostics.mark("link \(side) attempt \(number): ended after \(Self.ms(since: started)) ms – \(reason)")
        started = nil
    }
}

/// The device's own network (Wi-Fi network or none), logged at start and on every change, so a
/// slow connection can be matched to "one phone on Wi-Fi, the other not" or a network change.
final class LinkNetwork {
    static let shared = LinkNetwork()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "DigiScope.linkNetwork")
    private let lock = NSLock()
    private var current = "unknown"
    private var started = false
    /// Main thread: called after each change (not the first report).
    var onChange: ((String) -> Void)?

    var summary: String {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    func start() {
        guard !started else { return }
        started = true
        var first = true
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let interfaces = path.availableInterfaces.map { iface -> String in
                let type: String
                switch iface.type {
                case .wifi: type = "wifi"
                case .cellular: type = "cell"
                case .wiredEthernet: type = "wired"
                case .loopback: type = "loop"
                default: type = "other"
                }
                return "\(iface.name)/\(type)"
            }
            let status = path.status == .satisfied ? "online" : "offline"
            let onWifi = path.usesInterfaceType(.wifi) ? "on a Wi-Fi network" : "no Wi-Fi network"
            let text = "\(status), \(onWifi) [\(interfaces.joined(separator: " "))]"
            self.lock.lock()
            let changed = text != self.current
            self.current = text
            self.lock.unlock()
            guard changed else { return }
            CaptureDiagnostics.mark("network: \(text)")
            let isFirst = first
            first = false
            if !isFirst { DispatchQueue.main.async { self.onChange?(text) } }
        }
        monitor.start(queue: queue)
    }
}
