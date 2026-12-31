// File: Tools/MacConnector/WireMirror.swift
// Description: The link messages the Mac connector reads and writes, as Codable mirrors of the app's own types.
//              The app's types live in UIKit/SwiftUI files that cannot be built on the Mac, so only what the
//              shared handlers (DigiScope/AssistantControl.swift) use is mirrored here, with the app's exact
//              case names, labels and field names: Swift's Codable then produces and reads the same JSON as
//              the app (Design/Link-Transports.md, "Wire format"). Unknown fields in the camera's state are
//              ignored, as older builds do. check-wire-contract.py compares every name here with the app's
//              declarations (RemoteLink.swift, Setups.swift, DeviceWarnings.swift, SceneMotionDetector.swift,
//              CameraModel.swift), so a rename in the app fails the test instead of silently breaking the
//              connector. RepeatSettings is not mirrored: DigiScope/RepeatRun.swift is compiled as it is.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 Assist integration): Lucky mode,
//               BurstSettings / FastShootingState, stackFrames and isLongStacking; the Build 5 preflight rule;
//               luckyTarget and LuckyImaging.Target (worker-d03fd7-03: set_mode lucky); setLuckyTarget (-04)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
//               RemoteState.mounting (photo, video and Repeat requests are refused while mounting mode is on)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               LuckyImaging.Target.recordName / spoken (Whole picture, Small bright object) for the answers
import Foundation

// MARK: Commands (RemoteLink.swift: enum RemoteCommand; only the cases the connector sends)

enum RemoteCommand: Codable, Equatable {
    case shutter(delay: Int)
    case record(start: Bool, delay: Int)
    case repeatRun(start: Bool, delay: Int)
    case focusAtInfinity
    case focusAndLockCentre
    case unlock
    case toggleExposureLock
    case setExposureBias(Float)
    case autoExposure
    case setZoom(Double)
    case frameAck
    case setCaptureMode(CaptureMode)
    case setLuckyTarget(LuckyImaging.Target)
    case setMotionTrigger(MotionSensitivity)
    case setArmed(Bool)
    case setups(SetupAction)
}

/// RemoteLink.swift. Every case: the camera's state is decoded with it, and one unknown mode would make the
/// whole state unreadable (Build 5 added Lucky; check-wire-contract.py now requires the full list).
enum CaptureMode: String, Codable, CaseIterable {
    case single = "Single"
    case burst = "Burst"
    case stack = "Stack"
    case video = "Video"
    case lucky = "Lucky"
}

/// LuckyImaging.swift: Lucky mode's target (only the type: the connector reads it from the camera's state), with the
/// names the answers use (E30: recordName and spoken, as in the app).
enum LuckyImaging {
    enum Target: String, Codable, CaseIterable {
        case moon = "Moon"
        case planet = "Planet"

        var recordName: String {
            switch self {
            case .moon: return "Whole picture"
            case .planet: return "Small bright object"
            }
        }

        var spoken: String { recordName.lowercased() }
    }
}

/// FastShooting.swift (Build 4): the burst size and how many of the sharpest are kept.
struct BurstSettings: Codable, Equatable {
    /// FastShooting.swift: BurstSettings.keepAll and .standard
    static let keepAll = 0
    static let standard = BurstSettings(shots: 10, keep: 3)
    var shots: Int
    var keep: Int
    /// FastShooting.swift: BurstSettings.keepsAll
    var keepsAll: Bool { keep == Self.keepAll || keep >= shots }
}

/// FastShooting.swift: what the camera reports in RemoteState.fastShooting.
struct FastShootingState: Codable, Equatable {
    var burst: BurstSettings
    var fastShutter: Bool
    var shutterLimit: Double?
    var preCaptureSeconds: Double? = nil
    var highSpeedBurst: Bool? = nil
}

/// RemoteLink.swift
enum WhiteBalanceMode: String, Codable, CaseIterable {
    case auto = "Auto"
    case locked = "Lock"
    case manual = "Manual"
}

/// SceneMotionDetector.swift
enum MotionSensitivity: String, Codable, CaseIterable {
    case off = "Off"
    case low = "Low"
    case medium = "Med"
    case high = "High"
}

/// Setups.swift: enum SetupAction (only the cases the connector sends).
enum SetupAction: Codable, Equatable {
    case loadConfiguration(name: String)
    case selectFraming(name: String)
}

// MARK: State (RemoteLink.swift: struct RemoteState; only the fields the handlers read)

/// DeviceWarnings.swift
enum WarningLevel: String, Codable {
    case amber
    case red
}

/// DeviceWarnings.swift
struct DeviceWarning: Codable, Equatable {
    var id: String
    var level: WarningLevel
    var text: String
    /// DeviceWarnings.swift: DeviceWarning.preflightKinds
    static let preflightKinds: Set<String> = ["thermal", "battery", "storage"]
}

/// Setups.swift
struct Framing: Codable, Equatable {
    var name: String
    var configuration: String?
}

/// Setups.swift
struct SetupsState: Codable, Equatable {
    struct ConfigurationInfo: Codable, Equatable {
        var name: String
        var summary: String
    }
    var configurations: [ConfigurationInfo]
    var framings: [Framing]
    var selectedFraming: String?
    var selectedConfiguration: String?
    var configurationChanged: Bool
    var notice: String?
}

struct RemoteState: Codable, Equatable {
    var lensPosition: Float
    var isFocusLocked: Bool
    var isManualExposure: Bool
    var isExposureLocked: Bool
    var exposureBias: Float
    var exposureDuration: Double
    var iso: Float
    var whiteBalance: WhiteBalanceMode
    var zoom: Double
    var maxZoom: Double
    var rawEnabled: Bool
    var captureMode: CaptureMode
    var isRecording: Bool
    var recordingSeconds: Int
    var motionTrigger: MotionSensitivity
    var isArmed: Bool
    var repeatSettings: RepeatSettings
    var isRepeating: Bool
    var repeatShots: Int
    var repeatNextIn: Int?
    var repeatElapsed: Int
    var batteryPercent: Int?
    var countdown: Int?
    var isWaitingForSteady: Bool
    var isCapturing: Bool
    var message: String?
    var warnings: [DeviceWarning]
    var setups: SetupsState? = nil
    var pendingSaves: Int? = nil
    var shotsTaken: Int? = nil
    var diagnosticsSupported: Bool? = nil
    /// Burst size and keep count (Build 4); nil from an older build (10 shots, 3 kept).
    var fastShooting: FastShootingState? = nil
    /// Lucky mode's target; nil from a camera without Lucky (set_mode lucky is then refused).
    var luckyTarget: LuckyImaging.Target? = nil
    /// Stack frames and whether a long stack is running (Build 5 Astro); nil from an older build.
    var stackFrames: Int? = nil
    var isLongStacking: Bool? = nil
    /// DigiScope/ShotInfo.swift (compiled as it is): the newest photo as it was taken; present only on a camera
    /// that answers shot requests.
    var lastShot: ShotInfo? = nil
    /// Mounting mode (Design/Mounting-Mode.md): the shutter is off; nil from an older build.
    var mounting: Bool? = nil

    /// RemoteLink.swift: RemoteState.isBusy
    var isBusy: Bool { countdown != nil || isWaitingForSteady || isCapturing }

    /// RemoteLink.swift: RemoteState.repeatStatusText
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

    /// DeviceWarnings.swift: RemoteState.preflightQuestion(for:)
    func preflightQuestion(for command: RemoteCommand) -> String? {
        let starts: Bool
        switch command {
        case .record(let start, _), .repeatRun(let start, _): starts = start
        case .shutter: starts = (captureMode == .stack && isLongStacking != true) || captureMode == .lucky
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

extension SetupsState {
    /// Setups.swift: SetupsState.hasConfiguration
    func hasConfiguration(_ name: String?) -> Bool {
        guard let name else { return false }
        return configurations.contains { $0.name == name }
    }
}

/// RemoteLink.swift: the JSON of a "packet" message (kind 1); `transfer` is not used by the connector.
struct Packet: Codable {
    var command: RemoteCommand?
    var state: RemoteState?
    var busyWith: String? = nil
    var source: String? = nil
}

/// Message kinds on the wire (RemoteLink.swift: RemoteLink.Kind): the first byte of every message.
enum MessageKind: UInt8 {
    case packet = 1
    case jpegFrame = 2
    case review = 3
    /// Payload: "<request id>" or "<request id>|<reason>"; the camera answers with the file
    /// "camera-diagnostics-<request id>.zip" (the Send diagnostics package).
    case diagnosticsRequest = 4
    /// The package itself, up to 2 MB, as one message: [1 byte ID length][request ID][zip] (larger ones as a file).
    case diagnosticsFile = 5
    /// ShotRequest JSON (DigiScope/ShotInfo.swift); answered with shotReply [4-byte JSON length][ShotReply][review].
    case shotRequest = 7
    case shotReply = 8
}

/// The camera's numbers the handlers mention (CameraModel.swift; checked by check-wire-contract.py).
enum AssistantCamera {
    static let steadyDelay = -1
    static let stackCount = 12
    /// Load units since the build 13 fixes (a photo 1, with RAW 2; ShutterRules.maxLoad).
    static let maxPendingSaves = 12
}
