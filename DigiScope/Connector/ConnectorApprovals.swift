//
// File: DigiScope/Connector/ConnectorApprovals.swift
// Description: The local connector's approval queue and request history (Design/Mac-Local-Connector.md §4.2), free of
//              UI so the Mac checks drive it:
//              - ConnectorApprovalQueue: an "asks" call waits here until the user answers Allow or Don't allow in
//                the app. One request is shown at a time, the others wait in order. Each shown request has its own
//                time limit (60 s in the app), and no answer counts as Don't allow. Stop answers every waiting
//                request as refused. Every request, answer, time-out and Stop writes an always-on line.
//              - ConnectorCallRecord / ConnectorRecentCalls: the last 20 calls (time, assistant, tool, decision,
//                result) for the app's connector screen; photo ids are never kept.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06)
// Created: 2026-12-15
//

import Foundation

/// What the user is asked: which assistant wants to do what, to which photo.
struct ConnectorApprovalRequest: Equatable {
    var id: Int = 0
    var client: String
    var tool: String
    /// The photo as the user knows it (when it was taken, its size; the app formats them), never its id.
    var photoTaken: Date?
    var photoWidth: Int
    var photoHeight: Int
    /// The first characters of the photo id, for the log only.
    var photoRef: String
}

enum ConnectorApprovalOutcome: Equatable {
    case allowed
    case refused
    case timedOut
    case stopped
    /// The request could not be put to the user (for example, no such photo).
    case failed(code: String, message: String)

    var logText: String {
        switch self {
        case .allowed: return "asked:allowed"
        case .refused: return "asked:refused"
        case .timedOut: return "asked:timeout"
        case .stopped: return "asked:stopped"
        case .failed: return "asks"
        }
    }
}

final class ConnectorApprovalQueue {
    /// How long the shown request waits for an answer.
    let timeout: TimeInterval
    let log: (String) -> Void
    /// Called (on any thread) whenever the shown request or the waiting count changes.
    var onChange: (() -> Void)?

    private struct Pending {
        var request: ConnectorApprovalRequest
        var continuation: CheckedContinuation<ConnectorApprovalOutcome, Never>
        var shownAt: Date?
    }
    private let lock = NSLock()
    private var queue: [Pending] = []
    private var nextID = 1

    init(timeout: TimeInterval, log: @escaping (String) -> Void) {
        self.timeout = timeout
        self.log = log
    }

    /// The request shown now, and how many wait behind it.
    var current: ConnectorApprovalRequest? { lock.lock(); defer { lock.unlock() }; return queue.first?.request }
    var waiting: Int { lock.lock(); defer { lock.unlock() }; return max(0, queue.count - 1) }
    /// When the shown request times out (for the countdown).
    var currentDeadline: Date? {
        lock.lock(); defer { lock.unlock() }
        return queue.first?.shownAt.map { $0.addingTimeInterval(timeout) }
    }

    /// Waits for the user's answer to this request.
    func ask(_ request: ConnectorApprovalRequest) async -> ConnectorApprovalOutcome {
        await withCheckedContinuation { (c: CheckedContinuation<ConnectorApprovalOutcome, Never>) in
            lock.lock()
            var r = request
            r.id = nextID
            nextID += 1
            queue.append(Pending(request: r, continuation: c, shownAt: nil))
            let position = queue.count
            lock.unlock()
            log("connector: approval asked #\(r.id) \(r.tool) client=\(r.client) photo=\(r.photoRef)" + (position > 1 ? " (waits behind \(position - 1))" : ""))
            showNextIfIdle()
        }
    }

    /// The user's answer to the request shown now (ignored when `id` is no longer shown).
    func answer(id: Int, allowed: Bool) {
        finishCurrent(id: id, allowed ? .allowed : .refused)
    }

    /// Stop: every request shown or waiting is answered as refused (stopped). Returns how many.
    @discardableResult
    func stopAll() -> Int {
        lock.lock()
        let all = queue
        queue = []
        lock.unlock()
        for p in all { p.continuation.resume(returning: .stopped) }
        log("connector: Stop: \(all.count) approval(s) answered as refused")
        onChange?()
        return all.count
    }

    private func showNextIfIdle() {
        lock.lock()
        guard var first = queue.first, first.shownAt == nil else { lock.unlock(); onChange?(); return }
        first.shownAt = Date()
        queue[0] = first
        let id = first.request.id
        let waiting = queue.count - 1
        lock.unlock()
        log("connector: approval shown #\(id) \(first.request.tool) client=\(first.request.client)" + (waiting > 0 ? ", \(waiting) waiting" : ""))
        onChange?()
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
            self?.finishCurrent(id: id, .timedOut)
        }
    }

    private func finishCurrent(id: Int, _ outcome: ConnectorApprovalOutcome) {
        lock.lock()
        guard let first = queue.first, first.request.id == id else { lock.unlock(); return }
        queue.removeFirst()
        lock.unlock()
        let waited = first.shownAt.map { String(format: "%.1f", Date().timeIntervalSince($0)) } ?? "?"
        let word = outcome == .allowed ? "allowed" : outcome == .timedOut ? "timed out (no answer counts as Don't allow)" : "not allowed"
        log("connector: approval #\(id) \(first.request.tool) client=\(first.request.client) \(word) after \(waited) s")
        first.continuation.resume(returning: outcome)
        showNextIfIdle()
    }
}

/// One call, as the connector screen lists it.
struct ConnectorCallRecord: Equatable {
    var time: Date
    var client: String
    var tool: String
    /// "ran", "refused:<code>", "asked:allowed", "asked:refused", "asked:timeout", "asked:stopped".
    var decision: String
    /// "ok" or "error:<code>".
    var result: String
}

/// The last calls, newest first.
struct ConnectorRecentCalls {
    static let limit = 20
    private(set) var items: [ConnectorCallRecord] = []

    mutating func add(_ record: ConnectorCallRecord) {
        items.insert(record, at: 0)
        if items.count > Self.limit { items.removeLast(items.count - Self.limit) }
    }
}
