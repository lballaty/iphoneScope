//
// File: DigiScope/TransferSelfCheck.swift
// Description: Always-on self-checks for "Save photos on" (operator rule 2026-12-11 23:22: every defect leaves log
//              lines that show it from the log alone). Each check watches for a defect already seen once and logs
//              "transfer self-check FAILED: …" (error level in the always-on log) when it comes back:
//              - resend storm: 514 sends of one photo on 2026-12-11 (more than 20 sends in 60 s, or an item past
//                attempt 10);
//              - message loop: the phones answering each other's Photos-access messages (2026-12-11, 9dd1cef)
//                (more than 10 messages of one kind in 10 s; 60 for the status, which follows the queue);
//              - Photos prompt not from a user action: iOS refused within a second while 33 requests were in
//                flight (2026-12-11 18:01) (the system prompt asked without a Continue tap in the last 2 s).
//              Tools/DeviceTests/check-transfer-logs.py fails on any of these lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-11
//

import Foundation

final class TransferSelfCheck {
    static let shared = TransferSelfCheck()

    static let sendLimitPerMinute = 20
    static let attemptLimit = 10
    static let messageWindow: TimeInterval = 10
    static let messageLimit = 10
    static let statusMessageLimit = 60

    private let lock = NSLock()
    private var sends: [Date] = []
    private var stormReportedAt = Date.distantPast
    private var attemptReported: Set<String> = []
    private var messages: [String: [Date]] = [:]
    private var loopReportedAt: [String: Date] = [:]
    private var lastUserContinue: Date?

    /// Camera, any thread: an item starts sending (attempt counts from 1).
    /// Returns true when a check failed (logged).
    @discardableResult
    func sending(id: String, label: String, attempt: Int) -> Bool {
        let now = Date()
        lock.lock()
        sends = sends.filter { now.timeIntervalSince($0) < 60 } + [now]
        let count = sends.count
        let storm = count > Self.sendLimitPerMinute && now.timeIntervalSince(stormReportedAt) > 60
        if storm { stormReportedAt = now }
        let tooMany = attempt > Self.attemptLimit && attemptReported.insert(id).inserted
        lock.unlock()
        if storm {
            report("transfer self-check FAILED: \(count) sends in the last 60 s (limit \(Self.sendLimitPerMinute)): resend storm, the backoff is not holding")
        }
        if tooMany {
            report("transfer self-check FAILED: \(label) is on attempt \(attempt) (limit \(Self.attemptLimit)); last failure kept on the item")
        }
        return storm || tooMany
    }

    /// Either side, any thread: a transfer message is sent.
    @discardableResult
    func messageSent(_ message: TransferMessage) -> Bool {
        let kinds = [message.status != nil ? "status" : nil, message.setSettings != nil ? "setSettings" : nil,
                     message.ack != nil ? "ack" : nil, message.remoteAccess != nil ? "remoteAccess" : nil,
                     message.dismissReminder != nil ? "dismissReminder" : nil].compactMap { $0 }
        let now = Date()
        var reports: [(String, Int, Int)] = []
        lock.lock()
        for kind in kinds {
            let recent = (messages[kind] ?? []).filter { now.timeIntervalSince($0) < Self.messageWindow } + [now]
            messages[kind] = recent
            let limit = kind == "status" ? Self.statusMessageLimit : Self.messageLimit
            if recent.count > limit, now.timeIntervalSince(loopReportedAt[kind] ?? .distantPast) > Self.messageWindow {
                loopReportedAt[kind] = now
                reports.append((kind, recent.count, limit))
            }
        }
        lock.unlock()
        for (kind, count, limit) in reports {
            report("transfer self-check FAILED: \(count) '\(kind)' messages in \(Int(Self.messageWindow)) s (limit \(limit)): the phones may be answering each other in a loop")
        }
        return !reports.isEmpty
    }

    /// Remote, main: the user tapped Continue on the explanation before the system prompt.
    func userContinued() {
        lock.lock(); lastUserContinue = Date(); lock.unlock()
    }

    /// Remote, any thread: the system Photos prompt is about to be requested.
    @discardableResult
    func photosPromptRequested() -> Bool {
        lock.lock(); let last = lastUserContinue; lastUserContinue = nil; lock.unlock()
        if let last, Date().timeIntervalSince(last) <= 2 {
            report(String(format: "transfer self-check: Photos prompt asked %.2f s after the user's Continue (OK)", Date().timeIntervalSince(last)))
            return false
        }
        report("transfer self-check FAILED: the system Photos prompt was asked without the user's Continue in the last 2 s")
        return true
    }

    /// Set by the in-app self-test while it provokes the checks on purpose: its lines then say so, so a
    /// log checker never mistakes them for the defect.
    var testing = false

    private func report(_ line: String) {
        CaptureDiagnostics.mark(testing ? "transfer test: expected self-check line: \(line.replacingOccurrences(of: "FAILED", with: "fired"))" : line)
    }

    /// Test only: forgets everything (in-app self-test).
    func reset() {
        lock.lock()
        sends = []; stormReportedAt = .distantPast; attemptReported = []; messages = [:]; loopReportedAt = [:]; lastUserContinue = nil
        lock.unlock()
    }
}
