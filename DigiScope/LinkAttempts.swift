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
//                -diagLinkGiveUpAfter S            remote abandons an unconnected attempt after S s (2–9)
//                -diagLinkService NAME            separate link name, away from real phones (simulator: any;
//                                                 devices and the Mac: one listed in NSBonjourServices, "digiscope-t")
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): the peer name is cut
//               to 63 UTF-8 bytes at a whole character (PeerName.swift), not 60 characters, and a cut is logged
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               the Mac's name from its model; -diagLinkService on devices and the Mac for a listed test link name
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): test only: a remote with -diagLinkPreferCamera waits up to 8 s for that camera
//               before trying another (the iPad Air's tests joined another worker's iPhone 13, 2026-12-26)
//

import Foundation
import MultipeerConnectivity
import Network
import UIKit

/// Link settings, with the diagnostics-only overrides used to test one hypothesis at a time.
enum LinkTuning {
    static let defaultInviteTimeout = 10.0

    /// Bonjour service name; the device default must match NSBonjourServices in DigiScope-Info.plist.
    /// A Simulator build never uses the real name by default: a simulator remote reached the real
    /// camera phone (2026-12-11 14:07), and a simulator camera took over the operator's real iPad
    /// remote during a device test (18:15). Simulators use "digiscope-sim", so they only see each
    /// other. -diagLinkService NAME (Simulator only, with -diagCapture YES; 1–15 lowercase letters,
    /// digits, hyphens) picks another; only "-diagLinkService digiscope" joins the real devices.
    /// Self-check (operator rule 2026-12-11 23:22): simulators joined the real devices three times on
    /// 2026-12-11. On a device, a connected peer named "Simulator …" means a simulator is on the real link
    /// again; in a simulator, a connected peer without that name means the reverse. Error-level line; the
    /// device tests' log checks fail on it.
    static func checkPeer(_ name: String) {
        let peerIsSimulator = name.hasPrefix("Simulator ")
        #if targetEnvironment(simulator)
        let deliberate = serviceType != "digiscope-sim"
        if !peerIsSimulator {
            CaptureDiagnostics.mark("link self-check \(deliberate ? "WARNING" : "FAILED"): this simulator connected to a real device \"\(name)\" on link name \"\(serviceType)\"\(deliberate ? " (chosen with -diagLinkService)" : "")")
        }
        #else
        if peerIsSimulator {
            CaptureDiagnostics.mark("link self-check FAILED: a simulator (\"\(name)\") connected to this device on link name \"\(serviceType)\"")
        }
        #endif
    }

    static var serviceType: String {
        #if targetEnvironment(simulator)
        if CaptureDiagnostics.isEnabled,
           let name = UserDefaults.standard.string(forKey: "diagLinkService"),
           (1...15).contains(name.count),
           name.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }) {
            return name
        }
        return "digiscope-sim"
        #else
        return deviceServiceType
        #endif
    }

    /// Devices and the Mac: "digiscope", or for a test (-diagCapture YES -diagLinkService NAME) another link name listed in
    /// NSBonjourServices (DigiScope-Info.plist: "digiscope-t"), so a test pair (the Mac remote and its test camera)
    /// never meets the other phones in use. An unlisted name is refused and logged (MacRemoteRules.swift: the
    /// system would refuse to look or advertise with error -72008). Chosen once per launch.
    static let deviceServiceType: String = {
        let wish = CaptureDiagnostics.isEnabled ? UserDefaults.standard.string(forKey: "diagLinkService") : nil
        let listed = Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String] ?? []
        let choice = LinkNameRule.choose(wish: wish, listed: listed)
        if let refused = choice.refused {
            CaptureDiagnostics.mark("link: \(refused); using \"\(choice.name)\"", level: .warning)
        } else if choice.name != LinkNameRule.defaultName {
            CaptureDiagnostics.mark("link: test link name \"\(choice.name)\" (-diagLinkService): only devices launched with the same name meet this one")
        }
        return choice.name
    }()

    /// How this device appears on the other one: iOS gives apps only "iPhone" or "iPad" as the
    /// device name, so the model is added ("iPhone 12"), and "Simulator" for a simulator, so a remote
    /// can see which camera it is connected to (operator's iPad joined a simulator, 2026-12-11).
    /// The camera phone's ID, advertised with it so a remote can find the one it last used: from iOS's
    /// per-app device identifier, so a camera phone stores no setting for it (a stored one broke the found-state
    /// diff, 2026-12-12 01:05). "camera" if iOS has none.
    static let cameraID: String = String((UIDevice.current.identifierForVendor?.uuidString ?? "camera").prefix(8))

    /// Remote: how long a camera may take to answer an invitation before the remote tries another camera in
    /// view (lead NEXT 2026-12-12 01:08: a camera that never answered cost ~10.6 s on every launch, 00:57–01:01),
    /// and how long such a camera is then skipped.
    static let answerWait = 2.0
    static let silentSkip = 30.0

    /// Test only (-diagLinkPreferCamera NAME): try this camera first, ahead of the last one used (the decoy test).
    static var preferredCameraForTest: String? {
        CaptureDiagnostics.isEnabled ? UserDefaults.standard.string(forKey: "diagLinkPreferCamera") : nil
    }

    /// Test only: how long a remote with -diagLinkPreferCamera waits for that camera to come into view before trying
    /// another one. Without the wait the preference only counted when both were already in view, and the first camera
    /// found won: the iPad Air's device tests joined another worker's iPhone 13 in camera mode (2026-12-26) and the hold
    /// test's photo was taken on it.
    static let preferredWait = 8.0

    /// Test only: hold back the invitation while the test's camera is not in view (yet), up to `preferredWait` after
    /// the remote started looking. `inView`: the names of the cameras in view.
    static func waitForPreferred(inView: [String], lookingFor seconds: TimeInterval) -> Bool {
        guard let wanted = preferredCameraForTest, !inView.contains(wanted) else { return false }
        return seconds < preferredWait
    }

    /// Remote: which of the cameras in view to try (index into `cameras`, most recently found last): the test's
    /// choice, then the camera last connected to (by ID, else by name), else the most recently found.
    static func pick(_ cameras: [(name: String, id: String?)]) -> Int? {
        guard !cameras.isEmpty else { return nil }
        if let wanted = preferredCameraForTest, let i = cameras.firstIndex(where: { $0.name == wanted }) { return i }
        if let last = LastCamera.load(), let i = cameras.lastIndex(where: { last.matches(name: $0.name, id: $0.id) }) { return i }
        return cameras.count - 1
    }

    /// The name on both links, made once per launch and safe for MCPeerID and Bonjour (PeerName.swift: at most
    /// 63 bytes of UTF-8, whole characters). A shortened name is logged with the original, once.
    static let peerName: String = {
        let raw = rawPeerName
        let safe = PeerName.safe(raw)
        if safe.shortened {
            CaptureDiagnostics.mark(PeerName.logText(original: raw, used: safe.name), level: .warning)
        }
        return safe.name
    }()

    /// The name before it is made safe: the model ("iPhone 12"), or "Simulator <simulator name>".
    private static var rawPeerName: String {
        #if targetEnvironment(simulator)
        let model = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
        return "Simulator \(model)"
        #elseif targetEnvironment(macCatalyst)
        // A Mac: its model from hw.model ("MacBook Pro 16-inch"); uname's machine is only "arm64" there (as-is check
        // 2026-12-25: the Mac was "iPad (arm64)" on the link).
        return MacModelName.name(for: MacModelName.identifier())
        #else
        var info = utsname()
        uname(&info)
        let id = withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        let known = ["iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12", "iPhone13,3": "iPhone 12 Pro",
                     "iPhone13,4": "iPhone 12 Pro Max", "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13",
                     "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max",
                     "iPad14,5": "iPad Pro 12.9", "iPad14,6": "iPad Pro 12.9"]
        return known[id] ?? "\(UIDevice.current.name) (\(id))"
        #endif
    }

    /// Invitation timeout (seconds). -diagLinkInviteTimeout S, 2...120.
    static var inviteTimeout: Double {
        // Launch arguments arrive as strings; double(forKey:) reads "30" as 30.
        let value = CaptureDiagnostics.isEnabled ? UserDefaults.standard.double(forKey: "diagLinkInviteTimeout") : 0
        guard value > 0 else { return defaultInviteTimeout }
        return min(max(value, 2), 120)
    }

    /// Remote: abandon an attempt not connected after this many seconds and try again at once.
    /// -diagLinkGiveUpAfter S (2...9); nil (off) by default.
    static var giveUpAfter: Double? {
        let value = CaptureDiagnostics.isEnabled ? UserDefaults.standard.double(forKey: "diagLinkGiveUpAfter") : 0
        guard value > 0 else { return nil }
        return min(max(value, 2), 9)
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

    /// Which link carries the connection: Apple's MultipeerConnectivity (default) or the Network.framework
    /// prototype with peer-to-peer Wi-Fi (NWLink.swift). -diagLinkTransport mc|nw; both phones must match.
    enum Transport: String { case multipeer = "mc", network = "nw" }
    static var transport: Transport {
        guard CaptureDiagnostics.isEnabled,
              let value = UserDefaults.standard.string(forKey: "diagLinkTransport")?.lowercased(),
              let t = Transport(rawValue: value) else { return .multipeer }
        return t
    }

    /// Bonjour type for the Network.framework link ("_digiscope-nw._tcp" on devices: listed in
    /// NSBonjourServices; a simulator build gets its own so it never meets the real devices).
    static var networkServiceType: String {
        serviceType == "digiscope" ? "_digiscope-nw._tcp" : "_\(String(serviceType.prefix(12)))-nw._tcp"
    }

    static var summary: String {
        if transport == .network {
            return "transport Network.framework peer-to-peer (\(networkServiceType)), connect timeout \(Int(inviteTimeout)) s, encryption none (prototype)"
        }
        let enc: String = {
            switch encryption {
            case .none: return "none"
            case .optional: return "optional"
            default: return "required"
            }
        }()
        return "transport MultipeerConnectivity, invite timeout \(Int(inviteTimeout)) s, fresh session per attempt \(freshSessionPerAttempt ? "yes" : "no"), encryption \(enc), give up after \(giveUpAfter.map { "\($0) s" } ?? "off")"
    }
}

/// Remote: the camera phone it last connected to, tried first next time (UserDefaults "linkLastCamera",
/// "name<TAB>id"). Logged when it changes; the device tests put the key back as found (UITestSupport).
struct LastCamera: Equatable {
    static let key = "linkLastCamera"
    var name: String
    var id: String?

    static func load() -> LastCamera? {
        guard let text = UserDefaults.standard.string(forKey: key) else { return nil }
        let parts = text.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard let name = parts.first, !name.isEmpty else { return nil }
        return LastCamera(name: name, id: parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil)
    }

    /// By ID when both sides have one (several phones can share a name), by name otherwise.
    func matches(name: String, id: String?) -> Bool {
        if let id, let mine = self.id { return id == mine }
        return name == self.name
    }

    /// Main: stores it (only when it changed) and logs it.
    func remember() {
        guard LastCamera.load() != self else { return }
        UserDefaults.standard.set("\(name)\t\(id ?? "")", forKey: Self.key)
        // Model name only: no device or install identifier in the log (operator rule; lead CHECK 2026-12-12 01:14).
        CaptureDiagnostics.mark("link: the last camera (\(name)) is tried first next time")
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
    /// Seconds since this device started looking (remote) or the link was free (camera).
    var searchAge: TimeInterval { Date().timeIntervalSince(searchStarted) }
    /// The preferred camera's wait was logged for this search (LinkTuning.waitForPreferred).
    var preferredWaitLogged = false
    private var connectedSince: Date?
    private let side: String
    /// Time spent since starting to look on attempts the other phone never answered (self-check).
    private var lostToSilent: TimeInterval = 0
    static let lostLimit: TimeInterval = 5

    init(side: String) { self.side = side }

    var isActive: Bool { started != nil }
    /// The attempt in progress has been answered (the camera accepted).
    var answered: Bool { reachedConnecting }

    private static func ms(since date: Date?) -> Int {
        guard let date else { return 0 }
        return Int(Date().timeIntervalSince(date) * 1000)
    }

    func searchStarting() {
        searchStarted = Date()
        preferredWaitLogged = false
        number = 0
        started = nil
        connectedSince = nil
        lostToSilent = 0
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

    /// Peer currently connected (tag), for telling a real drop from a leftover connection ending.
    private var connectedPeer: String?

    /// "iPad·4821": the name plus a number that differs for each app launch on that device. Names
    /// are only "iPhone"/"iPad", and a relaunched remote is a new peer: a killed remote's leftover
    /// half-open connection ending was logged as the new remote dropping (2026-12-11, 15:11:04).
    static func tag(_ peer: MCPeerID) -> String {
        "\(peer.displayName)·\(UInt(bitPattern: peer.hash) % 10000)"
    }

    func stateChanged(_ state: MCSessionState, peer: String) {
        switch state {
        case .connecting:
            if peer == self.peer { reachedConnecting = true }
            CaptureDiagnostics.mark("link \(side) attempt \(number): \(peer) connecting +\(Self.ms(since: started)) ms")
        case .connected:
            CaptureDiagnostics.mark("link \(side) attempt \(number): \(peer) CONNECTED +\(Self.ms(since: started)) ms (\(Self.ms(since: searchStarted)) ms after \(side == "remote" ? "starting to look" : "the link was free"))")
            if lostToSilent > 0 {
                // Self-check (lead NEXT 2026-12-12 01:08): time lost on cameras that never answered.
                CaptureDiagnostics.mark(String(format: "link self-check%@: %.1f s lost on cameras that never answered (limit %.0f s)",
                                               lostToSilent > Self.lostLimit ? " FAILED" : "", lostToSilent, Self.lostLimit))
                lostToSilent = 0
            }
            started = nil
            connectedSince = Date()
            connectedPeer = peer
        case .notConnected:
            if started != nil, peer == self.peer {
                // Measured 2026-12-11: the iOS link framework gives up after ~10 s whatever the
                // invitation timeout; a connection that works takes 2.4–4.1 s.
                end(reachedConnecting
                    ? "stuck connecting, the link framework gave up"
                    : "never started connecting (declined or the camera phone did not answer)")
            } else if peer == connectedPeer, let since = connectedSince {
                CaptureDiagnostics.mark("link \(side): \(peer) DROPPED after \(Int(Date().timeIntervalSince(since))) s connected, network \(LinkNetwork.shared.summary)")
                connectedSince = nil
                connectedPeer = nil
                searchStarted = Date()
                number = 0
                lostToSilent = 0
            } else {
                CaptureDiagnostics.mark("link \(side): leftover connection from \(peer) ended (not the current \(connectedPeer ?? self.peer))")
            }
        @unknown default:
            break
        }
    }

    /// The attempt ended without connecting, for a reason this side knows (timer, stop, …).
    func end(_ reason: String) {
        guard let began = started else { return }
        CaptureDiagnostics.mark("link \(side) attempt \(number): ended after \(Self.ms(since: started)) ms – \(reason)")
        if !reachedConnecting { lostToSilent += Date().timeIntervalSince(began) }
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
        lock.lock(); let path = current; lock.unlock()
        return "\(path); radios \(Self.radioInterfaces())"
    }

    /// The direct-link radio interfaces as the system has them right now: awdl0 (peer-to-peer
    /// Wi-Fi, used without a shared network), llw0 (its low-latency companion) and en0 (Wi-Fi),
    /// each "up" / "running" / "down". The network monitor does not list awdl0, so whether the
    /// direct radio was up during a stuck attempt could not be seen (troubleshoot, 2026-12-11).
    static func radioInterfaces() -> String {
        var flags: [String: UInt32] = [:]
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return "unreadable" }
        defer { freeifaddrs(head) }
        var node: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = node {
            let name = String(cString: entry.pointee.ifa_name)
            if ["awdl0", "llw0", "en0"].contains(name) { flags[name, default: 0] |= entry.pointee.ifa_flags }
            node = entry.pointee.ifa_next
        }
        return ["awdl0", "llw0", "en0"].map { name -> String in
            guard let f = flags[name] else { return "\(name) absent" }
            let up = f & UInt32(IFF_UP) != 0, running = f & UInt32(IFF_RUNNING) != 0
            return "\(name) \(running ? "running" : up ? "up" : "down")"
        }.joined(separator: ", ")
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
