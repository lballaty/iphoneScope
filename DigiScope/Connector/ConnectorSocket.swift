//
// File: DigiScope/Connector/ConnectorSocket.swift
// Description: The UNIX domain socket between the helper an assistant starts (justscope-mcp) and the running Mac
//              app (Design/Mac-Local-Connector.md §2): the socket lives in the app-group container, so only the
//              app and its helper can reach it; no network port is opened. One JSON-RPC message per line, the
//              stdio framing the MCP spec says custom transports should reuse. ConnectorSocketHost (in the app)
//              accepts connections and answers each line through the same ConnectorServer, one call at a time
//              per connection. Path-length (sun_path, 104 bytes) and socket errors are structured and logged.
//              Pure Foundation + POSIX.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
//

import Foundation

struct ConnectorSocketError: Error, CustomStringConvertible {
    var code: String
    var detail: String
    var description: String { "\(code): \(detail)" }
}

enum ConnectorSocket {
    static let fileName = "mcp.sock"
    /// The helper's bundle id is the app's with this suffix (the signed helper target, later).
    static let helperSuffix = ".justscope-mcp"
    /// sun_path holds 104 bytes including the terminating NUL.
    static let maxPathBytes = 103

    /// The app group the app and its helper share: "group." + the app's bundle id (Config/Local.xcconfig; needs
    /// the App Groups capability in a signed build). Nil without a bundle id (an unsigned command-line build).
    static func appGroup(bundleID: String? = Bundle.main.bundleIdentifier) -> String? {
        guard var id = bundleID, !id.isEmpty else { return nil }
        if id.hasSuffix(helperSuffix) { id.removeLast(helperSuffix.count) }
        return "group." + id
    }

    /// The socket in the app-group container; nil when this build has no app group (unsigned builds).
    static func defaultPath() -> String? {
        guard let group = appGroup() else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent(fileName).path
    }

    private static func address(_ path: String) throws -> sockaddr_un {
        let bytes = Array(path.utf8)
        guard bytes.count <= maxPathBytes else {
            throw ConnectorSocketError(code: "path_too_long", detail: "socket path is \(bytes.count) bytes, the limit is \(maxPathBytes)")
        }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in bytes.enumerated() { raw[i] = b }
            raw[bytes.count] = 0
        }
        return addr
    }

    private static func newSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ConnectorSocketError(code: "socket_failed", detail: String(cString: strerror(errno))) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        return fd
    }

    /// Connects to the app. Fails at once (no waiting) when nothing listens there.
    static func connect(path: String) throws -> Int32 {
        var addr = try address(path)
        let fd = try newSocket()
        let r = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Foundation.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard r == 0 else {
            let e = errno
            close(fd)
            throw ConnectorSocketError(code: e == ENOENT || e == ECONNREFUSED ? "app_not_running" : "connect_failed",
                                       detail: "\(String(cString: strerror(e))) (errno \(e))")
        }
        return fd
    }

    /// Listens at `path`, replacing a stale socket left by an earlier run.
    static func listen(path: String) throws -> Int32 {
        var addr = try address(path)
        unlink(path)
        let fd = try newSocket()
        let r = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard r == 0, Foundation.listen(fd, 8) == 0 else {
            let e = errno
            close(fd)
            throw ConnectorSocketError(code: "listen_failed", detail: "\(String(cString: strerror(e))) (errno \(e))")
        }
        chmod(path, 0o600)
        return fd
    }

    /// Writes one message and its newline. False when the other side has gone.
    @discardableResult
    static func writeLine(_ fd: Int32, _ text: String) -> Bool {
        var bytes = Array(text.utf8)
        bytes.append(0x0A)
        var sent = 0
        while sent < bytes.count {
            let n = bytes[sent...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { return false }
            sent += n
        }
        return true
    }

    /// Gives up a read after `seconds` (0: wait forever).
    static func setReadTimeout(_ fd: Int32, seconds: Int) {
        var tv = timeval(tv_sec: seconds, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    }
}

/// Reads newline-delimited messages from a file descriptor (a socket or standard input).
final class ConnectorLineReader {
    private let fd: Int32
    private var buffer: [UInt8] = []
    /// A single message larger than this is refused (the connection is closed).
    static let maxLineBytes = 1 << 20

    init(fd: Int32) { self.fd = fd }

    /// The next line without its newline; nil at end of input, on a read error or timeout, or an oversized line.
    func next() -> String? {
        var chunk = [UInt8](repeating: 0, count: 16384)
        while true {
            if let nl = buffer.firstIndex(of: 0x0A) {
                let line = Array(buffer[..<nl])
                buffer.removeSubrange(...nl)
                return String(decoding: line, as: UTF8.self)
            }
            guard buffer.count <= Self.maxLineBytes else { return nil }
            let n = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { return nil }
            buffer.append(contentsOf: chunk[..<n])
        }
    }
}

/// The app's side: accepts the helpers' connections and answers each through the server.
final class ConnectorSocketHost {
    let path: String
    let server: ConnectorServer
    let log: (String) -> Void
    private var listenFD: Int32 = -1
    private let lock = NSLock()
    private var connections: [Int32] = []
    private var running = false

    init(path: String, server: ConnectorServer, log: @escaping (String) -> Void) {
        self.path = path
        self.server = server
        self.log = log
    }

    var connectionCount: Int { lock.lock(); defer { lock.unlock() }; return connections.count }

    func start() throws {
        listenFD = try ConnectorSocket.listen(path: path)
        running = true
        let fd = listenFD
        Thread.detachNewThread { [weak self] in self?.acceptLoop(fd) }
        log("connector: listening on the app-group socket (path \(path.utf8.count) of \(ConnectorSocket.maxPathBytes) bytes)")
    }

    /// Closes the socket and every connection (the helpers then answer "justScope isn't open").
    func stop() {
        lock.lock()
        running = false
        let open = connections
        connections = []
        lock.unlock()
        if listenFD >= 0 { close(listenFD); listenFD = -1 }
        for fd in open { shutdown(fd, SHUT_RDWR); close(fd) }
        unlink(path)
        log("connector: stopped listening, \(open.count) connection(s) closed")
    }

    private func acceptLoop(_ listenFD: Int32) {
        while true {
            let fd = accept(listenFD, nil, nil)
            if fd < 0 {
                if errno == EINTR { continue }
                lock.lock(); let still = running; lock.unlock()
                if still { log("connector: accept failed: \(String(cString: strerror(errno)))") }
                return
            }
            var on: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            lock.lock(); connections.append(fd); let count = connections.count; lock.unlock()
            log("connector: helper connected (\(count) open)")
            Thread.detachNewThread { [weak self] in self?.serve(fd) }
        }
    }

    private func serve(_ fd: Int32) {
        let reader = ConnectorLineReader(fd: fd)
        let session = ConnectorSession()
        while let line = reader.next() {
            if line.isEmpty { continue }
            let done = DispatchSemaphore(value: 0)
            var reply: String?
            Task {
                reply = await server.handle(line: line, session: session)
                done.signal()
            }
            done.wait()
            if let reply, !ConnectorSocket.writeLine(fd, reply) { break }
        }
        lock.lock()
        let wasOpen = connections.contains(fd)
        connections.removeAll { $0 == fd }
        let count = connections.count
        lock.unlock()
        if wasOpen { close(fd) }
        log("connector: helper disconnected client=\(session.client) (\(count) open)")
    }
}
