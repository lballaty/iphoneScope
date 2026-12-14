// File: Tools/MacConnector/ConnectorLink.swift
// Description: The Mac connector as one remote on the camera phone's Network.framework link (DigiScope/NWLink.swift,
//              unchanged). It sends a hello as role "remote" with a random ID kept on this Mac (never logged),
//              keeps the camera's latest state, and sends commands with the source label
//              "<assistant> (Mac connector)" so the camera phone logs them as "asked by Claude (Mac connector)".
//              It is the AssistantTarget of the shared handlers (DigiScope/AssistantControl.swift), so every tool
//              gives the same answers as the matching App Intent. Live frames are not acknowledged unless a tool
//              asks for one (the camera then sends only one frame at a time: no streaming load on its battery).
//              The camera phone must run the Network.framework link (launch argument -diagLinkTransport nw).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
import Foundation

/// What the shared handlers use on the Mac.
@MainActor
enum AssistantPlatform {
    static var target: any AssistantTarget { ConnectorTarget.shared }
    /// "Last Mac connector request: …" in the status answer.
    static let speaker = "Mac connector"

    /// No notification on the Mac: the assistant asks camera_status for the outcome of a long request.
    static func notify(_ text: String) async -> String {
        "not used on the Mac (camera_status reports it)"
    }
}

@MainActor
final class ConnectorTarget: AssistantTarget {
    static let shared = ConnectorTarget()

    /// "Claude (Mac connector)": the label the camera phone logs; the assistant's name is reduced to a fixed set.
    private(set) var source = "Assistant (Mac connector)"
    private var link: NWLink?
    private var connectedName: String?
    private var busyWith: String?
    private var busyRetryAfter = Date.distantPast
    private(set) var latestState: RemoteState?
    /// The newest live frame (JPEG) and when it came; the last photo's review payload.
    private(set) var lastFrame: (jpeg: Data, at: Date)?
    private(set) var lastReview: (payload: Data, at: Date)?
    /// Packets sent, for the loopback test (source label check).
    private(set) var sentSources: [String?] = []
    /// Started with --no-link (tool listing and tests): never joins any link.
    var linkDisabled = false

    /// The assistant's name from the MCP client ("claude-ai", "Claude Code", …), as a fixed label.
    static func assistantLabel(clientName: String?) -> String {
        let n = (clientName ?? "").lowercased()
        if n.contains("claude") { return "Claude" }
        if n.contains("chatgpt") || n.contains("openai") || n.contains("codex") { return "ChatGPT" }
        if n.contains("gemini") { return "Gemini" }
        return "Assistant"
    }

    func setClient(_ clientName: String?) {
        source = "\(Self.assistantLabel(clientName: clientName)) (Mac connector)"
        note("connector: requests are marked \"\(source)\" on the camera phone")
    }

    /// A random ID for this Mac's connector, kept so the camera knows it again after a restart (never logged).
    nonisolated static func installID() -> String {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("justScope Connector", isDirectory: true)
        let file = dir.appendingPathComponent("link-id")
        if let id = try? String(contentsOf: file, encoding: .utf8), !id.isEmpty { return id }
        let id = String(UUID().uuidString.prefix(8))
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? id.write(to: file, atomically: true, encoding: .utf8)
        return id
    }

    func start(installID: String = ConnectorTarget.installID()) {
        guard !linkDisabled, link == nil else { return }
        let link = NWLink(role: .remote, name: "Mac connector", installID: installID, attempts: LinkAttemptLog(side: "remote"))
        link.mayConnect = { [weak self] in
            guard let self else { return false }
            return MainActor.assumeIsolated { Date() >= self.busyRetryAfter }
        }
        link.onConnected = { [weak self] name, _ in
            MainActor.assumeIsolated {
                self?.connectedName = name
                self?.busyWith = nil
                self?.note("connector: connected to camera phone \(name)")
            }
        }
        link.onDisconnected = { [weak self] name in
            MainActor.assumeIsolated {
                self?.connectedName = nil
                self?.latestState = nil
                self?.note("connector: disconnected from \(name)")
            }
        }
        link.onMessage = { [weak self] data, _ in
            DispatchQueue.main.async { self?.received(data) }
        }
        link.onFileReceived = { [weak self] name, url, error in
            // Connection queue, before returning: NWLink removes the file afterwards.
            var kept: URL?
            if name.hasPrefix("camera-diagnostics-"), let url, error == nil {
                let target = FileManager.default.temporaryDirectory.appendingPathComponent("justscope-log-\(UUID().uuidString.prefix(8)).zip")
                kept = (try? FileManager.default.moveItem(at: url, to: target)).map { target }
            }
            DispatchQueue.main.async { self?.logPackageArrived(name: name, at: kept) }
        }
        self.link = link
        note("connector: looking for a camera phone on \(LinkTuning.networkServiceType) (it must run -diagLinkTransport nw)")
        link.start()
    }

    func stop() {
        link?.stop()
        link = nil
        connectedName = nil
        latestState = nil
    }

    private func received(_ data: Data) {
        guard let first = data.first, let kind = MessageKind(rawValue: first) else { return }
        let payload = Data(data.dropFirst())
        switch kind {
        case .jpegFrame:
            lastFrame = (payload, Date())
        case .review:
            lastReview = (payload, Date())
        case .diagnosticsRequest, .shotRequest:
            break   // only a remote asks; a camera phone never sends one
        case .diagnosticsFile:
            // [1 byte ID length][request ID][zip] (packages up to 2 MB; larger ones come as a file).
            guard let n = payload.first.map(Int.init), payload.count > 1 + n else { return }
            let id = String(decoding: payload.dropFirst().prefix(n), as: UTF8.self)
            let target = FileManager.default.temporaryDirectory.appendingPathComponent("justscope-log-\(UUID().uuidString.prefix(8)).zip")
            let kept = (try? payload.dropFirst(1 + n).write(to: target, options: .atomic)).map { target }
            logPackageArrived(name: "camera-diagnostics-\(id).zip", at: kept)
        case .shotReply:
            shotReplyArrived(payload)

        case .packet:
            guard let packet = try? JSONDecoder().decode(Packet.self, from: payload) else {
                note("connector: could not read a message from the camera phone (\(payload.count) bytes) – different app versions?")
                return
            }
            if let busy = packet.busyWith {
                if busyWith != busy { note("connector: the camera phone is connected to another remote; asking again every 10 s") }
                busyWith = busy
                busyRetryAfter = Date().addingTimeInterval(10)
            }
            if let state = packet.state {
                latestState = state
                busyWith = nil
            }
        }
    }

    /// Sends a message ([kind][payload]) to the camera phone.
    private func sendPacket(_ packet: Packet) {
        guard let body = try? JSONEncoder().encode(packet) else { return }
        sentSources.append(packet.source)
        link?.send(message: Data([MessageKind.packet.rawValue]) + body)
    }

    /// The log package request waiting for its file.
    private var pendingLog: (id: String, continuation: CheckedContinuation<URL?, Never>)?

    /// Asks the camera phone for its diagnostics package (what Send diagnostics sends); `reason` is a fixed
    /// label the camera logs ("log read by Mac connector log_errors"). Nil when it doesn't arrive in time.
    func requestLogPackage(reason: String, timeout: Double = 30) async throws -> URL {
        guard let s = state else { throw AssistantError("No camera phone: \(connection).") }
        guard s.diagnosticsSupported == true else {
            throw AssistantError("The camera phone runs an older justScope that cannot send its log.")
        }
        if let old = pendingLog { pendingLog = nil; old.continuation.resume(returning: nil) }
        let id = String(UUID().uuidString.prefix(8)).lowercased()
        link?.send(message: Data([MessageKind.diagnosticsRequest.rawValue]) + Data("\(id)|\(reason)".utf8))
        note("connector: asked the camera phone for its log (\(reason))")
        let started = Date()
        let url: URL? = await withCheckedContinuation { continuation in
            pendingLog = (id, continuation)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self, let pending = self.pendingLog, pending.id == id else { return }
                self.pendingLog = nil
                pending.continuation.resume(returning: nil)
            }
        }
        guard let url else {
            note("connector: no log from the camera phone within \(Int(timeout)) s")
            throw AssistantError("The camera phone's log did not arrive within \(Int(timeout)) s.")
        }
        note(String(format: "connector: camera phone's log arrived after %.1f s", Date().timeIntervalSince(started)))
        return url
    }

    private func logPackageArrived(name: String, at url: URL?) {
        guard let pending = pendingLog, name.hasPrefix("camera-diagnostics-\(pending.id)") else {
            if let url { try? FileManager.default.removeItem(at: url) }
            return
        }
        pendingLog = nil
        pending.continuation.resume(returning: url)
    }

    /// The shot request waiting for its reply (one at a time).
    private var pendingShot: CheckedContinuation<(reply: ShotReply, review: Data)?, Never>?

    /// Asks the camera for one of its last photos (0 = the newest); nil from a camera that keeps none (older build).
    func requestShot(back: Int, frames: Bool, timeout: Double = 10) async throws -> (reply: ShotReply, review: Data) {
        let s = try await ready()
        guard s.lastShot != nil else {
            throw AssistantError("No photo taken yet, or the camera phone runs an older justScope that doesn't keep its photos for an assistant.")
        }
        if let old = pendingShot { pendingShot = nil; old.resume(returning: nil) }
        let body = (try? JSONEncoder().encode(ShotRequest(back: back, frames: frames))) ?? Data()
        link?.send(message: Data([MessageKind.shotRequest.rawValue]) + body)
        let answer: (reply: ShotReply, review: Data)? = await withCheckedContinuation { continuation in
            pendingShot = continuation
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self, let pending = self.pendingShot else { return }
                self.pendingShot = nil
                pending.resume(returning: nil)
            }
        }
        guard let answer else { throw AssistantError("The camera phone didn't send the photo within \(Int(timeout)) s.") }
        if let error = answer.reply.error { throw AssistantError(error) }
        return answer
    }

    /// [4-byte big-endian JSON length][ShotReply JSON][review payload].
    private func shotReplyArrived(_ payload: Data) {
        guard let pending = pendingShot else { return }
        pendingShot = nil
        guard payload.count >= 4 else { pending.resume(returning: nil); return }
        let length = payload.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        let start = payload.startIndex + 4
        guard payload.count >= 4 + length,
              let reply = try? JSONDecoder().decode(ShotReply.self, from: payload[start..<(start + length)]) else {
            note("connector: a photo reply from the camera phone could not be read (\(payload.count) bytes)")
            pending.resume(returning: nil)
            return
        }
        pending.resume(returning: (reply, Data(payload[(start + length)...])))
    }

    /// Asks the camera for its next live frame (it sends one per acknowledgement) and waits for it.
    func freshFrame(timeout: Double = 4) async throws -> Data {
        _ = try await ready()
        let asked = Date()
        sendPacket(Packet(command: .frameAck))
        while Date().timeIntervalSince(asked) < timeout {
            if let f = lastFrame, f.at > asked { return f.jpeg }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        throw AssistantError("No live picture from the camera phone within \(Int(timeout)) s (is its screen showing the camera?).")
    }

    // MARK: AssistantTarget

    var phone: String { "Mac connector" }

    var state: RemoteState? { connectedName != nil ? latestState : nil }

    var connection: String {
        if linkDisabled { return "Mac connector started without the link (--no-link)" }
        if let connectedName { return "Mac connector connected to camera phone \(connectedName)" }
        if busyWith != nil { return "the camera phone is connected to another remote (close justScope there first)" }
        return "Mac connector not connected to a camera phone (is justScope open on it, with the Network.framework link?)"
    }

    func send(_ command: RemoteCommand) {
        sendPacket(Packet(command: command, source: source))
    }

    func ready(timeout asked: Double?) async throws -> RemoteState {
        let timeout = asked ?? 20
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if let s = state {
                let waited = Date().timeIntervalSince(start)
                if waited > 0.3 { note(String(format: "connector: camera ready after %.1f s", waited)) }
                return s
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        note(String(format: "connector: camera NOT ready after %.0f s (%@)", timeout, connection))
        throw AssistantError("No camera phone: \(connection).")
    }

    func wait(_ timeout: Double, until done: (RemoteState) -> Bool) async -> (ok: Bool, state: RemoteState?) {
        let start = Date()
        var last = state
        repeat {
            if let s = state {
                last = s
                if done(s) { return (true, s) }
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        } while Date().timeIntervalSince(start) < timeout
        return (false, last)
    }

    func note(_ text: String) { CaptureDiagnostics.mark(text) }

    func showOnScreen(_ text: String) {}
}
