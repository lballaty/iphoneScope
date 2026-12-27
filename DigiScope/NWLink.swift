//
// File: DigiScope/NWLink.swift
// Description: Prototype second link (build 4 Part 1, lead NEXT 2026-12-11 23:31): Network.framework with peer-to-peer
//              Wi-Fi (includePeerToPeer: Bonjour and TCP over AWDL when the phones share no network), behind
//              -diagLinkTransport nw. MultipeerConnectivity stays the default. It carries exactly the same messages as
//              the Multipeer link ([kind byte][payload], RemoteLink) plus files, framed on one TCP connection; every
//              attempt is logged through the same LinkAttemptLog, so Tools/DeviceTests/link.sh compares both links.
//              Wire format (documented in Design/Link-Transports.md, groundwork for a cross-platform link):
//              frame = [type: 1 byte][length: 4 bytes big-endian][body]; types 1 hello (JSON), 2 message, 3 file begin
//              (JSON name+size), 4 file chunk (≤256 KB), 5 file end. One remote at a time, as on Multipeer: a second
//              remote is told who has the camera (a normal message) and closed 1.5 s later; the same remote coming
//              back replaces its stale connection. Prototype: no encryption yet (Multipeer's link is encrypted).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-11
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): test only: waits up to 8 s for the -diagLinkPreferCamera camera (LinkTuning.waitForPreferred)
//

import Foundation
import MultipeerConnectivity
import Network

final class NWLink {
    enum Role { case camera, remote }

    /// First frame each side sends once connected.
    struct Hello: Codable {
        var v = 1
        var name: String
        var id: String
        var role: String
        /// The sender's test group tag (test runs with -diagPairGroup only; PairGroup.swift). Absent in older builds.
        var g: String? = nil
    }

    struct FileHeader: Codable {
        var name: String
        var size: Int64
    }

    private enum Frame: UInt8 {
        case hello = 1, message = 2, fileBegin = 3, fileChunk = 4, fileEnd = 5
    }

    static let maxFrame = 64 << 20
    static let chunkSize = 256 << 10

    /// One TCP connection to the other phone.
    final class Peer {
        let connection: NWConnection
        /// The other phone's name (the Bonjour name on the remote side, the hello's name on the camera).
        var name: String
        var remoteID: String?
        let number: UInt
        /// Connection queue only: the file being received.
        var fileName: String?
        var fileURL: URL?
        var fileHandle: FileHandle?
        /// Main: the TCP connection is up (the camera answered).
        var ready = false
        /// Any thread: whether this connection's messages and files reach RemoteLink (which then lets nothing but
        /// the pairing handshake through until it passes). Until the camera has decided on the connection (its hello
        /// is read on the main thread), frames are held in order and delivered once it is accepted: the remote's
        /// first pairing message can follow its hello at once. A turned-away connection's frames are dropped.
        enum Admission { case deliver, held, dropped }
        private let acceptLock = NSLock()
        private var acceptedFlag = false
        private var decided = false
        private var held: [(UInt8, Data)] = []
        /// Connection queue: frames dropped because the connection was not accepted (logged once).
        var droppedLogged = false
        static let maxHeld = 64

        func admit(_ type: UInt8, _ body: Data) -> Admission {
            acceptLock.withLock {
                if acceptedFlag && held.isEmpty { return .deliver }
                if (acceptedFlag || !decided) && held.count < Self.maxHeld { held.append((type, body)); return .held }
                return .dropped
            }
        }
        /// Accepted: returns nothing; the caller drains the held frames in order on the connection queue.
        func accept() { acceptLock.withLock { acceptedFlag = true; decided = true } }
        func reject() { acceptLock.withLock { acceptedFlag = false; decided = true; held.removeAll() } }
        func nextHeld() -> (UInt8, Data)? { acceptLock.withLock { held.isEmpty ? nil : held.removeFirst() } }

        init(connection: NWConnection, name: String) {
            self.connection = connection
            self.name = name
            number = UInt(bitPattern: ObjectIdentifier(connection).hashValue) % 10000
        }

        /// "iPhone 12·4821", like LinkAttemptLog.tag for Multipeer peers.
        var tag: String { "\(name)·\(number)" }
    }

    // Callbacks to RemoteLink.
    /// Main: a camera phone is being connected to (remote), with the attempt number.
    var onConnecting: ((String, Int) -> Void)?
    /// Main: connected to / disconnected from the other phone (its name; on connecting also its ID if known).
    var onConnected: ((String, String?) -> Void)?
    var onDisconnected: ((String) -> Void)?
    /// Connection queue: a message ([kind][payload]) from the connected phone.
    var onMessage: ((Data, String) -> Void)?
    /// Connection queue: a file starts arriving / has arrived (handle it before returning: the file is removed after).
    var onFileStarting: ((String) -> Void)?
    var onFileReceived: ((String, URL?, Error?) -> Void)?
    /// Main, remote: whether a connection may be tried now (not while told the camera is busy).
    var mayConnect: (() -> Bool)?
    /// Main, camera: the message telling a turned-away remote which remote has the camera.
    var busyMessage: ((String) -> Data?)?
    /// Main, remote: the camera phones in view changed (Bonjour name, camera ID), for the camera list.
    var onFoundChanged: (([(name: String, id: String?)]) -> Void)?
    /// Main, remote: whether to connect to this camera (name, camera ID): paired, or the one the user chose to pair.
    var mayConnectTo: ((String, String?) -> Bool)?

    private let role: Role
    private let name: String
    private let installID: String
    private let attempts: LinkAttemptLog
    private let queue = DispatchQueue(label: "DigiScope.nwlink")
    private var listener: NWListener?
    private var browser: NWBrowser?
    /// Main: camera phones seen (Bonjour name → endpoint, and the ID from its TXT record), in the order found
    /// (most recent last), and the ones skipped for a while because they didn't answer (LinkTuning.answerWait).
    private var endpoints: [String: NWEndpoint] = [:]
    private var ids: [String: String] = [:]
    private var order: [String] = []
    private var silentUntil: [String: Date] = [:]
    /// A test run's group tag (-diagPairGroup; set by RemoteLink from PairingStore.testGroupTag, nil otherwise): with
    /// one, only devices advertising or sending the same tag are connected to (PairGroup.swift explains; kept inline
    /// here so the Mac connector and loopback tests build this file on its own).
    var testGroupTag: String?
    static let groupKey = "g"
    private func sameTestGroup(_ theirs: String?) -> Bool {
        guard let mine = testGroupTag else { return true }
        return theirs == mine
    }
    /// Main: the connected phone, and the remote's connection being made.
    private var active: Peer?
    private var attempt: Peer?
    private var retryTimer: Timer?
    private var stopped = false
    /// Any thread: where messages and files go (the connected phone).
    private let lock = NSLock()
    private var target: Peer?

    init(role: Role, name: String, installID: String, attempts: LinkAttemptLog) {
        self.role = role
        self.name = name
        self.installID = installID
        self.attempts = attempts
    }

    private static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        // A dropped link is noticed in ~5 s (Multipeer: only when the remote came back, 2026-12-11 22:26).
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3
        tcp.connectionTimeout = Int(LinkTuning.inviteTimeout)
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.includePeerToPeer = true
        return parameters
    }

    private static func notConnected() -> NSError {
        NSError(domain: "DigiScope.link", code: 1, userInfo: [NSLocalizedDescriptionKey: "not connected"])
    }

    private func setTarget(_ peer: Peer?) {
        lock.lock(); target = peer; lock.unlock()
    }

    private func currentTarget() -> Peer? {
        lock.lock(); defer { lock.unlock() }
        return target
    }

    // MARK: Start and stop (main)

    func start() {
        stopped = false
        switch role {
        case .camera:
            startListener()
        case .remote:
            startBrowser()
            retryTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in self?.connectIfNeeded() }
        }
    }

    func stop() {
        stopped = true
        retryTimer?.invalidate()
        retryTimer = nil
        listener?.cancel()
        browser?.cancel()
        listener = nil
        browser = nil
        let peers = [active, attempt].compactMap { $0 }
        active = nil
        attempt = nil
        setTarget(nil)
        peers.forEach { $0.connection.cancel() }
        endpoints.removeAll()
        ids.removeAll()
        order.removeAll()
        silentUntil.removeAll()
    }

    private func startListener() {
        do {
            let listener = try NWListener(using: Self.parameters())
            // The ID in the TXT record lets a remote find the camera it last used among several; a test run's group
            // tag lets the other run's remotes skip this camera (PairGroup.swift).
            var txt = ["id": installID]
            if let tag = testGroupTag { txt[Self.groupKey] = tag }
            listener.service = NWListener.Service(name: name, type: LinkTuning.networkServiceType, domain: nil,
                                                  txtRecord: NWTXTRecord(txt))
            listener.stateUpdateHandler = { state in
                DispatchQueue.main.async { CaptureDiagnostics.mark("link (nw): listener \(state)") }
            }
            listener.newConnectionHandler = { [weak self] connection in
                DispatchQueue.main.async { self?.accept(connection) }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            CaptureDiagnostics.mark("link (nw): listener could not start (FAILED): \(error)")
        }
    }

    private func startBrowser() {
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: LinkTuning.networkServiceType, domain: nil), using: Self.parameters())
        browser.stateUpdateHandler = { state in
            DispatchQueue.main.async { CaptureDiagnostics.mark("link (nw): browser \(state)") }
        }
        browser.browseResultsChangedHandler = { [weak self] _, changes in
            DispatchQueue.main.async { self?.browseChanged(changes) }
        }
        browser.start(queue: queue)
        self.browser = browser
    }

    // MARK: Remote side (main)

    private func browseChanged(_ changes: Set<NWBrowser.Result.Change>) {
        func id(_ result: NWBrowser.Result) -> String? {
            if case let .bonjour(txt) = result.metadata { return txt["id"] }
            return nil
        }
        // Test runs with a group: a camera of another run's group (or with none) is not taken into the list at all.
        func inMyGroup(_ result: NWBrowser.Result, _ found: String) -> Bool {
            var theirs: String?
            if case let .bonjour(txt) = result.metadata { theirs = txt[Self.groupKey] }
            if sameTestGroup(theirs) { return true }
            CaptureDiagnostics.mark("link (nw): skipped camera \(found): another test group (\(theirs ?? "none"), this remote \(testGroupTag ?? "none"))")
            return false
        }
        for change in changes {
            switch change {
            case .added(let result):
                if case let .service(found, _, _, _) = result.endpoint, inMyGroup(result, found) {
                    endpoints[found] = result.endpoint
                    ids[found] = id(result)
                    order.removeAll { $0 == found }
                    order.append(found)
                    CaptureDiagnostics.mark("link: found \(found)\(id(result) == nil ? " (no camera ID)" : "")")
                }
            case .changed(_, let result, _):
                if case let .service(found, _, _, _) = result.endpoint {
                    endpoints[found] = result.endpoint
                    ids[found] = id(result)
                }
            case .removed(let result):
                if case let .service(lost, _, _, _) = result.endpoint {
                    endpoints[lost] = nil
                    ids[lost] = nil
                    silentUntil[lost] = nil
                    order.removeAll { $0 == lost }
                    CaptureDiagnostics.mark("link: lost \(lost)")
                }
            default:
                break
            }
        }
        onFoundChanged?(order.map { ($0, ids[$0]) })
        connectIfNeeded()
    }

    /// Main, remote: try connecting now (the user chose a camera, or a pairing changed).
    func connectNow() { connectIfNeeded() }

    /// Main: closes the accepted connection (the pairing check refused it).
    func closeActive() {
        guard let peer = active else { return }
        peer.reject()
        peer.connection.cancel()
    }

    private func connectIfNeeded() {
        guard role == .remote, !stopped, active == nil, attempt == nil, mayConnect?() ?? true, !order.isEmpty else { return }
        // The camera last connected to first; cameras that recently didn't answer only if nothing else is in view.
        let now = Date()
        let answering = order.filter { (silentUntil[$0] ?? .distantPast) <= now }
        let pool = (answering.isEmpty ? order : answering).filter { mayConnectTo?($0, ids[$0]) ?? true }
        // All cameras in view, not the answering pool: a decoy in view that did not answer is not waited for.
        if LinkTuning.waitForPreferred(inView: order, lookingFor: attempts.searchAge) {
            if !attempts.preferredWaitLogged {
                attempts.preferredWaitLogged = true
                CaptureDiagnostics.mark("link: waiting up to \(Int(LinkTuning.preferredWait)) s for the test's camera \(LinkTuning.preferredCameraForTest ?? "") (in view: \(pool.joined(separator: ", ")))")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.connectIfNeeded() }
            return
        }
        guard let index = LinkTuning.pick(pool.map { ($0, ids[$0]) }), let endpoint = endpoints[pool[index]] else { return }
        let found = pool[index]
        let connection = NWConnection(to: endpoint, using: Self.parameters())
        let peer = Peer(connection: connection, name: found)
        attempt = peer
        attempts.begin(peer: peer.tag, detail: "connecting to")
        onConnecting?(found, attempts.number)
        // Another camera in view: don't wait out one that doesn't answer (see LinkTuning.answerWait).
        if pool.count > 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + LinkTuning.answerWait) { [weak self] in
                guard let self, self.attempt === peer, !peer.ready else { return }
                self.silentUntil[found] = Date().addingTimeInterval(LinkTuning.silentSkip)
                let others = pool.filter { $0 != found }
                let next = LinkTuning.pick(others.map { ($0, self.ids[$0]) }).map { others[$0] } ?? "another camera"
                CaptureDiagnostics.mark("link: camera \(found) didn't answer in \(Int(LinkTuning.answerWait)) s; trying \(next)")
                self.attempts.end("camera didn't answer in \(Int(LinkTuning.answerWait)) s")
                self.attempt = nil
                peer.connection.cancel()
                self.retrySoon()
            }
        }
        // Bonjour resolution over peer-to-peer Wi-Fi can sit in "preparing"; the TCP timeout covers only the
        // handshake, so the remote gives up here too and tries again.
        let limit = LinkTuning.inviteTimeout
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { [weak self] in
            guard let self, self.attempt === peer else { return }
            self.attempts.end("not connected after \(Int(limit)) s, given up by the remote")
            self.attempt = nil
            peer.connection.cancel()
            self.retrySoon()
        }
        watch(peer)
        connection.start(queue: queue)
    }

    private func retrySoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.connectIfNeeded() }
    }

    // MARK: Camera side (main)

    private func accept(_ connection: NWConnection) {
        guard !stopped else { connection.cancel(); return }
        let peer = Peer(connection: connection, name: "\(connection.endpoint)")
        CaptureDiagnostics.mark("link (nw): connection from \(connection.endpoint), waiting for its hello")
        watch(peer)
        connection.start(queue: queue)
    }

    /// Main: the camera decides on a remote once it has said who it is.
    private func helloReceived(_ hello: Hello, from peer: Peer) {
        peer.name = hello.name
        peer.remoteID = hello.id
        // No ID in the log (operator rule: no device or install identifiers; lead CHECK 2026-12-12 01:14).
        CaptureDiagnostics.mark("link (nw): hello from \(hello.name) (\(hello.role), format v\(hello.v))")
        guard role == .camera else { return }
        // Test runs with a group: a remote of another run (or with no group) is turned away before anything starts.
        if !sameTestGroup(hello.g) {
            CaptureDiagnostics.mark("link (nw): \(hello.name) turned away: another test group (\(hello.g ?? "none"), this camera \(testGroupTag ?? "none"))")
            peer.reject()
            peer.connection.cancel()
            return
        }
        if let current = active, current !== peer {
            if current.remoteID == hello.id {
                // The same remote asking again: its old connection is stale (it restarted or dropped out).
                CaptureDiagnostics.mark("link: invitation from \(hello.name) replaces its stale connection")
                active = nil
                setTarget(nil)
                attempts.stateChanged(.notConnected, peer: current.tag)
                onDisconnected?(current.name)
                current.reject()
                current.connection.cancel()
                attempts.begin(peer: peer.tag, detail: "accepted (replacing a stale connection) connection from")
                connected(peer)
            } else {
                CaptureDiagnostics.mark("link: invitation from \(hello.name) turned away (another remote by install ID), \(current.name) connected")
                peer.reject()
                if let data = busyMessage?(current.name) { sendFrame(.message, data, on: peer) }
                CaptureDiagnostics.mark("link: told \(hello.name) the camera is connected to \(current.name)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { peer.connection.cancel() }
            }
            return
        }
        attempts.begin(peer: peer.tag, detail: "accepted connection from")
        connected(peer)
    }

    // MARK: Both sides

    private func connected(_ peer: Peer) {
        attempt = nil
        active = peer
        peer.accept()
        // Frames that arrived before the decision, in order (the queue is serial, so later frames wait behind them).
        queue.async { [weak self] in
            while let (type, body) = peer.nextHeld() { self?.deliver(type, body, from: peer) }
        }
        setTarget(peer)
        attempts.stateChanged(.connected, peer: peer.tag)
        onConnected?(peer.name, role == .remote ? ids[peer.name] : peer.remoteID)
    }

    private func watch(_ peer: Peer) {
        peer.connection.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async { self?.stateChanged(peer, state) }
        }
        receive(peer)
    }

    private func stateChanged(_ peer: Peer, _ state: NWConnection.State) {
        switch state {
        case .ready:
            // "Answered": the camera accepted the TCP connection (Multipeer's "connecting"). "Preparing" is only
            // this phone resolving the address, so it no longer counts as an answer.
            peer.ready = true
            let hello = Hello(name: name, id: installID, role: role == .camera ? "camera" : "remote", g: testGroupTag)
            if let data = try? JSONEncoder().encode(hello) { sendFrame(.hello, data, on: peer) }
            if role == .remote, peer === attempt {
                attempts.stateChanged(.connecting, peer: peer.tag)
                connected(peer)
            }
        case .waiting(let error):
            CaptureDiagnostics.mark("link (nw): \(peer.tag) waiting (\(error)); closing it to try again")
            peer.connection.cancel()
        case .failed(let error):
            CaptureDiagnostics.mark("link (nw): \(peer.tag) failed: \(error)")
            peer.connection.cancel()
        case .cancelled:
            ended(peer)
        default:
            break
        }
    }

    private func ended(_ peer: Peer) {
        if peer === attempt {
            attempt = nil
            attempts.stateChanged(.notConnected, peer: peer.tag)
            retrySoon()
        } else if peer === active {
            active = nil
            setTarget(nil)
            attempts.stateChanged(.notConnected, peer: peer.tag)
            onDisconnected?(peer.name)
            if role == .remote { retrySoon() }
        } else {
            CaptureDiagnostics.mark("link (nw): \(peer.tag) closed")
        }
    }

    // MARK: Frames

    private static func frame(_ type: Frame, _ body: Data) -> Data {
        var data = Data([type.rawValue])
        let length = UInt32(body.count)
        data.append(contentsOf: [UInt8(length >> 24 & 0xff), UInt8(length >> 16 & 0xff), UInt8(length >> 8 & 0xff), UInt8(length & 0xff)])
        data.append(body)
        return data
    }

    private func sendFrame(_ type: Frame, _ body: Data, on peer: Peer, completion: ((NWError?) -> Void)? = nil) {
        peer.connection.send(content: Self.frame(type, body), completion: .contentProcessed { error in
            if let error { CaptureDiagnostics.mark("link (nw): sending to \(peer.number) FAILED: \(error)") }
            completion?(error)
        })
    }

    /// Any thread: one message ([kind][payload]) to the connected phone.
    func send(message: Data) {
        guard let peer = currentTarget() else { return }
        sendFrame(.message, message, on: peer)
    }

    /// Any thread: a file, in chunks, each sent when the one before has been handed to the network (memory
    /// stays bounded; live frames go between chunks). The completion runs on the link's queue.
    func sendFile(at url: URL, name fileName: String, completion: @escaping (Error?) -> Void) {
        guard let peer = currentTarget() else { completion(Self.notConnected()); return }
        queue.async {
            do {
                let handle = try FileHandle(forReadingFrom: url)
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
                self.sendFrame(.fileBegin, try JSONEncoder().encode(FileHeader(name: fileName, size: size)), on: peer)
                self.sendChunks(handle, peer: peer, completion: completion)
            } catch {
                completion(error)
            }
        }
    }

    private func sendChunks(_ handle: FileHandle, peer: Peer, completion: @escaping (Error?) -> Void) {
        let chunk: Data?
        do {
            chunk = try handle.read(upToCount: Self.chunkSize)
        } catch {
            try? handle.close()
            completion(error)
            return
        }
        guard let chunk, !chunk.isEmpty else {
            try? handle.close()
            sendFrame(.fileEnd, Data(), on: peer) { error in completion(error) }
            return
        }
        sendFrame(.fileChunk, chunk, on: peer) { [weak self] error in
            guard let self, error == nil, self.currentTarget() === peer else {
                try? handle.close()
                completion(error ?? Self.notConnected())
                return
            }
            self.queue.async { self.sendChunks(handle, peer: peer, completion: completion) }
        }
    }

    /// Connection queue: reads frames one after another.
    private func receive(_ peer: Peer) {
        peer.connection.receive(minimumIncompleteLength: 5, maximumLength: 5) { [weak self] header, _, complete, error in
            guard let self else { return }
            guard let header, header.count == 5, error == nil else {
                self.receiveEnded(peer, error: error, complete: complete)
                return
            }
            let type = header[header.startIndex]
            let length = header.dropFirst().reduce(0) { ($0 << 8) | Int($1) }
            guard length <= Self.maxFrame else {
                CaptureDiagnostics.mark("link (nw): frame of \(length) bytes from \(peer.number) is too large (FAILED); closing")
                peer.connection.cancel()
                return
            }
            if length == 0 {
                self.handleFrame(type, Data(), from: peer)
                self.receive(peer)
                return
            }
            peer.connection.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, complete, error in
                guard let body, body.count == length, error == nil else {
                    self.receiveEnded(peer, error: error, complete: complete)
                    return
                }
                self.handleFrame(type, body, from: peer)
                self.receive(peer)
            }
        }
    }

    /// Connection queue: the connection ended or failed while reading; a file half received is reported failed.
    private func receiveEnded(_ peer: Peer, error: NWError?, complete: Bool) {
        if let fileName = peer.fileName {
            try? peer.fileHandle?.close()
            let failure = error.map { $0 as Error } ?? Self.notConnected()
            onFileReceived?(fileName, nil, failure)
            if let url = peer.fileURL { try? FileManager.default.removeItem(at: url) }
            peer.fileName = nil
            peer.fileHandle = nil
            peer.fileURL = nil
        }
        if complete || error != nil { peer.connection.cancel() }
    }

    /// Connection queue.
    private func handleFrame(_ type: UInt8, _ body: Data, from peer: Peer) {
        // A connection that was turned away never reaches RemoteLink, and one not yet decided on waits: only its
        // hello is read straight away.
        if let frame = Frame(rawValue: type), frame != .hello {
            switch peer.admit(type, body) {
            case .deliver: break
            case .held: return
            case .dropped:
                if !peer.droppedLogged {
                    peer.droppedLogged = true
                    CaptureDiagnostics.mark("link (nw): data from \(peer.tag) ignored: not the accepted connection")
                }
                return
            }
        }
        deliver(type, body, from: peer)
    }

    /// Connection queue: one frame from an accepted connection (or a hello).
    private func deliver(_ type: UInt8, _ body: Data, from peer: Peer) {
        switch Frame(rawValue: type) {
        case .hello:
            guard let hello = try? JSONDecoder().decode(Hello.self, from: body) else {
                CaptureDiagnostics.mark("link (nw): unreadable hello from \(peer.number) (\(body.count) bytes)")
                return
            }
            DispatchQueue.main.async { self.helloReceived(hello, from: peer) }
        case .message:
            onMessage?(body, peer.name)
        case .fileBegin:
            guard let header = try? JSONDecoder().decode(FileHeader.self, from: body) else {
                CaptureDiagnostics.mark("link (nw): unreadable file header from \(peer.number)")
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("nwlink-\(UUID().uuidString)")
            FileManager.default.createFile(atPath: url.path, contents: nil)
            peer.fileHandle = try? FileHandle(forWritingTo: url)
            peer.fileURL = url
            peer.fileName = header.name
            onFileStarting?(header.name)
        case .fileChunk:
            do {
                try peer.fileHandle?.write(contentsOf: body)
            } catch {
                CaptureDiagnostics.mark("link (nw): could not write a received file chunk: \(error)")
            }
        case .fileEnd:
            guard let fileName = peer.fileName, let url = peer.fileURL else { return }
            try? peer.fileHandle?.close()
            peer.fileHandle = nil
            peer.fileName = nil
            peer.fileURL = nil
            onFileReceived?(fileName, url, nil)
            try? FileManager.default.removeItem(at: url)
        case nil:
            CaptureDiagnostics.mark("link (nw): unknown frame type \(type) from \(peer.number) (\(body.count) bytes) ignored")
        }
    }
}
