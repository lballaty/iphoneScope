//
// File: DigiScope/DeviceWarnings.swift
// Description: Warnings shown on the live picture of both phones when the camera phone's state
//              threatens shooting or recording: too hot, battery low, storage low, a photo or video
//              that couldn't be saved, the camera paused by iOS, frames a video skipped, a very dark
//              picture explained by a setting, and a live picture that updates slowly (long shutter).
//              The camera phone computes them (DeviceWarningMonitor); RemoteState mirrors them.
//              Every change is written to the diagnostics log.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): very dark picture and slow live picture notes
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): no start question when the shutter stops a long stack
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery): OwnBatteryMonitor publishes the Remote battery ring's reading (E5)
//               the Mac remote's own battery from macOS (no warning on mains power or without a battery)
//

import AVFoundation
import Foundation
import UIKit
import os

enum WarningLevel: String, Codable {
    case amber
    case red
}

struct DeviceWarning: Codable, Equatable, Identifiable {
    /// Stable per kind: "thermal", "battery", "storage", "camera", "save", "videoFrames".
    var id: String
    var level: WarningLevel
    var text: String
    var symbol: String
    var dismissible: Bool
    /// What the user can do about it, shown when the warning is tapped.
    var tips: [String]? = nil
    /// `text` in English for the log. `text` and `tips` are in the camera phone's language (Build 7: they travel
    /// to the remote as text, so a remote on an older build still reads them). Nil from an older camera phone.
    var englishText: String? = nil

    /// The text for the log: English when known.
    var logText: String { englishText ?? text }

    /// Kinds that make a long capture (video, stack, repeat) ask before starting when red.
    static let preflightKinds: Set<String> = ["thermal", "battery", "storage"]

    /// Amber from 30% (operator request 2026-12-10: a battery warning with suggestions to slow
    /// the drain, early enough for them to help), red below 10%. Nil while charging or above 30%.
    static func battery(id: String, label: LocalizedStringResource, level: Float, charging: Bool,
                        tips: [LocalizedStringResource]) -> DeviceWarning? {
        guard level >= 0, !charging else { return nil }
        let percent = Int((level * 100).rounded())
        if percent < 10 {
            return DeviceWarning(id: id, level: .red, shown: "\(label) \(percent)% – charge soon. Tap for tips",
                                 symbol: "battery.0percent", dismissible: false, tips: tips)
        } else if percent < 30 {
            return DeviceWarning(id: id, level: .amber, shown: "\(label) \(percent)% – tap for tips to save power",
                                 symbol: "battery.25percent", dismissible: false, tips: tips)
        }
        return nil
    }

    private static var lowPowerTip: [LocalizedStringResource] {
        ProcessInfo.processInfo.isLowPowerModeEnabled ? [] : ["Turn on Low Power Mode (Settings → Battery)."]
    }

    /// Camera phone, most power first (iPhone 12 load tests 2026-12-10: Enhanced view ≈ 35% of a
    /// processor core, live picture to the remote ≈ 10–25%, camera alone 2–7%).
    static var cameraBatteryTips: [LocalizedStringResource] {
        ["Set the view to Original – the Enhanced view uses the most power. Photos keep their adjustments.",
         "Lock the remote phone while you wait – sending it the live picture uses power."]
        + lowPowerTip
        + ["Keep the phone out of the sun – a hot phone uses more power.",
           "For long sessions, plug in a power bank."]
    }

    /// Remote phone (its own battery).
    /// The Mac remote's tips (its own battery).
    static var macBatteryTips: [LocalizedStringResource] {
        ["Plug in the Mac's power adapter.",
         "Turn the screen brightness down.",
         "Set this Mac's picture to Original – that also saves the camera phone's battery."]
    }

    static var remoteBatteryTips: [LocalizedStringResource] {
        ["Turn the screen brightness down.",
         "Lock this phone while you wait – the camera phone keeps working on its own."]
        + lowPowerTip
        + ["Set this phone's picture to Original – that also saves the camera phone's battery.",
           "For long sessions, plug in a power bank."]
    }
}

extension DeviceWarning {
    /// A warning in this phone's language, with its English text for the log. (A literal given as `text:` would
    /// pick the memberwise String initializer and not be translatable; hence the label `shown:`.)
    init(id: String, level: WarningLevel, shown text: LocalizedStringResource, symbol: String, dismissible: Bool,
         tips: [LocalizedStringResource]? = nil) {
        self.init(id: id, level: level, text: text.shown, symbol: symbol, dismissible: dismissible,
                  tips: tips?.map(\.shown), englishText: text.english)
    }
}

/// Remote phone: watches its own battery (the camera phone's warnings arrive in RemoteState).
@MainActor
final class OwnBatteryMonitor: ObservableObject {
    @Published private(set) var warning: DeviceWarning?
    /// The Remote battery ring's reading (RemoteBattery.swift, E5); nil on a Mac without a battery (no Remote ring).
    /// A Mac reads it from the start, so a Mac without a battery never shows the ring for a moment.
    @Published private(set) var reading: RemoteBattery.Reading? =
        DeviceKind.isMac ? RemoteBattery.mac(MacPower.reading()) : .unavailable(.unknown)
    private var observers: [NSObjectProtocol] = []
    /// Mac: macOS's power source, read once a minute (UIDevice reports a Mac as "1%, full"); the last reading logged.
    private var macTimer: Timer?
    private var lastMacReading: MacPowerRule.Reading?

    func start() {
        guard observers.isEmpty else { return }
        UIDevice.current.isBatteryMonitoringEnabled = true
        let center = NotificationCenter.default
        let names: [Notification.Name] = [UIDevice.batteryLevelDidChangeNotification,
                                          UIDevice.batteryStateDidChangeNotification,
                                          .NSProcessInfoPowerStateDidChange]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
        if DeviceKind.isMac {
            macTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
        update()
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        macTimer?.invalidate()
        macTimer = nil
    }

    private func update() {
        if DeviceKind.isMac, CaptureDiagnostics.fakeBattery == nil { return updateMac() }
        let device = UIDevice.current
        let level = CaptureDiagnostics.fakeBattery.map { Float($0) / 100 } ?? device.batteryLevel
        let charging = CaptureDiagnostics.fakeBattery == nil
            && (device.batteryState == .charging || device.batteryState == .full)
        let ring = RemoteBattery.own(level: level)
        if ring != reading { reading = ring }
        let next = DeviceWarning.battery(id: "remoteBattery", label: LocalizedStringResource("This phone's battery", comment: "Battery warning on the remote: its own battery"), level: level,
                                         charging: charging, tips: DeviceWarning.remoteBatteryTips)
        guard next != warning else { return }
        if let next {
            CaptureDiagnostics.mark("warning \(next.level.rawValue): \(next.logText)")
        } else if let old = warning {
            CaptureDiagnostics.mark("warning cleared: \(old.logText)")
        }
        warning = next
    }

    /// The Mac remote: a warning only on battery power and low; none on mains power or without a battery.
    private func updateMac() {
        let reading = MacPower.reading()
        if reading != lastMacReading {
            CaptureDiagnostics.mark(MacPowerRule.logText(reading) + (lastMacReading == nil ? " (remote opened)" : " (changed)"))
            lastMacReading = reading
        }
        let ring = RemoteBattery.mac(reading)
        if ring != self.reading { self.reading = ring }
        let next = MacPowerRule.warningInput(reading).flatMap { input in
            DeviceWarning.battery(id: "remoteBattery", label: LocalizedStringResource("This Mac's battery", comment: "Battery warning on the Mac remote: its own battery"),
                                  level: input.level, charging: input.charging, tips: DeviceWarning.macBatteryTips)
        }
        guard next != warning else { return }
        if let next {
            CaptureDiagnostics.mark("warning \(next.level.rawValue): \(next.logText)")
        } else if let old = warning {
            CaptureDiagnostics.mark("warning cleared: \(old.logText)")
        }
        warning = next
    }
}

extension RemoteState {
    /// The question to ask before `command` starts a video, a stack or a Repeat run while the
    /// camera phone has a red thermal, battery or storage warning; nil if it can go ahead.
    /// In English: the log and the assistants (Siri phrases are not translated yet) use it.
    func preflightQuestion(for command: RemoteCommand) -> String? {
        switch preflightKind(for: command) {
        case nil: return nil
        case "thermal": return "Phone too hot – start anyway?"
        case "battery": return "Battery very low – start anyway?"
        default: return "Almost no storage left – start anyway?"
        }
    }

    /// The same question on screen, in the phone's language.
    func shownPreflightQuestion(for command: RemoteCommand) -> LocalizedStringResource? {
        switch preflightKind(for: command) {
        case nil: return nil
        case "thermal": return LocalizedStringResource("Phone too hot – start anyway?", comment: "Asked before a video, stack or Repeat run")
        case "battery": return LocalizedStringResource("Battery very low – start anyway?", comment: "Asked before a video, stack or Repeat run")
        default: return LocalizedStringResource("Almost no storage left – start anyway?", comment: "Asked before a video, stack or Repeat run")
        }
    }

    /// The red warning that makes `command` ask first ("thermal", "battery", "storage"), or nil.
    private func preflightKind(for command: RemoteCommand) -> String? {
        let starts: Bool
        switch command {
        case .record(let start, _), .repeatRun(let start, _): starts = start
        // A press during a long stack stops it (build 5): never ask "start anyway?" then, or a "no"
        // would leave the stack running on a hot, flat or full phone.
        case .shutter: starts = (captureMode == .stack && isLongStacking != true) || captureMode == .lucky
        default: starts = false
        }
        guard starts,
              let blocking = warnings.first(where: { $0.level == .red && DeviceWarning.preflightKinds.contains($0.id) })
        else { return nil }
        return blocking.id
    }
}

/// Camera phone (main thread): watches temperature, battery and storage, collects save failures,
/// camera interruptions and skipped video frames, and reports the current list on every change.
@MainActor
final class DeviceWarningMonitor {
    private let log = Logger(subsystem: "DigiScope", category: "warnings")
    private let onChange: ([DeviceWarning]) -> Void
    private let onUnpluggedBattery: (Int?) -> Void
    private var current: [String: DeviceWarning] = [:]
    private var observers: [NSObjectProtocol] = []
    private var storageTimer: Timer?

    /// Display order: red before amber, then by kind.
    private static let order = ["camera", "save", "thermal", "battery", "storage", "videoFrames", "dark", "slowView"]

    init(onChange: @escaping ([DeviceWarning]) -> Void, onUnpluggedBattery: @escaping (Int?) -> Void) {
        self.onChange = onChange
        self.onUnpluggedBattery = onUnpluggedBattery
    }

    func start() {
        guard observers.isEmpty else { return }
        UIDevice.current.isBatteryMonitoringEnabled = true
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateThermal() }
            },
            center.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateBattery() }
            },
            center.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateBattery() }
            },
            // The Low Power Mode tip is only offered while it is off.
            center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateBattery() }
            },
        ]
        storageTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkStorage() }
        }
        updateThermal()
        updateBattery()
        checkStorage()
    }

    // MARK: Conditions

    private func updateThermal() {
        let state = CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState
        switch state {
        case .critical:
            set(DeviceWarning(id: "thermal", level: .red,
                              shown: "Phone too hot – camera may stop. Enhanced view off; photos still enhanced",
                              symbol: "thermometer.sun.fill", dismissible: false))
        case .serious:
            // CameraModel.pausesViewEnhancement: the live views show the original while hot.
            set(DeviceWarning(id: "thermal", level: .amber,
                              shown: "Phone hot – Enhanced view off to cool it; photos still enhanced",
                              symbol: "thermometer.sun", dismissible: false))
        default:
            clear("thermal")
        }
    }

    private func updateBattery() {
        let device = UIDevice.current
        let level = CaptureDiagnostics.fakeBattery.map { Float($0) / 100 } ?? device.batteryLevel
        let charging = CaptureDiagnostics.fakeBattery == nil
            && (device.batteryState == .charging || device.batteryState == .full)
        onUnpluggedBattery(level >= 0 && !charging ? Int((level * 100).rounded()) : nil)
        // "Camera phone" so the remote, which also watches its own battery, can tell them apart.
        if let warning = DeviceWarning.battery(id: "battery", label: LocalizedStringResource("Camera phone battery", comment: "Battery warning: the camera phone's battery"), level: level,
                                               charging: charging, tips: DeviceWarning.cameraBatteryTips) {
            set(warning)
        } else {
            clear("battery")
        }
    }

    /// Free space for photos and videos. Also called before starting a video, stack or Repeat run.
    func checkStorage() {
        let bytes: Int64
        if let fake = CaptureDiagnostics.fakeStorageMB {
            bytes = Int64(fake) * 1_000_000
        } else {
            let home = URL(fileURLWithPath: NSHomeDirectory())
            guard let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
                  let available = values.volumeAvailableCapacityForImportantUsage else {
                log.error("Free storage could not be read")
                return
            }
            bytes = available
        }
        let free = Self.size(bytes)
        if bytes < 500_000_000 {
            set(DeviceWarning(id: "storage", level: .red, shown: "Storage almost full (\(free) free)",
                              symbol: "externaldrive.fill.badge.exclamationmark", dismissible: false))
        } else if bytes < 2_000_000_000 {
            set(DeviceWarning(id: "storage", level: .amber, shown: "Storage low (\(free) free)",
                              symbol: "externaldrive.badge.exclamationmark", dismissible: false))
        } else {
            clear("storage")
        }
    }

    // MARK: Events

    /// A photo, video or timelapse could not be saved. Stays until dismissed.
    func saveFailed(_ text: LocalizedStringResource) {
        log.error("\(text.english, privacy: .public)")
        set(DeviceWarning(id: "save", level: .red, shown: text,
                          symbol: "exclamationmark.triangle.fill", dismissible: true))
    }

    /// iOS paused the camera (nil = resumed).
    func cameraPaused(_ reason: AVCaptureSession.InterruptionReason?) {
        guard let reason else {
            clear("camera")
            return
        }
        set(DeviceWarning(id: "camera", level: .red, shown: "Camera paused: \(Self.plain(reason))",
                          symbol: "video.slash.fill", dismissible: false))
    }

    /// After a recording: frames left out because the phone was busy.
    func videoSkipped(_ frames: Int) {
        guard frames > 2 else { return }
        set(DeviceWarning(id: "videoFrames", level: .amber, shown: "Video skipped \(frames) frames – phone busy",
                          symbol: "film", dismissible: true))
    }

    // One note for a dark picture, from two checks (worker-logging, 2026-12-12; they must not double up):
    // the meter check (worker-steady ef9f8e4: manual or locked exposure far below what the camera's meter
    // asks, from exposureTargetOffset) and the brightness check (CameraPictureChecks: the picture very dark
    // and a setting explains it). The meter's text wins: it says exactly why and how far; the brightness
    // check covers what the meter can't see (a negative EV in auto). Dismissed, it stays away until
    // neither applies.
    private var meterNote: (stops: Int, locked: Bool)?
    private var darkCause: LocalizedStringResource?
    /// The cause in English, to tell a change of cause from the same cause again.
    private var darkCauseKey: String?
    private var darkCauseSince = Date.distantPast
    private var darkDismissed = false
    /// The very-dark text waits this long before it shows, so the meter check (once a second, 2 s to decide)
    /// can speak first: device test 2026-12-12 showed "Picture very dark – manual …" replaced a second later by
    /// the meter's text, one note changing its words in front of the user.
    static let darkNoteDelay = 3.0

    /// The live picture is very dark and a setting explains it ("EV −3, exposure locked"); nil: not.
    func pictureDark(_ cause: LocalizedStringResource?) {
        let key = cause?.english
        if key != darkCauseKey { darkCauseSince = Date() }
        darkCauseKey = key
        darkCause = cause
        updateDarkNote()
        if cause != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.darkNoteDelay + 0.1) { [weak self] in
                MainActor.assumeIsolated { self?.updateDarkNote() }
            }
        }
    }

    /// Manual or locked exposure far darker than the camera's meter (stops below it), or nil when it isn't.
    /// Low-light investigation 2026-12-11 (worker-steady): a daylight manual exposure (ISO 32-33) was restored
    /// at every launch and photos at dusk came out ~7 stops darker than Auto would give, with nothing on
    /// screen saying so.
    func exposureFarFromMeter(stopsBelow: Int?, locked: Bool) {
        meterNote = stopsBelow.map { ($0, locked) }
        updateDarkNote()
    }

    private func updateDarkNote() {
        guard meterNote != nil || darkCause != nil else {
            darkDismissed = false
            clear("dark")
            return
        }
        guard !darkDismissed else { return }
        if let meter = meterNote {
            let text: LocalizedStringResource = meter.locked ? "Locked exposure is \(meter.stops) stops darker than the meter"
                : "Manual exposure is \(meter.stops) stops darker than the meter"
            set(DeviceWarning(id: "dark", level: .amber, shown: text,
                              symbol: "sun.min", dismissible: true,
                              tips: ["For a brighter picture, tap Auto on the Expo tab.",
                                     meter.locked ? "The exposure was locked in brighter light."
                                                  : "A shutter and ISO set for daylight are far too dark at dusk or at night.",
                                     "If you want it dark on purpose, dismiss this."]))
        } else if let cause = darkCause, Date().timeIntervalSince(darkCauseSince) >= Self.darkNoteDelay {
            set(DeviceWarning(id: "dark", level: .amber, shown: "Picture very dark – \(cause)",
                              symbol: "moon.haze", dismissible: true,
                              tips: ["Set EV back towards 0 (Expo).", "Tap Auto in Expo to let the camera expose again.",
                                     "With manual exposure, use a longer shutter or a higher ISO.",
                                     "If you want it dark on purpose, dismiss this."]))
        }
    }

    /// The live picture updates slowly: a long shutter (1/4 s or longer) or a low frame rate; nil clears.
    /// Amber, compact (lead addition 2026-12-11 18:17: a 1 s shutter smeared the live picture unexplained).
    func liveViewSlow(_ text: LocalizedStringResource?) {
        guard let text else {
            clear("slowView")
            return
        }
        set(DeviceWarning(id: "slowView", level: .amber, shown: text, symbol: "tortoise", dismissible: true,
                          tips: ["Each live frame waits for the shutter: a shorter shutter (Expo) makes it smooth again.",
                                 "Photos are not affected by this."]))
    }

    func dismiss(_ id: String) {
        guard let warning = current[id], warning.dismissible else { return }
        if id == "dark" { darkDismissed = true }
        clear(id)
    }

    // MARK: Bookkeeping

    private func set(_ warning: DeviceWarning) {
        guard current[warning.id] != warning else { return }
        current[warning.id] = warning
        CaptureDiagnostics.mark("warning \(warning.level.rawValue): \(warning.logText)")
        publish()
    }

    private func clear(_ id: String) {
        guard let old = current.removeValue(forKey: id) else { return }
        CaptureDiagnostics.mark("warning cleared: \(old.logText)")
        publish()
    }

    private func publish() {
        let list = current.values.sorted { a, b in
            if a.level != b.level { return a.level == .red }
            return (Self.order.firstIndex(of: a.id) ?? 99) < (Self.order.firstIndex(of: b.id) ?? 99)
        }
        onChange(list)
    }

    /// "1.5 GB", "800 MB": in the phone's number format and units.
    private static func size(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file))
    }

    private static func plain(_ reason: AVCaptureSession.InterruptionReason) -> LocalizedStringResource {
        switch reason {
        case .videoDeviceNotAvailableInBackground: return LocalizedStringResource("app in the background", comment: "Why the camera paused")
        case .audioDeviceInUseByAnotherClient, .videoDeviceInUseByAnotherClient:
            return LocalizedStringResource("another app is using the camera", comment: "Why the camera paused")
        case .videoDeviceNotAvailableWithMultipleForegroundApps: return LocalizedStringResource("another app is on screen too", comment: "Why the camera paused")
        case .videoDeviceNotAvailableDueToSystemPressure: return LocalizedStringResource("phone too hot", comment: "Why the camera paused")
        @unknown default: return LocalizedStringResource("by iOS", comment: "Why the camera paused: iOS paused it, no reason given")
        }
    }
}
