//
// File: DigiScope/DeviceWarnings.swift
// Description: Warnings shown on the live picture of both phones when the camera phone's state
//              threatens shooting or recording: too hot, battery low, storage low, a photo or video
//              that couldn't be saved, the camera paused by iOS, and frames a video skipped.
//              The camera phone computes them (DeviceWarningMonitor); RemoteState mirrors them.
//              Every change is written to the diagnostics log.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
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

    /// Kinds that make a long capture (video, stack, repeat) ask before starting when red.
    static let preflightKinds: Set<String> = ["thermal", "battery", "storage"]
}

extension RemoteState {
    /// The question to ask before `command` starts a video, a stack or a Repeat run while the
    /// camera phone has a red thermal, battery or storage warning; nil if it can go ahead.
    func preflightQuestion(for command: RemoteCommand) -> String? {
        let starts: Bool
        switch command {
        case .record(let start, _), .repeatRun(let start, _): starts = start
        case .shutter: starts = captureMode == .stack
        default: starts = false
        }
        guard starts,
              let blocking = warnings.first(where: { $0.level == .red && DeviceWarning.preflightKinds.contains($0.id) })
        else { return nil }
        switch blocking.id {
        case "thermal": return "Phone too hot – start anyway?"
        case "battery": return "Battery very low – start anyway?"
        default: return "Almost no storage left – start anyway?"
        }
    }
}

/// Camera phone (main thread): watches temperature, battery and storage, collects save failures,
/// camera interruptions and skipped video frames, and reports the current list on every change.
@MainActor
final class DeviceWarningMonitor {
    private let log = Logger(subsystem: "DigiScope", category: "warnings")
    private let onChange: ([DeviceWarning]) -> Void
    private var current: [String: DeviceWarning] = [:]
    private var observers: [NSObjectProtocol] = []
    private var storageTimer: Timer?

    /// Display order: red before amber, then by kind.
    private static let order = ["camera", "save", "thermal", "battery", "storage", "videoFrames"]

    init(onChange: @escaping ([DeviceWarning]) -> Void) {
        self.onChange = onChange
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
            set(DeviceWarning(id: "thermal", level: .red, text: "Phone too hot – camera may stop",
                              symbol: "thermometer.sun.fill", dismissible: false))
        case .serious:
            set(DeviceWarning(id: "thermal", level: .amber, text: "Phone hot – shade it or pause",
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
        guard level >= 0, !charging else {
            clear("battery")
            return
        }
        let percent = Int((level * 100).rounded())
        if percent < 10 {
            set(DeviceWarning(id: "battery", level: .red, text: "Battery \(percent)% – charge soon",
                              symbol: "battery.0percent", dismissible: false))
        } else if percent < 20 {
            set(DeviceWarning(id: "battery", level: .amber, text: "Battery \(percent)%",
                              symbol: "battery.25percent", dismissible: false))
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
            set(DeviceWarning(id: "storage", level: .red, text: "Storage almost full (\(free) free)",
                              symbol: "externaldrive.fill.badge.exclamationmark", dismissible: false))
        } else if bytes < 2_000_000_000 {
            set(DeviceWarning(id: "storage", level: .amber, text: "Storage low (\(free) free)",
                              symbol: "externaldrive.badge.exclamationmark", dismissible: false))
        } else {
            clear("storage")
        }
    }

    // MARK: Events

    /// A photo, video or timelapse could not be saved. Stays until dismissed.
    func saveFailed(_ text: String) {
        log.error("\(text, privacy: .public)")
        set(DeviceWarning(id: "save", level: .red, text: text,
                          symbol: "exclamationmark.triangle.fill", dismissible: true))
    }

    /// iOS paused the camera (nil = resumed).
    func cameraPaused(_ reason: AVCaptureSession.InterruptionReason?) {
        guard let reason else {
            clear("camera")
            return
        }
        set(DeviceWarning(id: "camera", level: .red, text: "Camera paused: \(Self.plain(reason))",
                          symbol: "video.slash.fill", dismissible: false))
    }

    /// After a recording: frames left out because the phone was busy.
    func videoSkipped(_ frames: Int) {
        guard frames > 2 else { return }
        set(DeviceWarning(id: "videoFrames", level: .amber, text: "Video skipped \(frames) frames – phone busy",
                          symbol: "film", dismissible: true))
    }

    func dismiss(_ id: String) {
        guard let warning = current[id], warning.dismissible else { return }
        clear(id)
    }

    // MARK: Bookkeeping

    private func set(_ warning: DeviceWarning) {
        guard current[warning.id] != warning else { return }
        current[warning.id] = warning
        CaptureDiagnostics.mark("warning \(warning.level.rawValue): \(warning.text)")
        publish()
    }

    private func clear(_ id: String) {
        guard let old = current.removeValue(forKey: id) else { return }
        CaptureDiagnostics.mark("warning cleared: \(old.text)")
        publish()
    }

    private func publish() {
        let list = current.values.sorted { a, b in
            if a.level != b.level { return a.level == .red }
            return (Self.order.firstIndex(of: a.id) ?? 99) < (Self.order.firstIndex(of: b.id) ?? 99)
        }
        onChange(list)
    }

    private static func size(_ bytes: Int64) -> String {
        bytes >= 1_000_000_000
            ? String(format: "%.1f GB", Double(bytes) / 1_000_000_000)
            : "\(bytes / 1_000_000) MB"
    }

    private static func plain(_ reason: AVCaptureSession.InterruptionReason) -> String {
        switch reason {
        case .videoDeviceNotAvailableInBackground: return "app in the background"
        case .audioDeviceInUseByAnotherClient, .videoDeviceInUseByAnotherClient: return "another app is using the camera"
        case .videoDeviceNotAvailableWithMultipleForegroundApps: return "another app is on screen too"
        case .videoDeviceNotAvailableDueToSystemPressure: return "phone too hot"
        @unknown default: return "by iOS"
        }
    }
}
