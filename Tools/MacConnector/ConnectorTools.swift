// File: Tools/MacConnector/ConnectorTools.swift
// Description: The connector's MCP tools, one per App Intent (DigiScope/AssistantIntents.swift), with the same
//              arguments and the same answers: each tool calls the same shared handler
//              (DigiScope/AssistantControl.swift). Read-only tools say so (readOnlyHint); none deletes or sends
//              data (destructiveHint false on all). A photo, video or Repeat start that the camera phone would ask
//              about (too hot, very low battery, almost no storage) is not started: the answer says it needs
//              confirmation on the phone. Calls are rate-limited (actions at most one a second and 20 a minute).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): set_mode offers lucky; the
//               mode choices come from `modes`; descriptions no longer quote fixed burst/stack numbers;
//               set_lucky_target (worker-d03fd7-04)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               set_lucky_target's description gives the shown names (Whole picture, Small bright object); values unchanged
import Foundation

struct ConnectorTool {
    var name: String
    var title: String
    var description: String
    /// JSON Schema "properties" and "required".
    var properties: [String: Any]
    var required: [String]
    var readOnly: Bool
    var run: @MainActor ([String: Any]) async throws -> String
    /// Tools that return pictures (MCP image content): text plus JPEGs. When set, used instead of `run`.
    var runImages: (@MainActor ([String: Any]) async throws -> (text: String, jpegs: [Data]))? = nil

    var listing: [String: Any] {
        ["name": name, "title": title, "description": description,
         "inputSchema": ["type": "object", "properties": properties, "required": required, "additionalProperties": false],
         "annotations": ["title": title, "readOnlyHint": readOnly, "destructiveHint": false,
                         "idempotentHint": readOnly, "openWorldHint": false]]
    }
}

enum ConnectorTools {
    /// "now", "when_steady", "after_2_seconds", "after_5_seconds", "after_10_seconds" (App Intent: ShutterTiming).
    static let timings: [String: AssistantDelay] = [
        "now": .now, "when_steady": .whenSteady,
        "after_2_seconds": .seconds(2), "after_5_seconds": .seconds(5), "after_10_seconds": .seconds(10),
    ]
    /// Every capture mode (check-wire-contract.py compares this list with CaptureMode).
    static let modes: [String: CaptureMode] = ["single": .single, "burst": .burst, "stack": .stack, "video": .video, "lucky": .lucky]
    /// Every Lucky target (check-wire-contract.py compares this list with LuckyImaging.Target).
    static let luckyTargets: [String: LuckyImaging.Target] = ["moon": .moon, "planet": .planet]
    static let focuses: [String: AssistantFocus] = ["auto": .auto, "centre": .centre, "infinity": .infinity]
    /// App Intent: ExposureChoice (nil = auto at EV 0).
    static let exposures: [String: Double?] = [
        "auto": nil, "minus_2": -2, "minus_1": -1, "minus_half": -0.5, "plus_half": 0.5, "plus_1": 1, "plus_2": 2,
    ]

    static func choice(_ values: [String], _ description: String, default value: String? = nil) -> [String: Any] {
        var p: [String: Any] = ["type": "string", "enum": values, "description": description]
        if let value { p["default"] = value }
        return p
    }

    static let whenProperty = choice(["now", "when_steady", "after_2_seconds", "after_5_seconds", "after_10_seconds"],
                                     "When the shutter fires: now, when the phone is steady, or after a timer.", default: "now")

    /// The preflight question cannot be answered from the Mac: the start is refused with the question.
    static let noConfirm: (String) async throws -> Void = { question in
        throw AssistantError("Needs confirmation on the phone: “\(question)” The connector doesn't answer this for you – start it on the phone, or let the phone cool down or charge first.")
    }

    static func string(_ args: [String: Any], _ key: String, default value: String? = nil) throws -> String {
        if let s = args[key] as? String { return s }
        if let value { return value }
        throw AssistantError("Missing argument “\(key)”.")
    }

    static func number(_ args: [String: Any], _ key: String) throws -> Double {
        if let d = args[key] as? Double { return d }
        if let i = args[key] as? Int { return Double(i) }
        if let s = args[key] as? String, let d = Double(s) { return d }
        throw AssistantError("Missing or non-numeric argument “\(key)”.")
    }

    static func pick<T>(_ table: [String: T], _ value: String, _ key: String) throws -> T {
        guard let v = table[value] else {
            throw AssistantError("“\(key)” must be one of: \(table.keys.sorted().joined(separator: ", ")).")
        }
        return v
    }

    static let readFirst = " Read camera_status first when unsure of the current settings."

    static let all: [ConnectorTool] = [
        ConnectorTool(
            name: "camera_status", title: "Camera Status",
            description: "Reads the camera phone's battery, temperature, storage, the connection and the current settings (mode, zoom, focus, exposure, white balance, motion trigger, Repeat, selected configuration and framing), plus the outcome of the last long request. Changes nothing.",
            properties: [:], required: [], readOnly: true,
            run: { _ in try await AssistantActions.status() }),
        ConnectorTool(
            name: "list_setups", title: "List Saved Setups",
            description: "Lists the saved configurations (camera settings) and framings on the camera phone, by name, with each configuration's summary. Changes nothing.",
            properties: [:], required: [], readOnly: true,
            run: { _ in
                let s = try await ConnectorTarget.shared.ready()
                guard let setups = s.setups else { return "The camera phone runs an older justScope without saved setups." }
                let configs = setups.configurations.map { "\(AssistantText.name($0.name)): \($0.summary)" }
                let framings = setups.framings.map { "\(AssistantText.name($0.name))\($0.configuration.map { " → configuration \(AssistantText.name($0))" } ?? "")" }
                return "Configurations: \(configs.isEmpty ? "none" : configs.joined(separator: "; ")). Framings: \(framings.isEmpty ? "none" : framings.joined(separator: "; "))."
            }),
        ConnectorTool(
            name: "take_photo", title: "Take Photo",
            description: "Takes a photo in the current mode (Single, Burst or Stack), like the shutter button. Long photos (timer, when steady, stack) answer “started” within about 5 s; ask camera_status for the outcome. Refused when recording video or in Video mode. If the camera phone is too hot, its battery very low or storage almost full, a stack is not started and the answer says it needs confirmation on the phone.",
            properties: ["when": whenProperty], required: [], readOnly: false,
            run: { a in try await AssistantActions.takePhoto(try pick(timings, try string(a, "when", default: "now"), "when"), confirm: noConfirm) }),
        ConnectorTool(
            name: "video", title: "Start or Stop Video",
            description: "Starts a video (switching to Video mode if needed) or stops the one recording. A start needs confirmation on the phone when it is too hot, its battery very low or storage almost full.",
            properties: ["action": choice(["start", "stop"], "Start or stop recording."), "when": whenProperty],
            required: ["action"], readOnly: false,
            run: { a in
                switch try string(a, "action") {
                case "start": return try await AssistantActions.startVideo(try pick(timings, try string(a, "when", default: "now"), "when"), confirm: noConfirm)
                case "stop": return try await AssistantActions.stopVideo()
                default: throw AssistantError("“action” must be start or stop.")
                }
            }),
        ConnectorTool(
            name: "repeat", title: "Start or Stop Repeat",
            description: "Starts Repeat (interval shooting with the camera phone's Repeat settings) or stops the run. Photos already taken are kept. A start needs confirmation on the phone when it is too hot, its battery very low or storage almost full.",
            properties: ["action": choice(["start", "stop"], "Start or stop the Repeat run."), "when": whenProperty],
            required: ["action"], readOnly: false,
            run: { a in
                switch try string(a, "action") {
                case "start": return try await AssistantActions.startRepeat(try pick(timings, try string(a, "when", default: "now"), "when"), confirm: noConfirm)
                case "stop": return try await AssistantActions.stopRepeat()
                default: throw AssistantError("“action” must be start or stop.")
                }
            }),
        ConnectorTool(
            name: "motion_trigger", title: "Arm or Disarm Motion Trigger",
            description: "Arms the motion trigger (the camera shoots when something moves; sensitivity Medium if it was off) or disarms it.",
            properties: ["action": choice(["arm", "disarm"], "Arm or disarm.")], required: ["action"], readOnly: false,
            run: { a in
                switch try string(a, "action") {
                case "arm": return try await AssistantActions.setArmed(true)
                case "disarm": return try await AssistantActions.setArmed(false)
                default: throw AssistantError("“action” must be arm or disarm.")
                }
            }),
        ConnectorTool(
            name: "set_mode", title: "Set Shooting Mode",
            description: "Sets the mode: single, burst (the camera's burst setting: shots taken, the sharpest kept), stack (frames combined into one photo; more than 12 is a long stack), video, or lucky (the sharpest frames from the live stream; refused on a camera without it)." + readFirst,
            properties: ["mode": choice(modes.keys.sorted(), "The shooting mode.")], required: ["mode"], readOnly: false,
            run: { a in try await AssistantActions.setMode(try pick(modes, try string(a, "mode"), "mode")) }),
        ConnectorTool(
            name: "set_lucky_target", title: "Set Lucky Target",
            description: "Sets what Lucky mode shoots: moon = the whole picture (Moon, landscape, large subjects), planet = a small bright object (planet, distant light). The app shows them as Whole picture and Small bright object (refused on a camera without Lucky, while recording, during Repeat or while a photo is being taken)." + readFirst,
            properties: ["target": choice(luckyTargets.keys.sorted(), "The Lucky target.")], required: ["target"], readOnly: false,
            run: { a in try await AssistantActions.setLuckyTarget(try pick(luckyTargets, try string(a, "target"), "target")) }),
        ConnectorTool(
            name: "set_zoom", title: "Set Zoom",
            description: "Sets the digital zoom, from 1× to the camera's most (the answer says when it was limited).",
            properties: ["zoom": ["type": "number", "minimum": 1, "maximum": 20, "description": "Times magnification, for example 2 or 4.5."]],
            required: ["zoom"], readOnly: false,
            run: { a in try await AssistantActions.setZoom(try number(a, "zoom")) }),
        ConnectorTool(
            name: "set_focus", title: "Set Focus",
            description: "auto: focus and exposure follow the scene; centre: autofocus on the centre, then lock; infinity: lock at infinity.",
            properties: ["focus": choice(["auto", "centre", "infinity"], "Where to focus.")], required: ["focus"], readOnly: false,
            run: { a in try await AssistantActions.setFocus(try pick(focuses, try string(a, "focus"), "focus")) }),
        ConnectorTool(
            name: "set_exposure", title: "Set Exposure",
            description: "auto: auto exposure at EV 0; or auto exposure with a compensation in common steps (darker: minus_*, brighter: plus_*).",
            properties: ["exposure": choice(["auto", "minus_2", "minus_1", "minus_half", "plus_half", "plus_1", "plus_2"], "Auto, or a compensation.")],
            required: ["exposure"], readOnly: false,
            run: { a in
                if let ev = try pick(exposures, try string(a, "exposure"), "exposure") {
                    return try await AssistantActions.setExposureCompensation(ev)
                }
                return try await AssistantActions.setAutoExposure()
            }),
        ConnectorTool(
            name: "set_exposure_compensation", title: "Set Exposure Compensation",
            description: "Auto exposure with a compensation from −3 (darker) to +3 (brighter), in 0.1 steps.",
            properties: ["ev": ["type": "number", "minimum": -3, "maximum": 3, "description": "Compensation in EV."]],
            required: ["ev"], readOnly: false,
            run: { a in try await AssistantActions.setExposureCompensation(try number(a, "ev")) }),
        ConnectorTool(
            name: "load_configuration", title: "Load Configuration",
            description: "Loads a saved configuration (camera settings) by name; case, accents and spacing don't matter. list_setups gives the names.",
            properties: ["configuration": ["type": "string", "description": "The configuration's name."]], required: ["configuration"], readOnly: false,
            run: { a in try await AssistantActions.loadConfiguration(try string(a, "configuration")) }),
        ConnectorTool(
            name: "select_framing", title: "Select Framing",
            description: "Selects a saved framing by name and loads its configuration, if it has one. list_setups gives the names.",
            properties: ["framing": ["type": "string", "description": "The framing's name."]], required: ["framing"], readOnly: false,
            run: { a in try await AssistantActions.selectFraming(try string(a, "framing")) }),
    ]

    /// App Intent struct for each tool that mirrors one (list_setups stands in for the intents' name lookup).
    static let intentFor: [String: String] = [
        "camera_status": "CameraStatusIntent", "take_photo": "TakePhotoIntent", "video": "VideoIntent",
        "repeat": "RepeatIntent", "motion_trigger": "MotionTriggerIntent", "set_mode": "SetModeIntent",
        "set_zoom": "SetZoomIntent", "set_focus": "SetFocusIntent", "set_exposure": "SetExposureIntent",
        "set_exposure_compensation": "SetExposureCompensationIntent", "load_configuration": "LoadConfigurationIntent",
        "select_framing": "SelectFramingIntent",
    ]
}

/// Actions at most one a second and 20 a minute; reads at most ten a second (reads cost the phone nothing:
/// the state is the one it already sent, and the log tools reuse one package for 20 s).
@MainActor
final class RateLimiter {
    private var actions: [Date] = []
    private var lastRead = Date.distantPast

    func check(readOnly: Bool, now: Date = Date()) -> String? {
        if readOnly {
            if now.timeIntervalSince(lastRead) < 0.1 { return "Too many requests: wait a moment and ask again." }
            lastRead = now
            return nil
        }
        actions.removeAll { now.timeIntervalSince($0) > 60 }
        if let last = actions.last, now.timeIntervalSince(last) < 1 {
            return "Too many requests: one camera action a second at most. Ask again in a second."
        }
        if actions.count >= 20 {
            return "Too many requests: at most 20 camera actions a minute. Ask again in \(Int(60 - now.timeIntervalSince(actions[0])) + 1) s."
        }
        actions.append(now)
        return nil
    }
}
