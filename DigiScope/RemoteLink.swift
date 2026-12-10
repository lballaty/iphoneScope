//
// File: DigiScope/RemoteLink.swift
// Description: Phone-to-phone link (MultipeerConnectivity: Bluetooth / peer-to-peer Wi-Fi, no network needed).
//              The camera phone advertises; the remote phone finds it, connects, sends commands
//              and receives the camera's state.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-10 by Claude Opus 5.5 (iphonescope lead-7fdc9f): picture settings, capture mode, shake level, video and motion-trigger state
//

import MultipeerConnectivity
import UIKit
import os

enum RemoteCommand: Codable, Equatable {
    case shutter(delay: Int)
    /// Video: start (after the delay) or stop, as the sender's button showed. Unlike a toggle, a
    /// repeated or late press can't flip recording back (seen 2026-12-10: on/off/on from the remote).
    case record(start: Bool, delay: Int)
    /// Repeat (interval shooting): start a run (timer before the first shot) or stop it, as the
    /// sender's button showed; idempotent like .record.
    case repeatRun(start: Bool, delay: Int)
    /// Repeat settings (interval, limits, battery stop, timelapse).
    case setRepeat(RepeatSettings)
    /// Close a dismissible on-screen warning (by its kind id), on both phones.
    case dismissWarning(String)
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
    case setRaw(Bool)
    case setCaptureMode(CaptureMode)
    /// Video mode: iOS video stabilization on or off.
    case setStabilizeVideo(Bool)
    /// Scene-motion trigger sensitivity (Off disarms), and arm/disarm.
    case setMotionTrigger(MotionSensitivity)
    case setArmed(Bool)
    /// Picture adjustments (haze, detail, contrast, shadows, highlights) for saved photos.
    case setPicture(PictureSettings)
    /// Both phones' live pictures: true = with picture adjustments, false = original.
    case setPreviewEnhanced(Bool)
    /// Night mode (red screen) on both phones.
    case setNightMode(Bool)
    /// Camera phone's screen off (black, lowest brightness) to save battery; the camera keeps working.
    case setScreenDark(Bool)
}

/// Shoot tab mode: one photo, burst keeping the sharpest, a stack combined into one photo, or video.
enum CaptureMode: String, Codable, CaseIterable {
    case single = "Single"
    case burst = "Burst"
    case stack = "Stack"
    case video = "Video"
}

extension RemoteCommand {
    /// Commands sent continuously while a slider is dragged; only the latest of each kind matters.
    var sliderKey: String? {
        switch self {
        case .setLensPosition: return "lens"
        case .setZoom: return "zoom"
        case .setExposureBias: return "bias"
        case .setManualExposure: return "manualExposure"
        case .setWhiteBalance: return "whiteBalance"
        case .setPicture: return "picture"
        default: return nil
        }
    }
}

/// The armed motion trigger: watching the scene, or paused because the phone or the whole
/// picture moved (it starts afresh once things are still).
enum TriggerStatus: String, Codable {
    case watching
    case pausedPhoneMoving
    case pausedPictureMoved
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
    var rawSupported: Bool
    var rawEnabled: Bool
    var captureMode: CaptureMode
    var stabilizeVideo: Bool
    var isRecording: Bool
    var recordingSeconds: Int
    var motionTrigger: MotionSensitivity
    var isArmed: Bool
    /// What the armed motion trigger is doing (shown as ARMED / PAUSED).
    var triggerStatus: TriggerStatus
    var repeatSettings: RepeatSettings
    var isRepeating: Bool
    var repeatShots: Int
    var repeatNextIn: Int?
    var repeatElapsed: Int
    var batteryPercent: Int?
    var picture: PictureSettings
    var countdown: Int?
    var isWaitingForSteady: Bool
    /// Shake meter on the camera phone.
    var shake: ShakeLevel
    /// Frame number while a burst or stack is being taken.
    var burstProgress: Int?
    var isCapturing: Bool
    var message: String?
    /// On-screen warnings from the camera phone (too hot, battery, storage, save failed, …).
    var warnings: [DeviceWarning]
    /// Enhanced (true) or Original, one choice for both phones' live pictures (operator rule
    /// 2026-12-10: the remote must see what the camera phone sees). Held by the camera phone.
    var viewEnhanced: Bool
    /// The camera phone is hot, so both live pictures show the Original for now.
    var viewEnhancementPaused: Bool
    /// Night mode (red screen), one setting for both phones (operator, 2026-12-10).
    var nightMode: Bool
    /// The camera phone's screen is off (black) to save battery; set from either phone.
    var screenDark: Bool

    var isBusy: Bool { countdown != nil || isWaitingForSteady || isCapturing }

    /// What the shutter button sends: in video mode an explicit start or stop matching what the
    /// button shows now, otherwise a photo shutter.
    func shutterCommand(delay: Int) -> RemoteCommand {
        if isRecording { return .record(start: false, delay: 0) }
        if isRepeating { return .repeatRun(start: false, delay: 0) }
        if captureMode == .video { return .record(start: true, delay: delay) }
        if repeatSettings.enabled { return .repeatRun(start: true, delay: delay) }
        return .shutter(delay: delay)
    }

    /// "Repeat 3 of 30 · next 0:07 · 82%" (count-limited) or "Repeat 3 · 1:20 of 10:00 · …".
    var repeatStatusText: String? {
        guard isRepeating else { return nil }
        let s = repeatSettings
        var parts: [String] = []
        if s.limitCount {
            parts.append("Repeat \(repeatShots) of \(s.count)")
        } else {
            parts.append("Repeat \(repeatShots)")
        }
        if s.limitTime {
            parts.append("\(RepeatSettings.clock(repeatElapsed)) of \(RepeatSettings.clock(s.minutes * 60))")
        }
        if let next = repeatNextIn { parts.append("next \(RepeatSettings.clock(next))") }
        if let battery = batteryPercent { parts.append("\(battery)%") }
        return parts.joined(separator: " · ")
    }

    /// "Burst 3 of 10" / "Stack 3 of 12" while the frames are being taken.
    var frameProgressText: String? {
        guard let n = burstProgress else { return nil }
        return captureMode == .stack
            ? "Stack \(n) of \(CameraModel.stackCount)"
            : "Burst \(n) of \(CameraModel.burstCount)"
    }
}

/// The last photo, as reviewed on the remote phone.
struct ReviewImages {
    var overview: UIImage
    /// Centre of the photo at full resolution (one image pixel per screen pixel when shown at 100%).
    var centre: UIImage
    var received: Date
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
    /// Remote side: the last photo taken (overview + full-resolution centre).
    @Published private(set) var review: ReviewImages?
    /// Remote side: exposure warnings computed from the live picture (when enabled).
    @Published private(set) var exposure: ExposureAnalysis?
    /// Remote side: whether to compute exposure warnings for incoming frames. Any thread.
    var exposureAnalysisEnabled = false {
        didSet { if !exposureAnalysisEnabled { DispatchQueue.main.async { self.exposure = nil } } }
    }
    private let analysisContext = CIContext()
    private var lastAnalysis = Date.distantPast

    /// Message kinds on the wire: first byte of every message.
    private enum Kind: UInt8 {
        case packet = 1
        case jpegFrame = 2
        case review = 3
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
    /// Slider commands waiting to be sent, latest per kind (main thread). A zoom drag sent dozens
    /// a second (2026-12-10), queueing other commands behind them on the reliable channel.
    private var pendingSliders: [String: RemoteCommand] = [:]
    private var pendingSliderOrder: [String] = []
    /// Last value actually sent per slider kind.
    private var lastSliderValues: [String: RemoteCommand] = [:]
    private var lastSliderSend = Date.distantPast
    private var sliderFlushScheduled = false
    private static let sliderInterval = 1.0 / 15
    /// Remote side: camera phones seen, the time an invitation may still be pending until, and a
    /// timer that invites again while not connected (main thread). Inviting only once, on
    /// discovery, left the remote stuck if that invitation was declined or timed out.
    private var foundPeers: [MCPeerID] = []
    private var invitePendingUntil = Date.distantPast
    private var retryTimer: Timer?
    private static let inviteTimeout = 10.0
    private static let retryInterval = 4.0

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
            retryTimer = Timer.scheduledTimer(withTimeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
                self?.inviteIfNeeded()
            }
        }
    }

    /// Remote side (main thread): invite the most recently seen camera phone unless connected or
    /// an invitation is still pending.
    private func inviteIfNeeded() {
        guard let browser, let session, session.connectedPeers.isEmpty,
              Date() >= invitePendingUntil, let peer = foundPeers.last else { return }
        invitePendingUntil = Date().addingTimeInterval(Self.inviteTimeout)
        CaptureDiagnostics.mark("link: inviting \(peer.displayName)")
        browser.invitePeer(peer, to: session, withContext: nil, timeout: Self.inviteTimeout)
    }

    /// A diagnostics sample is on screen (diagnostics only).
    private var showingDiagnosticsSample = false

    /// Diagnostics only (-diagFakeRemote YES): show a sample camera state and picture as if a camera
    /// phone were connected, so the remote layout can be checked without one (Simulator, iPad).
    func injectDiagnosticsSample(state: RemoteState, frame: UIImage, peer: String) {
        guard CaptureDiagnostics.fakeRemote else { return }
        CaptureDiagnostics.mark("remote: showing a diagnostics sample camera state (\(peer))")
        // Connection events (e.g. a failed invitation) must not clear the sample.
        showingDiagnosticsSample = true
        remoteState = state
        self.frame = frame
        connectedPeer = peer
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        lastSliderValues.removeAll()
        lastCommand = nil
        foundPeers.removeAll()
        invitePendingUntil = .distantPast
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

    /// Camera side: send the review of the photo just taken. Safe to call from any thread.
    func sendReview(_ payload: Data) {
        send(kind: .review, payload: payload)
    }

    /// Sends a command. Slider commands are sent at most 15 times a second (the latest value
    /// always goes out); any other command first sends the waiting slider values, keeping order.
    func send(_ command: RemoteCommand) {
        guard command != .frameAck else {
            // From the session's queue, straight away.
            send(Packet(command: command, state: nil))
            return
        }
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.send(command) }
            return
        }
        if let key = command.sliderKey {
            if pendingSliders[key] == nil { pendingSliderOrder.append(key) }
            pendingSliders[key] = command
            let wait = Self.sliderInterval - Date().timeIntervalSince(lastSliderSend)
            if wait <= 0 {
                flushSliders()
            } else if !sliderFlushScheduled {
                sliderFlushScheduled = true
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.flushSliders() }
            }
            return
        }
        // An exact repeat within half a second is never sent: duplicates only fill the queue.
        let now = Date()
        if command == lastCommand, now.timeIntervalSince(lastCommandTime) < Self.duplicateWindow {
            CaptureDiagnostics.mark("link not sent (duplicate) \(command)")
            return
        }
        lastCommand = command
        lastCommandTime = now
        flushSliders()
        CaptureDiagnostics.mark("link sent \(command)")
        send(Packet(command: command, state: nil))
    }

    /// Repeats of the same command within this many seconds are dropped (sender and camera).
    static let duplicateWindow = 0.5
    /// Last non-slider command sent (main thread), for dropping duplicates.
    private var lastCommand: RemoteCommand?
    private var lastCommandTime = Date.distantPast

    private func flushSliders() {
        sliderFlushScheduled = false
        guard !pendingSliderOrder.isEmpty else { return }
        lastSliderSend = Date()
        for key in pendingSliderOrder {
            if let command = pendingSliders[key] {
                // A value equal to the last one sent for this slider changes nothing.
                if lastSliderValues[key] == command { continue }
                lastSliderValues[key] = command
                CaptureDiagnostics.mark("link sent \(command)")
                send(Packet(command: command, state: nil))
            }
        }
        pendingSliders.removeAll()
        pendingSliderOrder.removeAll()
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

    /// [4-byte big-endian length][overview JPEG][centre JPEG], as built by PhotoTools.reviewPayload.
    private static func decodeReview(_ data: Data) -> ReviewImages? {
        guard data.count > 4 else { return nil }
        let length = data.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        let start = data.startIndex + 4
        guard length > 0, data.count >= 4 + length,
              let overview = UIImage(data: data[start ..< start + length]),
              let centre = UIImage(data: data[(start + length)...])
        else { return nil }
        return ReviewImages(overview: overview, centre: centre, received: Date())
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
            guard session === self.session, !self.showingDiagnosticsSample else { return }
            let label = state == .connected ? "connected" : state == .connecting ? "connecting" : "not connected"
            CaptureDiagnostics.mark("link: \(peerID.displayName) \(label)")
            // Connected, or the invitation ended without connecting: either way none is pending.
            if state != .connecting { self.invitePendingUntil = .distantPast }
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
        switch kind {
        case .jpegFrame:
            // Acknowledge straight away so the camera can send the next frame.
            send(.frameAck)
            let image = UIImage(data: payload)
            var analysis: ExposureAnalysis?
            let now = Date()
            if exposureAnalysisEnabled, now.timeIntervalSince(lastAnalysis) >= 0.2,
               let ciImage = CIImage(data: payload) {
                lastAnalysis = now
                analysis = ExposureAnalysis.analyze(ciImage, context: analysisContext)
            }
            DispatchQueue.main.async {
                self.frame = image
                if let analysis, self.exposureAnalysisEnabled { self.exposure = analysis }
            }
            return
        case .review:
            guard let review = Self.decodeReview(Data(payload)) else {
                log.error("Undecodable review from \(peerID.displayName, privacy: .public)")
                return
            }
            DispatchQueue.main.async { self.review = review }
            return
        case .packet:
            break
        }
        guard let packet = try? JSONDecoder().decode(Packet.self, from: payload) else {
            log.error("Undecodable packet from \(peerID.displayName, privacy: .public)")
            return
        }
        DispatchQueue.main.async {
            if let command = packet.command {
                if command != .frameAck { CaptureDiagnostics.mark("link received \(command)") }
                self.onCommand?(command)
            }
            if let state = packet.state {
                if let old = self.remoteState {
                    if old.isRepeating != state.isRepeating {
                        CaptureDiagnostics.mark("link state: repeating \(state.isRepeating)")
                    }
                    if old.isRecording != state.isRecording {
                        CaptureDiagnostics.mark("link state: recording \(state.isRecording)")
                    }
                    if old.isArmed != state.isArmed || old.shake != state.shake {
                        CaptureDiagnostics.mark("link state: armed \(state.isArmed), shake \(state.shake)")
                    }
                }
                if self.remoteState?.viewEnhanced != state.viewEnhanced
                    || self.remoteState?.viewEnhancementPaused != state.viewEnhancementPaused {
                    CaptureDiagnostics.mark("link state: live view \(state.viewEnhanced ? "Enhanced" : "Original")\(state.viewEnhancementPaused ? ", paused (camera phone hot)" : "")")
                }
                if self.remoteState?.screenDark != state.screenDark || self.remoteState?.nightMode != state.nightMode {
                    CaptureDiagnostics.mark("link state: camera phone screen \(state.screenDark ? "off" : "on"), night mode \(state.nightMode ? "on" : "off")")
                }
                self.remoteState = state
            }
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension RemoteLink: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        let name = peerID.displayName
        DispatchQueue.main.async {
            guard let current = self.session else {
                invitationHandler(false, nil)
                return
            }
            let connected = current.connectedPeers
            if connected.isEmpty {
                CaptureDiagnostics.mark("link: invitation from \(name) accepted")
                invitationHandler(true, current)
            } else if connected.allSatisfy({ $0.displayName == name }) {
                // The same phone asking again: its old connection is stale (it restarted or
                // dropped out). Refusing it kept the remote out until the stale link timed out.
                CaptureDiagnostics.mark("link: invitation from \(name) replaces its stale connection")
                current.disconnect()
                let fresh = MCSession(peer: self.peerID, securityIdentity: nil, encryptionPreference: .required)
                fresh.delegate = self
                self.session = fresh
                self.connectedPeer = nil
                self.lastSentState = nil
                invitationHandler(true, fresh)
            } else {
                // One remote at a time.
                CaptureDiagnostics.mark("link: invitation from \(name) declined, \(connected.map(\.displayName)) connected")
                invitationHandler(false, nil)
            }
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        log.error("Advertising failed: \(error.localizedDescription, privacy: .public)")
    }
}

extension RemoteLink: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            CaptureDiagnostics.mark("link: found \(peerID.displayName)")
            self.foundPeers.removeAll { $0.displayName == peerID.displayName }
            self.foundPeers.append(peerID)
            self.inviteIfNeeded()
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            CaptureDiagnostics.mark("link: lost \(peerID.displayName)")
            self.foundPeers.removeAll { $0 == peerID }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        log.error("Browsing failed: \(error.localizedDescription, privacy: .public)")
    }
}
