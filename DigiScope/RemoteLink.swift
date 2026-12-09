//
// File: DigiScope/RemoteLink.swift
// Description: Phone-to-phone link (MultipeerConnectivity: Bluetooth / peer-to-peer Wi-Fi, no network needed).
//              The camera phone advertises; the remote phone finds it, connects, sends commands
//              and receives the camera's state.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import MultipeerConnectivity
import UIKit
import os

enum RemoteCommand: Codable, Equatable {
    case shutter(delay: Int)
    case setLensPosition(Float)
    case focusAtInfinity
    case focusAndLockCentre
    case unlock
    case toggleExposureLock
    case setExposureBias(Float)
    case setManualExposure(duration: Double?, iso: Float?)
    case autoExposure
    case autoWhiteBalance
    case lockWhiteBalance
    case setWhiteBalance(temperature: Float, tint: Float)
    case setZoom(Double)
    /// Focus + meter at a point given in portrait picture coordinates (0...1, origin top-left).
    case focusAt(x: Double, y: Double)
    /// Remote asks for a full-resolution centre crop (loupe) instead of the whole frame.
    case setPreviewLoupe(Bool)
    /// Remote received a preview frame; camera may send the next one.
    case frameAck
}

enum WhiteBalanceMode: String, Codable, CaseIterable {
    case auto = "Auto"
    case locked = "Lock"
    case manual = "Manual"
}

struct RemoteState: Codable, Equatable {
    var lensPosition: Float
    var isFocusLocked: Bool
    var isManualExposure: Bool
    var isExposureLocked: Bool
    var exposureBias: Float
    var exposureDuration: Double
    var iso: Float
    var minDuration: Double
    var maxDuration: Double
    var minISO: Float
    var maxISO: Float
    var whiteBalance: WhiteBalanceMode
    var temperature: Float
    var tint: Float
    var zoom: Double
    var maxZoom: Double
    var countdown: Int?
    var isCapturing: Bool
    var message: String?
}

private struct Packet: Codable {
    var command: RemoteCommand?
    var state: RemoteState?
}

final class RemoteLink: NSObject, ObservableObject {
    enum Role { case camera, remote }

    /// Bonjour service name; must match NSBonjourServices in DigiScope-Info.plist.
    static let serviceType = "digiscope"

    @Published private(set) var connectedPeer: String?
    @Published var remoteState: RemoteState?
    /// Remote side: latest live picture from the camera phone.
    @Published private(set) var frame: UIImage?

    /// Message kinds on the wire: first byte of every message.
    private enum Kind: UInt8 {
        case packet = 1
        case jpegFrame = 2
    }

    /// Camera side: called on the main thread for each command received.
    var onCommand: ((RemoteCommand) -> Void)?

    private let peerID = MCPeerID(displayName: UIDevice.current.name)
    private let log = Logger(subsystem: "DigiScope", category: "remote")
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var lastSentState: RemoteState?
    private var pendingState: RemoteState?
    private var lastPublish = Date.distantPast
    private var flushScheduled = false

    func start(role: Role) {
        stop()
        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session
        switch role {
        case .camera:
            let advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: Self.serviceType)
            advertiser.delegate = self
            advertiser.startAdvertisingPeer()
            self.advertiser = advertiser
        case .remote:
            let browser = MCNearbyServiceBrowser(peer: peerID, serviceType: Self.serviceType)
            browser.delegate = self
            browser.startBrowsingForPeers()
            self.browser = browser
        }
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        lastSentState = nil
        connectedPeer = nil
        remoteState = nil
        frame = nil
    }

    /// Camera side: send one JPEG preview frame. Safe to call from any thread.
    func sendFrame(_ jpeg: Data) {
        send(kind: .jpegFrame, payload: jpeg)
    }

    func send(_ command: RemoteCommand) {
        send(Packet(command: command, state: nil))
    }

    /// Camera side: push state to the remote if it changed.
    /// Throttled to ~10 per second (auto exposure changes constantly); the latest state is always sent.
    func publish(_ state: RemoteState, force: Bool = false) {
        guard force || state != lastSentState else { return }
        pendingState = state
        let wait = 0.1 - Date().timeIntervalSince(lastPublish)
        if force || wait <= 0 {
            flushPending()
        } else if !flushScheduled {
            flushScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.flushPending() }
        }
    }

    private func flushPending() {
        flushScheduled = false
        guard let state = pendingState else { return }
        pendingState = nil
        lastSentState = state
        lastPublish = Date()
        send(Packet(command: nil, state: state))
    }

    private func send(_ packet: Packet) {
        do {
            send(kind: .packet, payload: try JSONEncoder().encode(packet))
        } catch {
            log.error("Encode failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func send(kind: Kind, payload: Data) {
        guard let session, !session.connectedPeers.isEmpty else { return }
        var data = Data([kind.rawValue])
        data.append(payload)
        do {
            try session.send(data, toPeers: session.connectedPeers, with: .reliable)
        } catch {
            log.error("Send failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

extension RemoteLink: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let name = session.connectedPeers.first?.displayName
        log.info("Peer \(peerID.displayName, privacy: .public) state \(state.rawValue)")
        DispatchQueue.main.async {
            guard session === self.session else { return }
            self.connectedPeer = name
            if name == nil {
                self.remoteState = nil
                self.frame = nil
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let first = data.first, let kind = Kind(rawValue: first) else {
            log.error("Unknown message from \(peerID.displayName, privacy: .public)")
            return
        }
        let payload = data.dropFirst()
        if kind == .jpegFrame {
            // Acknowledge straight away so the camera can send the next frame.
            send(.frameAck)
            let image = UIImage(data: payload)
            DispatchQueue.main.async { self.frame = image }
            return
        }
        guard let packet = try? JSONDecoder().decode(Packet.self, from: payload) else {
            log.error("Undecodable packet from \(peerID.displayName, privacy: .public)")
            return
        }
        DispatchQueue.main.async {
            if let command = packet.command { self.onCommand?(command) }
            if let state = packet.state { self.remoteState = state }
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension RemoteLink: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // One remote at a time.
        let accept = (session?.connectedPeers.isEmpty ?? false)
        invitationHandler(accept, accept ? session : nil)
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        log.error("Advertising failed: \(error.localizedDescription, privacy: .public)")
    }
}

extension RemoteLink: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard let session, session.connectedPeers.isEmpty else { return }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 10)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        log.error("Browsing failed: \(error.localizedDescription, privacy: .public)")
    }
}
