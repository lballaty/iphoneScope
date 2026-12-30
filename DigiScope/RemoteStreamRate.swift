//
// File: DigiScope/RemoteStreamRate.swift
// Description: The remote's side of the adaptive live picture (battery package 2026-12-27, research
//              RESEARCH-camera-link-display-power.md recommendation 4, folding in Light remote E6): the remote tells the
//              camera phone how many live pictures a second it wants and paces its acknowledgements to the same rate,
//              so an older camera phone that can't read the request sends fewer pictures too. Build 11 streamed 12 a
//              second whenever a remote was connected, looked at or not. The rule is StreamRate.decide
//              (BatteryPolicy.swift): 12 while a focus overlay is shown here (peaking, the loupe and its focus aid,
//              the focus helper running on either phone), within 20 s of a touch, or within 20 s of the picture itself
//              changing (PictureActivity, up to 10 min after a touch); 4 otherwise, 1 after 2 min with no touch and no
//              change, 0 in the background or under Review. Logged: each change of rate with why ("live picture:
//              asking the camera phone for …"); a resend every 10 s is silent.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/batterypackage)
// Created: 2026-12-27
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/focusstreamrate): field report 2026-12-29 ("impossible to focus the scope": turning the scope's
//              knob is no touch on the remote, so the picture fell to 4 then 1 a second while focusing). Now peaking
//              and the focus helper (either owner) count as in use, the touch hold is 20 s, local touches (tabs, full
//              screen, peaking) count, and a changing picture keeps the full rate; each picture's grey copy is made on
//              the link's queue (PictureThumbnail) and its cost is logged with the rate change it causes. Operator
//              2026-12-30: peaking, the focus assistant or the loupe on never lets the rate drop, and the switch
//              "Save battery: slower live picture when idle" (IdleSlowdown, on by default) turns the slowdown off.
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

/// The remote's switch "Save battery: slower live picture when idle" (⋯ → Screen and power; operator 2026-12-30: "there
/// should be a way to disable it by the user"). On by default; off asks for the full rate always (none still in the
/// background or under Review). Stored per remote device like Light remote. Logged at start and when switched.
enum IdleSlowdown {
    static let key = "remoteIdleSlowdown"

    private static let cached = OSAllocatedUnfairLock<Bool?>(initialState: nil)

    /// On or off (any thread; read once from the settings, then kept).
    static var isOn: Bool {
        if let v = cached.withLock({ $0 }) { return v }
        let stored = UserDefaults.standard.object(forKey: key) as? Bool
        let on = stored ?? true
        cached.withLock { $0 = on }
        CaptureDiagnostics.mark("slower live picture when idle: \(on ? "on" : "off") (\(stored == nil ? "default" : "chosen"))")
        return on
    }

    /// Main: the switch on the remote.
    static func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: key)
        cached.withLock { $0 = on }
        CaptureDiagnostics.mark("slower live picture when idle: \(on ? "on" : "off") (switched on the remote; \(on ? "fewer pictures while nobody uses the remote and the picture is still" : "always the full rate"))")
    }
}

/// The received picture's 48 x 64 grey copy for PictureActivity, made on the link's queue (any thread).
enum PictureThumbnail {
    /// The signature of `image`, and the seconds it took; nil if no copy could be made.
    static func signature(of image: CGImage) -> (signature: PictureActivity.Signature, seconds: Double)? {
        let start = CACurrentMediaTime()
        let w = PictureActivity.width, h = PictureActivity.height
        var grey = [UInt8](repeating: 0, count: w * h)
        let drawn = grey.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            // Medium interpolation averages the pixels under each copy pixel, so JPEG and sensor noise mostly cancel.
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn, let signature = PictureActivity.signature(grey: grey, sourceWidth: image.width, sourceHeight: image.height)
        else { return nil }
        return (signature, CACurrentMediaTime() - start)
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
    /// Focus peaking shown on this remote's picture (its own switch, RemoteScreen).
    private var peakingShown = false
    private var inBackground = false
    /// The live picture is covered by a full-screen view on this remote (Review): nobody sees it, so none is asked for
    /// (battery package review 2026-12-27: it went on asking for 4 or 1 a second under Review).
    private var pictureCovered = false
    /// Is the received picture changing (feat/focusstreamrate)?
    private var activity = PictureActivity()
    /// The grey copies' cost since the last rate change, for the log.
    private var checkSeconds = 0.0
    private var checkCount = 0
    private var sent: Double?
    private var sentAt = Date.distantPast

    /// Remote side, when the link starts (main).
    func start(link: RemoteLink) {
        stop()
        self.link = link
        lastUse = Date()
        _ = IdleSlowdown.isOn   // logs the setting once per launch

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
        activity.reset()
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

    /// A touch on this remote that sends nothing to the camera phone (a tab, full screen, peaking) (main).
    func noteLocalTouch(_ what: String) {
        lastUse = Date()
        update(reason: "the remote was used: \(what)")
    }

    /// Focus peaking shown on this remote's picture, or hidden (main).
    func setPeakingShown(_ shown: Bool) {
        guard shown != peakingShown else { return }
        peakingShown = shown
        lastUse = Date()
        update(reason: shown ? "peaking shown" : "peaking hidden")
    }

    /// The switch "Save battery: slower live picture when idle" changed (main).
    func idleSlowdownChanged() {
        lastUse = Date()
        update(reason: IdleSlowdown.isOn ? "slower live picture when idle switched on" : "slower live picture when idle switched off")
    }

    /// A received picture's grey copy and what it cost to make (main).
    func notePicture(_ signature: PictureActivity.Signature, seconds: Double) {
        checkSeconds += seconds
        checkCount += 1
        let now = Date()
        guard activity.feed(signature, at: now) else { return }
        // A change only matters when it lifts the rate; the 1 s timer lets the rate fall again.
        if (sent ?? 0) < StreamRate.active { update(reason: nil) }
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
        activity.reset()
        update(reason: "connected")
    }

    private func update(reason: String?) {
        guard let link, link.connectedPeer != nil, let state = link.remoteState else { return }
        // The focus helper shows its readout on both phones whichever runs it: someone is focusing.
        let focusHelper = state.scopeFocus != nil
        let now = Date()
        let decision = StreamRate.decide(screenOn: !inBackground && !pictureCovered,
                                         inUse: loupeOn || peakingShown || focusHelper,
                                         sinceTouch: now.timeIntervalSince(lastUse),
                                         sincePictureChange: activity.sinceChange(at: now),
                                         slowWhenIdle: IdleSlowdown.isOn,
                                         light: LightRemote.isOn, lightCap: LightRemote.framesPerSecond)
        let rate = decision.rate
        ackRate.withLock { $0 = rate }
        let changed = rate != sent
        guard changed || now.timeIntervalSince(sentAt) >= StreamRate.resendEvery else { return }
        if changed {
            let why: String
            if inBackground { why = "app in the background" }
            else if pictureCovered { why = "live picture covered" }
            else if decision.why == .overlay {
                let shown = [loupeOn ? "loupe" : nil, peakingShown ? "peaking" : nil, focusHelper ? "focus helper" : nil]
                    .compactMap { $0 }.joined(separator: ", ")
                why = "shown: \(shown)" + (reason.map { "; \($0)" } ?? "")
            } else if decision.why == .pictureChanging {
                let d = activity.lastDifference
                why = String(format: "%@; picture difference %.1f, sharpness change %.0f%%, check %.2f ms a picture",
                             decision.why.text, d.mean, d.sharpness * 100,
                             checkCount > 0 ? checkSeconds / Double(checkCount) * 1000 : 0)
            } else {
                why = reason ?? decision.why.text
            }
            CaptureDiagnostics.mark(String(format: "live picture: asking the camera phone for %.0f a second (%@%@)", rate, why,
                                           LightRemote.isOn ? ", light remote" : ""))
            checkSeconds = 0
            checkCount = 0
        }
        sent = rate
        sentAt = now
        link.sendStreamRate(rate)
    }
}
