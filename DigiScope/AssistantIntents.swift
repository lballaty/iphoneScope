//
// File: DigiScope/AssistantIntents.swift
// Description: App Intents for Siri, Shortcuts and Spotlight (build 5, AI assistants phase 1): take a
//              photo, start/stop video, start/stop Repeat, arm/disarm the motion trigger, mode, zoom,
//              focus, exposure, load a configuration, select a framing, and read the camera's status.
//              Each intent only calls its handler in AssistantControl.swift, which uses the same
//              commands as the on-screen controls: on the camera phone directly, on a remote through
//              the link. Safety: every intent opens justScope (the camera must be running) and needs
//              the phone unlocked; nothing deletes or sends data; a photo, video or Repeat start asks
//              the shutter's own question first when the camera phone is too hot, on a very low
//              battery or almost out of storage. The App Shortcuts below give the Siri phrases.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): Lucky in the mode list
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04): Set Lucky Target intent
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30): Lucky
//               targets' new names (whole picture, small bright object) as synonyms; descriptions name no celestial body
//

import AppIntents
import Foundation

extension AssistantError: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

// MARK: - Parameter types

enum ShutterTiming: String, AppEnum {
    case now
    case whenSteady
    case twoSeconds
    case fiveSeconds
    case tenSeconds

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Shutter Timing"
    static var caseDisplayRepresentations: [ShutterTiming: DisplayRepresentation] = [
        .now: DisplayRepresentation(title: "Now", synonyms: ["right now", "immediately"]),
        .whenSteady: DisplayRepresentation(title: "When steady", synonyms: ["when still", "steady"]),
        .twoSeconds: DisplayRepresentation(title: "After 2 seconds", synonyms: ["2 second timer", "two seconds"]),
        .fiveSeconds: DisplayRepresentation(title: "After 5 seconds", synonyms: ["5 second timer", "five seconds"]),
        .tenSeconds: DisplayRepresentation(title: "After 10 seconds", synonyms: ["10 second timer", "ten seconds"]),
    ]

    var delay: AssistantDelay {
        switch self {
        case .now: return .now
        case .whenSteady: return .whenSteady
        case .twoSeconds: return .seconds(2)
        case .fiveSeconds: return .seconds(5)
        case .tenSeconds: return .seconds(10)
        }
    }
}

enum ShootingMode: String, AppEnum {
    case single, burst, stack, video, lucky

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Shooting Mode"
    static var caseDisplayRepresentations: [ShootingMode: DisplayRepresentation] = [
        .single: DisplayRepresentation(title: "Single", synonyms: ["single photo", "one photo"]),
        .burst: DisplayRepresentation(title: "Burst", synonyms: ["burst mode"]),
        .stack: DisplayRepresentation(title: "Stack", synonyms: ["stacking", "stack mode"]),
        .video: DisplayRepresentation(title: "Video", synonyms: ["movie", "video mode"]),
        // Build 5 Astro: Moon and planets from the live stream.
        .lucky: DisplayRepresentation(title: "Lucky", synonyms: ["lucky mode", "lucky imaging", "Moon mode", "planet mode"]),
    ]

    /// Every case maps to a capture mode, and every capture mode has a case (check-wire-contract.py).
    var captureMode: CaptureMode {
        switch self {
        case .single: return .single
        case .burst: return .burst
        case .stack: return .stack
        case .video: return .video
        case .lucky: return .lucky
        }
    }
}

/// Lucky mode's target (build 5). Every LuckyImaging.Target has a case (check-wire-contract.py).
enum LuckyTargetChoice: String, AppEnum {
    case moon, planet

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Lucky Target"
    // The spoken titles stay "Moon" and "Planet" (shortcuts people made and the spoken checklist use them); the
    // on-screen names "Whole picture" and "Small bright object" (E30) are synonyms.
    static var caseDisplayRepresentations: [LuckyTargetChoice: DisplayRepresentation] = [
        .moon: DisplayRepresentation(title: "Moon", synonyms: ["the Moon", "lunar", "whole picture", "the whole picture", "landscape"]),
        .planet: DisplayRepresentation(title: "Planet", synonyms: ["a planet", "planets", "Jupiter", "Saturn", "Mars", "Venus",
                                                                   "small bright object", "a small bright object", "distant light"]),
    ]

    var target: LuckyImaging.Target {
        switch self {
        case .moon: return .moon
        case .planet: return .planet
        }
    }
}

enum FocusChoice: String, AppEnum {
    case auto, centre, infinity

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Focus"
    static var caseDisplayRepresentations: [FocusChoice: DisplayRepresentation] = [
        .auto: DisplayRepresentation(title: "Auto", synonyms: ["automatic", "autofocus"]),
        .centre: DisplayRepresentation(title: "On the centre", synonyms: ["centre", "center", "on the center", "AF centre"]),
        .infinity: DisplayRepresentation(title: "At infinity", synonyms: ["infinity", "far away", "far"]),
    ]

    var focus: AssistantFocus {
        switch self {
        case .auto: return .auto
        case .centre: return .centre
        case .infinity: return .infinity
        }
    }
}

/// Spoken exposure choices: auto (EV 0) or a compensation in common steps.
enum ExposureChoice: String, AppEnum {
    case auto
    case minus2, minus1, minusHalf, plusHalf, plus1, plus2

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Exposure"
    static var caseDisplayRepresentations: [ExposureChoice: DisplayRepresentation] = [
        .auto: DisplayRepresentation(title: "Auto", synonyms: ["automatic", "normal", "EV zero"]),
        .minus2: DisplayRepresentation(title: "Minus 2", synonyms: ["EV minus 2", "two stops darker"]),
        .minus1: DisplayRepresentation(title: "Minus 1", synonyms: ["EV minus 1", "darker", "one stop darker"]),
        .minusHalf: DisplayRepresentation(title: "Minus half", synonyms: ["minus 0.5", "a bit darker"]),
        .plusHalf: DisplayRepresentation(title: "Plus half", synonyms: ["plus 0.5", "a bit brighter"]),
        .plus1: DisplayRepresentation(title: "Plus 1", synonyms: ["EV plus 1", "brighter", "one stop brighter"]),
        .plus2: DisplayRepresentation(title: "Plus 2", synonyms: ["EV plus 2", "two stops brighter"]),
    ]

    var ev: Double? {
        switch self {
        case .auto: return nil
        case .minus2: return -2
        case .minus1: return -1
        case .minusHalf: return -0.5
        case .plusHalf: return 0.5
        case .plus1: return 1
        case .plus2: return 2
        }
    }
}

enum StartStop: String, AppEnum {
    case start, stop

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Start or Stop"
    static var caseDisplayRepresentations: [StartStop: DisplayRepresentation] = [
        .start: DisplayRepresentation(title: "Start", synonyms: ["begin"]),
        .stop: DisplayRepresentation(title: "Stop", synonyms: ["end", "finish"]),
    ]
}

enum ArmDisarm: String, AppEnum {
    case arm, disarm

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Arm or Disarm"
    static var caseDisplayRepresentations: [ArmDisarm: DisplayRepresentation] = [
        .arm: DisplayRepresentation(title: "Arm", synonyms: ["turn on", "start"]),
        .disarm: DisplayRepresentation(title: "Disarm", synonyms: ["turn off", "stop"]),
    ]
}

// MARK: - Saved setups as entities (names come from the camera phone)

@MainActor
enum SetupCatalog {
    /// The camera phone's saved setups: from the camera's state, or on a camera phone whose screen
    /// isn't showing yet, from its saved library. A remote not connected knows none.
    static var setups: (configurations: [(String, String)], framings: [(String, String?)]) {
        if let s = AssistantBridge.shared.state?.setups {
            return (s.configurations.map { ($0.name, $0.summary) }, s.framings.map { ($0.name, $0.configuration) })
        }
        if !DeviceKind.isPad, !UserDefaults.standard.bool(forKey: "isRemoteMode") {
            let lib = SetupLibrary.load()
            return (lib.configurations.map { ($0.name, $0.configuration.summary) }, lib.framings.map { ($0.name, $0.configuration) })
        }
        return ([], [])
    }
}

struct ConfigurationEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Configuration"
    static var defaultQuery = ConfigurationQuery()

    var id: String
    var summary: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)", subtitle: summary.isEmpty ? nil : "\(summary)")
    }
}

struct ConfigurationQuery: EntityStringQuery {
    @MainActor
    private func all() -> [ConfigurationEntity] {
        SetupCatalog.setups.configurations.map { ConfigurationEntity(id: $0.0, summary: $0.1) }
    }

    func entities(for identifiers: [String]) async throws -> [ConfigurationEntity] {
        let known = await all()
        // A name not known here (remote not yet connected) is still passed on; the camera answers.
        return identifiers.map { id in known.first { $0.id == id } ?? ConfigurationEntity(id: id, summary: "") }
    }

    func entities(matching string: String) async throws -> [ConfigurationEntity] {
        let known = await all()
        let k = SetupNames.key(string)
        return known.filter { SetupNames.key($0.id).contains(k) }
    }

    func suggestedEntities() async throws -> [ConfigurationEntity] { await all() }
}

struct FramingEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Framing"
    static var defaultQuery = FramingQuery()

    var id: String
    var configuration: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)", subtitle: configuration.map { "Configuration \($0)" })
    }
}

struct FramingQuery: EntityStringQuery {
    @MainActor
    private func all() -> [FramingEntity] {
        SetupCatalog.setups.framings.map { FramingEntity(id: $0.0, configuration: $0.1) }
    }

    func entities(for identifiers: [String]) async throws -> [FramingEntity] {
        let known = await all()
        return identifiers.map { id in known.first { $0.id == id } ?? FramingEntity(id: id, configuration: nil) }
    }

    func entities(matching string: String) async throws -> [FramingEntity] {
        let known = await all()
        let k = SetupNames.key(string)
        return known.filter { SetupNames.key($0.id).contains(k) }
    }

    func suggestedEntities() async throws -> [FramingEntity] { await all() }
}

// MARK: - Intents

/// What every justScope intent shares. Each intent also declares, in its own body, that it opens the
/// app (the camera has to be running) and needs the phone unlocked: Xcode's metadata extraction,
/// which iOS reads, does not see defaults given here (build of 2026-12-11 23:3x: extracted as
/// "doesn't open the app, allowed when locked"). Tools/DeviceTests/check-intents-metadata.py checks it.
protocol JustScopeIntent: AppIntent {}

extension JustScopeIntent {

    /// The shutter's preflight question, asked by Siri or Shortcuts; throws (nothing starts) on Cancel.
    func askBeforeStarting(_ question: String, _ action: ConfirmationActionName) async throws {
        try await requestConfirmation(actionName: action, dialog: IntentDialog(stringLiteral: question))
    }
}

/// The answer as Siri says it and as a value for the next Shortcuts action.
private func answer(_ text: String) -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
    .result(value: text, dialog: IntentDialog(stringLiteral: text))
}

struct TakePhotoIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Take Photo"
    static var description = IntentDescription(
        "Takes a photo in the current mode (Single, Burst or Stack), like the shutter button. Asks first if the camera phone is too hot, its battery is very low or its storage is almost full.")

    @Parameter(title: "When", default: .now)
    var when: ShutterTiming

    static var parameterSummary: some ParameterSummary { Summary("Take a photo \(\.$when)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try await AssistantActions.takePhoto(when.delay) { question in
            try await askBeforeStarting(question, .go)
        }
        return answer(text)
    }
}

struct VideoIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Start or Stop Video"
    static var description = IntentDescription(
        "Starts a video (switching to Video mode if needed) or stops the one recording. Asks first if the camera phone is too hot, its battery is very low or its storage is almost full.")

    @Parameter(title: "Action", default: .start)
    var action: StartStop

    @Parameter(title: "When", default: .now)
    var when: ShutterTiming

    static var parameterSummary: some ParameterSummary {
        When(\.$action, .equalTo, .start) {
            Summary("\(\.$action) video \(\.$when)")
        } otherwise: {
            Summary("\(\.$action) video")
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        switch action {
        case .start:
            let text = try await AssistantActions.startVideo(when.delay) { question in
                try await askBeforeStarting(question, .start)
            }
            return answer(text)
        case .stop:
            return answer(try await AssistantActions.stopVideo())
        }
    }
}

struct RepeatIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Start or Stop Repeat"
    static var description = IntentDescription(
        "Starts Repeat (interval shooting with the Repeat settings) or stops the run. Photos already taken are kept.")

    @Parameter(title: "Action", default: .start)
    var action: StartStop

    @Parameter(title: "When", default: .now)
    var when: ShutterTiming

    static var parameterSummary: some ParameterSummary {
        When(\.$action, .equalTo, .start) {
            Summary("\(\.$action) Repeat \(\.$when)")
        } otherwise: {
            Summary("\(\.$action) Repeat")
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        switch action {
        case .start:
            let text = try await AssistantActions.startRepeat(when.delay) { question in
                try await askBeforeStarting(question, .start)
            }
            return answer(text)
        case .stop:
            return answer(try await AssistantActions.stopRepeat())
        }
    }
}

struct MotionTriggerIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Arm or Disarm Motion Trigger"
    static var description = IntentDescription(
        "Arms the motion trigger (the camera shoots when something moves; sensitivity Medium if it was off) or disarms it.")

    @Parameter(title: "Action", default: .arm)
    var action: ArmDisarm

    static var parameterSummary: some ParameterSummary { Summary("\(\.$action) the motion trigger") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.setArmed(action == .arm))
    }
}

struct SetModeIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Set Shooting Mode"
    static var description = IntentDescription("Sets the mode: Single, Burst, Stack, Video or Lucky (the sharpest frames from the live picture).")

    @Parameter(title: "Mode")
    var mode: ShootingMode

    static var parameterSummary: some ParameterSummary { Summary("Set the mode to \(\.$mode)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.setMode(mode.captureMode))
    }
}

/// Not an App Shortcut (Apple allows 10 and justScope has 10): available in Shortcuts and Spotlight, and to Siri
/// through a shortcut the user makes.
struct SetLuckyTargetIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Set Lucky Target"
    static var description = IntentDescription("Sets what Lucky mode shoots: the whole picture (Moon, landscape, large subjects) or a small bright object (planet, distant light).")

    @Parameter(title: "Target")
    var target: LuckyTargetChoice

    static var parameterSummary: some ParameterSummary { Summary("Set the Lucky target to \(\.$target)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.setLuckyTarget(target.target))
    }
}

struct SetZoomIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Set Zoom"
    static var description = IntentDescription("Sets the digital zoom, from 1× to the camera's most.")

    @Parameter(title: "Zoom", description: "Times magnification, for example 2 or 4.5",
               inclusiveRange: (1, 20))
    var zoom: Double

    static var parameterSummary: some ParameterSummary { Summary("Set the zoom to \(\.$zoom)×") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.setZoom(zoom))
    }
}

struct SetFocusIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Set Focus"
    static var description = IntentDescription(
        "Focus auto (focus and exposure follow the scene), autofocus on the centre and lock, or lock at infinity.")

    @Parameter(title: "Focus")
    var focus: FocusChoice

    static var parameterSummary: some ParameterSummary { Summary("Focus \(\.$focus)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.setFocus(focus.focus))
    }
}

struct SetExposureIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Set Exposure"
    static var description = IntentDescription(
        "Auto exposure at EV 0, or auto exposure with a compensation (brighter or darker).")

    @Parameter(title: "Exposure")
    var exposure: ExposureChoice

    static var parameterSummary: some ParameterSummary { Summary("Set the exposure to \(\.$exposure)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        if let ev = exposure.ev {
            return answer(try await AssistantActions.setExposureCompensation(ev))
        }
        return answer(try await AssistantActions.setAutoExposure())
    }
}

struct SetExposureCompensationIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Set Exposure Compensation"
    static var description = IntentDescription("Auto exposure with a compensation from −3 to +3 EV (0.1 steps).")

    @Parameter(title: "EV", description: "From -3 (darker) to +3 (brighter)", inclusiveRange: (-3, 3))
    var ev: Double

    static var parameterSummary: some ParameterSummary { Summary("Set exposure compensation to \(\.$ev) EV") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.setExposureCompensation(ev))
    }
}

struct LoadConfigurationIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Load Configuration"
    static var description = IntentDescription("Loads a saved configuration (camera settings) by name.")

    @Parameter(title: "Configuration")
    var configuration: ConfigurationEntity

    static var parameterSummary: some ParameterSummary { Summary("Load the configuration \(\.$configuration)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.loadConfiguration(configuration.id))
    }
}

struct SelectFramingIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Select Framing"
    static var description = IntentDescription("Selects a saved framing by name and loads its configuration, if it has one.")

    @Parameter(title: "Framing")
    var framing: FramingEntity

    static var parameterSummary: some ParameterSummary { Summary("Select the framing \(\.$framing)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.selectFraming(framing.id))
    }
}

struct CameraStatusIntent: JustScopeIntent {
    static var openAppWhenRun = true
    static var authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var title: LocalizedStringResource = "Camera Status"
    static var description = IntentDescription(
        "Reads the camera phone's battery, temperature, storage, the connection and the current settings. Changes nothing.")

    static var parameterSummary: some ParameterSummary { Summary("Get the camera status") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        answer(try await AssistantActions.status())
    }
}

// MARK: - Siri phrases (App Shortcuts; Apple allows at most 10)

struct JustScopeShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor = .teal

    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TakePhotoIntent(), phrases: [
            "Take a photo with \(.applicationName)",
            "Take a picture with \(.applicationName)",
            "\(.applicationName) take a photo",
            "Shoot with \(.applicationName)",
        ], shortTitle: "Take Photo", systemImageName: "camera.shutter.button")
        AppShortcut(intent: VideoIntent(), phrases: [
            "\(\.$action) video in \(.applicationName)",
            "\(\.$action) recording in \(.applicationName)",
            "\(.applicationName) \(\.$action) video",
        ], shortTitle: "Video", systemImageName: "video")
        AppShortcut(intent: RepeatIntent(), phrases: [
            "\(\.$action) Repeat in \(.applicationName)",
            "\(\.$action) interval shooting in \(.applicationName)",
            "\(.applicationName) \(\.$action) Repeat",
        ], shortTitle: "Repeat", systemImageName: "repeat")
        AppShortcut(intent: MotionTriggerIntent(), phrases: [
            "\(\.$action) the \(.applicationName) motion trigger",
            "\(\.$action) the motion trigger in \(.applicationName)",
            "\(.applicationName) \(\.$action) trigger",
        ], shortTitle: "Motion Trigger", systemImageName: "figure.walk.motion")
        AppShortcut(intent: CameraStatusIntent(), phrases: [
            "\(.applicationName) status",
            "Check \(.applicationName)",
            "How is \(.applicationName) doing",
        ], shortTitle: "Camera Status", systemImageName: "info.circle")
        AppShortcut(intent: SetModeIntent(), phrases: [
            "Set \(.applicationName) to \(\.$mode)",
            "Switch \(.applicationName) to \(\.$mode)",
            "\(.applicationName) \(\.$mode) mode",
        ], shortTitle: "Mode", systemImageName: "square.stack.3d.up")
        AppShortcut(intent: SetFocusIntent(), phrases: [
            "Focus \(.applicationName) \(\.$focus)",
            "\(.applicationName) focus \(\.$focus)",
        ], shortTitle: "Focus", systemImageName: "scope")
        AppShortcut(intent: SetZoomIntent(), phrases: [
            "Set the zoom in \(.applicationName)",
            "Zoom \(.applicationName)",
        ], shortTitle: "Zoom", systemImageName: "plus.magnifyingglass")
        AppShortcut(intent: SetExposureIntent(), phrases: [
            "Set \(.applicationName) exposure to \(\.$exposure)",
            "\(.applicationName) exposure \(\.$exposure)",
        ], shortTitle: "Exposure", systemImageName: "plusminus.circle")
        AppShortcut(intent: LoadConfigurationIntent(), phrases: [
            "Load \(\.$configuration) in \(.applicationName)",
            "\(.applicationName) load \(\.$configuration)",
            "Load a configuration in \(.applicationName)",
        ], shortTitle: "Load Configuration", systemImageName: "slider.horizontal.3")
    }
}
