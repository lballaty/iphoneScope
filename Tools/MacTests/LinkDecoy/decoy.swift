// File: Tools/MacTests/LinkDecoy/decoy.swift
// Description: A camera that never answers, for Tools/DeviceTests/link.sh ... decoy (lead NEXT 2026-12-12 01:08). On this
//              Mac it advertises "Decoy Camera" (ID decoy001) on the phones' Multipeer service ("digiscope") and accepts
//              no invitation (never calls the handler, like the silent "iPhone" seen 2026-12-12 00:57), and registers
//              the same name on the Network.framework service (_digiscope-nw._tcp) pointing at an unreachable address
//              (192.0.2.1), so a connection to it never answers either. It runs for the given seconds (default 600)
//              or until stopped, and prints each invitation it ignores. It is not the app and sends nothing.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-12
import Foundation
import MultipeerConnectivity

final class Decoy: NSObject, MCNearbyServiceAdvertiserDelegate {
    let peer = MCPeerID(displayName: "Decoy Camera")
    lazy var advertiser = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: ["id": "decoy001"], serviceType: "digiscope")
    var ignored = 0
    /// Kept so the invitations stay pending (unanswered) instead of being released.
    var pending: [(Bool, MCSession?) -> Void] = []

    func start() {
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        print("decoy: advertising \"Decoy Camera\" on digiscope (Multipeer)")
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        ignored += 1
        pending.append(invitationHandler)
        print("decoy: invitation \(ignored) from \(peerID.displayName) ignored at \(ISO8601DateFormatter().string(from: Date()))")
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        print("decoy: could not advertise: \(error)")
    }
}

let seconds = CommandLine.arguments.count > 1 ? Double(CommandLine.arguments[1]) ?? 600 : 600
let decoy = Decoy()
decoy.start()
let bonjour = Process()
bonjour.executableURL = URL(fileURLWithPath: "/usr/bin/dns-sd")
bonjour.arguments = ["-P", "Decoy Camera", "_digiscope-nw._tcp", "local", "9", "decoy-camera.local", "192.0.2.1", "id=decoy001"]
bonjour.standardOutput = FileHandle.nullDevice
do {
    try bonjour.run()
    print("decoy: registered \"Decoy Camera\" on _digiscope-nw._tcp at an unreachable address")
} catch {
    print("decoy: could not register on _digiscope-nw._tcp: \(error)")
}
func finish(_ why: String) -> Never {
    // The dns-sd registration lives in a child process: end it too, or the decoy would stay advertised.
    bonjour.terminate()
    decoy.advertiser.stopAdvertisingPeer()
    print("decoy: stopped (\(why)), \(decoy.ignored) invitation(s) ignored")
    exit(0)
}
var stopSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler { finish("signal \(sig)") }
    source.resume()
    stopSources.append(source)
}
RunLoop.main.run(until: Date().addingTimeInterval(seconds))
finish("after \(Int(seconds)) s")
