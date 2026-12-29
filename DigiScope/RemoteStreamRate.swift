//
// File: DigiScope/RemoteStreamRate.swift
// Description: The remote's side of the adaptive live picture (battery package 2026-12-27, research
//              RESEARCH-camera-link-display-power.md recommendation 4, folding in Light remote E6): the remote tells the
//              camera phone how many live pictures a second it wants — 12 while it is used (a command sent in the last
//              5 s, the loupe on, the focus helper run from here), 4 when idle, 1 after 2 min without a touch, 0 in the
//              background — and paces its acknowledgements to the same rate, so an older camera phone that can't read
//              the request sends fewer pictures too. Build 11 streamed 12 a second whenever a remote was connected,
//              looked at or not. Logged: each change of rate with why, and a resend every 10 s is silent.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/batterypackage)
// Created: 2026-12-27
//

import UIKit
import os

extension RemoteCommand {
    var isStreamRate: Bool { if case .setStreamRate = self { return true }; return false }

    /// A command the person sent from the remote (not the link's own bookkeeping).
    var countsAsRemoteUse: Bool {
        switch self {
        case .frameAck, .setStreamRate: return false
        default: return true
        }
    }
}

/// Main thread, except `ackRate` (any thread).
final class StreamRateRequester {
    /// The rate asked for, read by the link's queue to pace acknowledgements.
    let ackRate = OSAllocatedUnfairLock<Double>(initialState: StreamRate.active)

    private weak var link: RemoteLink?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var lastUse = Date()
    private var loupeOn = false
    private var inBackground = false
    /// The live picture is covered by a full-screen view on this remote (Review): nobody sees it, so none is asked for
    /// (battery package review 2026-12-27: it went on asking for 4 or 1 a second under Review).
    private var pictureCovered = false
    private var sent: Double?
    private var sentAt = Date.distantPast

    /// Remote side, when the link starts (main).
    func start(link: RemoteLink) {
        stop()
        self.link = link
        lastUse = Date()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.inBackground = true
            self?.update(reason: "app in the background")
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.inBackground = false
            self?.lastUse = Date()
            self?.update(reason: "app back")
        })
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.update(reason: nil) }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        sent = nil
        ackRate.withLock { $0 = StreamRate.active }
    }

    /// The person sent a command from the remote (main).
    func noteUse(_ command: RemoteCommand) {
        guard command.countsAsRemoteUse else { return }
        switch command {
        case .setPreviewLoupe(let on): loupeOn = on
        case .setPreviewLoupeArea(let on, _, _): loupeOn = on
        default: break
        }
        lastUse = Date()
        update(reason: "the remote was used")
    }

    /// A full-screen view (Review) covers the live picture, or is closed (main).
    func setPictureCovered(_ covered: Bool) {
        guard covered != pictureCovered else { return }
        pictureCovered = covered
        if !covered { lastUse = Date() }
        update(reason: covered ? "live picture covered (Review open)" : "live picture shown again")
    }

    /// A new connection: ask afresh (main).
    func connectionChanged() {
        sent = nil
        lastUse = Date()
        update(reason: "connected")
    }

    private func update(reason: String?) {
        guard let link, link.connectedPeer != nil, let state = link.remoteState else { return }
        let focusHere = state.scopeFocus?.owner == .remote
        let now = Date()
        let rate = StreamRate.requested(screenOn: !inBackground && !pictureCovered, inUse: loupeOn || focusHere,
                                        sinceTouch: now.timeIntervalSince(lastUse), light: LightRemote.isOn,
                                        lightCap: LightRemote.framesPerSecond)
        ackRate.withLock { $0 = rate }
        let changed = rate != sent
        guard changed || now.timeIntervalSince(sentAt) >= StreamRate.resendEvery else { return }
        if changed {
            let why = reason ?? (inBackground ? "app in the background" : pictureCovered ? "live picture covered"
                : loupeOn ? "loupe on" : focusHere ? "focus helper"
                : now.timeIntervalSince(lastUse) >= StreamRate.longIdleAfter ? "no touch for 2 min" : "idle")
            CaptureDiagnostics.mark(String(format: "live picture: asking the camera phone for %.0f a second (%@%@)", rate, why,
                                           LightRemote.isOn ? ", light remote" : ""))
        }
        sent = rate
        sentAt = now
        link.sendStreamRate(rate)
    }
}
