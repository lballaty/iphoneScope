//
// File: DigiScope/RemoteLink.swift
// Description: Phone-to-phone link (MultipeerConnectivity: Bluetooth / peer-to-peer Wi-Fi, no network needed).
//              The camera phone advertises; the remote phone finds it, connects, sends commands
//              and receives the camera's state.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): controls-test step command and readback; sample-camera loopback
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): diagnostics request over the link, link failures logged
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): Lucky capture mode, setLuckyTarget, RemoteState.luckyTarget
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): resetFocusBest, RemoteState.focusReading
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-assist): commands can carry who asked (Siri/Shortcuts,
//               the Mac connector); earlier by worker-fieldlink: per-attempt connection log, network log,
//               diagnostics switches for connection tests (LinkAttempts.swift), "Connecting… attempt N" on the remote,
//               Network.framework prototype (NWLink.swift), last camera first
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 Assist integration): lastShot after the Astro fields
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): RemoteCommand.logFocusReading
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): RemoteState.fitToEyepieceSupported
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes):
//               lockAEAFAt and lastPhoto commands, RemoteState aeafLockSupported / lastPhotoActionsSupported / aeafLock;
//               setTheme and RemoteState.theme (the remote follows the camera phone's theme)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               lookingFailedCode (looking for cameras could not start: shown on the remote)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               crash fix: a session is let go with its delegate cleared first (retire)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               RemoteState.driftArrow and driftArrowSupported (the drift arrow on the remote)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): test only: waits up to 8 s for the -diagLinkPreferCamera camera (LinkTuning.waitForPreferred)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery): stateReceivedAt / stateAgeSeconds for the Scope phone battery ring's staleness (E5)
//               setMounting and RemoteState.mounting / mountingSupported (Design/Mounting-Mode.md)
// Last Updated: 2026-12-18 by Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17): pairing. A link counts
//               as connected only after the pairing handshake (PairingHandshake.swift) passes; until then nothing but
//               handshake messages (and, on a remote, the "camera is busy" notice) is read. The remote connects only to
//               paired cameras or the one the user chose to pair, and lists the cameras in view (nearbyCameras).
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing):
//               the remote confirms its own pairing at once (the camera's Allow decides); first use pairs with the only camera in view; -diagPairingPreview
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): the live picture in its own store (E21), decoded once off the main thread; setStreamRate and acknowledgements paced to the asked rate
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/focusstreamrate): each received live picture's 48 x 64 grey copy (PictureThumbnail) goes to the rate
//               requester, so a changing picture (focusing the scope by hand) keeps the full rate
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): RemoteState.levelPitch (No scope's front/back tilt beside the level line)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fullscreengestures): RemoteState.customExposureSupported (the full-screen shutter drag's path)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): RemoteState.levelPitchCalibrated (the tilt reading is the scope's elevation)
//               feat/aspectratio): RemoteCommand.setAspectRatio, RemoteState.aspectRatio and aspectCrop (the live mask)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): RemoteCommand.setMetering / setBracket, RemoteState.metering, meteringCorrection, bracket
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and sharpest from before the press (J11, PreRoll.swift)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J3/J14): RemoteCommand.setISOAuto / setISOCeiling, RemoteState.slowShutter
//               (SlowShutterState), frameProgressText says "Exposing N s" and "Long exposure k of n"
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16/J17): RemoteCommand.setMacro / setFocusRange, RemoteState.macro (MacroState)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): RemoteState.liveComposite and RemoteCommand.stopAndKeep
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): RemoteCommand.suggestion and RemoteState.suggestion (smart suggestions)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a08f7c27d5a372940): RemoteState.focusWarning and RemoteCommand.dismissFocusWarning
// Last Updated: 2027-01-02 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a0add3608fcd21a60): the remote logs the camera phone's Scope / No scope mode
//              [LINK_SCOPE_MODE] when first seen and on every change
//

import CryptoKit
import MultipeerConnectivity
import UIKit
import os

enum RemoteCommand: Codable, Equatable {
    case shutter(delay: Int)
    /// Video: start (after the delay) or stop, as the sender's button showed. Unlike a toggle, a
    /// repeated or late press can't flip recording back (seen 2026-12-10: on/off/on from the remote).
    case record(start: Bool, delay: Int)
    /// Repeat (interval shooting): start a run (timer before the first shot) or stop it, as the
    /// sender's button showed; idempotent like .record.
    case repeatRun(start: Bool, delay: Int)
    /// Repeat settings (interval, limits, battery stop, timelapse).
    case setRepeat(RepeatSettings)
    /// Close a dismissible on-screen warning (by its kind id), on both phones.
    case dismissWarning(String)
    case setLensPosition(Float)
    case focusAtInfinity
    case setScopeFocus(Bool)
    /// What a tap on the picture sets. Sent only to a camera phone whose state has tapAction
    /// (an older one can't read it).
    case setTapAction(TapAction)
    /// Fast shooting (FastShooting.swift). Sent only to a camera phone whose state has
    /// fastShooting. Shutter limit in seconds; nil = no limit.
    case setBurst(shots: Int, keep: Int)
    case setFastShutter(Bool)
    case setShutterLimit(Double?)
    case setPreCapture(Double)
    case setHighSpeedBurst(Bool)
    /// Video pre-roll length in seconds, 0 = off (PreRoll.swift, J11). Sent only to a camera phone whose
    /// fastShooting has preRollSeconds.
    case setPreRoll(Int)
    /// "Sharpest from before the press" (J11). Sent only to a camera phone whose fastShooting has preCaptureBest.
    case setPreCaptureBest(Bool)
    case focusAndLockCentre
    case unlock
    /// Focus only back to continuous auto; exposure stays as it is (the Focus tab's Auto, 2026-12-18). Sent only to a
    /// camera phone whose state has focusAutoOnly (an older one gets unlock).
    case autoFocusOnly
    /// Zoom just far enough that the eyepiece's black ring is cropped away (EyepieceRing.swift). Sent only to a camera
    /// phone whose state has eyepieceRing or fitToEyepieceSupported.
    case fitZoomToEyepiece
    case toggleExposureLock
    case setExposureBias(Float)
    case setManualExposure(duration: Double?, iso: Float?)
    case autoExposure
    case autoWhiteBalance
    case lockWhiteBalance
    case setWhiteBalance(temperature: Float, tint: Float)
    case setZoom(Double)
    /// Focus + meter at a point given in portrait picture coordinates (0...1, origin top-left).
    case focusAt(x: Double, y: Double)
    /// Remote asks for an unscaled centre crop (loupe) instead of the whole frame. Sent by
    /// remotes on builds before the movable loupe, and to a camera phone that has no loupeAreaSupported.
    case setPreviewLoupe(Bool)
    /// Movable loupe: on/off and the area's centre (portrait picture 0...1, origin top-left).
    /// Sent only to a camera phone whose state has loupeAreaSupported (an older one can't read it).
    case setPreviewLoupeArea(on: Bool, x: Double, y: Double)
    /// The loupe area while it is being dragged (sent like a slider: latest value, 15 a second).
    case moveLoupe(x: Double, y: Double)
    /// Remote received a preview frame; camera may send the next one.
    case frameAck
    /// Remote → camera (battery package 2026-12-27): live pictures a second the remote wants now, 0 = none (its screen is
    /// off or the app is in the background). The camera sends at most this, under its own heat, camera-pressure and
    /// power-saver caps (StreamRate). An older camera can't read it and keeps pacing by the acknowledgement, which the
    /// remote paces to the same rate.
    case setStreamRate(Double)
    case setRaw(Bool)
    case setCaptureMode(CaptureMode)
    /// Lucky mode: Moon or planet. Sent only to a camera phone whose state has luckyTarget.
    case setLuckyTarget(LuckyImaging.Target)
    /// Focus aid: start the best value again. Sent only to a camera phone whose state has a focusReading.
    case resetFocusBest
    /// Focus aid: log the current reading now (the controls test's focus-aid-reading step; the reading is otherwise
    /// logged every 5 s). Sent only to a camera phone whose state has a focusReading.
    case logFocusReading
    /// Bright view: live pictures brightened by 0...4 stops (never the photos). Sent only to a camera phone
    /// whose state has viewBoost.
    case setViewBoost(Int)
    /// Dark frames for Stack: take them (scope capped) or remove the kept ones. Sent only to a camera phone whose
    /// state has darkFramesSupported.
    case darkFrames(take: Bool)
    /// Stack frames: 12 (today's Stack) or 50...300 (long astro stack). Sent only to a camera phone whose state has
    /// stackFrames.
    case setStackFrames(Int)
    /// Video mode: iOS video stabilization on or off.
    case setStabilizeVideo(Bool)
    /// Scene-motion trigger sensitivity (Off disarms), and arm/disarm.
    case setMotionTrigger(MotionSensitivity)
    case setArmed(Bool)
    /// Picture adjustments (haze, detail, contrast, shadows, highlights) for saved photos.
    case setPicture(PictureSettings)
    /// Both phones' live pictures: true = with picture adjustments, false = original.
    case setPreviewEnhanced(Bool)
    /// Night mode (red screen) on both phones.
    case setNightMode(Bool)
    /// Camera phone's screen off (black, lowest brightness) to save battery; the camera keeps working.
    case setScreenDark(Bool)
    /// Conserve power on the camera phone for the current session.
    case setFieldPowerSaver(Bool)
    case setFieldPowerThreshold(Int)
    /// The Field power saver setting (build 11): FieldPowerMode raw value, "off", "automatic" or "on". Saved on the camera.
    case setFieldPowerMode(String)
    /// Saved framings and configurations: save, load, rename, delete, select (Setups.swift).
    case setups(SetupAction)
    /// Diagnostics only (-diagRemoteControlsTest): a controls-test step starts (check false) or is
    /// to be checked (check true: the camera reads itself back into its state). Logged with the
    /// step ID on the camera phone, so both phones' logs can be matched step by step.
    case controlsTestStep(id: String, check: Bool)
    /// Press and hold on the live picture: AE/AF lock at that point (portrait picture 0...1, origin top-left; in manual
    /// focus or exposure only the automatic one). Sent only to a camera phone whose state has aeafLockSupported (an
    /// older build cannot read it; the remote then says the camera phone needs updating).
    case lockAEAFAt(x: Double, y: Double)
    /// Press and hold on the last-photo thumbnail: Delete / Flag / Reject the camera phone's newest justScope photo
    /// (Share is done on the remote with its own copy). Sent only to a camera phone whose state has lastPhotoActionsSupported.
    case lastPhoto(LastPhotoAction)
    /// Appearance on the remote: use this theme (Night off) on the camera phone, which both phones then follow
    /// (Design/Themes.md). Sent only to a camera phone whose state has a theme (an older one cannot read it).
    case setTheme(ThemeDefinition)
    /// Mounting mode on or off (Design/Mounting-Mode.md): shutter off, zoom 1×, focus ∞, only the live picture. Sent only
    /// to a camera phone whose state has mountingSupported (an older one cannot read it).
    case setMounting(Bool)
    /// Scope / No scope (E23, Design/Scope-Modes.md): switch the camera phone to the mode by its raw value ("scope",
    /// "noScope"). Sent only to a camera phone whose state has scopeMode (an older one cannot read it); refused while
    /// mounting and while anything takes pictures.
    case setScopeMode(String)
    /// Photos' aspect ratio (Design/Aspect-Ratio.md) by its raw value ("4:3", "3:2", "16:9", "1:1", "eyepiece"). Sent only
    /// to a camera phone whose state has aspectRatio (an older one cannot read it).
    case setAspectRatio(String)
    /// Metering (Design/Metering.md) by its raw value ("whole", "centre", "spot", "highlights"). Sent only to a camera
    /// phone whose state has metering (an older one cannot read it).
    case setMetering(String)
    /// Exposure bracketing in Single (Design/Bracketing.md): photos per press (0 off, 3, 5) and the step in thirds of an
    /// EV. Sent only to a camera phone whose state has bracket.
    case setBracket(BracketSettings)
    /// Video settings (Design/Video-Settings.md): resolution, frame rate, sound, microphone, stabilisation. Sent only to a
    /// camera phone whose state has videoSettings (an older one cannot read it); refused while recording and mounting.
    case setVideoSettings(VideoSettings)
    /// The Photo / Video switch: true = Video mode, false = the photo mode used last. Sent only to a camera phone whose
    /// state has videoSettings.
    case setPhotoVideo(Bool)
    /// RAW kind (J15, Design/RAW-And-High-Resolution.md) by its raw value ("bayer", "proRAW"). Sent only to a camera phone
    /// whose state has rawKind (an older one cannot read it); refused while mounting like the other Shoot options.
    case setRawKind(String)
    /// Photo resolution of the camera phone's current Scope mode ("standard", "full"). Sent only to a camera phone whose
    /// state has photoResolution.
    case setPhotoResolution(String)
    /// Manual exposure with ISO chosen by the camera from the metered brightness (shutter priority, J14). Sent only to a
    /// camera phone whose state has slowShutter (an older one cannot read it).
    case setISOAuto(Bool)
    /// ISO Auto's ceiling: 400, 800, 1600, 3200, or nil for Max (the camera's highest). Same condition as setISOAuto.
    case setISOCeiling(Double?)
    /// Watch a long exposure build up (J18): end the run now and save what has built up. Sent only while the camera
    /// phone's state has liveComposite (an older build never has it).
    case stopAndKeep
    /// Macro on or off (J16, Design/Macro.md; No scope only). Sent only to a camera phone whose state has macro.
    case setMacro(Bool)
    /// The autofocus range limit by its raw value ("full", "near", "far"; J17, Design/Focus-Range-Limit.md). Same
    /// condition as setMacro.
    case setFocusRange(String)
    /// Smart suggestions (E29, Design/Smart-Suggestions.md): the chip was answered (Suggestion and SuggestionAnswer raw
    /// values: accept, dismiss, neverAgain). The camera phone carries out an accepted action itself. Sent only for a
    /// chip in the camera phone's state (an older camera has none).
    case suggestion(kind: String, answer: String)
    /// The out-of-focus warning was tapped away on the remote (FocusWarning.swift, Design/Focus-Warning.md). Sent only
    /// while the camera phone's state has the warning (an older camera has none).
    case dismissFocusWarning
}

/// The camera phone's Macro and autofocus range limit, as the remote shows them (J16/J17).
struct MacroState: Codable, Equatable {
    var on: Bool
    /// How Macro is done on this camera phone (MacroRules.Plan raw value: "ultraWide" or "mainClosest").
    var plan: String
    /// The person's chosen autofocus range (FocusRange raw value); with Macro on, near is in effect.
    var focusRange: String
    /// The camera takes a range (iOS: isAutoFocusRangeRestrictionSupported).
    var focusRangeSupported: Bool
}

/// The camera phone's slow shutter and ISO Auto, as the remote shows them (J3/J14).
struct SlowShutterState: Codable, Equatable {
    /// The camera's own longest shutter; a slower manual shutter is a Long exposure (stacked frames at this length).
    var deviceMaxDuration: Double
    /// What the live view runs at now (1/15 s or faster in photo modes).
    var liveDuration: Double
    var liveISO: Float
    /// The live view is darker than the photo by this many stops (the ISO range stopped the match); nil when not split.
    var liveDarkerStops: Double?
    var isoAuto: Bool
    /// ISO Auto's ceiling; 0 = Max (the camera's highest).
    var isoCeiling: Double
    /// ISO Auto is stopped by the ceiling or the lowest ISO: the photo is this many stops darker (> 0) or brighter (< 0).
    var autoISOShortStops: Double?
    /// Seconds left while a slow still is exposing (the live view may pause meanwhile); nil otherwise.
    var exposingSeconds: Int?
    /// Frames of a running Long exposure (its progress is burstProgress); nil otherwise.
    var longExposureFrames: Int?

    /// ISO Auto's ceiling as the commands carry it (nil = Max).
    var ceiling: Double? { isoCeiling > 0 ? isoCeiling : nil }
}

extension RemoteState {
    /// The camera phone's mode; Scope from an older build (no scopeMode in its state).
    var shownScopeMode: ScopeMode { ScopeMode.from(scopeMode) }
    /// Merge bracket and the focus bracket are offered by this camera phone (E3/E14).
    var focusBracketOffered: Bool { bracketExtras == true }
}

/// Shoot tab mode: one photo, burst keeping the sharpest, a stack combined into one photo, video, or
/// lucky imaging (Moon and planets: many frames from the live stream, the sharpest few combined).
enum CaptureMode: String, Codable, CaseIterable {
    case single = "Single"
    case burst = "Burst"
    case stack = "Stack"
    case video = "Video"
    case lucky = "Lucky"

    /// Modes a remote may offer: Lucky only when the camera phone has it (its state has luckyTarget).
    static func offered(cameraHasLucky: Bool) -> [CaptureMode] {
        cameraHasLucky ? allCases : allCases.filter { $0 != .lucky }
    }
}

extension RemoteCommand {
    /// Commands sent continuously while a slider is dragged; only the latest of each kind matters.
    var sliderKey: String? {
        switch self {
        case .setLensPosition: return "lens"
        case .setZoom: return "zoom"
        case .setExposureBias: return "bias"
        case .setManualExposure: return "manualExposure"
        case .setWhiteBalance: return "whiteBalance"
        case .setPicture: return "picture"
        case .moveLoupe: return "loupe"
        default: return nil
        }
    }
}

/// The armed motion trigger: watching the scene, or paused because the phone or the whole
/// picture moved (it starts afresh once things are still).
enum TriggerStatus: String, Codable {
    case watching
    case pausedPhoneMoving
    case pausedPictureMoved
}

enum WhiteBalanceMode: String, Codable, CaseIterable {
    case auto = "Auto"
    case locked = "Lock"
    case manual = "Manual"
}

struct RemoteState: Codable, Equatable {
    var lensPosition: Float
    var isFocusLocked: Bool
    var isManualExposure: Bool
    var isExposureLocked: Bool
    var exposureBias: Float
    var exposureDuration: Double
    var iso: Float
    var minDuration: Double
    var maxDuration: Double
    var minISO: Float
    var maxISO: Float
    var whiteBalance: WhiteBalanceMode
    var temperature: Float
    var tint: Float
    var zoom: Double
    var maxZoom: Double
    var rawSupported: Bool
    var rawEnabled: Bool
    var captureMode: CaptureMode
    var stabilizeVideo: Bool
    var isRecording: Bool
    var recordingSeconds: Int
    var motionTrigger: MotionSensitivity
    var isArmed: Bool
    /// What the armed motion trigger is doing (shown as ARMED / PAUSED).
    var triggerStatus: TriggerStatus
    var repeatSettings: RepeatSettings
    var isRepeating: Bool
    var repeatShots: Int
    var repeatNextIn: Int?
    var repeatElapsed: Int
    var batteryPercent: Int?
    var picture: PictureSettings
    var countdown: Int?
    var isWaitingForSteady: Bool
    /// Shake meter on the camera phone.
    var shake: ShakeLevel
    /// Frame number while a burst or stack is being taken.
    var burstProgress: Int?
    var isCapturing: Bool
    var message: String?
    /// On-screen warnings from the camera phone (too hot, battery, storage, save failed, …).
    var warnings: [DeviceWarning]
    /// Enhanced (true) or Original, one choice for both phones' live pictures (operator rule
    /// 2026-12-10: the remote must see what the camera phone sees). Held by the camera phone.
    var viewEnhanced: Bool
    /// The camera phone is hot, so both live pictures show the Original for now.
    var viewEnhancementPaused: Bool
    /// Night mode (red screen), one setting for both phones (operator, 2026-12-10).
    var nightMode: Bool
    /// The camera phone's screen is off (black) to save battery; set from either phone.
    var screenDark: Bool
    /// Nil for a camera on an older build.
    var fieldPowerSaver: Bool? = nil
    var fieldPowerThreshold: Int? = nil
    /// The Field power saver setting (FieldPowerMode raw value); nil from a camera on build 10 or older.
    var fieldPowerMode: String? = nil
    /// Saved framings and configurations, held by the camera phone. Optional: a camera phone on
    /// an older build sends none, and the remote says so instead of failing to read the state.
    var setups: SetupsState? = nil
    /// The camera phone takes setPreviewLoupeArea / moveLoupe (movable loupe). Nil from an older
    /// build: the remote then asks for the centre loupe and says the area can't be moved.
    var loupeAreaSupported: Bool? = nil
    /// Diagnostics only: the camera's own readback for the controls-test step last checked.
    var controlsReadback: ControlsReadback? = nil
    /// Photos taken and still being adjusted and saved on the camera phone (shown on the shutter).
    /// Nil from an older build.
    var pendingSaves: Int? = nil
    /// Count of shutter presses whose picture has been taken; a change means the camera is ready
    /// for the next press, even when the busy state flipped too fast to be sent. Nil from an older build.
    var shotsTaken: Int? = nil
    /// What a tap on the picture sets on the camera phone. Nil from an older build (taps then
    /// always set focus and exposure, and the remote hides the choice).
    var tapAction: TapAction? = nil
    /// The camera phone takes autoFocusOnly (nil from an older build: the remote sends unlock instead).
    var focusAutoOnly: Bool? = nil
    /// The eyepiece's image circle as the camera phone sees it now (nil: no ring seen, or an older build).
    var eyepieceRing: EyepieceRingInfo? = nil
    /// The camera phone takes fitZoomToEyepiece with or without a ring (it says "No eyepiece ring seen"), so the remote
    /// always shows the button, as Android does (2026-12-25). Nil from an older build: shown only while a ring is seen.
    var fitToEyepieceSupported: Bool? = nil
    /// The camera phone sends its diagnostics log when the remote asks (Send diagnostics). Nil
    /// from an older build: the remote then sends its own log only and says why.
    var diagnosticsSupported: Bool? = nil
    /// Burst size, Fast shutter and shutter limit (FastShooting.swift). Nil from an older build
    /// (burst 10 keep 3, and the remote hides these controls).
    var fastShooting: FastShootingState? = nil
    /// Lucky mode's target on the camera phone. Nil from an older build (no Lucky mode there).
    var luckyTarget: LuckyImaging.Target? = nil
    /// Focus aid reading while a loupe is open. Nil when no loupe is open, and from an older build.
    var focusReading: FocusReading? = nil
    /// Bright view stops on the camera phone (0 = off). Nil from an older build (no Bright view there).
    var viewBoost: Int? = nil
    /// The kept dark frames (nil: none). darkFramesSupported is nil from an older build.
    var darkFrame: DarkFrameInfo? = nil
    var darkFramesSupported: Bool? = nil
    /// Dark frame number while they are being taken.
    var darkProgress: Int? = nil
    /// Stack frames on the camera phone, and whether a long stack is running (the shutter then stops it).
    /// Nil from an older build.
    var stackFrames: Int? = nil
    var isLongStacking: Bool? = nil
    /// The newest photo as it was taken (settings, motion, burst/stack frame scores; ShotRecords.swift). Nil
    /// from an older build, which also cannot answer shot requests.
    var lastShot: ShotInfo? = nil
    /// Scope focus helper (FocusHelper.swift). Optional so camera and remote can still pair with older builds.
    var scopeFocusSupported: Bool? = nil
    var scopeFocus: ScopeFocusState? = nil
    /// Press and hold (Design/Press-And-Hold.md): the camera phone takes lockAEAFAt and lastPhoto. Nil from an older
    /// build: the remote's holds on the picture and the thumbnail then say the camera phone needs updating.
    var aeafLockSupported: Bool? = nil
    var lastPhotoActionsSupported: Bool? = nil
    /// The AE/AF lock a hold set and still holds (HoldLockPlan raw value; nil: none, or an older build).
    var aeafLock: String? = nil
    /// The camera phone's theme when Night is off (Design/Themes.md: the remote follows it; Night is nightMode).
    /// Nil from an older build: the remote then keeps its own theme.
    var theme: ThemeDefinition? = nil
    /// The drift arrow (DriftArrow.swift): where the subject drifts and when it leaves the view, as the camera phone
    /// measures it; nil while no steady drift is measured. The remote shows it by its own switch, offered only when
    /// driftArrowSupported (nil from an older build).
    var driftArrow: DriftArrowReading? = nil
    var driftArrowSupported: Bool? = nil
    /// Mounting mode (Design/Mounting-Mode.md): the camera phone's shutter is off and the remote shows its banner. Nil from
    /// an older build, which also has no mountingSupported: the remote then offers no Mounting button.
    var mounting: Bool? = nil
    var mountingSupported: Bool? = nil
    /// Scope / No scope (E23, Design/Scope-Modes.md): the camera phone's mode ("scope" / "noScope"). Nil from an older
    /// build: the remote shows no switch and its panel looks as before (Fit to eyepiece, the scope focus assistant).
    var scopeMode: String? = nil
    /// No scope's lens buttons as user zooms (for example [0.5, 1, 3]); nil in Scope or with one lens.
    var lensZooms: [Double]? = nil
    /// The lowest user zoom now (0.5 in No scope with an ultra wide); nil from an older build = 1.
    var minZoom: Double? = nil
    /// The lens streaming now ("ultraWide", "wide", "telephoto"); nil from an older build.
    var activeLens: String? = nil
    /// No scope's level line: the camera phone's roll (degrees, 0 upright and level, ±90 sideways; 0.5° steps with
    /// hysteresis, sent at most twice a second and only while this remote shows the picture); nil in Scope.
    var levelTilt: Double? = nil
    /// No scope's front/back tilt (ScopePitch): the camera's elevation (degrees, + up; 0.5° steps), sent with levelTilt;
    /// nil in Scope and from an older build (the remote then shows the level line alone).
    var levelPitch: Double? = nil
    /// True when levelPitch is the scope's own elevation (Scope with a scope level calibration, feat/scopelevelcal),
    /// false when it is the phone camera's; nil from an older build or while no pitch is sent.
    var levelPitchCalibrated: Bool? = nil
    // Optional for compatibility with camera phones that only send ISO.
    var tipMean: Double? = nil
    var tipClipped: Double? = nil
    /// The camera in use takes a custom exposure; false where it can't (some virtual cameras), and the full-screen
    /// sideways drag then sets the shutter limit instead (FullScreenGestureRules.shutterPath). Nil from an older build.
    var customExposureSupported: Bool? = nil
    /// Photos' aspect ratio on the camera phone (AspectRatio raw value), and the part of the upright live picture a photo
    /// keeps ([x, y, width, height], 0...1, origin top left; nil when the whole picture: 4:3, or Video). The remotes dim
    /// the rest as the camera phone does. Nil from an older build: no choice and no mask on the remote.
    var aspectRatio: String? = nil
    var aspectCrop: [Double]? = nil
    /// No scope only: the camera phone's hold as its capture angle (PhoneHold: 90 upright, 0 top to the left, 180 top to
    /// the right, 270 upside down), so the remote turns the picture upright (Design/Phone-Hold.md). Nil in Scope (the
    /// picture stays as the eyepiece shows it) and from an older build (not turned).
    var hold: Int? = nil
    /// Metering on the camera phone (MeteringMode raw value) and the app's correction in use (EV); nil from an older build
    /// (no choice shown on the remote).
    var metering: String? = nil
    var meteringCorrection: Double? = nil
    /// Exposure bracketing in Single; nil from an older build (no bracket rows on the remote).
    var bracket: BracketSettings? = nil
    /// The camera phone has Merge bracket and the focus bracket (E3/E14; BracketSettings.merge, focusShots); nil from an
    /// older build, whose remote rows stay exposure-only.
    var bracketExtras: Bool? = nil
    /// Video settings (Design/Video-Settings.md) and the camera phone's choices for them; the sound level while recording
    /// with sound (dBFS, 2 dB steps). Nil from an older build: no Photo / Video switch and no Video settings row there.
    var videoSettings: VideoSettings? = nil
    var videoOffered: VideoOffered? = nil
    var audioLevel: Double? = nil
    /// The 16:9 video's part of the upright live picture in Video mode ([x, y, width, height], 0...1), dimmed outside
    /// like the photos' aspect mask. Nil outside Video mode and from an older build.
    var videoCrop: [Double]? = nil
    /// J15: the RAW kinds the camera phone has and the one chosen (RawKind raw value), and its Full resolution size
    /// (nil when its camera has none) with the current mode's choice (PhotoResolution raw value). Nil from an older
    /// build: the remote offers neither choice.
    var bayerRawSupported: Bool? = nil
    var proRAWSupported: Bool? = nil
    var rawKind: String? = nil
    var fullResolutionPixels: PixelSize? = nil
    var photoResolution: String? = nil
    /// Slow shutter and ISO Auto on the camera phone (J3/J14, Design/Slow-Shutter.md, Design/Shutter-Priority.md). Nil from
    /// an older build: the remote hides ISO Auto and its ceiling, and shows no live-view note.
    var slowShutter: SlowShutterState? = nil
    /// Macro and the autofocus range on the camera phone (J16/J17). Nil from an older build: the remote hides both.
    var macro: MacroState? = nil
    /// A run's result building up on the camera phone (J18, Design/Live-Long-Exposure.md): what, how many frames, how
    /// long. The remote shows the label and Stop and keep over the picture, which is then that result. Nil when nothing
    /// builds up, and from an older build.
    var liveComposite: LiveCompositeState? = nil
    /// The smart-suggestion chip on the camera phone (E29, Design/Smart-Suggestions.md); the remote shows the same chip
    /// and answers with .suggestion. Nil when none, and from an older build.
    var suggestion: ShownSuggestion? = nil
    /// The out-of-focus warning on the camera phone (FocusWarning.swift, Design/Focus-Warning.md); the remote shows the
    /// same warning and can tap it away (.dismissFocusWarning). Nil when none, and from an older build.
    var focusWarning: FocusWarningInfo? = nil

    var isBusy: Bool { countdown != nil || isWaitingForSteady || isCapturing }

    /// What the shutter button sends: in video mode an explicit start or stop matching what the
    /// button shows now, otherwise a photo shutter.
    func shutterCommand(delay: Int) -> RemoteCommand {
        if isRecording { return .record(start: false, delay: 0) }
        if isRepeating { return .repeatRun(start: false, delay: 0) }
        // A long stack is stopped by the shutter (the camera phone keeps what was combined).
        if isLongStacking == true { return .shutter(delay: 0) }
        if captureMode == .video { return .record(start: true, delay: delay) }
        if repeatSettings.enabled { return .repeatRun(start: true, delay: delay) }
        return .shutter(delay: delay)
    }

    /// "Repeat 3 of 30 · next 0:07 · 82%" (count-limited) or "Repeat 3 · 1:20 of 10:00 · …", on screen.
    var repeatStatus: LocalizedStringResource? {
        guard isRepeating else { return nil }
        let s = repeatSettings
        var parts: [String] = []
        if s.limitCount {
            parts.append(String(localized: "Repeat \(repeatShots) of \(s.count)", comment: "Repeat run: photo number of total"))
        } else {
            parts.append(String(localized: "Repeat \(repeatShots)", comment: "Repeat run: photo number"))
        }
        if s.limitTime {
            parts.append(String(localized: "\(RepeatSettings.clock(repeatElapsed)) of \(RepeatSettings.clock(s.minutes * 60))",
                                comment: "Repeat run: time elapsed of total, as clock times"))
        }
        if let next = repeatNextIn {
            parts.append(String(localized: "next \(RepeatSettings.clock(next))", comment: "Repeat run: time to the next photo"))
        }
        if let battery = batteryPercent { parts.append("\(battery)%") }
        return "\(parts.joined(separator: " · "))"
    }

    /// The same in English (the assistants read it; their texts are not translated yet).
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

    /// "Burst 3 of 10" / "Stack 3 of 12" while the frames are being taken.
    var frameProgressText: LocalizedStringResource? {
        if let d = darkProgress { return "Dark frame \(d) of \(DarkFrames.frameCount)" }
        // A slow still exposing (J3): the live view may pause meanwhile, so say why.
        if let frames = slowShutter?.longExposureFrames, let n = burstProgress {
            if let left = slowShutter?.exposingSeconds {
                return LocalizedStringResource("Long exposure \(n) of \(frames) · \(left) s",
                                               comment: "A long exposure (stacked frames) running: frame number, total frames, seconds left of this frame")
            }
            return LocalizedStringResource("Long exposure \(n) of \(frames)", comment: "A long exposure (stacked frames) running: frame number of total")
        }
        if let left = slowShutter?.exposingSeconds {
            return LocalizedStringResource("Exposing \(left) s", comment: "A slow shutter photo is being exposed: seconds left")
        }
        guard let n = burstProgress else { return nil }
        switch captureMode {
        case .stack: return "Stack \(n) of \(stackFrames ?? CameraModel.stackCount)"
        case .lucky: return "Lucky \(n) of \((luckyTarget ?? .moon).frameCount)"
        default: return "Burst \(n) of \(fastShooting?.burst.shots ?? BurstSettings.standard.shots)"
        }
    }
}

/// The last photo, as reviewed on the remote phone.
struct ReviewImages {
    var overview: UIImage
    /// Centre of the photo at full resolution (one image pixel per screen pixel when shown at 100%).
    var centre: UIImage
    var received: Date
}

private struct Packet: Codable {
    var command: RemoteCommand?
    var state: RemoteState?
    /// Camera to a turned-away remote: the name of the remote that has the camera.
    var busyWith: String? = nil
    /// "Save photos on" (PhotoTransferService). Optional: builds without it ignore the field.
    var transfer: TransferMessage? = nil
    /// Who asked for the command on the remote, when not a tap there ("Siri/Shortcuts on the
    /// remote", "Claude (Mac connector)"), for the camera phone's log. Older builds ignore it.
    var source: String? = nil
}

/// Whether the current connection passed the pairing handshake, and which Multipeer session is the current one, for
/// the link's own queues (the main thread changes them). Data from any other session, or from the current one before
/// the handshake passes, is not read (logged once per connection).
final class AuthGate {
    private let lock = NSLock()
    private var open = false
    private var sessionID: ObjectIdentifier?
    private var isRemote = false
    private var droppedLogged = false

    var isOpen: Bool { lock.withLock { open } }
    var remote: Bool { lock.withLock { isRemote } }
    func setRole(remote: Bool) { lock.withLock { isRemote = remote } }
    func setSession(_ id: ObjectIdentifier?) { lock.withLock { sessionID = id } }
    func isCurrent(_ id: ObjectIdentifier) -> Bool { lock.withLock { sessionID == id } }
    func setOpen(_ value: Bool) { lock.withLock { open = value; if !value { droppedLogged = false } } }
    /// True the first time something is dropped on this connection (to log it once).
    func firstDrop() -> Bool { lock.withLock { defer { droppedLogged = true }; return !droppedLogged } }
}

final class RemoteLink: NSObject, ObservableObject {
    enum Role { case camera, remote }

    /// Bonjour service name; the device name must match NSBonjourServices in DigiScope-Info.plist.
    /// A Simulator build uses "digiscope-sim" unless -diagLinkService says otherwise (LinkTuning), so it
    /// only sees other simulators: simulators reached the real devices three times on 2026-12-11 (14:07 a
    /// remote reached the camera phone, 18:15 a camera took the iPad remote, 21:48 a fake-remote layout
    /// check joined the iPhone 12 mid-test).
    static var serviceType: String { LinkTuning.serviceType }

    @Published private(set) var connectedPeer: String? {
        didSet { if connectedPeer != oldValue, connectedPeer != nil { DispatchQueue.main.async { self.streamRater.connectionChanged() } } }
    }
    /// Remote side: the live-picture rate this remote asks for (RemoteStreamRate.swift, battery package).
    let streamRater = StreamRateRequester()
    @Published var remoteState: RemoteState? {
        didSet {
            stateReceivedAt = remoteState == nil ? nil : Date()
            if remoteState != oldValue { stateSerial &+= 1 }
        }
    }
    /// Counts changes of the camera's state, for the remote screen's redraw self-check (main).
    private(set) var stateSerial = 0
    /// Remote side: when the camera phone's state last arrived (nil: none). The camera phone sends it at least every
    /// RemoteBattery.keepAliveSeconds; the Scope phone battery ring shows "unavailable" once it is older than
    /// RemoteBattery.staleAfter instead of the last percentage (E5).
    private(set) var stateReceivedAt: Date?
    /// Seconds since the camera phone's state last arrived (nil: none). A diagnostics sample stays fresh.
    var stateAgeSeconds: TimeInterval? {
        showingDiagnosticsSample ? 0 : stateReceivedAt.map { Date().timeIntervalSince($0) }
    }
    /// Last camera-controls summary logged by the remote (only changes are logged).
    private var lastControlsSummary = ""

    /// The camera controls a remote shows, in one comparable line (lens to 3 decimals).
    static func controlsSummary(_ s: RemoteState) -> String {
        String(format: "focus %@ lens %.3f, exposure %@%@ %@ ISO %.0f EV %+.1f, zoom %.2f",
               s.isFocusLocked ? "locked" : "auto", s.lensPosition,
               s.isManualExposure ? "manual" : "auto", s.isExposureLocked ? " locked" : "",
               s.exposureDuration >= 1 ? String(format: "%.1f s", s.exposureDuration)
                                       : String(format: "1/%.0f s", 1 / max(s.exposureDuration, 1e-6)),
               s.iso, s.exposureBias, s.zoom)
    }
    /// Remote side: the live picture, in its own store (LiveFrameStore.swift, plan E21): only the picture's view observes
    /// it, so a new picture no longer rebuilds the whole remote screen.
    let live = LiveFrameStore()
    /// Remote side: a live picture has arrived. Changes only between none and some, never per picture.
    @Published private(set) var hasFrame = false
    /// Remote side: the latest live picture (not observed: read through `live` to follow it).
    var frame: UIImage? {
        get { live.image }
        set {
            if let newValue { live.publish(newValue) } else {
                // Cleared (stop, disconnect): a picture still being decoded for the old connection is not shown after
                // this (battery package review 2026-12-27: it republished the old camera's picture after a disconnect).
                frameGeneration.withLock { $0 += 1 }
                live.clear()
            }
            if hasFrame != (newValue != nil) { hasFrame = newValue != nil }
        }
    }
    /// Moves on each time the live picture is cleared; a decode started before that is dropped (any thread).
    private let frameGeneration = OSAllocatedUnfairLock(initialState: 0)
    /// Remote side: the last photo taken (overview + full-resolution centre).
    @Published private(set) var review: ReviewImages?
    /// Remote side: exposure warnings computed from the live picture (when enabled), kept with the picture (E21).
    var exposure: ExposureAnalysis? { live.exposure }
    /// Remote side: whether to compute exposure warnings for incoming frames. Any thread.
    var exposureAnalysisEnabled = false {
        didSet { if !exposureAnalysisEnabled { DispatchQueue.main.async { self.live.setExposure(nil) } } }
    }
    private let analysisContext = CIContext()
    /// When the last exposure analysis ran and the last live picture was acknowledged (a light remote paces its
    /// acknowledgements, LightRemote). Locked: Multipeer calls back on its own queues, not one serial queue (review
    /// 2026-12-27).
    private let frameTimes = OSAllocatedUnfairLock(initialState: (analysis: Date.distantPast, ack: Date.distantPast))

    /// Message kinds on the wire: first byte of every message.
    private enum Kind: UInt8 {
        case packet = 1
        case jpegFrame = 2
        case review = 3
        /// Remote asks the camera phone for its diagnostics log; payload: request ID (UTF-8).
        /// The camera answers with a file resource named "camera-diagnostics-<request ID>.zip".
        case diagnosticsRequest = 4
        /// Camera to remote: its diagnostics package as one message (packages up to 2 MB); payload: one byte
        /// with the request ID's length, the request ID (UTF-8), then the zip. Device test 2026-12-12 08:44: the
        /// resource transfer of a 10 KB package stalled silently (no completion, nothing arrived) while commands on
        /// this reliable channel kept flowing.
        case diagnosticsFile = 5
        /// Remote asks for one of the camera's last photos (ShotRecords.swift: ShotRequest JSON); sent only to a
        /// camera whose state has lastShot (an older one would ignore it). 7 and 8: 5 is the diagnostics package
        /// (main c24ebf3) and 6 is left free next to it.
        case shotRequest = 7
        /// Camera's answer: [4-byte JSON length][ShotReply JSON][review payload].
        case shotReply = 8
        /// Pairing and connection handshake (PairingHandshake.swift: AuthMessage JSON). The only kind read before the
        /// handshake has passed.
        case auth = 9
    }

    /// Camera side: called on the main thread for each command received, with who asked for it
    /// on the remote when that was not a tap there (nil: the remote's own controls).
    var onCommand: ((RemoteCommand, String?) -> Void)?
    /// Camera side: makes this phone's diagnostics file when the remote asks (main).
    var diagnosticsProvider: (@MainActor () async -> URL?)?
    /// Remote side: the request waiting for the camera phone's diagnostics file (main).
    private var pendingDiagnostics: (id: String, continuation: CheckedContinuation<URL?, Never>)?
    /// Link state per peer, so a drop can be told from a failed connection (main).
    private var lastPeerState: [String: MCSessionState] = [:]

    /// "iPhone 12", "iPad Pro 12.9", "Simulator iPhone 17" (LinkTuning.peerName), so each side
    /// shows which device it is connected to.
    private let peerID = MCPeerID(displayName: LinkTuning.peerName)
    private let log = Logger(subsystem: "DigiScope", category: "remote")
    private var session: MCSession? {
        didSet { gate.setSession(session.map(ObjectIdentifier.init)) }
    }
    /// Whether the current connection passed the pairing handshake, readable from the link's queues.
    private let gate = AuthGate()
    /// Main: this side's handshake for the current connection, and a counter that retires stale timeouts.
    private var cameraHandshake: CameraHandshake?
    private var remoteHandshake: RemoteHandshake?
    private var handshakeGeneration = 0
    /// Main: the peer the handshake is with (its name), and the remote ID a camera's pairing request came from.
    private var handshakePeer: String?
    private var pairingRequestID: String?
    /// Camera (main): remotes whose pairing the user declined, not offered again until then.
    private var declinedUntil: [String: Date] = [:]
    /// Remote (main): the camera the user chose to pair with (its camera ID, or name without one).
    private var pairTarget: String?
    /// Remote (main): cameras that refused this remote (not paired, different key), not tried again until the user
    /// pairs or connects by hand.
    private var refusedCameras: [String: AuthRefusal] = [:]
    /// Remote (main): the cameras in view (camera ID, name), whichever link found them.
    private var inView: [(name: String, id: String?)] = []
    /// Remote: started pairing by itself this search (a test run's first camera, or the only camera in view on first use).
    private var autoPairDone = false
    /// Remote: the first-use list ("no camera paired yet, N in view") was logged this search.
    private var firstUseListLogged = false
    /// Remote (main): the key (camera ID, or name) of the camera the handshake is with.
    private var remoteCameraKey: String?
    /// Main: the device the current connection proved its pairing with (its ID).
    private var lastAuthenticatedID: String?

    /// A camera phone in view, for the remote's camera list.
    struct NearbyCamera: Identifiable, Equatable {
        /// The camera ID, or its name when it has none (an older build).
        var id: String
        var name: String
        var cameraID: String?
        var paired: Bool
    }
    /// Remote: the cameras in view, paired ones first.
    @Published private(set) var nearbyCameras: [NearbyCamera] = []
    /// The code to compare while pairing, and the other device's name (both sides).
    struct PairingPrompt: Equatable {
        var code: String
        var peerName: String
        /// This side tapped Pair and waits for the other.
        var answered = false
    }
    @Published private(set) var pairingPrompt: PairingPrompt?
    /// The last refusal, for the screens (the other device's name and why).
    struct PairingNotice: Equatable { var peerName: String; var reason: AuthRefusal; var cameraKey: String? }
    @Published private(set) var pairingNotice: PairingNotice?
    /// Connected at the link level and checking the pairing with this device (name).
    @Published private(set) var checkingPairingWith: String?
    /// Kept pairings changed (paired or forgotten), for lists that show them.
    @Published private(set) var pairingsChanged = 0
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    /// The Network.framework link when chosen with -diagLinkTransport nw (prototype; NWLink.swift).
    private var nwLink: NWLink?

    /// This install's own short ID. iOS gives apps only "iPhone" or "iPad" as the device name, so
    /// names can't tell two iPhones apart: a second iPhone remote was taken for the connected one
    /// reconnecting (2026-12-10). Remotes send it with their invitation; the camera advertises the
    /// connected remote's ID so a turned-away remote can say why.
    private static let installID: String = {
        let key = "linkInstallID"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = String(UUID().uuidString.prefix(8))
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()
    /// Camera side: ID and name of the connected remote, and of the one just accepted (main).
    private var connectedRemote: (id: String?, name: String)?
    private var pendingRemote: (id: String?, name: String)?
    /// The accepted remote's claim lapses after this if it never connects (main).
    private var pendingUntil = Date.distantPast
    /// Remote side: after being told the camera is busy, ask again only after this (main).
    private var busyRetryAfter = Date.distantPast
    private static let busyRetryInterval = 10.0
    /// Remote side: the camera phone is connected to another remote, named here (main).
    @Published private(set) var cameraBusyWith: String?
    /// The connected phone sends messages this version cannot read (different app versions), by
    /// name; shown on screen so a connected-but-silent link is explained (main).
    @Published private(set) var unreadablePeer: String?
    private var lastSentState: RemoteState?
    private var pendingState: RemoteState?
    private var lastPublish = Date.distantPast
    private var flushScheduled = false
    /// Slider commands waiting to be sent, latest per kind (main thread). A zoom drag sent dozens
    /// a second (2026-12-10), queueing other commands behind them on the reliable channel.
    private var pendingSliders: [String: RemoteCommand] = [:]
    private var pendingSliderOrder: [String] = []
    /// Last value actually sent per slider kind.
    private var lastSliderValues: [String: RemoteCommand] = [:]
    private var lastSliderSend = Date.distantPast
    private var sliderFlushScheduled = false
    private static let sliderInterval = 1.0 / 15
    /// Remote side: camera phones seen, the time an invitation may still be pending until, and a
    /// timer that invites again while not connected (main thread). Inviting only once, on
    /// discovery, left the remote stuck if that invitation was declined or timed out.
    private var foundPeers: [MCPeerID] = []
    /// Remote side (main): each found camera's advertised ID, and cameras skipped until a time because they
    /// did not answer an invitation within LinkTuning.answerWait while another camera was in view.
    private var foundIDs: [MCPeerID: String] = [:]
    /// Remote side (main): each found camera's test group tag (test runs with -diagPairGroup only), and the cameras
    /// already logged as skipped for being in another group (logged once each).
    private var foundGroups: [MCPeerID: String] = [:]
    private var groupSkipLogged: Set<MCPeerID> = []
    private var silentUntil: [MCPeerID: Date] = [:]
    private var invitePendingUntil = Date.distantPast
    private var retryTimer: Timer?
    private static var inviteTimeout: Double { LinkTuning.inviteTimeout }
    private static let retryInterval = 4.0
    /// Per-attempt connection log (LinkAttempts.swift); main thread.
    private var attempts = LinkAttemptLog(side: "remote")
    /// Remote side: the camera phone being connected to, and the attempt number, shown while
    /// connecting ("Connecting to iPhone… attempt 2") instead of a silent spinner (main).
    @Published private(set) var connectingTo: String?
    @Published private(set) var connectAttempt = 0
    /// Remote side: looking for (or advertising to) camera phones could not start, with the system's error code
    /// (-72008: local network access off, or the link name not allowed); shown on the remote with where to turn it
    /// on, and cleared when a camera is found (main). Mac as-is check 2026-12-25: only a silent spinner showed.
    @Published private(set) var lookingFailedCode: Int?

    /// A link session with the current encryption setting.
    private func makeSession() -> MCSession {
        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: LinkTuning.encryption)
        session.delegate = self
        return session
    }

    func start(role: Role) {
        stop()
        // Test clean-up (diagnostics only): -diagLinkForgetInstallID YES removes this device's link ID, for a
        // device that did not have one before a test (found-state diff, 2026-12-12).
        if CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagLinkForgetInstallID"),
           UserDefaults.standard.object(forKey: "linkInstallID") != nil {
            UserDefaults.standard.removeObject(forKey: "linkInstallID")
            CaptureDiagnostics.mark("link: install ID removed (diagnostics clean-up; a new one is made only when this device invites as a remote)")
        }
        attempts = LinkAttemptLog(side: role == .camera ? "camera" : "remote")
        attempts.searchStarting()
        gate.setRole(remote: role == .remote)
        gate.setOpen(false)
        PairingStore.forgetTestPairingsIfRequested()
        CaptureDiagnostics.mark("pairing: \(PairingStore.pairsWithAnyForTests ? "test run: every device counts as paired" : "\(PairingStore.all().count) device(s) paired")\(PairingStore.testGroupTag.map { "; test group \($0): only devices of this group are connected to" } ?? (PairingStore.pairsWithAnyForTests ? "; no test group (no -diagPairGroup and no \(TestLogFiles.pairGroupFileName))" : ""))")
        if showPairingPreviewIfRequested(role: role) { return }
        LinkNetwork.shared.start()
        LinkNetwork.shared.onChange = { [weak self] text in
            guard let self, self.session != nil else { return }
            CaptureDiagnostics.mark("link: network changed while \(self.connectedPeer == nil ? "not connected" : "connected to \(self.connectedPeer ?? "")") – \(text)")
        }
        CaptureDiagnostics.mark("link: starting as \(role == .camera ? "camera" : "remote") \"\(LinkTuning.peerName)\" on link name \"\(Self.serviceType)\", \(LinkTuning.summary), network \(LinkNetwork.shared.summary)")
        PhotoTransferService.shared.attach(self, role: role)
        if LinkTuning.transport == .network {
            if role == .remote { streamRater.start(link: self) }
            startNetworkLink(role: role)
            return
        }
        self.session = makeSession()
        switch role {
        case .camera:
            advertise()
        case .remote:
            streamRater.start(link: self)
            let browser = MCNearbyServiceBrowser(peer: peerID, serviceType: Self.serviceType)
            browser.delegate = self
            browser.startBrowsingForPeers()
            self.browser = browser
            retryTimer = Timer.scheduledTimer(withTimeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
                self?.inviteIfNeeded()
            }
        }
    }

    /// Camera side (main): starts advertising. Started once: restarting it to announce "busy"
    /// dropped the remote that had just connected, and other remotes saw stale announcements
    /// (2026-12-10), so a turned-away remote is told directly instead (handleBusySession).
    private func advertise() {
        // The camera's ID lets a remote find the camera it last used among several (LinkTuning.pick).
        // A test run's group tag too (PairGroup.swift), so the other run's remotes skip this camera.
        var info = ["id": LinkTuning.cameraID]
        if let tag = PairingStore.testGroupTag { info[PairGroup.discoveryKey] = tag }
        let advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: info, serviceType: Self.serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
    }

    /// Camera side (main): sessions with remotes let in only to be told the camera is busy.
    private var busySessions: [MCSession] = []

    /// Camera side (main): tell a turned-away remote which remote has the camera, then let go.
    private func handleBusySession(_ session: MCSession, index: Int, peer: MCPeerID, state: MCSessionState) {
        switch state {
        case .connected:
            let busyName = (connectedRemote ?? pendingRemote)?.name ?? "another remote"
            var data = Data([Kind.packet.rawValue])
            if let json = try? JSONEncoder().encode(Packet(command: nil, state: nil, busyWith: busyName)) {
                data.append(json)
                try? session.send(data, toPeers: [peer], with: .reliable)
            }
            CaptureDiagnostics.mark("link: told \(peer.displayName) the camera is connected to \(busyName)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { session.disconnect() }
        case .notConnected:
            busySessions.remove(at: index)
        default:
            break
        }
    }

    /// Remote side (main thread): invite the most recently seen camera phone unless connected or
    /// an invitation is still pending.
    private func inviteIfNeeded() {
        guard let browser, var session, session.connectedPeers.isEmpty,
              Date() >= invitePendingUntil, Date() >= busyRetryAfter, !foundPeers.isEmpty else { return }
        // The camera last connected to first; cameras that recently didn't answer only if nothing else is in view.
        let now = Date()
        // Only paired cameras, or the one the user chose to pair with; never a stranger by itself.
        let allowed = foundPeers.filter { mayConnect(name: $0.displayName, id: foundIDs[$0]) && inMyTestGroup($0) }
        let answering = allowed.filter { (silentUntil[$0] ?? .distantPast) <= now }
        let pool = answering.isEmpty ? allowed : answering
        // All cameras in view, not the answering pool: a test camera in view that did not answer (link.sh's decoy) is
        // not waited for (NWLink loopback test 2026-12-26: waiting for it held the remote 8 s).
        if LinkTuning.waitForPreferred(inView: foundPeers.map(\.displayName), lookingFor: attempts.searchAge) {
            if !attempts.preferredWaitLogged {
                attempts.preferredWaitLogged = true
                CaptureDiagnostics.mark("link: waiting up to \(Int(LinkTuning.preferredWait)) s for the test's camera \(LinkTuning.preferredCameraForTest ?? "") (in view: \(pool.map(\.displayName).joined(separator: ", ")))")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.inviteIfNeeded() }
            return
        }
        guard let index = LinkTuning.pick(pool.map { ($0.displayName, foundIDs[$0]) }) else { return }
        let peer = pool[index]
        if LinkTuning.freshSessionPerAttempt, attempts.number > 0 {
            // Hypothesis test: a session that failed once may keep failing.
            Self.retire(session)
            session = makeSession()
            self.session = session
        }
        invitePendingUntil = Date().addingTimeInterval(Self.inviteTimeout)
        attempts.begin(peer: LinkAttemptLog.tag(peer), detail: "inviting")
        connectingTo = peer.displayName
        connectAttempt = attempts.number
        browser.invitePeer(peer, to: session, withContext: PairGroup.inviteContext(installID: Self.installID, tag: PairingStore.testGroupTag),
                           timeout: Self.inviteTimeout)
        // Another camera in view: don't wait out one that doesn't answer (a silent "iPhone" cost ~10.6 s per launch,
        // 2026-12-12 00:57–01:01). Skipped for LinkTuning.silentSkip, then tried again like any other.
        if pool.count > 1 {
            let number = attempts.number
            DispatchQueue.main.asyncAfter(deadline: .now() + LinkTuning.answerWait) { [weak self, weak session] in
                guard let self, let session, session === self.session, self.attempts.isActive,
                      self.attempts.number == number, !self.attempts.answered, session.connectedPeers.isEmpty else { return }
                self.silentUntil[peer] = Date().addingTimeInterval(LinkTuning.silentSkip)
                let others = pool.filter { $0 != peer }
                let next = LinkTuning.pick(others.map { ($0.displayName, self.foundIDs[$0]) }).map { others[$0].displayName } ?? "another camera"
                CaptureDiagnostics.mark("link: camera \(peer.displayName) didn't answer in \(Int(LinkTuning.answerWait)) s; trying \(next)")
                self.attempts.end("camera didn't answer in \(Int(LinkTuning.answerWait)) s")
                self.invitePendingUntil = .distantPast
                session.cancelConnectPeer(peer)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.inviteIfNeeded() }
            }
        }
        // Test switch: give up early on an attempt that has not connected (measured 2026-12-11:
        // working attempts connect in 2.4–4.1 s; stuck ones hang ~10 s and never recover).
        if let giveUp = LinkTuning.giveUpAfter {
            let number = attempts.number
            DispatchQueue.main.asyncAfter(deadline: .now() + giveUp) { [weak self, weak session] in
                guard let self, let session, session === self.session, self.attempts.isActive,
                      self.attempts.number == number, session.connectedPeers.isEmpty else { return }
                self.attempts.end("given up by the remote after \(giveUp) s")
                // The cancel's own "not connected" report then asks again (0.3 s later); asking
                // here as well would overlap two invitations. The retry timer is the fallback.
                self.invitePendingUntil = .distantPast
                session.cancelConnectPeer(peer)
            }
        }
    }

    /// A diagnostics sample is on screen (diagnostics only).
    private var showingDiagnosticsSample = false
    /// Diagnostics only: where commands go while the sample camera is shown (RemoteScreen sets it).
    var diagnosticsLoopback: ((RemoteCommand) -> Void)?

    /// Diagnostics only (-diagFakeRemote YES): show a sample camera state and picture as if a camera
    /// phone were connected, so the remote layout can be checked without one (Simulator, iPad).
    func injectDiagnosticsSample(state: RemoteState, frame: UIImage, peer: String) {
        guard CaptureDiagnostics.fakeRemote else { return }
        CaptureDiagnostics.mark("remote: showing a diagnostics sample camera state (\(peer))")
        // Connection events (e.g. a failed invitation) must not clear the sample.
        showingDiagnosticsSample = true
        remoteState = state
        self.frame = frame
        connectedPeer = peer
    }

    func stop() {
        streamRater.stop()
        attempts.end("link stopped")
        connectingTo = nil
        connectAttempt = 0
        retryTimer?.invalidate()
        retryTimer = nil
        lastSliderValues.removeAll()
        lastCommand = nil
        foundPeers.removeAll()
        foundIDs.removeAll()
        foundGroups.removeAll()
        groupSkipLogged.removeAll()
        silentUntil.removeAll()
        invitePendingUntil = .distantPast
        connectedRemote = nil
        pendingRemote = nil
        cameraBusyWith = nil
        busyRetryAfter = .distantPast
        endHandshake()
        inView = []
        nearbyCameras = []
        autoPairDone = false
        firstUseListLogged = false
        pairTarget = nil
        refusedCameras.removeAll()
        pairingNotice = nil
        nwLink?.stop()
        nwLink = nil
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        if let session {
            if let peer = connectedPeer {
                CaptureDiagnostics.mark("link: stopped while connected to \(peer); its session is let go without callbacks")
            }
            Self.retire(session)
        }
        advertiser = nil
        browser = nil
        session = nil
        lastSentState = nil
        connectedPeer = nil
        remoteState = nil
        frame = nil
    }

    /// Lets a session go: its delegate is cleared first, then it is disconnected. Released with its delegate still set,
    /// MultipeerConnectivity reported the disconnect from the session's own deallocation, and the state handler's
    /// main-queue block then retained a freed session: EXC_BAD_ACCESS in session(_:peer:didChange:) (Mac remote
    /// 2026-12-26 00:30:55, View › Review while connected; the same path runs when a phone switches remote → camera
    /// while connected, and on the camera when a remote replaces its stale connection). Callbacks from a retired
    /// session were ignored anyway (`session === self.session`).
    private static func retire(_ session: MCSession) {
        session.delegate = nil
        session.disconnect()
    }

    /// Camera side: send one JPEG preview frame. Safe to call from any thread.
    func sendFrame(_ jpeg: Data) {
        send(kind: .jpegFrame, payload: jpeg)
    }

    /// Camera side: send the review of the photo just taken. Safe to call from any thread.
    func sendReview(_ payload: Data) {
        send(kind: .review, payload: payload)
        // Which remote got the photo (its name, e.g. "Mac connector"; no ID) and how much, for the privacy record.
        let kb = payload.count / 1024
        DispatchQueue.main.async {
            guard let peer = self.connectedPeer else { return }
            CaptureDiagnostics.mark("photo review sent to the remote \(peer) (\(kb) KB: overview and full-resolution centre)")
        }
    }

    /// "Save photos on" message (PhotoTransferService). Safe to call from any thread.
    func sendTransfer(_ message: TransferMessage) {
        TransferSelfCheck.shared.messageSent(message)
        send(Packet(command: nil, state: nil, transfer: message))
    }

    /// Sends a file on the link's file channel (beside the live picture and the controls).
    /// The completion runs on a framework queue; an error if not connected.
    func sendFile(at url: URL, name: String, completion: @escaping (Error?) -> Void) {
        if let nwLink {
            nwLink.sendFile(at: url, name: name, completion: completion)
            return
        }
        guard let session, let peer = session.connectedPeers.first else {
            completion(NSError(domain: "DigiScope.link", code: 1, userInfo: [NSLocalizedDescriptionKey: "not connected"]))
            return
        }
        session.sendResource(at: url, withName: name, toPeer: peer) { error in completion(error) }
    }

    /// Sends a command. Slider commands are sent at most 15 times a second (the latest value
    /// always goes out); any other command first sends the waiting slider values, keeping order.
    func send(_ command: RemoteCommand) {
        guard command != .frameAck else {
            // From the session's queue, straight away.
            send(Packet(command: command, state: nil))
            return
        }
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.send(command) }
            return
        }
        // Diagnostics sample camera (-diagFakeRemote): commands go to the sample camera model on this
        // device instead of the network, so the remote's UI tests can run with no camera phone.
        if showingDiagnosticsSample, let loopback = diagnosticsLoopback {
            CaptureDiagnostics.mark("link loopback (sample camera) \(command)")
            loopback(command)
            return
        }
        streamRater.noteUse(command)
        if let key = command.sliderKey {
            if pendingSliders[key] == nil { pendingSliderOrder.append(key) }
            pendingSliders[key] = command
            let wait = Self.sliderInterval - Date().timeIntervalSince(lastSliderSend)
            if wait <= 0 {
                flushSliders()
            } else if !sliderFlushScheduled {
                sliderFlushScheduled = true
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.flushSliders() }
            }
            return
        }
        // An exact repeat within half a second is never sent: duplicates only fill the queue.
        let now = Date()
        if command == lastCommand, now.timeIntervalSince(lastCommandTime) < Self.duplicateWindow(for: command) {
            if case .shutter = command {
                CaptureDiagnostics.mark(String(format: "shutter ignored: duplicate within %.2f s (not sent)", Self.duplicateWindow(for: command)))
            } else {
                CaptureDiagnostics.mark("link not sent (duplicate) \(command.logText)")
            }
            return
        }
        lastCommand = command
        lastCommandTime = now
        flushSliders()
        CaptureDiagnostics.mark("link sent \(command.logText)")
        send(Packet(command: command, state: nil))
    }

    /// Sends a command asked for by an assistant (Siri/Shortcuts) on this remote, with that source
    /// for the camera phone's log. Sent at once, after any waiting slider values; not dropped as a
    /// duplicate (each request is a deliberate one, and the camera drops exact repeats itself).
    func send(_ command: RemoteCommand, source: String) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.send(command, source: source) }
            return
        }
        if showingDiagnosticsSample, let loopback = diagnosticsLoopback {
            CaptureDiagnostics.mark("link loopback (sample camera) \(command.logText) (asked by \(source))")
            loopback(command)
            return
        }
        flushSliders()
        if let key = command.sliderKey { lastSliderValues[key] = command }
        lastCommand = command
        lastCommandTime = Date()
        CaptureDiagnostics.mark("link sent \(command.logText) (asked by \(source))")
        send(Packet(command: command, state: nil, source: source))
    }

    /// Remote side (main): the live-picture rate for the camera phone (StreamRateRequester logs changes; this is silent,
    /// since the same rate is sent again every 10 s so a lost message heals).
    func sendStreamRate(_ fps: Double) {
        guard !showingDiagnosticsSample else { return }
        send(Packet(command: .setStreamRate(fps), state: nil))
    }

    /// Repeats of the same command within this many seconds are dropped (sender and camera).
    static let duplicateWindow = 0.5
    /// The shutter only gets a guard against a doubled message: deliberate fast presses (0.4-0.5 s
    /// apart) were dropped as duplicates in the 2026-12-11 22:57 run, and with 0.12 s two separate
    /// touches 52 ms apart were still dropped (23:35 run). Bounce is handled by iOS and the
    /// switches themselves; 30 ms is below any two real presses.
    static let shutterBounceWindow = 0.03

    static func duplicateWindow(for command: RemoteCommand) -> TimeInterval {
        if case .shutter = command { return shutterBounceWindow }
        return duplicateWindow
    }
    /// Last non-slider command sent (main thread), for dropping duplicates.
    private var lastCommand: RemoteCommand?
    private var lastCommandTime = Date.distantPast

    private func flushSliders() {
        sliderFlushScheduled = false
        guard !pendingSliderOrder.isEmpty else { return }
        lastSliderSend = Date()
        for key in pendingSliderOrder {
            if let command = pendingSliders[key] {
                // A value equal to the last one sent for this slider changes nothing.
                if lastSliderValues[key] == command { continue }
                lastSliderValues[key] = command
                CaptureDiagnostics.mark("link sent \(command.logText)")
                send(Packet(command: command, state: nil))
            }
        }
        pendingSliders.removeAll()
        pendingSliderOrder.removeAll()
    }

    /// Camera side: push state to the remote if it changed.
    /// Throttled to ~10 per second (auto exposure changes constantly); the latest state is always sent.
    func publish(_ state: RemoteState, force: Bool = false) {
        guard force || state != lastSentState else { return }
        pendingState = state
        let wait = 0.1 - Date().timeIntervalSince(lastPublish)
        if force || wait <= 0 {
            flushPending()
        } else if !flushScheduled {
            flushScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.flushPending() }
        }
    }

    private func flushPending() {
        flushScheduled = false
        guard let state = pendingState else { return }
        pendingState = nil
        lastSentState = state
        lastPublish = Date()
        send(Packet(command: nil, state: state))
    }

    private func send(_ packet: Packet) {
        do {
            send(kind: .packet, payload: try JSONEncoder().encode(packet))
        } catch {
            log.error("Encode failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// [4-byte big-endian length][overview JPEG][centre JPEG], as built by PhotoTools.reviewPayload.
    private static func decodeReview(_ data: Data) -> ReviewImages? {
        guard data.count > 4 else { return nil }
        let length = data.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        let start = data.startIndex + 4
        guard length > 0, data.count >= 4 + length,
              let overview = UIImage(data: data[start ..< start + length]),
              let centre = UIImage(data: data[(start + length)...])
        else { return nil }
        return ReviewImages(overview: overview, centre: centre, received: Date())
    }

    private func send(kind: Kind, payload: Data) {
        var data = Data([kind.rawValue])
        data.append(payload)
        if let nwLink {
            nwLink.send(message: data)
            return
        }
        guard let session, !session.connectedPeers.isEmpty else { return }
        do {
            try session.send(data, toPeers: session.connectedPeers, with: .reliable)
        } catch {
            log.error("Send failed: \(error.localizedDescription, privacy: .public)")
            if kind != .jpegFrame { CaptureDiagnostics.mark("link: send FAILED (\(kind)): \(error.localizedDescription)") }
        }
    }
}

extension RemoteLink: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let name = session.connectedPeers.first?.displayName
        log.info("Peer \(peerID.displayName, privacy: .public) state \(state.rawValue)")
        DispatchQueue.main.async {
            // Camera side: a remote let in only to be told who has the camera.
            if let index = self.busySessions.firstIndex(where: { $0 === session }) {
                self.handleBusySession(session, index: index, peer: peerID, state: state)
                return
            }
            guard session === self.session, !self.showingDiagnosticsSample else { return }
            let label = state == .connected ? "connected" : state == .connecting ? "connecting" : "not connected"
            let before = self.lastPeerState[peerID.displayName]
            self.lastPeerState[peerID.displayName] = state
            let reason: String
            switch (before, state) {
            case (.connected?, .notConnected): reason = " – dropped (out of range, the other phone closed the app or went to the background, or Wi-Fi/Bluetooth off)"
            case (.connecting?, .notConnected): reason = " – connection failed (invitation declined or timed out, or local network access off)"
            default: reason = ""
            }
            CaptureDiagnostics.mark("link: \(peerID.displayName) \(label)\(reason)",
                                    level: before == .connected && state == .notConnected ? .warning : nil)
            if state == .connected { LinkTuning.checkPeer(peerID.displayName) }
            self.attempts.stateChanged(state, peer: LinkAttemptLog.tag(peerID))
            // Connected, or the invitation ended without connecting: either way none is pending.
            if state != .connecting { self.invitePendingUntil = .distantPast }
            if self.browser != nil {
                if state == .connected {
                    // Connected at the link level: the pairing check runs first (connectingTo stays until it passes).
                    let id = self.foundIDs[peerID] ?? self.foundIDs.first { $0.key.displayName == peerID.displayName }?.value
                    self.transportConnected(peerName: peerID.displayName, cameraID: id)
                } else if state == .notConnected, name == nil {
                    // Set again by the next invitation; cleared so a turned-away or dropped
                    // link never shows a stale "Connecting…".
                    self.connectingTo = nil
                    // Ask again straight away rather than at the next retry tick (up to 4 s).
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.inviteIfNeeded() }
                }
            }
            // Camera side: which remote is connected (by install ID), for telling others apart.
            if self.advertiser != nil, state != .connecting {
                self.connectedRemote = name.map { connectedName in
                    if let pending = self.pendingRemote, pending.name == connectedName { return pending }
                    return (nil, connectedName)
                }
                // Connected or failed: the accepted remote no longer needs its claim.
                self.pendingRemote = nil
                self.pendingUntil = .distantPast
                if state == .connected { self.transportConnected(peerName: peerID.displayName, cameraID: nil) }
            }
            // Connected only once the pairing check passes (handshakeActions); gone at once.
            if name == nil { self.transportDisconnected() }
            if name == nil {
                self.remoteState = nil
                self.frame = nil
                self.unreadablePeer = nil
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        // Only the current session (never a turned-away remote's), and only the handshake until it passes.
        guard gate.isCurrent(ObjectIdentifier(session)) else { return }
        guard admit(data, from: peerID.displayName) else { return }
        // Send diagnostics needs the asking peer and its session (Multipeer only for now).
        if data.first == Kind.diagnosticsRequest.rawValue {
            let id = String(decoding: data.dropFirst(), as: UTF8.self)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.sendDiagnostics(requestID: id, to: peerID, in: session) }
            }
            return
        }
        handleMessage(data, from: peerID.displayName)
    }

    /// One message ([kind][payload]) from the other phone, on the link's queue: from the Multipeer session
    /// or from the Network.framework link (NWLink), which carry the same messages.
    fileprivate func handleMessage(_ data: Data, from peerName: String) {
        guard let first = data.first, let kind = Kind(rawValue: first) else {
            log.error("Unknown message from \(peerName, privacy: .public)")
            CaptureDiagnostics.mark("link: unknown message kind \(data.first.map { "\($0)" } ?? "-") from \(peerName) (\(data.count) bytes) – different app versions?")
            return
        }
        let payload = data.dropFirst()
        switch kind {
        case .jpegFrame:
            // Acknowledged at the rate this remote asks for (StreamRate.ackDelay), so an older camera phone that only waits
            // for the acknowledgement (or 1 s) sends no more than that either; a light remote (older phone) asks for at
            // most LightRemote.framesPerSecond. Paced on a background queue, not the main one: a busy main thread must not
            // slow the stream further (research 2026-12-27, feat/lightremote review).
            let now = Date()
            let light = LightRemote.isOn
            let requested = streamRater.ackRate.withLock { $0 }
            let generation = frameGeneration.withLock { $0 }
            let ackDelay: TimeInterval? = frameTimes.withLock { times in
                guard let delay = StreamRate.ackDelay(requested: requested, sinceLastAck: now.timeIntervalSince(times.ack)) else { return nil }
                times.ack = now.addingTimeInterval(delay)
                return delay
            }
            if let delay = ackDelay {
                if delay > 0 {
                    DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + delay) { [weak self] in self?.send(.frameAck) }
                } else {
                    send(.frameAck)
                }
            }
            // Decoded once, here and not on the main thread at its first draw (E21); the exposure warnings and peaking
            // use this decoded picture instead of decoding the JPEG again.
            guard let picture = LiveFrameDecode.decoded(Data(payload)) else {
                CaptureDiagnostics.mark("link: live picture from \(peerName) could not be decoded (\(payload.count) bytes)", level: .warning)
                return
            }
            var analysis: ExposureAnalysis?
            let analyseNow = exposureAnalysisEnabled && frameTimes.withLock { times in
                guard now.timeIntervalSince(times.analysis) >= LightRemote.analysisInterval(light: light) else { return false }
                times.analysis = now
                return true
            }
            if analyseNow, let cg = picture.image.cgImage {
                // At this phone's own zebra level (the ⋯ menu; ZebraLevel).
                let level = ZebraLevel.from(UserDefaults.standard.object(forKey: ZebraLevel.key) as? Int ?? ZebraLevel.standard)
                analysis = ExposureAnalysis.analyze(CIImage(cgImage: cg), context: analysisContext, level: level)
            }
            // Is the picture changing (the scope's knob turned, the view moved)? A 48 x 64 grey copy, made here off the
            // main thread, keeps the full rate while someone focuses by hand (feat/focusstreamrate, StreamRate.decide).
            let activity = picture.image.cgImage.flatMap(PictureThumbnail.signature(of:))
            DispatchQueue.main.async {
                // Cleared since this picture arrived (stop, disconnect): not shown (review 2026-12-27).
                guard self.frameGeneration.withLock({ $0 }) == generation else {
                    CaptureDiagnostics.mark("link: live picture from \(peerName) dropped, it arrived before the picture was cleared (stop or disconnect)")
                    return
                }
                self.live.publish(picture.image, decodeSeconds: picture.seconds)
                if !self.hasFrame { self.hasFrame = true }
                if let analysis, self.exposureAnalysisEnabled { self.live.setExposure(analysis) }
                if let activity { self.streamRater.notePicture(activity.signature, seconds: activity.seconds) }
            }
            return
        case .review:
            guard let review = Self.decodeReview(Data(payload)) else {
                log.error("Undecodable review from \(peerName, privacy: .public)")
            CaptureDiagnostics.mark("link: photo review from \(peerName) could not be read (\(payload.count) bytes)")
                return
            }
            DispatchQueue.main.async { self.review = review }
            return
        case .diagnosticsFile:
            let bytes = Data(payload)
            guard let n = bytes.first.map(Int.init), bytes.count > 1 + n else {
                CaptureDiagnostics.mark("link: diagnostics package from \(peerName) unreadable (\(bytes.count) bytes)", level: .error)
                return
            }
            let id = String(decoding: bytes.dropFirst().prefix(n), as: UTF8.self)
            let name = "camera-diagnostics-\(id).zip"
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            do {
                try bytes.dropFirst(1 + n).write(to: target, options: .atomic)
                CaptureDiagnostics.mark("link: received \(name) (\(bytes.count - 1 - n) bytes) over the data channel from \(peerName)")
                DispatchQueue.main.async { self.diagnosticsArrived(name: name, url: target) }
            } catch {
                CaptureDiagnostics.mark("link: \(name) received but could not be kept: \(error.localizedDescription)", level: .error)
                DispatchQueue.main.async { self.diagnosticsArrived(name: name, url: nil) }
            }
            return
        case .diagnosticsRequest:
            // Multipeer requests are handled by its receiver above; this is the Network.framework link (a phone
            // remote on it, or the Mac connector): the same package as Send diagnostics, on the link's file channel.
            let request = String(decoding: payload, as: UTF8.self)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.sendDiagnosticsOverNetworkLink(request: request, from: peerName) }
            }
            return
        case .shotRequest:
            // Camera side: one of the last photos, as kept in memory (ShotRecords.swift); logged with the asker.
            let answer = ShotHistory.shared.reply(to: Data(payload))
            send(kind: .shotReply, payload: answer.data)
            CaptureDiagnostics.mark("\(answer.logText) sent to the remote \(peerName) on request")
            return
        case .shotReply:
            // Only the Mac connector asks for photos; a phone remote never gets one.
            return
        case .auth:
            // Handshake messages never get here (admit sends them to the handshake first).
            return
        case .packet:
            break
        }
        let packet: Packet
        do {
            packet = try JSONDecoder().decode(Packet.self, from: payload)
        } catch {
            // Usually the two phones run different app versions (a command or state this build
            // does not know); logged so a remote button that "does nothing" can be explained.
            log.error("Undecodable packet from \(peerName, privacy: .public)")
            CaptureDiagnostics.mark("link: could not read a message from \(peerName) (\(payload.count) bytes) – different app versions? \(error)")
            let name = peerName
            DispatchQueue.main.async { if self.unreadablePeer != name { self.unreadablePeer = name } }
            return
        }
        DispatchQueue.main.async {
            if self.unreadablePeer != nil { self.unreadablePeer = nil }
            if let transfer = packet.transfer { PhotoTransferService.shared.received(transfer) }
            if let busy = packet.busyWith {
                if self.cameraBusyWith != busy {
                    CaptureDiagnostics.mark("remote: camera phone is connected to another remote (\(busy)); asking again every \(Int(Self.busyRetryInterval)) s")
                }
                self.cameraBusyWith = busy
                self.busyRetryAfter = Date().addingTimeInterval(Self.busyRetryInterval)
            }
            if packet.state != nil, self.cameraBusyWith != nil {
                self.cameraBusyWith = nil
                self.busyRetryAfter = .distantPast
            }
            if let command = packet.command {
                if command != .frameAck, !command.isStreamRate {
                    CaptureDiagnostics.mark("link received \(command.logText)\(packet.source.map { " (asked by \($0))" } ?? "")")
                }
                self.onCommand?(command, packet.source)
            }
            if let state = packet.state {
                // Camera controls as the remote receives them, so a remote control that doesn't
                // follow the camera can be matched against the camera's own log (operator
                // 2026-12-11: "get proper logging in both the remote and the scope camera and
                // correlate").
                let controls = Self.controlsSummary(state)
                if controls != self.lastControlsSummary {
                    CaptureDiagnostics.mark("link state: controls \(controls)")
                    self.lastControlsSummary = controls
                }
                if let old = self.remoteState {
                    if old.isRepeating != state.isRepeating {
                        CaptureDiagnostics.mark("link state: repeating \(state.isRepeating)")
                    }
                    if old.isRecording != state.isRecording {
                        CaptureDiagnostics.mark("link state: recording \(state.isRecording)")
                    }
                    if old.isArmed != state.isArmed || old.shake != state.shake {
                        CaptureDiagnostics.mark("link state: armed \(state.isArmed), shake \(state.shake)")
                    }
                }
                if self.remoteState?.viewEnhanced != state.viewEnhanced
                    || self.remoteState?.viewEnhancementPaused != state.viewEnhancementPaused {
                    CaptureDiagnostics.mark("link state: live view \(state.viewEnhanced ? "Enhanced" : "Original")\(state.viewEnhancementPaused ? ", paused (camera phone hot)" : "")")
                }
                // The camera phone's Scope / No scope mode changes the remote's panel (No scope: lens buttons instead of
                // 2×/3×, and a virtual camera refuses a locked lens). Logged on the remote when it is first seen and when
                // it changes, so a remote run can be read without the camera's log (iPad Air run 2027-01-01: every remote
                // focus and zoom step failed with the camera left in No scope by an earlier test, and the remote's log
                // never said so).
                if self.remoteState == nil || self.remoteState?.scopeMode != state.scopeMode {
                    CaptureDiagnostics.mark("link state: camera phone mode \(state.shownScopeMode == .noScope ? "No scope" : "Scope") (sent \(state.scopeMode ?? "nothing: an older build, read as Scope")) [LINK_SCOPE_MODE]")
                }
                if self.remoteState?.screenDark != state.screenDark || self.remoteState?.nightMode != state.nightMode {
                    CaptureDiagnostics.mark("link state: camera phone screen \(state.screenDark ? "off" : "on"), night mode \(state.nightMode ? "on" : "off")")
                }
                let previousStep = self.remoteState?.controlsReadback?.step
                self.remoteState = state
                // SwiftUI can coalesce state changes between renders. Record each test step as its
                // packet arrives, then sample the state exposed to the remote one second later.
                if let step = state.controlsReadback?.step, step != previousStep {
                    CaptureDiagnostics.mark("controls test step \(step): remote received the readback; remote shows \(Self.controlsSummary(state)); \(ControlsTest.appSummary(state))")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                        guard let now = self?.remoteState else { return }
                        CaptureDiagnostics.mark("controls test step \(step): remote shows after 1 s \(Self.controlsSummary(now)); \(ControlsTest.appSummary(now))")
                    }
                }
            }
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {
        guard gate.isCurrent(ObjectIdentifier(session)), gate.isOpen else {
            progress.cancel()
            CaptureDiagnostics.mark("link: file from \(peerID.displayName) refused: the pairing check has not passed")
            return
        }
        // "Save photos on" files (PhotoTransferService) and the camera's diagnostics file share this channel.
        if resourceName.hasPrefix("xfer|") {
            CaptureDiagnostics.mark("transfer: receiving \(resourceName.split(separator: "|").dropFirst().prefix(3).joined(separator: " ")) from \(peerID.displayName)")
            PhotoTransferService.shared.fileStarting(name: resourceName)
            return
        }
        CaptureDiagnostics.mark("link: receiving \(resourceName) from \(peerID.displayName)")
    }

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        // Not read before the pairing check passes (the framework removes the file).
        guard gate.isCurrent(ObjectIdentifier(session)), gate.isOpen else { return }
        if resourceName.hasPrefix("xfer|") {
            // Handled here, before returning: the framework removes the temporary file afterwards.
            PhotoTransferService.shared.fileReceived(name: resourceName, at: localURL, error: error)
            return
        }
        // The file is deleted when this returns: move it first.
        var kept: URL?
        if let localURL, error == nil {
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(resourceName)
            try? FileManager.default.removeItem(at: target)
            do {
                try FileManager.default.moveItem(at: localURL, to: target)
                kept = target
            } catch {
                CaptureDiagnostics.mark("link: \(resourceName) received but could not be kept: \(error.localizedDescription)")
            }
        }
        let size = kept.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0
        CaptureDiagnostics.mark(error == nil ? "link: received \(resourceName) (\(size) bytes) from \(peerID.displayName)"
                                : "link: receiving \(resourceName) failed: \(error!.localizedDescription)")
        DispatchQueue.main.async { self.diagnosticsArrived(name: resourceName, url: kept) }
    }

    /// Remote (main): the camera phone's package arrived (data channel or resource); answers the waiting request.
    fileprivate func diagnosticsArrived(name: String, url: URL?) {
        guard let pending = pendingDiagnostics, name == "camera-diagnostics-\(pending.id).zip" else { return }
        pendingDiagnostics = nil
        pending.continuation.resume(returning: url)
    }
}

// MARK: - Diagnostics over the link

extension RemoteLink {
    /// Remote side (main): asks the camera phone for its diagnostics file and waits for it.
    /// Returns the file, or nil with the reason (not connected, older build, no answer in time).
    @MainActor
    func requestCameraDiagnostics(timeout: Double = 30) async -> (url: URL?, note: String) {
        if nwLink != nil { return await requestCameraDiagnosticsOverNetworkLink(timeout: timeout) }
        guard let session, let peer = session.connectedPeers.first else {
            return (nil, "no camera phone connected")
        }
        guard remoteState?.diagnosticsSupported == true else {
            CaptureDiagnostics.mark("diagnostics: camera phone is on an older build without Send diagnostics; not asked")
            return (nil, "camera phone is on an older build that cannot send its log")
        }
        if let old = pendingDiagnostics {
            pendingDiagnostics = nil
            old.continuation.resume(returning: nil)
        }
        let id = String(UUID().uuidString.prefix(8)).lowercased()
        var data = Data([Kind.diagnosticsRequest.rawValue])
        data.append(Data(id.utf8))
        do {
            try session.send(data, toPeers: [peer], with: .reliable)
        } catch {
            CaptureDiagnostics.mark("diagnostics: request to the camera phone failed: \(error.localizedDescription)")
            return (nil, "the request could not be sent: \(error.localizedDescription)")
        }
        CaptureDiagnostics.mark("diagnostics: asked \(peer.displayName) for its log (request \(id))")
        let started = Date()
        let url: URL? = await withCheckedContinuation { continuation in
            pendingDiagnostics = (id, continuation)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                guard let pending = self.pendingDiagnostics, pending.id == id else { return }
                self.pendingDiagnostics = nil
                CaptureDiagnostics.mark("diagnostics: no log from the camera phone within \(Int(timeout)) s (request \(id))")
                pending.continuation.resume(returning: nil)
            }
        }
        let seconds = String(format: "%.1f", Date().timeIntervalSince(started))
        if url != nil {
            CaptureDiagnostics.mark("diagnostics: camera phone's log arrived after \(seconds) s")
            return (url, "camera phone's log included")
        }
        return (nil, "the camera phone's log did not arrive (link dropped, or no answer within \(Int(timeout)) s)")
    }

    /// Remote side on the Network.framework link (main): the same request, sent on that link; the camera
    /// answers on the link's file channel (startNetworkLink routes "camera-diagnostics-…" files here).
    @MainActor
    private func requestCameraDiagnosticsOverNetworkLink(timeout: Double) async -> (url: URL?, note: String) {
        guard connectedPeer != nil else { return (nil, "no camera phone connected") }
        guard remoteState?.diagnosticsSupported == true else {
            CaptureDiagnostics.mark("diagnostics: camera phone is on an older build without Send diagnostics; not asked")
            return (nil, "camera phone is on an older build that cannot send its log")
        }
        if let old = pendingDiagnostics {
            pendingDiagnostics = nil
            old.continuation.resume(returning: nil)
        }
        let id = String(UUID().uuidString.prefix(8)).lowercased()
        send(kind: .diagnosticsRequest, payload: Data(id.utf8))
        CaptureDiagnostics.mark("diagnostics: asked the camera phone for its log over the Network.framework link (request \(id))")
        let started = Date()
        let url: URL? = await withCheckedContinuation { continuation in
            pendingDiagnostics = (id, continuation)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                guard let pending = self.pendingDiagnostics, pending.id == id else { return }
                self.pendingDiagnostics = nil
                CaptureDiagnostics.mark("diagnostics: no log from the camera phone within \(Int(timeout)) s (request \(id))")
                pending.continuation.resume(returning: nil)
            }
        }
        if url != nil {
            CaptureDiagnostics.mark(String(format: "diagnostics: camera phone's log arrived after %.1f s (Network.framework link)",
                                           Date().timeIntervalSince(started)))
            return (url, "camera phone's log included")
        }
        return (nil, "the camera phone's log did not arrive (link dropped, or no answer within \(Int(timeout)) s)")
    }

    /// Remote side, Network.framework link (framework queue, before the callback returns: the file is
    /// removed after): a "camera-diagnostics-<id>…" file is kept and handed to the waiting request. Matched
    /// by prefix, so an older camera that took "id|reason" as its whole ID still answers the request.
    fileprivate func networkDiagnosticsReceived(name: String, at url: URL?, error: Error?) {
        var kept: URL?
        if let url, error == nil {
            let target = FileManager.default.temporaryDirectory.appendingPathComponent("camera-diagnostics-\(UUID().uuidString.prefix(8)).zip")
            do {
                try FileManager.default.moveItem(at: url, to: target)
                kept = target
            } catch {
                CaptureDiagnostics.mark("diagnostics: camera phone's log received but could not be kept: \(error.localizedDescription)")
            }
        } else if let error {
            CaptureDiagnostics.mark("diagnostics: receiving the camera phone's log failed: \(error.localizedDescription)")
        }
        DispatchQueue.main.async {
            guard let pending = self.pendingDiagnostics, name.hasPrefix("camera-diagnostics-\(pending.id)") else {
                // No request waiting (it timed out): the file is not kept.
                if let kept { try? FileManager.default.removeItem(at: kept) }
                return
            }
            self.pendingDiagnostics = nil
            pending.continuation.resume(returning: kept)
        }
    }

    /// Camera side, Network.framework link (main): the request is "<id>" or "<id>|<reason>" (the Mac connector
    /// says which of its tools reads the log). The ID is a short random request number; the reason is kept to
    /// letters, digits, spaces and "_:-." (fixed labels, no device or user identifier) for the log line
    /// "log read by <reason>".
    @MainActor
    fileprivate func sendDiagnosticsOverNetworkLink(request: String, from peerName: String) {
        let parts = request.split(separator: "|", maxSplits: 1).map(String.init)
        let id = parts.first ?? ""
        guard !id.isEmpty, id.count <= 16, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            CaptureDiagnostics.mark("diagnostics: unreadable log request on the Network.framework link (\(request.count) characters) ignored")
            return
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " _:-."))
        let reason = parts.count > 1
            ? String(parts[1].unicodeScalars.filter { allowed.contains($0) && $0.isASCII }.prefix(80).map(Character.init)) : nil
        CaptureDiagnostics.mark("diagnostics: \(peerName) asked for this phone's log over the Network.framework link (request \(id))"
                                + (reason.map { "; log read by \($0)" } ?? ""))
        guard let provider = diagnosticsProvider, let link = nwLink else {
            CaptureDiagnostics.mark("diagnostics: no log to send (camera screen not open)")
            return
        }
        Task { @MainActor in
            guard let url = await provider() else {
                CaptureDiagnostics.mark("diagnostics: this phone's log could not be packed")
                return
            }
            let name = "camera-diagnostics-\(id).zip"
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            // As on Multipeer (main c24ebf3): up to 2 MB as one message (kind diagnosticsFile), larger on the
            // link's file channel.
            if size > 0, size <= 2_000_000, let zip = try? Data(contentsOf: url) {
                var payload = Data([UInt8(id.utf8.count)])
                payload.append(Data(id.utf8))
                payload.append(zip)
                self.send(kind: .diagnosticsFile, payload: payload)
                CaptureDiagnostics.mark("diagnostics: \(name) (\(size) bytes) sent over the Network.framework link as one message")
                try? FileManager.default.removeItem(at: url)
                return
            }
            link.sendFile(at: url, name: name) { error in
                CaptureDiagnostics.mark(error == nil ? "diagnostics: \(name) (\(size) bytes) sent over the Network.framework link as a file"
                                        : "diagnostics: sending \(name) failed: \(error!.localizedDescription)")
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    /// Camera side (main): makes this phone's diagnostics file and sends it to the asking remote.
    @MainActor
    fileprivate func sendDiagnostics(requestID: String, to peer: MCPeerID, in session: MCSession) {
        CaptureDiagnostics.mark("diagnostics: \(peer.displayName) asked for this phone's log (request \(requestID))")
        guard let provider = diagnosticsProvider else {
            CaptureDiagnostics.mark("diagnostics: no log to send (camera screen not open)")
            return
        }
        Task { @MainActor in
            guard let url = await provider() else {
                CaptureDiagnostics.mark("diagnostics: this phone's log could not be packed")
                return
            }
            let name = "camera-diagnostics-\(requestID).zip"
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            // Small packages go as one message on the reliable channel (the resource transfer stalled silently
            // in the device test of 2026-12-12 08:44); larger ones as a resource, watched for 25 s.
            if size > 0, size <= 2_000_000, let zip = try? Data(contentsOf: url) {
                var data = Data([Kind.diagnosticsFile.rawValue, UInt8(requestID.utf8.count)])
                data.append(Data(requestID.utf8))
                data.append(zip)
                do {
                    try session.send(data, toPeers: [peer], with: .reliable)
                    CaptureDiagnostics.mark("diagnostics: \(name) (\(size) bytes) sent to \(peer.displayName) over the data channel")
                } catch {
                    CaptureDiagnostics.mark("diagnostics: sending \(name) over the data channel failed: \(error.localizedDescription)", level: .error)
                }
                try? FileManager.default.removeItem(at: url)
                return
            }
            var finished = false
            let progress = session.sendResource(at: url, withName: name, toPeer: peer) { error in
                DispatchQueue.main.async { finished = true }
                CaptureDiagnostics.mark(error == nil ? "diagnostics: \(name) (\(size) bytes) sent to \(peer.displayName) as a resource"
                                        : "diagnostics: sending \(name) failed: \(error!.localizedDescription)")
                try? FileManager.default.removeItem(at: url)
            }
            CaptureDiagnostics.mark("diagnostics: sending \(name) (\(size) bytes) to \(peer.displayName) as a resource")
            DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
                guard !finished else { return }
                CaptureDiagnostics.mark(String(format: "diagnostics: sending %@ not finished after 25 s (%.0f %% done)", name,
                                               (progress?.fractionCompleted ?? 0) * 100), level: .error)
            }
        }
    }
}

extension RemoteLink: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        let name = peerID.displayName
        let (id, remoteGroup) = PairGroup.parseInviteContext(context)
        DispatchQueue.main.async {
            guard let current = self.session else {
                invitationHandler(false, nil)
                return
            }
            // Test runs with a group: a remote of another run (or with no group) is declined before anything starts.
            if !PairGroup.sameGroup(mine: PairingStore.testGroupTag, theirs: remoteGroup) {
                CaptureDiagnostics.mark("link: invitation from \(name) declined: another test group (\(remoteGroup ?? "none"), this camera \(PairingStore.testGroupTag ?? "none"))")
                invitationHandler(false, nil)
                return
            }
            let connected = current.connectedPeers
            // The same remote asking again: by its install ID when both have one (names are only
            // "iPhone"/"iPad"), by name otherwise.
            let sameRemote: Bool = {
                if let id, let known = self.connectedRemote?.id { return id == known }
                return connected.allSatisfy { $0.displayName == name }
            }()
            // A remote accepted moments ago and still connecting holds the camera too: two
            // remotes asking at once were both let into the same session (2026-12-10).
            let pendingOther: Bool = {
                guard let pending = self.pendingRemote, Date() < self.pendingUntil else { return false }
                if let id, let pendingID = pending.id { return id != pendingID }
                return name != pending.name
            }()
            if connected.isEmpty && !pendingOther {
                // The install ID is not logged (operator 2026-12-11: no per-install identifier in the log).
                CaptureDiagnostics.mark("link: invitation from \(name) (\(id == nil ? "no install ID" : "with install ID")) accepted")
                var target = current
                if LinkTuning.freshSessionPerAttempt {
                    // Hypothesis test: never accept into a session that may hold a half-open
                    // connection from an earlier, failed attempt.
                    Self.retire(current)
                    target = self.makeSession()
                    self.session = target
                }
                self.attempts.begin(peer: LinkAttemptLog.tag(peerID), detail: "accepted invitation from")
                self.pendingRemote = (id, name)
                self.pendingUntil = Date().addingTimeInterval(Self.inviteTimeout)
                invitationHandler(true, target)
            } else if !connected.isEmpty && sameRemote {
                // The same phone asking again: its old connection is stale (it restarted or
                // dropped out). Refusing it kept the remote out until the stale link timed out.
                CaptureDiagnostics.mark("link: invitation from \(name) replaces its stale connection")
                Self.retire(current)
                let fresh = self.makeSession()
                self.session = fresh
                if let old = connected.first { self.attempts.stateChanged(.notConnected, peer: LinkAttemptLog.tag(old)) }
                self.attempts.begin(peer: LinkAttemptLog.tag(peerID), detail: "accepted (replacing a stale connection) invitation from")
                self.connectedPeer = nil
                self.lastSentState = nil
                self.pendingRemote = (id, name)
                invitationHandler(true, fresh)
            } else {
                // One remote at a time. This one is let in on a separate session only to be told
                // who has the camera (handleBusySession), so it can say why instead of waiting.
                CaptureDiagnostics.mark("link: invitation from \(name) turned away (\(sameRemote ? "same" : "another") remote by install ID), \(self.connectedRemote?.name ?? "\(connected.map(\.displayName))") connected")
                let busy = self.makeSession()
                self.busySessions.append(busy)
                invitationHandler(true, busy)
            }
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        log.error("Advertising failed: \(error.localizedDescription, privacy: .public)")
        let nsError = error as NSError
        CaptureDiagnostics.mark("link: advertising FAILED: \(nsError.domain) \(nsError.code) \(error.localizedDescription) (local network access off for justScope?)")
    }
}

extension RemoteLink: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            CaptureDiagnostics.mark("link: found \(peerID.displayName)\(info?["id"] == nil ? " (no camera ID: older build)" : "")")
            self.lookingFailedCode = nil
            for old in self.foundPeers where old.displayName == peerID.displayName {
                self.foundIDs[old] = nil
                self.foundGroups[old] = nil
                self.groupSkipLogged.remove(old)
                self.silentUntil[old] = nil
            }
            self.foundPeers.removeAll { $0.displayName == peerID.displayName }
            self.foundPeers.append(peerID)
            if let id = info?["id"] { self.foundIDs[peerID] = id }
            self.foundGroups[peerID] = info?[PairGroup.discoveryKey]
            // Cameras of another test run's group are not listed either (only test runs with -diagPairGroup).
            self.camerasInView(self.foundPeers.filter { PairGroup.sameGroup(mine: PairingStore.testGroupTag, theirs: self.foundGroups[$0]) }
                .map { ($0.displayName, self.foundIDs[$0]) })
            self.inviteIfNeeded()
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            CaptureDiagnostics.mark("link: lost \(peerID.displayName)")
            self.foundPeers.removeAll { $0 == peerID }
            self.foundIDs[peerID] = nil
            self.foundGroups[peerID] = nil
            self.groupSkipLogged.remove(peerID)
            self.silentUntil[peerID] = nil
            if self.foundPeers.isEmpty { self.cameraBusyWith = nil }
            // Cameras of another test run's group are not listed either (only test runs with -diagPairGroup).
            self.camerasInView(self.foundPeers.filter { PairGroup.sameGroup(mine: PairingStore.testGroupTag, theirs: self.foundGroups[$0]) }
                .map { ($0.displayName, self.foundIDs[$0]) })
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        log.error("Browsing failed: \(error.localizedDescription, privacy: .public)")
        let nsError = error as NSError
        CaptureDiagnostics.mark("link: looking for the camera phone FAILED: \(nsError.domain) \(nsError.code) \(error.localizedDescription) (local network access off for justScope?)")
        DispatchQueue.main.async {
            self.lookingFailedCode = nsError.code
            CaptureDiagnostics.mark("link: remote shows \"Local network access is off\" with where to turn it on (error \(nsError.code))", level: .error)
        }
    }
}

// MARK: - Network.framework link (prototype, -diagLinkTransport nw)

extension RemoteLink {
    /// Main. Starts the Network.framework link instead of Multipeer; it reports to the same published state
    /// (connectedPeer, connectingTo, …), the same attempt log and the same message handling, so the screens,
    /// the photo transfer and the tests work unchanged on either link.
    fileprivate func startNetworkLink(role: Role) {
        // The camera's ID comes from LinkTuning.cameraID, never Self.installID: reading that creates the
        // "linkInstallID" setting, which a camera phone never had on Multipeer (found-state diff failed, 01:05).
        let link = NWLink(role: role == .camera ? .camera : .remote, name: LinkTuning.peerName,
                          installID: role == .camera ? LinkTuning.cameraID : Self.installID, attempts: attempts)
        link.testGroupTag = PairingStore.testGroupTag
        link.onConnecting = { [weak self] name, number in
            self?.connectingTo = name
            self?.connectAttempt = number
        }
        link.onConnected = { [weak self] name, id in
            guard let self else { return }
            CaptureDiagnostics.mark("link: \(name) connected")
            LinkTuning.checkPeer(name)
            // Connected at the link level: the pairing check runs first (handshakeActions sets connectedPeer).
            self.transportConnected(peerName: name, cameraID: role == .remote ? id : nil)
        }
        link.onDisconnected = { [weak self] name in
            guard let self else { return }
            CaptureDiagnostics.mark("link: \(name) not connected")
            self.transportDisconnected()
            self.remoteState = nil
            self.frame = nil
            self.unreadablePeer = nil
            // The next remote gets the whole state, not only changes.
            self.lastSentState = nil
        }
        link.onMessage = { [weak self] data, name in
            guard let self, self.admit(data, from: name) else { return }
            self.handleMessage(data, from: name)
        }
        link.onFileStarting = { [weak self] name in
            // Only photo transfers ("xfer|…") go to the transfer service; the camera's log has its own path.
            guard name.hasPrefix("xfer|"), self?.gate.isOpen == true else { return }
            CaptureDiagnostics.mark("transfer: receiving \(name.split(separator: "|").dropFirst().prefix(3).joined(separator: " ")) (Network.framework link)")
            PhotoTransferService.shared.fileStarting(name: name)
        }
        link.onFileReceived = { [weak self] name, url, error in
            guard self?.gate.isOpen == true else {
                CaptureDiagnostics.mark("link: file \(name.hasPrefix("xfer|") ? "(photo transfer)" : name) refused: the pairing check has not passed")
                return
            }
            if name.hasPrefix("camera-diagnostics-") {
                self?.networkDiagnosticsReceived(name: name, at: url, error: error)
            } else {
                PhotoTransferService.shared.fileReceived(name: name, at: url, error: error)
            }
        }
        link.mayConnect = { [weak self] in Date() >= (self?.busyRetryAfter ?? .distantPast) }
        link.mayConnectTo = { [weak self] name, id in self?.mayConnect(name: name, id: id) ?? false }
        link.onFoundChanged = { [weak self] list in self?.camerasInView(list) }
        link.busyMessage = { busyName in
            guard let json = try? JSONEncoder().encode(Packet(command: nil, state: nil, busyWith: busyName)) else { return nil }
            var data = Data([Kind.packet.rawValue])
            data.append(json)
            return data
        }
        nwLink = link
        link.start()
    }
}

// MARK: - Pairing (PairingHandshake.swift, PairingStore.swift; operator 2026-12-17)

extension RemoteLink {
    /// How long a connection may take to prove its pairing, and how long the user has to compare the code.
    static let handshakeTime = 15.0
    static let pairingAnswerTime = 120.0
    /// A remote whose pairing the camera's user declined is not offered again for this long.
    static let declinedPause = 600.0

    /// Any thread: whether a message may be read now. Handshake messages go to the handshake (main); everything
    /// else waits for it to pass, except the camera's "busy" notice on a remote (it says why it can't connect).
    fileprivate func admit(_ data: Data, from peerName: String) -> Bool {
        if data.first == Kind.auth.rawValue {
            let payload = Data(data.dropFirst())
            DispatchQueue.main.async { self.authReceived(payload, from: peerName) }
            return false
        }
        if gate.isOpen { return true }
        if gate.remote, data.first == Kind.packet.rawValue,
           let p = try? JSONDecoder().decode(Packet.self, from: data.dropFirst()),
           p.busyWith != nil, p.command == nil, p.state == nil, p.transfer == nil { return true }
        if gate.firstDrop() {
            CaptureDiagnostics.mark("link: message from \(peerName) not read: the pairing check has not passed")
        }
        return false
    }

    /// Main: the cameras in view changed (either link); the list the remote shows.
    fileprivate func camerasInView(_ list: [(name: String, id: String?)]) {
        inView = list
        refreshNearby()
        // Test runs only: pair with the first camera found that this remote is not paired with (pairing.sh).
        if CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagPairWithFirstCamera"), !autoPairDone,
           connectedPeer == nil, handshakePeer == nil, let c = nearbyCameras.first(where: { !$0.paired && $0.cameraID != nil }) {
            autoPairDone = true
            CaptureDiagnostics.mark("pairing: test run pairs with the first camera found (\(c.name))")
            pair(with: c)
            return
        }
        // First use: a remote paired with no camera yet, and exactly one camera that can pair in view, starts pairing with
        // it by itself, once per search (the camera's person still checks the code and taps Allow). With several in view
        // the person chooses from the list.
        if !autoPairDone, !PairingStore.pairsWithAnyForTests, connectedPeer == nil, handshakePeer == nil, pairTarget == nil,
           !PairingStore.all().contains(where: { $0.role == "camera" }) {
            let pairable = nearbyCameras.filter { $0.cameraID != nil && refusedCameras[$0.id] == nil }
            if pairable.count == 1, let only = pairable.first {
                autoPairDone = true
                CaptureDiagnostics.mark("pairing: no camera paired yet and one in view (\(only.name)); starting to pair with it")
                pair(with: only)
            } else if pairable.count > 1, !firstUseListLogged {
                firstUseListLogged = true
                CaptureDiagnostics.mark("pairing: no camera paired yet and \(pairable.count) in view; the remote lists them to choose")
            }
        }
    }

    private func refreshNearby() {
        let list = inView.map { NearbyCamera(id: $0.id ?? $0.name, name: $0.name, cameraID: $0.id,
                                             paired: $0.id.map { PairingStore.key(for: $0) != nil } ?? false) }
        let sorted = list.filter(\.paired) + list.filter { !$0.paired }
        if sorted != nearbyCameras { nearbyCameras = sorted }
    }

    /// Main, remote: whether to connect to this camera by itself: paired and not refused, or the one being paired.
    /// Remote (main): is this found camera in this test run's group (always true without a group)? Logs a skip once.
    private func inMyTestGroup(_ peer: MCPeerID) -> Bool {
        let theirs = foundGroups[peer]
        if PairGroup.sameGroup(mine: PairingStore.testGroupTag, theirs: theirs) { return true }
        if groupSkipLogged.insert(peer).inserted {
            CaptureDiagnostics.mark("link: skipped camera \(peer.displayName): another test group (\(theirs ?? "none"), this remote \(PairingStore.testGroupTag ?? "none"))")
        }
        return false
    }

    fileprivate func mayConnect(name: String, id: String?) -> Bool {
        let key = id ?? name
        if let target = pairTarget { return target == key }
        // A camera without an ID is an older build: it cannot pair, so it is never connected to.
        guard let id, refusedCameras[id] == nil else { return false }
        return PairingStore.key(for: id) != nil
    }

    /// Main: the link connected (either kind); the pairing check starts. Nothing else is read until it passes.
    fileprivate func transportConnected(peerName: String, cameraID: String?) {
        endHandshake()
        gate.setOpen(false)
        handshakePeer = peerName
        checkingPairingWith = peerName
        if !gate.remote {
            cameraHandshake = CameraHandshake(
                cameraID: LinkTuning.cameraID, cameraName: LinkTuning.peerName,
                keyFor: { PairingStore.key(for: $0) },
                mayPair: { [weak self] id in
                    guard let self else { return false }
                    self.pairingRequestID = id
                    return Date() >= (self.declinedUntil[id] ?? .distantPast)
                })
            CaptureDiagnostics.mark("pairing: \(peerName) connected; waiting for it to prove its pairing")
        } else {
            let key = cameraID ?? peerName
            remoteCameraKey = key
            let handshake = RemoteHandshake(remoteID: Self.installID, remoteName: LinkTuning.peerName, keyFor: { PairingStore.key(for: $0) })
            remoteHandshake = handshake
            let pairing = pairTarget == key
            CaptureDiagnostics.mark("pairing: connected to \(peerName); \(pairing ? "starting to pair (the user asked)" : "proving this remote's pairing")")
            handshakeActions(pairing ? handshake.pair() : handshake.connect())
        }
        scheduleHandshakeTimeout(Self.handshakeTime)
    }

    /// Main: the link closed (either kind).
    fileprivate func transportDisconnected() {
        if let peer = handshakePeer, !gate.isOpen {
            CaptureDiagnostics.mark("pairing: \(peer) left before the pairing check finished")
        }
        endHandshake()
        gate.setOpen(false)
        lastAuthenticatedID = nil
        connectedPeer = nil
    }

    private func endHandshake() {
        cameraHandshake = nil
        remoteHandshake = nil
        handshakePeer = nil
        remoteCameraKey = nil
        handshakeGeneration += 1
        if checkingPairingWith != nil { checkingPairingWith = nil }
        if pairingPrompt != nil { pairingPrompt = nil }
    }

    private func scheduleHandshakeTimeout(_ seconds: Double) {
        handshakeGeneration += 1
        let generation = handshakeGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.handshakeGeneration == generation, !self.gate.isOpen, let peer = self.handshakePeer else { return }
            CaptureDiagnostics.mark("pairing: \(peer) did not finish the pairing check in \(Int(seconds)) s; closing the connection", level: .warning)
            self.pairingNotice = PairingNotice(peerName: peer, reason: .noAnswer, cameraKey: self.remoteCameraKey)
            if self.gate.remote, let key = self.remoteCameraKey {
                // Not tried again by itself: the user connects or pairs from the list.
                self.refusedCameras[key] = .noAnswer
                if self.pairTarget == key { self.pairTarget = nil }
            }
            self.endHandshake()
            self.closeTransport()
        }
    }

    /// Main: a handshake message arrived.
    fileprivate func authReceived(_ payload: Data, from peerName: String) {
        guard let message = AuthMessage.decode(payload) else {
            CaptureDiagnostics.mark("pairing: unreadable pairing message from \(peerName) (\(payload.count) bytes) – different app versions?", level: .warning)
            return
        }
        if let handshake = cameraHandshake {
            handshakeActions(handshake.receive(message))
        } else if let handshake = remoteHandshake {
            handshakeActions(handshake.receive(message))
        } else {
            CaptureDiagnostics.mark("pairing: \(message.kind.rawValue) from \(peerName) ignored: no pairing check running")
        }
    }

    /// Main: does what the handshake asks.
    private func handshakeActions(_ actions: [AuthAction]) {
        let peer = handshakePeer ?? "the other device"
        for action in actions {
            switch action {
            case .send(let message):
                send(kind: .auth, payload: message.encoded)
            case .showCode(let code, let name):
                pairingPrompt = PairingPrompt(code: code, peerName: name)
                scheduleHandshakeTimeout(Self.pairingAnswerTime)
                // The code itself never goes to the log; test runs log a short label of it, so a test can tell both
                // devices showed the same code.
                let label = CaptureDiagnostics.isEnabled
                    ? " (code label \(SHA256.hash(data: Data(code.utf8)).prefix(2).map { String(format: "%02x", $0) }.joined()))" : ""
                CaptureDiagnostics.mark("pairing: code shown; comparing it with \(name)\(label)")
                if gate.remote {
                    // The remote's person already chose this camera (Pair, or the first pairing started for them): its
                    // confirmation goes at once, and the comparison and the decision are the camera's Allow or Deny
                    // (operator 2026-12-27: "a matching code showing on each at pairing time should confirm").
                    answerPairing(true, by: "the remote (it asked to pair)")
                } else if CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagPairingAutoAnswer") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.answerPairing(true, by: "the test run") }
                }
            case .keepPairing(let id, let name, let key):
                PairingStore.keep(Pairing(id: id, name: name, role: gate.remote ? "camera" : "remote", key: key, pairedAt: Date()))
                pairingsChanged += 1
                if gate.remote {
                    pairTarget = nil
                    refusedCameras[id] = nil
                }
            case .authenticated(let id, let name):
                gate.setOpen(true)
                lastAuthenticatedID = id
                let linkName = handshakePeer ?? name
                if gate.remote {
                    connectingTo = nil
                    connectAttempt = 0
                    LastCamera(name: linkName, id: id).remember()
                    refusedCameras[id] = nil
                    cameraBusyWith = nil
                }
                pairingNotice = nil
                CaptureDiagnostics.mark("pairing: \(name) proved its pairing; connected")
                endHandshake()
                connectedPeer = linkName
                refreshNearby()
            case .refused(let reason, let sent):
                CaptureDiagnostics.mark("pairing: \(sent ? "refused" : "refused by") \(peer) (\(reason.rawValue))", level: .warning)
                let key = remoteCameraKey
                if gate.remote {
                    switch reason {
                    case .busy:
                        busyRetryAfter = Date().addingTimeInterval(Self.busyRetryInterval)
                    default:
                        if let key { refusedCameras[key] = reason }
                    }
                    pairTarget = nil
                } else if reason == .declined, sent, let id = pairingRequestID {
                    declinedUntil[id] = Date().addingTimeInterval(Self.declinedPause)
                }
                pairingNotice = PairingNotice(peerName: peer, reason: reason, cameraKey: key)
                endHandshake()
                // Let the refusal reach the other device, then close.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self, !self.gate.isOpen else { return }
                    self.closeTransport()
                }
                refreshNearby()
            }
        }
    }

    /// Main: closes the current connection (either link).
    private func closeTransport() {
        if let nwLink {
            nwLink.closeActive()
            return
        }
        transportDisconnected()
        connectingTo = nil
        // The old session's own reports are ignored once it is replaced, so its claims are cleared here.
        connectedRemote = nil
        pendingRemote = nil
        pendingUntil = .distantPast
        session?.disconnect()
        session = makeSession()
        invitePendingUntil = .distantPast
    }

    // MARK: For the screens (main)

    /// Remote: pair with this camera (the user tapped Pair next to it). Both screens then show the code.
    func pair(with camera: NearbyCamera) {
        CaptureDiagnostics.mark("pairing: the user chose to pair with \(camera.name)")
        pairTarget = camera.id
        refusedCameras[camera.id] = nil
        pairingNotice = nil
        if connectedPeer != nil || handshakePeer != nil { closeTransport() }
        busyRetryAfter = .distantPast
        reconnectNow()
    }

    /// Remote: connect to this paired camera (the user chose it in the list).
    func connect(to camera: NearbyCamera) {
        CaptureDiagnostics.mark("link: the user chose \(camera.name)")
        LastCamera(name: camera.name, id: camera.cameraID).remember()
        refusedCameras[camera.id] = nil
        pairingNotice = nil
        pairTarget = nil
        if connectedPeer != nil && lastAuthenticatedID != camera.cameraID { closeTransport() }
        busyRetryAfter = .distantPast
        reconnectNow()
    }

    private func reconnectNow() {
        if let nwLink { nwLink.connectNow(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.inviteIfNeeded() }
    }

    /// Both: the user's answer to the code (Pair, or Don't pair / Cancel).
    func answerPairing(_ pair: Bool, by who: String = "the user") {
        CaptureDiagnostics.mark("pairing: \(who) tapped \(pair ? "Pair" : "Don't pair")")
        if pair, var prompt = pairingPrompt { prompt.answered = true; pairingPrompt = prompt }
        if let handshake = cameraHandshake {
            handshakeActions(handshake.userAnswered(pair: pair))
        } else if let handshake = remoteHandshake {
            handshakeActions(handshake.userAnswered(pair: pair))
        }
    }

    /// Both: the kept pairings, newest first.
    var pairings: [Pairing] { PairingStore.all() }

    /// Both: forget a paired device. If it is the one connected, the connection closes (it no longer passes).
    func forgetPairing(_ pairing: Pairing) {
        PairingStore.forget(pairing.id)
        pairingsChanged += 1
        if lastAuthenticatedID == pairing.id {
            CaptureDiagnostics.mark("pairing: \(pairing.name) forgotten while connected; closing the connection")
            closeTransport()
        }
        refreshNearby()
    }

    /// The screens' notice is dismissed.
    func clearPairingNotice() { pairingNotice = nil }

    /// Diagnostics only (-diagPairingPreview prompt|nearby|notice): shows the pairing screens with sample names and code, and
    /// starts no link at all (so a layout check on a simulator never reaches a real phone). For the 320 x 693 pt and
    /// Czech layout checks of the Allow card, the code panel and the camera list (Design/Pairing.md → Screens).
    fileprivate func showPairingPreviewIfRequested(role: Role) -> Bool {
        guard CaptureDiagnostics.isEnabled, let what = UserDefaults.standard.string(forKey: "diagPairingPreview") else { return false }
        CaptureDiagnostics.mark("pairing: preview \(what) (diagnostics; no link started)")
        let sample = role == .camera ? "iPad Pro 12.9" : "iPhone 12 Pro Max"
        switch what {
        case "prompt":
            pairingPrompt = PairingPrompt(code: "0427", peerName: sample)
        case "notice":
            pairingNotice = PairingNotice(peerName: sample, reason: .otherVersion, cameraKey: nil)
            fallthrough
        default:
            nearbyCameras = [
                NearbyCamera(id: "P1", name: "iPhone 12", cameraID: "P1", paired: true),
                NearbyCamera(id: "P2", name: "iPhone 13 Pro Max", cameraID: "P2", paired: false),
                NearbyCamera(id: "P3", name: "iPhone 15 Plus", cameraID: "P3", paired: false),
                NearbyCamera(id: "iPhone", name: "iPhone", cameraID: nil, paired: false),
                NearbyCamera(id: "P5", name: "iPhone 16 Pro Max", cameraID: "P5", paired: false),
            ]
        }
        return true
    }
}

/// What the panels show about the eyepiece ring (EyepieceRing.swift): the zoom that crops it, and how far off-centre
/// the circle sits (fractions of the frame's height; x right, y down), so the adapter can be nudged.
struct EyepieceRingInfo: Codable, Equatable {
    var fitZoom: Double
    var offsetX: Double
    var offsetY: Double
    /// The exposure correction in use for metering on the image only (EV, 0 when none).
    var meteringCorrection: Double
    /// The camera phone's Flip picture mode (FlipMode raw value), so a remote picks the same turn for the hint; nil from
    /// a camera without it (= off).
    var flip: String? = nil

    var flipMode: FlipMode { flip.flatMap(FlipMode.init(rawValue:)) ?? .off }
}
