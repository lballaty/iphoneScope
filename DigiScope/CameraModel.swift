//
// File: DigiScope/CameraModel.swift
// Description: Capture session and manual camera controls for digiscoping.
//              Uses only the physical 1x wide camera (no lens switching, no auto macro).
//              Manual focus, manual exposure (shutter + ISO) or auto with EV, white balance
//              (auto / locked / manual temperature + tint), zoom, timer or shoot-when-steady,
//              single shot (optionally with RAW), burst keeping the sharpest, or stack (frames held at
//              the same focus/exposure/colour, aligned and averaged into one photo), picture adjustments
//              (haze, detail, contrast, shadows, highlights) on saved photos and optionally on the
//              live view of either phone, exposure analysis, live picture + photo review for a remote phone,
//              shake meter and "moved during the shot" from one continuous motion feed (MotionMonitor),
//              video recording from the live frames (VideoRecorder) with optional stabilization, and
//              the scene-motion trigger (SceneMotionDetector) that shoots when something moves, and
//              Repeat (interval shooting with count/time/battery limits and a timelapse at the end).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): capture location, direction and elevation (CaptureGeo) on every photo, video and timelapse path
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): live-picture checks hooked in (CameraPictureChecks.swift)
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): capture IDs, commands with source, messages and status logged
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-steady, build 4): picture check CPU time, budget self-check, hot rate, pictureDrift
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01): shake dot and Steady also use movement measured from the picture (PictureSteadiness); merged with worker-loupe's movable loupe (remote's loupe crops the chosen area)
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): Lucky mode (runLucky in LuckyCapture.swift), Lucky target saved, frames fed to LuckyRunner
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): focus aid measured on the frame queue, reading in the state, reset command
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): Build 4 release merged with Build 5 Astro (stack setup records with dark frames, high-speed burst with Lucky, pre-capture ring with the Lucky feed, picture check with the focus aid)
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 Assist integration): shot records (ShotRecords.swift)
//               with the release's burst keep count, ranking log and stack dark frames; lastShot in the state
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): star trails stamped with
//               their setup record and location; Lucky and long stack get the press's trigger for theirs
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, hotfix):
//               custom white balance gains only where the camera supports them (crash on start in No scope, iPhone 13)
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): shutter rules in
//               ShutterRules.swift; pre-capture's live frames never hold the shutter and are taken once each
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06): timelapse writer stages
//               logged; the screen says why without error codes; pre-capture windows claimed before the fetch
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): eyepiece
//               ring kept while zoomed in (RingKeeper), each frame read only once its zoom has settled, Fit from zoom-1 rings;
//               follow-ups: kept ring dropped when lost for 3 s or moved, the hint logged with the screen offset
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): one-time
//               ready-made ids migration of the saved setups at start, logged and read back
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
//               the frame thread's QoS in the peaking line (peaking cost diagnosis)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               white-balance gains as the camera gave them in the readback line and once per launch (always-on); the
//               UI-test-only white-balance self-check ("wbcheck") on the real camera
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               the drift arrow (DriftArrow.swift): evaluated once a second from pictureDrift, logged, published and sent
//               to the remote; -diagFakeDrift for tests
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery): batteryPercent kept current at all times for the remote's battery ring (E5)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis): one shared grey copy from the Y plane for the ring, trigger and exposure (LiveLuma); the loupe aid and the focus helper share one measurement; their costs in the load line (research live analysis items 3, 8)
//               mounting mode (MountingCapture.swift): every capture path asks mountingBlocks first; commands that change
//               the camera are refused while mounting; no settings saved while mounting; shutter commands log their source
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): battery package: adaptive stream rate, camera pressure, Lucky/Stack stream pause and cool-down, still scene at 10 fps, Low Power Mode, the power: load line
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               motiondrift): the motion trigger gets the eyepiece circle; its log lines carry the fractional shift, score, threshold and fired
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): Scope / No scope (E23, Design/Scope-Modes.md): the mode's camera (the main lens alone, or
//               the virtual camera), user zoom (1x = main lens), lens lock during runs, no ring search in No scope, looser
//               shake limits, the level line's tilt, setScopeMode and its refusals, the migration, the self-check
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode review fixes): after a swap the preview's rotation and drawing, the exposure ranges and
//               the Camera Control sliders are put back; manual exposure clamped to the camera in use; a failed swap
//               rolls back and saves nothing; RAW per mode; no switch with photos in flight or the trigger armed; the
//               lens lock skips unsupported cameras; the level line only while seen, with hysteresis, the remote at
//               2 a second; the self-check reads what is drawn
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/b11battery, merged into build 12 by feat/b11into12): Field power saver setting Off / Automatic
//               (default) / Always on, saved; every switch logged with why and the battery %, an automatic switch shown
//               as a message (build 11's Core Image still-scene grid not taken: build 12 reads the shared LiveLuma copy)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): Scope focus at infinity at start, on switching into Scope, on resume and after a
//               session restart unless the profile chose it (ScopeFocusCamera.swift); a tap at infinity sets exposure only
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): each mode keeps its own last settings, picture adjustments and selected configuration
//               (ScopeModeSettings.swift); No scope starts from the plain Photo default; per-shot PHOTO_QUALITY line; the
//               photo output's quality ceiling re-asserted after a camera swap
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the front/back tilt (levelPitch, ScopePitch) beside the level line, and its remote copy
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fullscreengestures): customExposureSupported read with the exposure ranges, logged, in the state
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and sharpest from before the press (J11, PreRoll.swift)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): in Scope with a scope calibration the front/back tilt is the scope's elevation
//               (levelPitchCalibrated, remoteLevelPitchCalibrated; logged once per change)
//               feat/fsdragfix): exposure commands traced (ExposureResponse.swift): the camera's frame confirmation and
//               how fast the exposure settles, one [EXPOSURE_RESPONSE] line per burst
//               feat/aspectratio): photos' aspect ratio (aspectRatio, saved settings, state, command; the crop taken at
//               each press and applied when the photos are saved; the timelapse keeps the whole picture)
//               feat/loglonger): the always-on log gets "picture 10 s" instead of "picture second" and the per-jump
//               line (both kept in the test-mode log); shake dot changes and the picture's measurable / not measurable
//               flips are logged once they have held 1 s (LogCoalescer), with "shake 10 s" summaries of the flips
//               J7): white-balance presets logged [WB_PRESET] with kelvin, tint and the gains asked / given
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): shutter delay (Design/Shutter-Delay.md): a Single press asks the camera
//               in shutter(delay:) (beginPhoto/askCamera, no task hop), capturePhoto before the per-shot log lines, a
//               SHUTTER_TIMING line per photo; deferred processing logged and kept off; "Shutter sound" off (iOS 18 suppression)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J3/J14): slow shutter with a smooth live view (the device runs the
//               live plan, the press takes a bracketed manual still, Long exposure beyond the camera's longest; shutters
//               offered to 30 s, deviceMaxDuration) and ISO Auto (state, saved settings, commands); SlowShutter.swift
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14): Merge bracket (the bracket's saved photos merged into one
//               more, BracketMerge.swift, saved after them) and the focus bracket (runFocusBracket: lens stepped near to
//               far, one photo when the camera cannot hold a lens position; focus put back)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16/J17): Macro and the autofocus range (state, saved settings, commands,
//               the lens lock holds for Macro, ends on a switch to Scope); MacroCamera.swift
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): liveComposite (the result building up), the remote gets that picture instead of live frames, the 12-frame
//               Stack and star trails feed the preview, Stop and keep (stopAndKeep command)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): smart suggestions: the chip state, the rules' inputs (suggestionInputs), run twice a second from handleMotion, .suggestion answers
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): a tap in Scope at infinity says what it did; the save bound is a load (ShutterRules.maxLoad, RAW counts 2)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 leftovers): picture adjustments and pre-capture frames read at the press (pictureAtPress, preCaptureTake),
//               not when a delayed capture task starts (R12 haze, C05 pre-capture frames from after the press)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-aba36dea75a6f7f1f): the exposure bracket's processor keeps its photos apart
//              (keepsBracketParts); the slow still and long-stack frames are the photo itself again
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              build13 gate2): a tap/AF settle wait ends with its own save check [SETTINGS_SETTLED_CHECK]
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a08f7c27d5a372940): out-of-focus warning (the edge-width reading at the ring's twice a
//              second while the focus is fixed, the state, dismissFocusWarning); the finder's typed reason for No
//              telescope seen and [RING_REASONS]; the Stack/Lucky save note in Scope (showSaved, 6 s)
//

import AVFoundation
import Combine
import CoreImage
import CoreMotion
import ImageIO
import Photos
import UIKit
import os

final class CameraModel: NSObject, ObservableObject {
    enum Status {
        case starting
        case running
        case denied
        case failed(String)
    }

    /// Shutter delay value meaning "wait until the phone is steady".
    static let steadyDelay = -1
    /// Stack: frames taken, and how many of the sharpest are combined.
    static let stackCount = 12
    static let stackKeep = 9

    let session = AVCaptureSession()

    @Published var status: Status = .starting {
        didSet {
            switch status {
            case .denied: CaptureDiagnostics.mark("camera status: access denied (screen tells the user to allow it in Settings)", level: .error)
            case .failed(let text): CaptureDiagnostics.mark("camera status: failed, shown to the user: \(text)", level: .error)
            case .running: if case .running = oldValue {} else { CaptureDiagnostics.mark("camera status: running") }
            case .starting: break
            }
        }
    }
    // Focus
    @Published var lensPosition: Float = 1.0
    @Published var isFocusLocked = false
    // Exposure
    @Published var isManualExposure = false {
        // Auto again (by any path, also the camera's own mode change): the press takes the camera's exposure again and
        // the Auto ISO loop stops (SlowShutter.swift).
        didSet { if oldValue != isManualExposure { manualExposureModeChanged() } }
    }
    @Published var isExposureLocked = false
    @Published var exposureBias: Float = 0
    /// In manual exposure the user's shutter, which is the photo's; the live view may run faster (liveExposure, J3).
    @Published var exposureDuration: Double = 1.0 / 60
    @Published var iso: Float = 100
    @Published var minDuration: Double = 1.0 / 8000
    /// The longest manual shutter offered: SlowShutterRules.longestOffered (Long exposure beyond deviceMaxDuration).
    @Published var maxDuration: Double = 1.0
    /// The camera's own longest shutter (activeFormat.maxExposureDuration).
    @Published var deviceMaxDuration: Double = 1.0
    @Published var minISO: Float = 25
    @Published var maxISO: Float = 3000
    // Slow shutter and Auto ISO (J3/J14, SlowShutter.swift)
    /// The live view's exposure when it differs from the photo's (manual shutter slower than 1/15 s); nil otherwise.
    @Published var liveExposure: SlowShutterRules.Live?
    @Published var isoAuto = false
    /// ISO Auto's ceiling; nil = Max.
    @Published var isoCeiling: Double? = SlowShutterRules.defaultCeiling
    /// ISO Auto stopped by the ceiling or the lowest ISO: stops short (nil: not stopped).
    @Published var autoISOShort: Double?
    /// Seconds left while a slow still is exposing; frames of a running Long exposure.
    @Published var exposingSeconds: Int?
    @Published var longExposureFrames: Int?
    var exposingTask: Task<Void, Never>?
    var autoISOTimer: Timer?
    /// The press's slow still (main writes, session queue reads).
    let slowStill = OSAllocatedUnfairLock(initialState: SlowStillRequest(duration: 1.0 / 60, iso: 100, active: false))
    /// The camera in use takes a custom exposure (isExposureModeSupported(.custom)); read with the exposure ranges. The
    /// full-screen sideways drag sets the shutter limit instead where it does not (FullScreenGestureRules.shutterPath).
    @Published var customExposureSupported = true
    // Colour
    @Published var whiteBalance: WhiteBalanceMode = .auto
    @Published var temperature: Float = 5500
    @Published var tint: Float = 0
    /// The white-balance preset last logged ("auto", "daylight" … or "custom"), so slider moves log once (J7).
    private var wbPresetLogged = ""
    // Zoom
    @Published var zoom: CGFloat = 1.0
    @Published var maxZoom: CGFloat = 10.0
    // Capture options
    @Published var rawSupported = false
    /// Diagnostics only: the camera's own readback for the controls-test step last checked (ControlsTest.swift).
    @Published var controlsReadback: ControlsReadback?
    @Published var rawEnabled = false
    /// J15 (Design/RAW-And-High-Resolution.md): which RAW kinds this camera has, the person's kind (kept per phone),
    /// the photo sizes it can deliver and the resolution choice of the current Scope mode (kept per mode).
    @Published var bayerRawSupported = false
    @Published var proRAWSupported = false
    @Published var rawKind = RawKind.from(UserDefaults.standard.string(forKey: RawKind.key))
    @Published var photoSizes: [PixelSize] = []
    @Published var photoResolution = PhotoResolution.from(UserDefaults.standard.string(
        forKey: PhotoResolution.key(mode: ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key)).rawValue)))
    /// The camera switches lenses itself (No scope's virtual camera): no zoom jump for a whole-sensor RAW there.
    var cameraSwitchesLenses = false
    @Published var captureMode: CaptureMode = .single {
        // Photo names carry the mode even when no setup record is written (PhotoAlbums.swift).
        didSet {
            PhotoNaming.cameraMode = captureMode.rawValue
            // Video pre-roll is armed only in Video mode (PreRoll.swift).
            if captureMode != oldValue { DispatchQueue.main.async { self.updatePreRoll("mode \(self.captureMode.rawValue)") } }
        }
    }
    /// Video pre-roll (PreRoll.swift, J11): the length chosen (0 = off, the default), kept between launches.
    @Published private(set) var preRollSeconds = PreRollSettings.seconds
    /// Pre-roll is armed: the last preRollSeconds of video are being kept (the "Pre-roll armed" indicator).
    @Published private(set) var preRollArmed = false
    /// "Sharpest from before the press" (photo pre-capture, J11), kept between launches.
    @Published private(set) var preCaptureBest = PreRollSettings.preCaptureBest
    /// Lucky mode: Moon or planet (frames taken and kept). Saved with the camera settings.
    @Published var luckyTarget: LuckyImaging.Target = .moon
    /// Lucky mode's frame collector (fed from the frame queue) and its own Core Image context.
    let lucky = LuckyRunner()
    let luckyContext = CIContext()
    /// Stack frames: 12 is today's Stack; 50...300 is a long astro stack (LongStackCapture.swift). Saved.
    @Published var stackFrames = CameraModel.stackCount
    /// A long stack is running (the shutter stops it), and why it was asked to stop (main).
    @Published var isLongStacking = false
    var longStackStopReason: String?
    /// Watch a long exposure build up (J18, LiveComposite.swift): the result so far on screen, and the run's preview
    /// session (main).
    @Published var liveComposite: LiveCompositeFrame?
    var liveCompositeSession: LiveCompositeSession?

    func setStackFrames(_ n: Int) {
        guard !isCapturing, Self.stackFrameChoices.contains(n) else { return }
        stackFrames = n
    }

    /// Dark frames for Stack: the kept master's description, and progress while they are being taken.
    @Published var darkFrame: DarkFrameInfo? = DarkFrames.loadInfo()
    @Published var darkProgress: Int?
    /// Focus aid: the loupe area's sharpness and the best so far, shown on both phones while a loupe is open.
    @Published var focusReading: FocusReading?
    let focusAid = FocusAid()
    /// A focus reading is on screen (frameQueue), so closing the loupe clears it once.
    private var focusShown = false
    /// Video mode: iOS video stabilization on the live frames (and so the recording). Kept between launches.
    /// Now the video settings' stabilisation in effect (not Off), kept for configurations and older remotes.
    @Published var stabilizeVideo: Bool = CameraModel.loadVideoSettings()
        .effectiveStabilization(scopeMode: UserDefaults.standard.string(forKey: ScopeMode.key)) != .off
    /// Photos' aspect ratio (AspectRatio.swift, AspectRatioCapture.swift): photos are cropped when saved; saved with the
    /// mode's camera settings and in configurations. Set through setAspectRatio.
    @Published var aspectRatio: AspectRatio = AspectRatio.modeDefault(scopeMode: UserDefaults.standard.string(forKey: ScopeMode.key))
    /// The shape Auto took last (true: Eyepiece square), for AspectAuto's margin; nil: none yet. Main.
    var autoAspectSquare: Bool?
    /// For the aspect-ratio crop (AspectRatioCapture.swift): the camera's own zoom (the eyepiece ring is kept in zoom-1
    /// terms) and the phone's hold as the photo's capture angle (90 upright; PhoneHold, Design/Phone-Hold.md).
    var aspectCropInputs: (deviceZoom: Double, captureAngle: Double) {
        (Double(device?.videoZoomFactor ?? zoom), Double(captureHoldAngle))
    }
    /// The flipped picture for star diagonals and refractors (FlipMode.swift). Kept between launches.
    @Published private(set) var flipMode: FlipMode = FlipMode.current
    // Video recording
    @Published var isRecording = false
    @Published var recordingSeconds = 0
    /// Video settings (VideoSettings.swift, Design/Video-Settings.md), kept between launches; set through setVideoSettings.
    @Published private(set) var videoSettings: VideoSettings = CameraModel.loadVideoSettings()
    /// The camera's choices for them and what a recording gets (nil until the camera is running).
    @Published private(set) var videoOffered: VideoOffered?
    /// Sound level while recording with sound (dBFS, 2 dB steps); nil otherwise.
    @Published private(set) var audioLevel: Double?
    /// The 16:9 video's part of the upright live picture in Video mode ([x, y, w, h], 0...1); nil otherwise.
    @Published private(set) var videoCrop: [Double]?
    /// The format a recording uses now (main copy; set after the camera applied it).
    private(set) var videoChoice: VideoFormatChoice?
    /// The camera has a video format applied (sessionQueue).
    private var videoFormatActive = false
    let videoAudio = VideoAudio()
    /// The photo mode the Photo / Video switch goes back to.
    private var lastPhotoMode: CaptureMode = CaptureMode(rawValue: UserDefaults.standard.string(forKey: "lastPhotoMode") ?? "") ?? .single
    /// The heat advice last shown for video (so it is said once per step up).
    private var videoHeatShown: VideoFormatRules.HeatAdvice?
    /// Thermal state at the recording's start, for its finished line.
    private var recordingThermalStart = "nominal"
    /// The last finished video file's facts line (VideoRecorder.fileFacts) and a count of finished files (main), for
    /// the video settings device test.
    private(set) var lastVideoFileFacts = ""
    private(set) var videoFilesFinished = 0
    // Scene-motion trigger
    @Published var motionTrigger: MotionSensitivity = .off
    @Published var isArmed = false
    // Repeat (interval shooting). Settings are kept between launches.
    @Published var repeatSettings: RepeatSettings = CameraModel.loadRepeat()
    @Published var isRepeating = false
    /// Photos taken so far in the current run.
    @Published var repeatShots = 0
    /// Seconds until the next shot (nil while a shot is being taken).
    @Published var repeatNextIn: Int?
    /// Seconds since the run's first shot was due.
    @Published var repeatElapsed = 0
    /// Camera phone's battery (nil when unknown). Kept current at all times (battery rings on the remote, E5: the remote
    /// shows it while connected); until 2026-12-27 it was set only during a Repeat run or a long stack.
    @Published var batteryPercent: Int?
    /// Picture adjustments for saved photos (and the enhanced live views). Kept between launches.
    @Published var picture: PictureSettings = CameraModel.loadPicture()
    /// Whether the picture adjustments are neutral (any queue): the per-shot PHOTO_QUALITY line says whether the photo is
    /// saved as the camera made it.
    let pictureNeutralNow = OSAllocatedUnfairLock(initialState: CameraModel.loadPicture().isNeutral)
    // Capture progress
    @Published var countdown: Int?
    @Published var isWaitingForSteady = false
    /// Shake meter: how much the phone is moving right now.
    @Published var shake: ShakeLevel = .still
    @Published var burstProgress: Int?
    /// True only while the camera is taking the picture (or a burst's or stack's frames). Adjusting
    /// and saving run behind it, so the shutter is free again for the next shot (operator,
    /// 2026-12-11: "nothing preventing taking more shots as quick as you can click the button").
    @Published var isCapturing = false
    /// Photos (or bursts) taken and still being adjusted and saved, in order. At
    /// maxPendingSaves the shutter waits, so memory stays bounded. Full-size photos only (ShutterRules).
    @Published var pendingSaves = 0
    /// The waiting saves' memory load (ShutterRules.load: a photo with RAW counts 2); the shutter waits at maxPendingSaves.
    private var pendingSaveLoad = 0
    /// iOS lets this phone take photos without the shutter sound (ShutterSound; false in regions that require it, and
    /// until the camera has started). The "Shutter sound" switch shows only when true.
    @Published var shutterSoundSwitchable = false
    /// Pre-capture's live frames waiting to be saved: logged, never holding the shutter (ShutterRules).
    private var pendingFrameSaves = 0
    /// Pre-capture windows handed out to presses (main): the next press takes only later frames, even when it
    /// arrives while an earlier press is still fetching its frames (ShutterRules.PreCaptureClaims).
    private var preCaptureClaims = ShutterRules.PreCaptureClaims()
    /// What a tap on the picture sets (restored with the saved settings; part of configurations).
    @Published var tapAction: TapAction = .focusAndExposure
    /// Burst shots and sharpest kept; Fast shutter for Single; auto-exposure shutter limit
    /// (FastShooting.swift). Restored with the saved settings; part of configurations.
    @Published var burst = BurstSettings.standard
    @Published var fastShutter = false
    @Published var shutterLimit: Double?
    /// Shutter presses whose picture has been taken (or failed); the remote's shutter is ready
    /// again when this changes, even if the busy state flipped too fast to be sent.
    @Published var shotsTaken = 0
    /// The newest photo as it was taken (ShotRecords.swift), sent in the state for an assistant's picture tools.
    @Published var lastShot: ShotInfo?
    /// In load units (ShutterRules.maxLoad: 12, a photo with RAW 2), so 12 processed or 6 RAW photos may wait. A literal,
    /// because the Mac connector's mirror (Tools/MacConnector/WireMirror.swift) is checked against it.
    static let maxPendingSaves = 12
    /// The last queued save; each save waits for the one before it so photos land in order.
    private var saveChain: Task<Void, Never>?
    /// Set on the main thread only, through show() (OffMainUI.swift; the 2026-12-31 hot-phone crash).
    @Published var message: String?
    /// Debug builds and test launches: names any published value written off the main thread (OffMainUI.swift).
    private var offMainSelfCheck: OffMainSelfCheck?
    /// On-screen warnings (too hot, battery, storage, save failed, camera paused, skipped frames).
    @Published var warnings: [DeviceWarning] = []
    /// The phone is hot: live views show the original picture (photos stay adjusted).
    @Published var viewEnhancementPaused = false
    /// Enhanced or Original, one choice for both phones' live pictures; set from either phone
    /// (.setPreviewEnhanced) and saved. Was two separate choices until 2026-12-10, so the remote
    /// could show a different picture from the camera phone.
    @Published private(set) var viewEnhanced = CameraModel.loadViewEnhanced()

    /// Same key the camera screen used, so the saved choice carries over.
    private static let viewEnhancedKey = "viewEnhanced"

    private static func loadViewEnhanced() -> Bool {
        UserDefaults.standard.object(forKey: viewEnhancedKey) as? Bool ?? true
    }

    /// Night mode (red screen) for both phones, set from either and saved (same key the screens
    /// used, so the saved choice carries over).
    @Published private(set) var nightMode = UserDefaults.standard.bool(forKey: "nightMode")

    /// The AE/AF lock a press and hold on the live picture set (Design/Press-And-Hold.md); nil once a tap, Auto, Unlock
    /// or a manual focus or exposure change ends it. Shown as a yellow "AE/AF LOCK" label on both phones.
    @Published private(set) var aeafLock: HoldLockPlan?

    func setNightMode(_ on: Bool) {
        guard on != nightMode else { return }
        nightMode = on
        UserDefaults.standard.set(on, forKey: "nightMode")
        CaptureDiagnostics.mark("night mode \(on ? "on" : "off") (both phones), from the \(commandSource)")
    }

    /// Camera phone's screen off (black, lowest brightness) while the remote is used, to save
    /// battery (operator, 2026-12-10); optional, set from either phone, tap the camera phone to
    /// see it again. Saved like the other settings. The camera, trigger and remote keep working.
    @Published private var prefersDarkScreen = UserDefaults.standard.bool(forKey: "cameraScreenDark")
    @Published private var hasRemotePreview = false
    /// The connected remote is actually showing the picture (it asks for more than 0 a second; an older remote that
    /// asks nothing counts as showing). The power saver darkens this phone only then (battery package review 2026-12-27:
    /// a remote in the background or under Review kept this phone dark with nobody watching). Main.
    @Published private var remoteWatching = true
    var screenDark: Bool { prefersDarkScreen || (fieldPowerSaver && hasRemotePreview && remoteWatching) }

    func setScreenDark(_ on: Bool) {
        if !on && hasRemotePreview && fieldPowerSaver { setFieldPowerSaver(false) }
        guard on != prefersDarkScreen else { return }
        prefersDarkScreen = on
        UserDefaults.standard.set(on, forKey: "cameraScreenDark")
        CaptureDiagnostics.mark("camera phone screen \(on ? "off (dark)" : "on"), from the \(commandSource)")
    }

    /// The setting (Off / Automatic / Always on) and Automatic's level are saved on the camera phone (build 11,
    /// PowerSaverPolicy.launchSetting); a switch by hand (the quick switch, the remote, a tap on the darkened screen) lasts
    /// for this session.
    @Published private(set) var fieldPowerSaver = false
    @Published private(set) var fieldPowerMode: FieldPowerMode = CameraModel.launchFieldPowerSetting().mode
    @Published private(set) var fieldPowerThreshold: Int = CameraModel.launchFieldPowerSetting().threshold
    /// The levels an older remote may still send ("Auto power saver at": 0 = Off).
    static let fieldPowerThresholds = [0, 10, 15, 20, 25, 30, 40, 50]
    private static let fieldPowerThresholdKey = "fieldPowerThreshold"
    private static let fieldPowerModeKey = "fieldPowerMode"
    private static func launchFieldPowerSetting() -> (mode: FieldPowerMode, threshold: Int) {
        let d = UserDefaults.standard
        return PowerSaverPolicy.launchSetting(storedMode: d.string(forKey: fieldPowerModeKey),
                                              storedThreshold: d.object(forKey: fieldPowerThresholdKey) == nil ? nil : d.integer(forKey: fieldPowerThresholdKey))
    }
    private var manualFieldPowerSaver: Bool?
    private var unpluggedBatteryLevel: Int?

    func setFieldPowerSaver(_ on: Bool) {
        manualFieldPowerSaver = on || automaticallySavesPower ? on : nil
        refreshFieldPowerSaver(trigger: "switched \(on ? "on" : "off") from the \(commandSource)")
    }

    /// The setting, saved. Choosing Automatic sets its level to 50 % (the rule the app describes); a switch by hand this
    /// session is dropped, so the chosen setting applies at once.
    func setFieldPowerMode(_ mode: FieldPowerMode) {
        manualFieldPowerSaver = nil
        UserDefaults.standard.set(mode.rawValue, forKey: Self.fieldPowerModeKey)
        if mode == .automatic, fieldPowerThreshold != PowerSaverPolicy.automaticThreshold {
            fieldPowerThreshold = PowerSaverPolicy.automaticThreshold
            UserDefaults.standard.set(fieldPowerThreshold, forKey: Self.fieldPowerThresholdKey)
        }
        let changed = mode != fieldPowerMode
        fieldPowerMode = mode
        CaptureDiagnostics.mark("field power saver setting: \(mode.rawValue)\(changed ? "" : " (again)"), from the \(commandSource)")
        refreshFieldPowerSaver(trigger: "setting \(mode.rawValue)")
    }

    /// From a remote on an older build ("Auto power saver at"): Off is the setting Off, a level is Automatic at that level.
    func setFieldPowerThreshold(_ percent: Int) {
        guard Self.fieldPowerThresholds.contains(percent) else { return }
        let mode: FieldPowerMode = percent == 0 ? .off : .automatic
        guard percent != fieldPowerThreshold || mode != fieldPowerMode else { return }
        if percent > 0 {
            fieldPowerThreshold = percent
            UserDefaults.standard.set(percent, forKey: Self.fieldPowerThresholdKey)
        }
        fieldPowerMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.fieldPowerModeKey)
        manualFieldPowerSaver = nil
        CaptureDiagnostics.mark("field power saver setting: \(mode.rawValue) at \(percent) % (older remote's Auto power saver at), from the \(commandSource)")
        refreshFieldPowerSaver(trigger: "Auto power saver at \(percent) %")
    }

    private var automaticallySavesPower: Bool {
        PowerSaverPolicy.modeTurnsOn(fieldPowerMode, lowPowerMode: lowPowerMode, battery: unpluggedBatteryLevel,
                                     threshold: fieldPowerThreshold)
    }
    /// The threshold an older remote shows: 0 while the setting is Off.
    var fieldPowerThresholdForOlderRemotes: Int { fieldPowerMode == .off ? 0 : fieldPowerThreshold }
    /// iOS Low Power Mode, followed (main): under Automatic, on battery, it turns the power saver on (battery package).
    private var lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var lowPowerObserver: NSObjectProtocol?

    /// Starts following Low Power Mode (main, once).
    func startLowPowerWatch() {
        guard lowPowerObserver == nil else { return }
        lowPowerObserver = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil,
                                                                  queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lowPowerModeChanged() }
        }
        CaptureDiagnostics.mark("field power saver setting at launch: \(fieldPowerMode.rawValue), Automatic at \(fieldPowerThreshold) % or Low Power Mode (Low Power Mode \(lowPowerMode ? "on" : "off"))")
        refreshFieldPowerSaver(trigger: "camera started")
    }

    private func lowPowerModeChanged() {
        let on = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard on != lowPowerMode else { return }
        lowPowerMode = on
        CaptureDiagnostics.mark("Low Power Mode \(on ? "on" : "off") (field power saver setting \(fieldPowerMode.rawValue))")
        if on, manualFieldPowerSaver == false, automaticallySavesPower { manualFieldPowerSaver = nil }
        refreshFieldPowerSaver(trigger: "Low Power Mode \(on ? "on" : "off")")
    }

    /// Re-decides the saver; every switch is logged with why and the battery %, and an automatic switch says so on screen.
    private func refreshFieldPowerSaver(trigger: String = "battery") {
        let enabled = manualFieldPowerSaver ?? automaticallySavesPower
        guard enabled != fieldPowerSaver else { return }
        fieldPowerSaver = enabled
        sceneStill = false
        frameQueue.async {
            self.framePowerSaver = enabled
            self.stillTracker = StaticScene()
            self.stillGrid = nil
            self.stillReported = false
        }
        let why = PowerSaverPolicy.reason(mode: fieldPowerMode, manual: manualFieldPowerSaver, lowPowerMode: lowPowerMode,
                                          battery: unpluggedBatteryLevel, threshold: fieldPowerThreshold)
        CaptureDiagnostics.mark("field power saver \(PowerSaverPolicy.summary(enabled)); why: \(why); after: \(trigger)")
        if manualFieldPowerSaver == nil, fieldPowerMode == .automatic {
            if enabled, lowPowerMode {
                show("Low Power Mode is on, so Field power saver is on too")
            } else if enabled, let level = unpluggedBatteryLevel {
                show("Battery at \((Double(level) / 100).formatted(.percent)), so Field power saver is on")
            } else if !enabled {
                show(unpluggedBatteryLevel == nil ? "Charging, so Field power saver is off" : "Field power saver is off")
            }
        }
        motionMonitor.setRate(PowerSaverPolicy.motionRate(saver: enabled))
        applyCameraFrameCap(reason: enabled ? "power saver on" : "power saver off")
    }

    // MARK: Power saver: the camera's frame rate (PowerSaverPolicy)

    /// The frame-rate cap last applied (main); nil: full rate.
    private var appliedFrameCap: Double?
    /// The picture and the phone have been still and untouched for 10 s (main; StaticScene), so the power saver runs
    /// the camera at 10 frames a second instead of 15.
    private var sceneStill = false
    /// StaticScene and its last grid (frameQueue).
    private var stillTracker = StaticScene()
    private var stillGrid: [Float]?
    private var stillReported = false
    private var frameCapWatch: AnyCancellable?

    /// Starts following shots and recordings, so a shot always gets the full frame rate back (main, once).
    func startFrameCapWatch() {
        guard frameCapWatch == nil else { return }
        frameCapWatch = Publishers.CombineLatest3($fieldPowerSaver, $isCapturing, $isRecording)
            .map { [$0, $1, $2] }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] v in
                DispatchQueue.main.async { self?.applyCameraFrameCap(reason: v[1] ? "shot started" : v[2] ? "recording" : "idle") }
            }
    }

    /// Caps the camera at PowerSaverPolicy.idleCameraFPS while the power saver is on and nothing is being taken, or
    /// gives it its full rate back; `force` re-applies after the camera (re)started, which resets the device.
    func applyCameraFrameCap(reason: String, force: Bool = false) {
        // Video mode: the video's own frame rate, exactly, and never the power saver's cap (Design/Video-Settings.md);
        // an armed pre-roll is in Video mode, so it records at that rate too.
        if captureMode == .video, let fps = videoChoice?.fps {
            appliedFrameCap = nil
            withDevice { d in Self.setFrameRate(d, fps: fps, reason: "Video mode, \(reason)") }
            return
        }
        let cap = PowerSaverPolicy.cameraFPSCap(saver: fieldPowerSaver, capturing: isCapturing, recording: isRecording || preRollArmed,
                                                still: sceneStill)
        guard force || cap != appliedFrameCap else { return }
        appliedFrameCap = cap
        withDevice { d in
            if let cap {
                let fits = d.activeFormat.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= cap && cap <= $0.maxFrameRate }
                guard fits else {
                    CaptureDiagnostics.mark(String(format: "camera frame rate not capped at %.0f fps: this camera format can't (%@)", cap, reason), level: .warning)
                    return
                }
                let frame = CMTime(value: 1, timescale: CMTimeScale(cap))
                // The shortest frame capped; the longest kept, or raised to the cap (safe with a custom exposure too).
                let longest = d.activeVideoMaxFrameDuration.isValid && CMTimeCompare(d.activeVideoMaxFrameDuration, frame) >= 0
                    ? d.activeVideoMaxFrameDuration : frame
                Self.setFrameDurations(d, min: frame, max: longest, reason: "power saver cap, \(reason)")
            } else {
                Self.setFrameDurations(d, min: .invalid, max: .invalid, reason: "full rate, \(reason)")
            }
            let fps = d.activeVideoMinFrameDuration.seconds > 0 ? 1 / d.activeVideoMinFrameDuration.seconds : 0
            CaptureDiagnostics.mark(String(format: "camera frame rate: %@ (%@); camera now at most %.0f fps",
                                           cap.map { String(format: "capped at %.0f fps", $0) } ?? "full rate", reason, fps))
        }
    }

    /// Bright view: the live pictures on both phones brightened by this many stops (0 = off). Never the photos.
    /// Held by the camera phone, kept between launches.
    @Published private(set) var viewBoost = BrightView.clamped(UserDefaults.standard.integer(forKey: CameraModel.viewBoostKey))
    static let viewBoostKey = "viewBoost"
    /// Copy of viewBoost for frameQueue.
    private var frameBoost = BrightView.clamped(UserDefaults.standard.integer(forKey: CameraModel.viewBoostKey))

    func setViewBoost(_ stops: Int) {
        let s = BrightView.clamped(stops)
        guard s != viewBoost else { return }
        viewBoost = s
        UserDefaults.standard.set(s, forKey: Self.viewBoostKey)
        frameQueue.async { self.frameBoost = s }
        CaptureDiagnostics.mark("bright view: \(BrightView.label(s) ?? "off") (live pictures on both phones only; photos and videos unchanged), from the \(commandSource)")
    }

    func setViewEnhanced(_ on: Bool) {
        guard on != viewEnhanced else { return }
        viewEnhanced = on
        UserDefaults.standard.set(on, forKey: Self.viewEnhancedKey)
        frameQueue.async { self.streamEnhanced = on }
        CaptureDiagnostics.mark("live view choice: \(on ? "Enhanced" : "Original") (both phones), from the \(commandSource)")
    }
    @MainActor private(set) lazy var warningMonitor = DeviceWarningMonitor(onChange: { [weak self] list in
        self?.warnings = list
    }, onUnpluggedBattery: { [weak self] level in
        guard let self else { return }
        self.unpluggedBatteryLevel = level
        // Every battery change, plugged in or not: the remote's Scope phone ring (RemoteBattery.swift).
        self.updateBattery()
        if self.manualFieldPowerSaver == false && !self.automaticallySavesPower {
            self.manualFieldPowerSaver = nil
        }
        self.refreshFieldPowerSaver()
    })
    /// Brightness histogram + blown-highlight mask (only while exposure warnings are on).
    @Published var exposure: ExposureAnalysis?
    /// Last sample at a tip threshold change. Avoid publishing noise to SwiftUI and the remote.
    @Published var tipLight: PictureChecks.Light?
    /// Smart suggestions (E29, SmartSuggestionsCamera.swift): the chip on screen, shown on both phones. Main.
    @Published var suggestion: ShownSuggestion?
    var suggestionEngine = SuggestionEngine()
    var lastSuggestionTick = Date.distantPast
    /// The latest brightness grid reading (twice a second; tipLight is published only at its thresholds). Any queue.
    let suggestionLight = OSAllocatedUnfairLock<PictureChecks.Light?>(initialState: nil)
    /// The latest measurable picture check's shimmer, photo px (nil when not measurable). Main.
    var suggestionShimmer: Double?
    /// When and from where the shutter was last pressed (a remote, Siri or trigger press means the phone isn't held). Main.
    var lastShutterPress: (at: Date, source: String)?
    /// No telescope (operator 2027-01-01; SmartSuggestions.swift NoTelescopeWatch): how long Scope mode has looked like no
    /// telescope, and the ring finder's latest typed reason (reference-date seconds; does it say "no dark surround"?).
    /// Main.
    var noTelescopeWatch = NoTelescopeWatch()
    var ringFinderNoTelescope: (at: Double, says: Bool)?
    /// Main: the finder's last 10 readings, circle found or not (No telescope: a telescope is "seen" at 3 of 10).
    var ringFinderHits: [Bool] = []
    var ringFinderConfirmed: Bool { ringFinderHits.filter { $0 }.count >= NoTelescopeWatch.ringHitsNeeded }
    /// Main: the finder's reasons counted over 30 s in Scope ([RING_REASONS] line), for tuning and the device check.
    var ringReasonTally: [String: Int] = [:]
    var ringReasonTallySince: Double?
    /// Main: an eyepiece circle was seen (or kept) at any time since launch: after a Stack or Lucky run lined up over the
    /// whole frame in Scope with none ever seen, the save message says "No telescope eyepiece seen" (operator 2027-01-01).
    var ringSeenThisSession = false
    /// Out-of-focus warning (FocusWarning.swift): the state on screen (and on the remote), its rules, and the latest
    /// blur reading from the frame queue. Main (the reading: any queue, under its lock).
    @Published var focusWarning: FocusWarningInfo?
    var focusWarningWatch = FocusWarningWatch()
    let focusBlurReading = OSAllocatedUnfairLock<FocusBlur.Reading?>(initialState: nil)
    /// Set on main while the focus is fixed and the check can matter; the frame queue measures only then.
    let focusBlurWanted = OSAllocatedUnfairLock(initialState: false)
    /// Main: when the warning view last reported being drawn for the current episode (the self-check), and the last
    /// [FOCUS_CHECK] reading line.
    var focusWarningDrawn: Double?
    var lastFocusCheckLine = 0.0
    var focusWarningSelfChecked = false
    var focusSelfCheckDone = false
    /// Main, layout matrix only (-diagFakeFocusWarning): when the fake warning appeared, and whether it was tapped away.
    var fakeFocusWarningSince: Double?
    var fakeFocusWarningTapped = false
    /// The eyepiece's image circle in the live picture, when there is one (EyepieceRing.swift). Main.
    @Published private(set) var eyepieceRing: EyepieceRing.Ring?
    /// Exposure correction the app adds to the person's EV for the metering choice (MeteringWatch, Metering.swift): in
    /// Whole picture the eyepiece ring's, so the phone meters on the image only and not on the black edge (operator
    /// 2026-12-19: "the phone should not use the black on the edges"); Centre-weighted's area correction; none in Spot;
    /// Protect highlights' ring correction plus its step-down. Main.
    var meterBias: Float = 0
    /// The metering choice (Design/Metering.md), saved per mode and in configurations; Whole picture by default. Main.
    @Published var metering: MeteringMode = .whole
    /// Main: the app's metering correction from its parts (Metering.swift MeteringWatch).
    var meteringWatch = MeteringWatch()
    /// Main: Spot's point in the upright picture (x right, y down, fractions): the last tap, centre until one.
    var spotPoint = (x: 0.5, y: 0.5)
    /// Frame queue: the metering choice and spot as the frame queue reads them, and the latest blown share measured
    /// (Protect highlights).
    var frameMetering: MeteringMode = .whole
    var frameSpot = (x: 0.5, y: 0.5)
    var frameBlown: Double?
    /// Exposure bracketing in Single (Design/Bracketing.md), saved per mode and in configurations; off by default. Main.
    @Published var bracket: BracketSettings = .off
    /// Main: the photos of the last bracket saved, with the exposure each carries (the device test reads them).
    var lastBracket: [Bracketing.Delivered] = []
    /// Main: the last Merge bracket's outcome (E3; the device test reads it); nil while one runs.
    var lastMergedBracket: BracketMerge.Outcome?
    /// Main: the last focus bracket's photos, asked and reached lens positions (E14; the device test reads them).
    var lastFocusBracket: [FocusBracket.Taken] = []
    /// Main: why the last focus bracket took one photo instead (unsupported or refused), nil when it ran.
    var lastFocusBracketFallback: String?
    /// Main: the last spot reading (Spot metering), for the device test.
    var lastSpotReading: Metering.Reading?
    /// Frame queue: the zebra level the exposure warnings mark at (ZebraLevel, this phone's own setting).
    var frameZebraLevel = ZebraLevel.from(UserDefaults.standard.object(forKey: ZebraLevel.key) as? Int ?? ZebraLevel.standard)
    /// Frame queue: when the ring was last looked for, and the ring in the frame last read (for the exposure warnings).
    private var lastRingCheck = Date.distantPast
    /// (Internal: the metering choice measures inside it, MeteringCapture.swift.)
    var frameRing: EyepieceRing.Ring?
    /// Frame queue: keeps a ring seen at a lower zoom while zooming in shows too little of it (EyepieceRing.swift).
    private var ringKeeper = RingKeeper()
    /// Frame queue: the zoom the device last reported and when it changed (host seconds, as frame times), so frames
    /// taken before a zoom change had reached the picture are skipped (on-scope test 2026-12-25: a frame taken at 1.5
    /// was read as if at 2.0); and the change last logged as skipped.
    private var ringDeviceZoom = 1.0
    private var ringZoomChangedAt = 0.0
    private var ringSkipLogged = -1.0
    /// The phone's largest rotation (rad/s) since the ring was last looked for: handling the phone drops a kept ring.
    private let ringMotionPeak = OSAllocatedUnfairLock(initialState: 0.0)
    /// Main: what is published, the metering correction and the ring's log lines (EyepieceRing.swift RingWatch).
    /// (Internal: its correction is one part of the metering choice's, MeteringCapture.swift.)
    var ringWatch = RingWatch()
    /// Main: the hint last logged (EyepieceRing.Side raw value, or "none").
    private var lastRingHint = "none"
    /// Saved framings and configurations (Setups.swift), held here and shown on both phones.
    /// "Record setup in photos" (SetupRecord): on unless turned off; saved on its own, not in configurations.
    @Published var recordSetupInPhotos = UserDefaults.standard.object(forKey: SetupRecord.settingKey) as? Bool ?? true
    /// What fired the capture in progress, for the setup record (main); set at each entry point.
    var pendingTrigger = SetupTrigger()
    /// Set by the motion trigger just before it presses the shutter, so the record says so (main).
    var pendingTriggerOverride: SetupTrigger?
    /// QuickTime items (setup record) for the recording being started (set on main before the writer
    /// is made on recordingQueue).
    private var recordingMetadata: [AVMetadataItem] = []
    /// The video settings' plan for the recording being started (set on main like recordingMetadata; nil: the old
    /// whole-frame recording).
    private var recordingPlan: VideoRecorder.Plan?
    @Published var setups = SetupLibrary.load() {
        didSet { if setups != oldValue { setups.save() } }
    }
    /// Last problem with a setups action (name taken, configuration not found, camera did not
    /// take a loaded setting), shown in the Setups sheet on both phones until the next action.
    @Published var setupsNotice: String?
    /// The last configuration timer for the remote to set on its own phone (Setups.swift).
    @Published var setupsTimerLoad: SetupsState.TimerLoad?
    /// The "changed" list last logged (main; Setups.swift).
    var lastLoggedChanged = ""
    /// After a configuration load, "changed" is not shown until the camera has settled (main).
    var configurationSettleUntil = Date.distantPast

    let sessionQueue = DispatchQueue(label: "DigiScope.session")
    private let photoOutput = AVCapturePhotoOutput()
    private let log = Logger(subsystem: "DigiScope", category: "camera")
    let motionMonitor = MotionMonitor()
    /// Location and the camera's aim for each shot (CaptureGeo), made on main in start() before any capture.
    private(set) lazy var captureGeo: CaptureGeoSource = {
        let source = CaptureGeoSource(motion: motionMonitor)
        source.onChange = { [weak self] in self?.refreshLocationStatus() }
        source.restoreAimCalibration()
        return source
    }()
    /// The scope-aim status line for the Setups sheet on both phones, in the camera phone's language (main).
    @Published var aimStatus = ""
    /// "Record location and direction" (CaptureGeo): off unless the user turns it on; independent of
    /// "Record setup in photos". Saved on its own, not in configurations.
    @Published var recordLocation = UserDefaults.standard.object(forKey: CaptureGeo.settingKey) as? Bool ?? false
    /// What the location setting can record now, for the Setups sheet on both phones.
    @Published var locationStatus = ""
    /// The location snapshot of the recording being started (main), for the Photos item's location.
    private var recordingGeo: CaptureGeo?
    /// The recording's press, for binding a late fix at the end ("When I move", review 2026-12-27). Main.
    private var recordingShot: CaptureGeoSource.ShotGeo?
    /// Recent motion samples (main only): time, rotation rad/s.
    private var recentRotation: [(Date, Double)] = []
    /// Since when the phone has been still (main only).
    private var calmSince: Date?
    /// Resumed when the phone has been still for steadyHold (main only).
    private var steadyWaiter: CheckedContinuation<Bool, Never>?
    private var steadyWaitID = 0
    private static let steadyHold = 0.6
    /// Session queue. Readable by the extensions in other files (MacroCamera.swift); set only here.
    private(set) var device: AVCaptureDevice?
    /// Bayer RAW (DNG) format of the current camera (sessionQueue).
    private var rawFormat: OSType?
    /// Apple ProRAW format where the camera offers it (Pro iPhones from the 12 Pro; sessionQueue). J15.
    private var proRAWFormat: OSType?
    /// The photo sizes the current camera's format can deliver (sessionQueue), for Standard / Full resolution.
    private var photoSizesQ: [PixelSize] = []
    /// The camera's own horizon-level angle: used for the phone hold only without a motion sensor (PhoneHold.decide).
    var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    // Phone hold (PhoneHold.swift, PhoneHoldCapture.swift, Design/Phone-Hold.md).
    /// No scope's tracked hold (main, from each motion reading); nil until the first reading after entering No scope.
    var noScopeHold: Int?
    /// The hold capture paths use (set on main by refreshHold, read on any queue).
    let holdNow = OSAllocatedUnfairLock(initialState: PhoneHold.Decision(angle: PhoneHold.portrait, source: .noCalibration))
    /// A multi-frame run (Stack, long stack, dark frames, star trails) keeps the hold it started with, so every frame
    /// has the same size and the frames line up.
    let holdForRun = OSAllocatedUnfairLock<Int?>(initialState: nil)
    /// The hold a recording started with (startRecording; read by the video writer and the pre-roll export).
    let recordingHold = OSAllocatedUnfairLock(initialState: PhoneHold.portrait)
    /// The camera screen's icons' turn (degrees; No scope only, 0 in Scope), published only on a change.
    @Published var iconTurn: Double = 0
    /// The hold sent to the remotes so they show the picture upright (No scope only; nil in Scope).
    @Published var remoteHold: Int?
    private var observations: [NSKeyValueObservation] = []
    /// In-flight capture delegates, keyed by settings id (sessionQueue only).
    private var processors: [Int64: PhotoCaptureProcessor] = [:]
    /// Captures asked since launch (sessionQueue only), for -diagGiveUpCapture.
    private var capturesAsked = 0
    /// A Burst press arrived during a running burst; it starts when that burst ends (main). Internal: mounting mode
    /// drops it (MountingCapture.swift).
    var burstQueued: SetupTrigger?
    /// Mounting mode (MountingCapture.swift, Design/Mounting-Mode.md): on/off, who asked, the settings to put back (main).
    @Published var mounting = MountingMachine()
    /// The same on/off for any queue (takePhoto runs on the session queue).
    let mountingFlag = OSAllocatedUnfairLock(initialState: false)
    /// The Camera Control button's Zoom and Focus sliders (iPhone 16 and later; CameraControlButton.swift).
    let cameraControls = CameraControlBridge()
    /// Captures blocked while mounting since launch (main), for the self-test readback.
    var mountingBlockedCount = 0
    /// When the "shutter off" message was last shown (main): at most one every 2 s while blocked presses keep coming.
    var mountingMessageAt = Date.distantPast
    /// The mounting self-test ran this launch (MountingSelfTest.swift; diagnostics only).
    var mountingTestStarted = false
    /// Scope / No scope (ScopeMode.swift, Design/Scope-Modes.md): saved under ScopeMode.key at every switch and put back
    /// at launch; absent (every existing user) = Scope, today's behaviour (main).
    @Published private(set) var scopeMode = ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key))
    /// The camera in use: its lenses and switch-over zooms (main copy; the session queue keeps `sessionLensInfo`).
    @Published private(set) var lensInfo = ScopeLens.Info.mainOnly
    /// The lens streaming now (No scope: the virtual camera's active lens, read by key-value observation).
    @Published private(set) var activeLens = ScopeLens.Kind.wide
    /// The lowest user zoom now: 0.5 in No scope with an ultra wide, else 1 (main).
    @Published private(set) var minZoom: CGFloat = 1
    /// No scope's level line on this screen: the roll in 0.5° steps with hysteresis (ScopeLevel), nil when nobody here
    /// sees it (Scope, the line off, the screen dark). Main; changed only by a step.
    @Published private(set) var levelTilt: Double?
    /// The same for the remote, at most every ScopeLevel.remoteInterval and only while a remote shows the picture, so it
    /// is not in every state packet (review 2026-12-29).
    @Published private(set) var remoteLevelTilt: Double?
    /// The front/back tilt beside the level line (ScopePitch, operator 2026-12-30): the camera's elevation in 0.5° steps,
    /// from the same reading and only while the level line is worked out; the remote's copy with the roll's.
    @Published private(set) var levelPitch: Double?
    @Published private(set) var remoteLevelPitch: Double?
    /// The tilt reading is the scope's own elevation (Scope with a scope calibration, ScopePitch.reading), not the phone
    /// camera's; the remote's copy is sent with remoteLevelPitch (nil while no pitch is sent).
    @Published private(set) var levelPitchCalibrated = false
    @Published private(set) var remoteLevelPitchCalibrated: Bool?
    /// Which elevation the reading last showed, for the once-per-change log line (nil: not worked out yet).
    private var levelPitchSourceLogged: Bool?
    private var levelRoll: Double?
    private var levelPitchShown: Double?
    private var remoteLevelAt = Date.distantPast
    /// This phone's level line switch (CameraScreen keeps it in step with its setting). Main.
    var levelLineOn = UserDefaults.standard.object(forKey: ScopeAids.levelIndicatorKey) as? Bool ?? true
    /// Session queue: the camera's lens info, for user zoom <-> the camera's zoom (internal: MacroCamera.swift reads it).
    var sessionLensInfo = ScopeLens.Info.mainOnly
    /// Session queue: the lens switching last set (nil: not set on this camera yet). Internal for MacroCamera.swift.
    var lensLockApplied: Bool?
    // Macro and the autofocus range limit (J16/J17, MacroCamera.swift, Design/Macro.md, Design/Focus-Range-Limit.md)
    /// Macro is on (No scope only; main).
    @Published var macroOn = false
    /// How Macro is done on this phone, from No scope's camera as it reports its lenses (main; set at camera start).
    @Published var macroCapability = MacroRules.Capability(plan: .mainClosest, ultraWideMinMM: nil, mainMinMM: nil,
                                                           whyNotUltraWide: "not read yet")
    /// The person's autofocus range for No scope (main); with Macro on, near is in effect.
    @Published var focusRange = FocusRange.full
    /// The camera in use takes a range (isAutoFocusRangeRestrictionSupported; main).
    @Published var focusRangeSupported = false
    /// Session queue: Macro holds the lens (ScopeModeRules.lensLocked).
    var macroLensHeld = false
    /// Main: the focus before Macro (a locked lens position, or nil for autofocus), put back when Macro ends.
    var macroFocusBefore: Float??
    /// Main: Macro turned peaking on (so it turns it off again).
    var macroTurnedPeakingOn = false
    /// Session queue: when the last zoom was asked, to time a lens change (SCOPE_MODE_LENS took=).
    private var lensZoomAskedAt: CFTimeInterval?
    private var activeLensObservation: NSKeyValueObservation?
    /// Frame queue: the eyepiece ring search runs (Scope only).
    private var frameRingSearch = ScopeAids.of(ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key))).eyepieceRing
    /// Main: something that takes pictures is running (the lens is locked meanwhile in No scope).
    private var scopeModeRunWatch: AnyCancellable?
    /// The user's RAW and mode while a diagnostics launch switch overrides them for this launch;
    /// saved instead of the override. Cleared when the user (or a configuration) sets them.
    private var diagRawUnder: Bool?
    private var diagModeUnder: CaptureMode?
    /// Context for photo processing off the main thread.
    private let processingContext = CIContext()

    /// Longest manual shutter offered (was 1 s: longer made the preview unusable). The live view now stays at 1/15 s or
    /// faster and a slower shutter is taken at the press (J3), beyond the camera's own longest as a Long exposure; a
    /// camera without custom exposure offers only its own range.
    static func longestOffered(deviceMax: Double, custom: Bool) -> Double {
        custom ? max(deviceMax, SlowShutterRules.longestOffered) : deviceMax
    }

    // Frame processing (remote stream + exposure analysis). Used only on frameQueue.
    private let videoOutput = AVCaptureVideoDataOutput()
    // QoS left as it was: user-initiated was tried on the build 7 device run (2026-12-25) and peaking stayed at 9.9 ms a
    // frame on a cool iPhone 12, so it was not the cause. The peaking line logs the frame thread's QoS.
    let frameQueue = DispatchQueue(label: "DigiScope.frames")
    private let ciContext = CIContext()
    private var streamEnabled = false
    /// The camera's pressure level (main), and when the last Lucky or Stack run ended (main).
    @Published private(set) var cameraPressure = CameraPressure.nominal
    private var lastHeavyRunEnded: Date?
    /// Live pictures a second the connected remote asked for (frameQueue; nil: an older remote that asks nothing, so the
    /// camera's own caps apply). Battery package 2026-12-27 (StreamRate).
    private var streamRequestedFPS: Double?
    /// A Lucky or Stack run is taking its frames: the stream to the remote pauses (frameQueue).
    private var heavyRunActive = false
    /// A run's result is building up (J18): the remote gets that picture, not live frames (frameQueue).
    private var liveCompositeOnRemote = false
    /// The camera's own pressure level (AVCaptureDevice.systemPressureState), mirrored for frameQueue.
    private var framePressure = CameraPressure.nominal
    /// The stream rate last logged (frameQueue), so each change is logged once with why.
    private var loggedStreamRate = -1.0
    private var framePowerSaver = false
    private var streamLoupe = false
    /// Where the remote's loupe is (frameQueue); the centre for a remote on an older build.
    private var streamLoupeArea = LoupeArea.centre
    /// Last crop written to the log, and when (frameQueue): a moved area is logged twice a second at most.
    private var loggedCropArea: LoupeArea?
    private var loggedCropAt = Date.distantPast
    /// Adjustments applied to live frames (copy of `picture` for frameQueue).
    private var framePicture = CameraModel.loadPicture()
    /// Copy of `viewEnhanced` for frameQueue: the remote's live picture shows the adjustments.
    private var streamEnhanced = CameraModel.loadViewEnhanced()
    /// This phone's own live view shows the adjustments.
    private var localEnhanced = false
    private var lastLocalFrame = Date.distantPast
    /// Called on frameQueue with each adjusted live-view frame for this phone's screen.
    var localFrameSink: ((CGImage) -> Void)?
    /// Focus peaking on this phone's screen (FocusPeaking.swift): what to mark, nil = off (any queue).
    struct PeakingRequest: Equatable {
        /// The loupe's area in portrait picture coordinates (0...1, origin top-left); nil = whole picture.
        var crop: CGRect?
        /// Night mode: a dark rim around the marks.
        var rim: Bool
    }
    let peakingRequest = OSAllocatedUnfairLock<PeakingRequest?>(initialState: nil)
    /// Called on frameQueue with the marks and the crop they were made for.
    var peakingSink: ((CGImage, CGRect?) -> Void)?
    /// Frame time of the last peaking (frameQueue).
    private var lastPeaking = -Double.infinity
    private var peakingTally = PeakingTally()
    /// Peaking's working memory, reused frame to frame (frameQueue only).
    private let peakingBuffers = FocusPeaking.Buffers()
    private var awaitingAck = false
    private var lastFrameSent = Date.distantPast
    private var analysisEnabled = false
    private var lastAnalysis = Date.distantPast
    /// Called on a background queue with each JPEG preview frame to send.
    var frameSink: ((Data) -> Void)?
    /// Called on a background queue with a review payload after each saved photo.
    var reviewSink: ((Data) -> Void)?

    /// Width in pixels of streamed preview frames (portrait).
    private static let streamWidth: CGFloat = 540
    /// Upper bound on streamed frames per second.
    private static let streamMaxFPS = 12.0
    /// Exposure analysis rate.
    private static let analysisInterval = 0.2
    /// Long side in pixels of this phone's adjusted live view, and its frame-rate cap.
    private static let localLongSide: CGFloat = 1440
    private static let localMaxFPS = 30.0
    /// The adjusted live view's rate while recording, leaving time for the video's own frames.
    private static let localRecordingFPS = 15.0
    /// Haze black levels are re-measured this often for the live view and the stream, not every
    /// frame: the read-back is the slow part, and a scene's haze changes slowly (as for video).
    private static let hazeBlackInterval = 0.5
    /// Haze black levels reused across live-view / stream frames, with when and for what they
    /// were measured (frameQueue). The stream keeps its own: its loupe crop has other blacks.
    private var localHazeBlack: (levels: HazeFilter.BlackLevels, at: Date)?
    private var streamHazeBlack: (levels: HazeFilter.BlackLevels, at: Date, loupe: Bool)?
    /// Frame-queue time per part since the last load line (frameQueue).
    private var frameWork = FrameWork()
    /// Reasons the live grey copy fell back to Core Image, each logged once (video queue only).
    private var lumaFallbackLogged = Set<String>()
    struct FrameWork {
        var local = 0.0, localFrames = 0
        var stream = 0.0, streamFrames = 0
        /// Bytes of live pictures sent to the remote (radio airtime; battery research 2026-12-27).
        var streamBytes = 0
        var black = 0.0, blackCount = 0
        /// Motion trigger: making the small picture (grid) and comparing it (feed).
        var detectGrid = 0.0, detectFeed = 0.0, detectCount = 0
        /// Picture steadiness (movement measured from the picture); checks that needed the slower
        /// Core Image route because the frame wasn't YUV.
        var picture = 0.0, pictureCount = 0, pictureSlowPath = 0
        /// The checks' own thread CPU time (picture is wall clock).
        var pictureCPU = 0.0
        /// Focus peaking on this phone's screen.
        var peaking = 0.0, peakingCount = 0
        /// The shared upright grey copy (LiveLuma) and the readers that use it (research 2026-12-27, item 3); copies the
        /// Y plane could not give (not 4:2:0) fall back to Core Image.
        var luma = 0.0, lumaCount = 0, lumaFallback = 0
        var ring = 0.0, ringCount = 0
        var exposure = 0.0, exposureCount = 0
        /// Focus measurements (loupe aid and scope focus helper), and how many served both at once (item 8).
        var focus = 0.0, focusCount = 0, focusShared = 0
    }

    // Picture steadiness (ImageMotionMeter): movement measured from the live picture, alongside
    // the motion sensors, for the shake dot and Steady. The sensors missed the scope's tremor in a
    // breeze entirely (2026-12-11: 0.002-0.007 rad/s while the picture moved a median 14 photo px/s).
    private let pictureSteadiness = PictureSteadiness()
    /// Presentation-time sampling cadence (frameQueue).
    private var pictureCadence = FrameCadence()
    /// The picture check's CPU budget self-check has been logged in this launch (frameQueue).
    private var pictureBudgetLogged = false
    /// Photo pixels per live-frame pixel (frameQueue): photo long side / live frame long side.
    private var framePhotoLongSide: Float = 4032
    /// Picture speed peak during each capture, for ranking Burst and Stack frames (any queue).
    private let picturePeaks = PicturePeakRecorder()
    /// The picture's steady drift (upright, photo px/s, over the last 5 s): `pictureDrift.reading()`
    /// from any queue, for the drift arrow (build 5). For secondsToEdge pass the upright photo size
    /// (photoOutput.maxPhotoDimensions is landscape: width and height swapped).
    let pictureDrift = PictureDrift()
    /// The drift arrow (DriftArrow.swift): what it shows, on this phone's screen and the remote's, each by its own
    /// switch. Nil while no steady drift is measured. Set once a second at most, when what is shown changes. Main.
    @Published private(set) var driftArrow: DriftArrowReading? = CameraModel.fakeDriftArrowAtStart()
    /// The arrow's rules and log, fed once a second with the drift reading (frameQueue).
    private var driftTracker = DriftArrowTracker()
    private var driftLog = DriftArrowLog()
    /// Upright photo width in photo pixels (frameQueue), for the time to leave the view.
    private var framePhotoShortSide: Float = 3024
    /// The eyepiece ring in zoom-1 terms and the zoom, for the drift arrow's field (set on main, read on frameQueue).
    private let driftRing = OSAllocatedUnfairLock<(ring: EyepieceRing.Ring?, zoom: Double)>(initialState: (nil, 1))
    /// Diagnostics only (-diagFakeDrift "x,y", photo px/s): a steady synthetic drift in place of the meter's, so the
    /// layout matrix and the drift arrow device test see the arrow without a moving subject.
    static let fakeDrift: PictureDrift.Reading? = CaptureDiagnostics.isEnabled
        ? DriftArrow.fakeReading(UserDefaults.standard.string(forKey: "diagFakeDrift")) : nil

    /// With -diagFakeDrift the arrow is there from the start, and stays while the rules confirm the fake drift (the
    /// remote's sample camera never runs its frames; the layout matrix walks the screens from 2 s after launch).
    private static let fakeDriftStart: DriftArrowReading? = fakeDrift.map { fake in
        let field = DriftArrow.Field(width: 3024, height: 4032, circle: nil)
        return DriftArrowReading(degrees: DriftArrow.degrees(x: fake.x, y: fake.y),
                                 leavesIn: DriftArrow.rounded(leavesIn: DriftArrow.secondsToLeave(x: fake.x, y: fake.y, field: field) ?? 0))
    }

    private static func fakeDriftArrowAtStart() -> DriftArrowReading? {
        guard let fake = fakeDrift, let reading = fakeDriftStart else { return nil }
        CaptureDiagnostics.mark(String(format: "drift arrow: diagnostics fake drift %.1f, %.1f photo px/s (-diagFakeDrift), shown from the start: heading %d°, leaves view in %d s",
                                       fake.x, fake.y, reading.degrees, reading.leavesIn))
        return reading
    }
    /// Pre-capture and the high-speed burst (FrameBurst.swift): frames kept from the live picture
    /// (frameQueue), and their settings as read at start and at each press (any queue).
    private let frameCollector = FrameCollector()
    private let frameSettings = OSAllocatedUnfairLock(initialState: (preCapture: 0.0, highSpeed: false))
    /// "Sharpest from before the press" on (frameQueue reads it for the ring's length; any queue).
    private let preCaptureBestOn = OSAllocatedUnfairLock(initialState: PreRollSettings.preCaptureBest)

    /// "Sharpest from before the press" (J11): in Burst and in Single with Fast shutter, the last second of the live
    /// picture is kept and the sharpest frame before the press is saved beside the photo.
    private func setPreCaptureBest(_ on: Bool) {
        CaptureDiagnostics.mark("sharpest from before the press: asked \(on ? "on" : "off"), was \(preCaptureBest ? "on" : "off") (from the \(commandSource))")
        UserDefaults.standard.set(on, forKey: PreRollSettings.preCaptureBestKey)
        let now = PreRollSettings.preCaptureBest
        preCaptureBestOn.withLock { $0 = now }
        preCaptureBest = now
    }

    /// Reads the fast-shooting frame settings (FrameBurstSettings) into frameSettings.
    @discardableResult
    func refreshFrameSettings() -> (preCapture: Double, highSpeed: Bool) {
        let value = (preCapture: FrameBurstSettings.preCaptureSeconds, highSpeed: FrameBurstSettings.highSpeedBurst)
        let old = frameSettings.withLock { s -> (preCapture: Double, highSpeed: Bool) in
            defer { s = value }
            return s
        }
        if old != value {
            CaptureDiagnostics.mark(String(format: "fast shooting: pre-capture %@, high-speed burst %@",
                                           value.preCapture > 0 ? String(format: "%.1f s", value.preCapture) : "off",
                                           value.highSpeed ? "on" : "off"))
        }
        return value
    }

    private func setPreCapture(_ seconds: Double) {
        let duration = FrameBurstSettings.roundedPreCapture(seconds)
        guard duration != FrameBurstSettings.savedPreCaptureSeconds else { return }
        objectWillChange.send()
        UserDefaults.standard.set(duration, forKey: FrameBurstSettings.preCaptureKey)
        refreshFrameSettings()
    }

    private func setHighSpeedBurst(_ enabled: Bool) {
        guard enabled != FrameBurstSettings.savedHighSpeedBurst else { return }
        objectWillChange.send()
        UserDefaults.standard.set(enabled, forKey: FrameBurstSettings.highSpeedKey)
        refreshFrameSettings()
    }
    /// Once-a-second picture summary for the test-mode log, and the 10 s one for the always-on log (frameQueue).
    private var pictureSecond = PictureSummary()
    private var pictureTen = PictureSummary(period: 10)
    /// Shake dot changes and the picture's measurable / not measurable flips, logged once held 1 s (main).
    private var shakeLog = LogCoalescer(initial: ShakeLevel.still.rawValue)
    private var pictureMeasureLog = LogCoalescer(initial: "not measurable", period: nil)
    /// Latest picture sample, for the per-capture log line (any queue).
    private let latestPicture = OSAllocatedUnfairLock<PictureSteadiness.Sample?>(initialState: nil)
    /// Recent picture speeds (main): time, photo px/s.
    private var recentPictureSpeed: [(Date, Float)] = []
    /// Picture level and when it was last measured (main); nil = no usable picture measurement.
    private var pictureLevel: ShakeLevel?
    private var pictureLevelAt = Date.distantPast
    /// Level from the motion sensors alone (main).
    private var sensorLevel: ShakeLevel = .still
    /// Since when the picture has been still (main).
    private var pictureCalmSince: Date?
    /// Main-queue copy of frameShakeStill, so it is only sent when it changes (main).
    private var frameShakeStillMain = true
    /// Last once-a-second picture line while waiting for Steady (main).
    private var lastPictureTick = Date.distantPast
    /// Thermal state as last read by the frame handler, re-read once a second (frameQueue).
    private var frameThermal = ProcessInfo.ThermalState.nominal
    private var frameThermalRead = Date.distantPast
    // Live-picture checks (CameraPictureChecks.swift, decisions in PictureChecks.swift). Internal for
    // that extension; frameQueue unless noted.
    var darkWatch = DarkPictureWatch()
    var lastLumaCheck = 0.0
    var lastTipLight: PictureChecks.Light?
    var lastLuma: Double?
    var frameRateWatch = FrameRateWatch()
    /// Live frame rate over the last second, for the load line.
    var liveFrameRate = 0.0
    /// The device's exposure duration as last reported (any thread).
    let deviceExposure = OSAllocatedUnfairLock(initialState: 1.0 / 60)
    /// Lens moves while focus is locked (any thread).
    let lensWatch = OSAllocatedUnfairLock(initialState: LensLockWatch())
    /// Main: the state the notes are built from.
    var pictureIsDark = false
    /// Main: the cause text last logged and shown for the dark picture ("" = none explains it).
    var darkCauseShown: String?
    /// Latest live-picture brightness (0–1) from the picture checks, for the exposure lines (any thread).
    let liveLuma = OSAllocatedUnfairLock<Double?>(initialState: nil)
    /// How fast the camera answers exposure commands (ExposureResponse.swift; one log line per burst).
    let exposureResponse = ExposureResponseTracer()

    /// Notes an exposure command for the response line; returns the time it was sent (for the completion handler).
    @discardableResult
    func traceExposureCommand(_ kind: String) -> CFTimeInterval {
        let sent = CACurrentMediaTime()
        if exposureResponse.command(kind) {
            sessionQueue.async { self.exposureResponse.attach(self.device) }
        }
        return sent
    }
    /// Exposure-against-meter check (ExposureProbe.swift): last check, and since when a manual or locked
    /// exposure has been far below the meter (main).
    var exposureCheckAt = Date.distantPast
    var meterWatch = MeterWatch()
    var meterSelfCheckLogged = false
    var liveSlow: (slow: Bool, rate: Double) = (false, 0)
    private static let stabilizeKey = "stabilizeVideo"

    // Video recording. Frames are adjusted and encoded on recordingQueue, so the frame handler
    // (live view, remote stream) and the encoding run side by side. Measured on an iPhone 12
    // (2026-12-10): one after the other they took 41.5 ms a frame (recording 18.5 + live view 23.0)
    // against a 33 ms budget, so iOS discarded ~1 frame in 4 and videos stuttered.
    private let recordingQueue = DispatchQueue(label: "DigiScope.recording")
    private let recordingContext = CIContext()
    /// Frames handed to recordingQueue and not yet encoded (any queue).
    private let recordingPending = OSAllocatedUnfairLock(initialState: 0)
    /// Encoding time for the current recording (recordingQueue).
    private var recordingWork: (total: Double, frames: Int) = (0, 0)
    /// Slowest frame encode (ms, frame number) and the writer's set-up time (recordingQueue), to
    /// tell a slow start from slow frames when the encoder falls behind.
    private var recordingSlowest: (ms: Double, frame: Int) = (0, 0)
    private var recordingWriterSetupMs = 0.0
    /// Haze black levels reused across recording frames (recordingQueue).
    private var recordingHazeBlack: HazeFilter.BlackLevels?
    /// Frames are being fed to the recording (frameQueue only).
    private var recordingActive = false
    /// Frames are being fed to an armed pre-roll's segmented recorder (frameQueue only); recordingActive joins it after the press.
    private var preRollActive = false
    /// The armed pre-roll's segments (main).
    private var preRollRing: PreRollRing?
    /// Bumped at each arm and disarm, so a late arming step of an earlier arm does nothing (any queue).
    private let preRollGeneration = OSAllocatedUnfairLock(initialState: 0)
    /// Why pre-roll was disarmed automatically (main); it stays off until the user chooses a length again.
    private var preRollDisarmed: PreRollRules.DisarmReason?
    /// When pre-roll was armed and the battery then (main), for the once-a-minute heat and battery line.
    private var preRollArmedAt: Date?
    private var preRollBatteryAtArm: Int?
    private var preRollWatch: Task<Void, Never>?
    /// Why a chosen pre-roll length is not armed now, as last logged (main).
    private var preRollWaiting: String?
    /// Sharpest-from-before-the-press tally since launch (main).
    private var preCaptureBestTally = PreCaptureBest.Tally()
    /// Size of the latest camera frame (frameQueue), so the writer can be made when recording
    /// starts instead of on its first frame.
    private var lastFrameSize: (width: Int, height: Int)?
    /// Most frames waiting for the encoder at once during the current recording (any queue).
    private let recordingPendingMax = OSAllocatedUnfairLock(initialState: 0)
    /// Frames allowed to wait for the encoder. Was 3: single encode stalls of ~120 ms (seen at
    /// frame 42, iPhone 12, 2026-12-10) then skipped frames in 4 of 5 clips at 30 fps ("Video
    /// skipped 4 frames"). 6 frames absorbs a 200 ms stall; if the camera itself runs short of
    /// buffers, iOS discards frames instead, which is counted and reported the same way.
    private static let recordingQueueLimit = 6
    /// The writer (recordingQueue only).
    private var recorder: VideoRecorder?
    /// Set by stopRecording on the main thread and read by every frame, so the next frame ends the
    /// recording. A stop queued with frameQueue.async alone ran 11.6 s late on an iPhone 12
    /// (2026-12-10), with frames still being appended meanwhile (406 frames for a 5 s clip).
    private let recordingStopFlag = OSAllocatedUnfairLock(initialState: false)
    /// The current recording has been finished (recordingQueue), so a second finish stays silent.
    private var recordingFinished = false
    /// Frame handling time and frames iOS discarded during the current recording (frameQueue).
    private var frameStats = FrameStats()

    struct FrameStats {
        var count = 0
        var total = 0.0
        var longest = 0.0
        var over33ms = 0
        var dropped = 0
        /// Frames skipped because the encoder was 3 frames behind.
        var encoderBusy = 0
        /// Frames offered to the recording so far, the first one's time, and where the first
        /// skips happened ("#frame +ms since the first frame"), to see whether they cluster at
        /// the start (writer setup) or spread through the clip (2026-12-10: 4 of 146 skipped).
        var offered = 0
        var firstOffered: CFTimeInterval?
        var skipPlaces: [String] = []
        /// Time spent on this phone's adjusted live view.
        var localViewTotal = 0.0

        mutating func record(_ seconds: Double) {
            count += 1
            total += seconds
            longest = max(longest, seconds)
            if seconds > 1.0 / 30 { over33ms += 1 }
        }

        var summary: String {
            let n = Double(max(count, 1))
            return String(format: "frames handled %d, mean %.1f ms (live view %.1f), longest %.1f ms, over 33 ms %d, discarded by iOS %d, encoder busy %d",
                          count, total / n * 1000, localViewTotal / n * 1000,
                          longest * 1000, over33ms, dropped, encoderBusy)
                + (skipPlaces.isEmpty ? "" : " at \(skipPlaces.joined(separator: ", "))")
        }
    }
    /// Adjustments applied to the recording, fixed when recording starts.
    private var recordingPicture = PictureSettings()
    /// Recording number, so a timed stop (motion trigger) only stops its own recording (main only).
    private var recordingID = 0
    private var interruptionObserver: NSObjectProtocol?
    /// Why the camera is paused (an interruption: background, call, another app), nil while it delivers (main only).
    /// While paused the session still counts as running, but no photo request is ever answered, so Repeat and the
    /// shutter refuse to start (device suite 2026-12-16: a Repeat stack started 2 s after an interruption hung).
    private var cameraPausedReason: String? = CaptureDiagnostics.fakeCameraPause ? "test switch -diagFakeCameraPause" : nil
    /// Interruption-ended, runtime-error and thermal-state observers (logging).
    private var lifecycleObservers: [NSObjectProtocol] = []

    /// A thread's quality of service for the log (the frame thread's, with the peaking line).
    static func qosName(_ q: qos_class_t) -> String {
        switch q {
        case QOS_CLASS_USER_INTERACTIVE: return "user-interactive"
        case QOS_CLASS_USER_INITIATED: return "user-initiated"
        case QOS_CLASS_DEFAULT: return "default"
        case QOS_CLASS_UTILITY: return "utility"
        case QOS_CLASS_BACKGROUND: return "background"
        default: return "unspecified"
        }
    }

    private static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    // Scene-motion trigger (frameQueue only, except where noted).
    private var detector = SceneMotionDetector()
    private var detectSensitivity: MotionSensitivity = .off
    private var lastDetect = Date.distantPast
    private var detectCooldownUntil = Date.distantPast
    private var frameShakeStill = true
    /// The motion trigger is held until this time after any phone movement (frameQueue).
    private var frameMotionHoldUntil = Date.distantPast
    private static let triggerHoldAfterMovement = 1.0
    /// What the motion trigger is doing, shown next to ARMED on both phones.
    @Published var triggerStatus: TriggerStatus = .watching

    /// Updates triggerStatus from any queue, only when it changes.
    private func setTriggerStatus(_ status: TriggerStatus) {
        DispatchQueue.main.async {
            if self.triggerStatus != status { self.triggerStatus = status }
        }
    }
    /// Last command handled (main), for ignoring exact repeats within RemoteLink.duplicateWindow.
    private var lastHandledCommand: RemoteCommand?
    private var lastHandledTime = Date.distantPast
    /// Last once-a-second diagnostics line while armed (main) and from the detector (frameQueue).
    private var lastArmedTick = Date.distantPast
    private var lastDetectTick = Date.distantPast
    private static let detectInterval = 0.2
    private static let triggerCooldown = 5.0
    // Repeat run state (main only, except timelapseQueue).
    private static let repeatKey = "repeatSettings"
    private var repeatRunID = 0
    /// Why the current run should stop; set by stopRepeat, read by the run loop.
    /// Why the run is stopping (shown on screen in the phone's language, logged in English).
    private var repeatStopReason: LocalizedStringResource?
    /// Settings fixed when the run started.
    private var repeatRunSettings = RepeatSettings()
    /// The run's star trail (StarTrails.swift), when Repeat's Star trails is on (main; used on timelapseQueue).
    private var trailRun: TrailBuilder?
    /// The run's saved photos as temporary files, in order, for the timelapse.
    private var repeatFrames: [URL] = []
    /// Writes timelapse frames to disk and builds the video, in order (serial).
    private let timelapseQueue = DispatchQueue(label: "DigiScope.timelapse")
    private let timelapseContext = CIContext()
    /// A video started by the motion trigger stops after this many seconds.
    static let triggeredVideoSeconds = 10

    // MARK: - Lifecycle

    func start() {
        startOffMainSelfCheck()
        refreshFrameSettings()
        ShotHistory.shared.onChange = { [weak self] info in self?.lastShot = info }
        captureGeo.setEnabled(recordLocation, ask: false)
        captureGeo.setCameraRunning(true)
        refreshLocationStatus()
        #if targetEnvironment(simulator)
        // No camera in the Simulator: show the controls anyway so the layout can be checked.
        settingsTestBeforeRestore()
        status = .running
        rawSupported = true
        bayerRawSupported = true
        // Layout checks of the J15 choices on a newer-iPhone simulator: -diagFakeProRAW YES / -diagFake48MP YES.
        proRAWSupported = UserDefaults.standard.bool(forKey: "diagFakeProRAW")
        photoSizes = UserDefaults.standard.bool(forKey: "diagFake48MP")
            ? [PixelSize(width: 4032, height: 3024), PixelSize(width: 8064, height: 6048)] : [PixelSize(width: 4032, height: 3024)]
        if let start = CaptureDiagnostics.startMode, let mode = CaptureMode(rawValue: start.capitalized) {
            captureMode = mode
        }
        setupsTestAfterRestore()
        settingsTestAfterRestore()
        geoCheckAfterStart()
        MainActor.assumeIsolated {
            warningMonitor.start()
            // No saves in the Simulator: show the save-failed warning directly, for layout checks.
            if let fake = CaptureDiagnostics.consumeFakeSaveFailure() {
                warningMonitor.saveFailed("Photo not saved – \(fake)")
            }
        }
        return
        #endif
        Task { @MainActor in
            let before = DiagnosticsLog.authName(AVCaptureDevice.authorizationStatus(for: .video))
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            CaptureDiagnostics.mark("permission camera: was \(before), now \(granted ? "allowed" : "not allowed")",
                                    level: granted ? .info : .warning)
            DiagnosticsLog.shared.checkPermissions(reason: "camera requested")
            guard granted else {
                status = .denied
                return
            }
            startMotion()
            // A restart after the camera was stopped gets no "interruption ended"; a pause still in force when the
            // session starts is reported again by iOS, so the flag starts clear (never stuck refusing every shot).
            if let paused = cameraPausedReason, !CaptureDiagnostics.fakeCameraPause {
                CaptureDiagnostics.mark("camera paused flag cleared: camera starting (was \(paused))")
                cameraPausedReason = nil
            }
            sessionQueue.async { self.configureSession() }
        }
    }

    func stop() {
        stopScopeFocus(source: "camera stopped")
        // A recording in progress is finished and saved, not lost; a Repeat run ends (its photos
        // are already saved) and still makes its timelapse.
        stopRecording()
        stopRepeat(reason: "camera stopped")
        saveSettingsIfChanged()
        captureGeo.setCameraRunning(false)
        motionMonitor.stop()
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    // MARK: - Saved settings

    /// Last settings written (main); nil until they have been restored at startup, so the
    /// defaults of a starting camera never overwrite what was saved. Internal: mounting mode saves before it changes the
    /// camera and counts the restored settings as saved (MountingCapture.swift).
    var savedSettings: SavedCameraSettings?
    private var settingsSaver: AnyCancellable?
    /// The camera's current white-balance gains (red, green, blue), from the device (main).
    private var whiteBalanceGains: [Float]?
    /// No saving before this (main): the camera is still settling after start.
    private var settingsSettleUntil = Date.distantFuture
    private static let settingsSettleTime = 2.5

    /// What the camera itself is set to (not the app's copy), for the settings test.
    struct DeviceState {
        var zoom: Double, lens: Float, focusLocked: Bool
        var exposure: String, duration: Double, iso: Float, bias: Float
        var whiteBalance: String, temperature: Float, tint: Float
        /// The camera can hold a custom lens position (not No scope's virtual camera on some phones; SetupFocusLock.swift).
        var canLockLens = true
    }

    func deviceReadback(_ completion: @escaping @MainActor (String, DeviceState?) -> Void) {
        // The person's EV only: the metering correction (eyepiece ring, Centre-weighted, Protect highlights) is the app's,
        // not a setting (Metering.swift).
        let ringShare = meterBias
        sessionQueue.async {
            guard let d = self.device else {
                DispatchQueue.main.async { completion("no camera", nil) }
                return
            }
            // The gains as the camera gave them (before limiting and conversion) go in the line too: out-of-range values
            // crashed build 8 on an iPhone 13, and the converted temperature alone would hide them.
            let gains = d.deviceWhiteBalanceGains
            let tt = CameraModel.safeTemperatureAndTint(d, gains, at: "camera readback")
            let wb: String
            switch d.whiteBalanceMode {
            case .locked: wb = "locked"
            case .autoWhiteBalance: wb = "auto once"
            case .continuousAutoWhiteBalance: wb = "auto"
            @unknown default: wb = "?"
            }
            let focus = d.focusMode == .locked ? "locked" : (d.focusMode == .autoFocus ? "auto once" : "auto")
            let exposure: String
            switch d.exposureMode {
            case .locked: exposure = "locked"
            case .custom: exposure = "manual"
            case .autoExpose: exposure = "auto once"
            default: exposure = "auto"
            }
            let text = String(format: "camera itself: zoom %.2f, focus %@ %.3f, exposure %@ 1/%.0f s ISO %.0f bias %.1f, white balance %@ %.0f K tint %.0f (gains red %.4f green %.4f blue %.4f, max %.3f)",
                              self.userZoom(ofDevice: d), focus, d.lensPosition, exposure, 1 / d.exposureDuration.seconds,
                              d.iso, d.exposureTargetBias - ringShare, wb, tt.temperature, tt.tint,
                              gains.redGain, gains.greenGain, gains.blueGain, d.maxWhiteBalanceGain)
            let state = DeviceState(zoom: self.userZoom(ofDevice: d), lens: d.lensPosition, focusLocked: d.focusMode == .locked,
                                    exposure: exposure, duration: d.exposureDuration.seconds, iso: d.iso,
                                    bias: d.exposureTargetBias - ringShare, whiteBalance: wb,
                                    temperature: tt.temperature, tint: tt.tint,
                                    canLockLens: d.isLockingFocusWithCustomLensPositionSupported)
            DispatchQueue.main.async { completion(text, state) }
        }
    }

    /// The settings as they are now (main).
    func currentSettings() -> SavedCameraSettings {
        var s = SavedCameraSettings()
        s.zoom = Double(zoom)
        if scopeFocusTicket != nil {
            s.lockedLensPosition = scopeFocusSavedLens
        } else {
            s.lockedLensPosition = isFocusLocked ? lensPosition : nil
        }
        if isManualExposure {
            s.manualDuration = exposureDuration
            s.manualISO = iso
        } else if isExposureLocked {
            s.exposureLocked = true
        }
        s.exposureBias = exposureBias
        s.whiteBalance = whiteBalance
        if whiteBalance != .auto {
            s.temperature = temperature
            s.tint = tint
        }
        if whiteBalance == .locked {
            s.lockedGains = whiteBalanceGains
        }
        s.raw = diagRawUnder ?? rawEnabled
        s.captureMode = diagModeUnder ?? captureMode
        s.luckyTarget = luckyTarget == .moon ? nil : luckyTarget
        s.stackFrames = stackFrames == Self.stackCount ? nil : stackFrames
        s.motionTrigger = motionTrigger
        s.armed = isArmed ? true : nil
        s.tapAction = tapAction == .focusAndExposure ? nil : tapAction
        // Stored only when not the default, so older saves compare equal.
        if burst != .standard {
            s.burstShots = burst.shots
            s.burstKeep = burst.keep
        }
        s.fastShutter = fastShutter ? true : nil
        s.shutterLimit = shutterLimit
        let preCapture = FrameBurstSettings.savedPreCaptureSeconds
        s.preCaptureSeconds = preCapture > 0 ? preCapture : nil
        s.highSpeedBurst = FrameBurstSettings.savedHighSpeedBurst ? true : nil
        s.aspectRatio = aspectRatio.storedValue(scopeMode: scopeMode.rawValue)
        s.metering = metering.storedValue
        if bracket.isOn {
            s.bracketShots = bracket.shots
            s.bracketStepThirds = bracket.stepThirds
        }
        // Merge bracket and the focus bracket (E3/E14): only when on, so older saves compare equal.
        s.bracketMerge = bracket.merge == true ? true : nil
        s.focusBracketShots = bracket.isFocusOn ? bracket.focusShots : nil
        // ISO Auto (J14): stored only when not the default, so older saves compare equal. Ceiling 0 = Max.
        s.isoAuto = isoAuto ? true : nil
        s.isoCeiling = isoCeiling == SlowShutterRules.defaultCeiling ? nil : (isoCeiling ?? 0)
        // Macro and the autofocus range (J16/J17): No scope's only. While Macro holds the lens the person's own focus
        // from before Macro is what is saved, so turning Macro off after a restart puts it back.
        if scopeMode == .noScope {
            s.macro = macroOn ? true : nil
            s.focusRange = focusRange == .full ? nil : focusRange.rawValue
            if macroOn, let before = macroFocusBefore { s.lockedLensPosition = before }
        }
        return s
    }

    /// Main. Writes the settings if they differ from the last ones written.
    private func saveSettingsIfChanged() {
        guard let last = savedSettings, Date() >= settingsSettleUntil else { return }
        // Mounting mode's zoom 1× and focus ∞ are not the user's settings: the ones saved before it stay saved, so a
        // launch after the app was closed while mounting still gets them back.
        guard !mounting.isOn else { return }
        // Burst and Stack hold focus and exposure for the shot (seen saved on the iPhone 12,
        // 2026-12-10); save what is left once the capture is over (isCapturing changing
        // triggers the next check).
        guard !isCapturing else { return }
        let now = currentSettings()
        guard now != last else { return }
        // Under the mode's own key (ScopeModeSettings): No scope never writes over Scope's last settings, or back.
        now.save(scopeMode)
        savedSettings = now
        CaptureDiagnostics.mark("settings saved: \(now.summary)\(scopeMode == .noScope ? " (no scope)" : "")")
    }

    /// Main, once per launch when the camera is running: puts back the last settings, then
    /// saves any later change (checked at most once a second).
    private func restoreSettings() {
        guard settingsSaver == nil else { return }
        settingsTestBeforeRestore()
        defer {
            // Diagnostics launch switches win over the saved settings for that launch.
            // They are not the user's settings: the user's values are kept for saving
            // (-diagRaw YES was saved as "RAW on" and stayed on, 2026-12-11 22:21).
            if CaptureDiagnostics.startWithRaw, rawSupported {
                let user = rawEnabled
                rawEnabled = true
                diagRawUnder = user
                CaptureDiagnostics.mark("RAW on (diagnostics; the user's RAW \(user ? "on" : "off") is what gets saved)")
            }
            if let start = CaptureDiagnostics.startMode, let mode = CaptureMode(rawValue: start.capitalized) {
                let user = captureMode
                setCaptureMode(mode)
                diagModeUnder = user
                CaptureDiagnostics.mark("mode \(mode.rawValue) (diagnostics; the user's mode \(user.rawValue) is what gets saved)")
            }
            settingsTestAfterRestore()
            slowShutterTestAfterRestore()
            macroTestAfterRestore()
            setupsTestAfterRestore()
            fastShootTestAfterRestore()
            bracketTestAfterRestore()
            focusBracketTestAfterRestore()
            videoSettingsTestAfterRestore()
            shutterDelayTestAfterRestore()
            geoCheckAfterStart()
            // Mounting mode on when the app was closed, or turned on before the camera ran: set the camera now.
            mountingAfterRestore()
            mountingSelfTestIfRequested()
        }
        CaptureDiagnostics.mark("settings restored: picture \(picture), live view \(viewEnhanced ? "Enhanced" : "Original"), night mode \(nightMode), screen off \(screenDark), repeat \(repeatSettings)")
        // Scope focus (2026-12-30): focus that only came from defaults becomes infinity once, before the restore below,
        // so a configuration whose focus the user chose already counts at this start. Scope's last settings are always
        // Scope's own now (ScopeModeSettings), whichever mode the camera starts in.
        var scopeSaved = SavedCameraSettings.load(.scope)
        var focusLibrary = setups
        if let line = focusLibrary.migrateScopeFocus(last: &scopeSaved, lastMode: .scope) {
            CaptureDiagnostics.mark(line)
            setups = focusLibrary   // saved by the property's didSet
            scopeSaved?.save(.scope)
        }
        // Each mode its own last settings (operator 2026-12-30: one shared set carried Scope's Action into No scope);
        // No scope without its own starts from the plain Photo default.
        let modeSaved = scopeMode == .scope ? scopeSaved : SavedCameraSettings.load(.noScope)
        let startSource = ScopeModeSettings.source(for: scopeMode, hasSaved: modeSaved != nil)
        let startSettings = modeSaved ?? (scopeMode == .noScope ? SavedCameraSettings.photoDefault : nil)
        if var s = startSettings {
            // Scope: the lens per ScopeFocusRule (infinity unless the selected configuration chose another focus).
            let lensWas = lensPosition
            let scopeFocusStart = scopeFocusAdjust(&s)
            applySavedSettings(s, resetOthers: false)
            scopeFocusApplied(scopeFocusStart, .start, lensWas: lensWas)
            if scopeMode == .noScope {
                // Pre-capture and the high-speed burst are kept app-wide (FrameBurstSettings): No scope's own go back on.
                setPreCapture(s.preCaptureSeconds ?? 0)
                setHighSpeedBurst(s.highSpeedBurst == true)
            }
            CaptureDiagnostics.mark("settings restored: \(s.summary)")
            CaptureDiagnostics.mark(ScopeModeSettingsLog.entered(scopeMode, source: startSource, event: "launch", summary: s.summary,
                                                                 notPhoto: ScopeModeSettings.differences(fromPhoto: s.asPhotoTerms)))
            if s.raw && !rawSupported {
                CaptureDiagnostics.mark("settings restored: RAW was on but this camera has no RAW")
            }
        } else {
            CaptureDiagnostics.mark("settings restored: none saved yet, using defaults")
            CaptureDiagnostics.mark(ScopeModeSettingsLog.entered(scopeMode, source: startSource, event: "launch", summary: "defaults"))
            applyScopeFocus(.start)
        }
        selectConfigurationForMode(scopeMode, event: "launch")
        // Saved lists from before ready-made ids get them once (names shown in the phone's language; nothing else
        // changes), before the offers, which add theirs with ids.
        var migrated = setups
        if let line = migrated.migrateReadyMadeIds() {
            CaptureDiagnostics.mark(line)
            setups = migrated   // saved by the property's didSet
            // Self-check: the saved lists read back with the ids and everything else as before.
            let back = SetupLibrary.load()
            let ok = back == migrated
            CaptureDiagnostics.mark(ok ? "setups: migration SELF-CHECK PASS: ready-made ids saved and read back"
                                       : "setups: migration SELF-CHECK FAIL: saved lists read back different (ids \(back.configurations.compactMap(\.readyMade)), version \(back.readyMadeIds.map(String.init) ?? "none"))",
                                    level: ok ? .info : .error)
        }
        // E23: existing configurations and framings are marked Scope once (today's behaviour), before the offers.
        var marked = setups
        if let line = marked.migrateScopeModes() {
            CaptureDiagnostics.mark(line)
            setups = marked   // saved by the property's didSet
            let back = SetupLibrary.load()
            let ok = back == marked
            CaptureDiagnostics.mark(ok ? "scope mode: migration SELF-CHECK PASS [SCOPE_MODE_MIGRATION]: modes saved and read back"
                                       : "scope mode: migration SELF-CHECK FAIL [SCOPE_MODE_MIGRATION]: saved lists read back different",
                                    level: ok ? .info : .error)
        }
        offerActionConfigurationOnce()
        offerNightConfigurationsOnce()
        offerScopeModeScenesOnce()
        // J4: every configuration gets its mount once (after the offers, so the new scenes get theirs too); then the
        // current mount (MountRules.swift, Design/Mount-In-Presets.md).
        var mounted = setups
        if let line = mounted.migrateMounts() {
            CaptureDiagnostics.mark(line)
            setups = mounted   // saved by the property's didSet
            let ok = SetupLibrary.load() == mounted
            CaptureDiagnostics.mark(ok ? "mount: migration SELF-CHECK PASS [MOUNT_MIGRATION]: mounts saved and read back"
                                       : "mount: migration SELF-CHECK FAIL [MOUNT_MIGRATION]: saved lists read back different",
                                    level: ok ? .info : .error)
        }
        CaptureDiagnostics.mark(MountLog.launch(stored: setups.currentMount, current: currentMount, mode: scopeMode))
        // What was restored counts as saved; the device reports locks back a moment later,
        // and the first check after that writes the settings if they really differ.
        savedSettings = SavedCameraSettings.load(scopeMode) ?? currentSettings()
        // Nothing is saved while the camera settles: for a moment after start it reports the
        // exposure lock (put back after 1.5 s) and focus lock as off, and saving then lost the
        // user's exposure lock (iPhone 12 settings test, 2026-12-10).
        holdSettingsSave()
        settingsSaver = objectWillChange
            .throttle(for: .seconds(1), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] _ in self?.saveSettingsIfChanged() }
    }

    /// Main. Sets the camera to `s`: the path that puts the saved settings back at start, also
    /// used to load a configuration (Setups.swift). At start everything not in `s` is already auto;
    /// with `resetOthers` (loading over other settings) focus, exposure, white balance, EV and
    /// the armed trigger are first returned to what `s` says even when that is auto or off.
    func applySavedSettings(_ s: SavedCameraSettings, resetOthers: Bool) {
        setTapAction(s.tapAction ?? .focusAndExposure)
        setBurst(s.burst)
        setFastShutter(s.fastShutter == true)
        // Applied every time: the camera forgets the limit when it restarts.
        setShutterLimit(s.shutterLimit)
        if resetOthers {
            setPreCapture(s.preCaptureSeconds ?? 0)
            setHighSpeedBurst(s.highSpeedBurst == true)
            // Focus first: unlock() also returns exposure to auto, so it must come before the
            // exposure below (both queue on the session queue, in order).
            if s.lockedLensPosition == nil, isFocusLocked || isManualFocus { unlock() }
            if s.manualDuration == nil, isManualExposure || isExposureLocked { setAutoExposure() }
            if s.whiteBalance == .auto, whiteBalance != .auto { setAutoWhiteBalance() }
            if s.exposureBias != exposureBias { setExposureBias(s.exposureBias) }
            if s.armed != true, isArmed { setArmed(false) }
        }
        setZoom(CGFloat(s.zoom))
        if s.whiteBalance == .locked, let g = s.lockedGains, g.count == 3 {
            // The camera's own colour values: going through temperature and tint came
            // back ~90 K off (iPhone 12, 2026-12-10), and a lock should match exactly.
            whiteBalance = .locked
            withDevice { d in
                guard d.isWhiteBalanceModeSupported(.locked), self.customWhiteBalanceSupported(d, asked: "locked gains") else { return }
                let c = WhiteBalanceGainLimits.clamp(red: g[0], green: g[1], blue: g[2], maxGain: d.maxWhiteBalanceGain)
                d.setWhiteBalanceModeLocked(with: .init(redGain: c.red, greenGain: c.green, blueGain: c.blue),
                                            completionHandler: nil)
            }
        } else if s.whiteBalance != .auto {
            setWhiteBalance(temperature: s.temperature, tint: s.tint)
            whiteBalance = s.whiteBalance
        }
        // ISO Auto and its ceiling before the manual exposure, so the loop starts with it (J14).
        isoCeiling = s.isoCeiling.map { $0 > 0 ? $0 : nil } ?? SlowShutterRules.defaultCeiling
        isoAuto = s.isoAuto == true
        if let d = s.manualDuration, let i = s.manualISO {
            setManualExposure(duration: d, iso: i)
        } else if s.exposureLocked == true {
            // Lock once auto exposure has settled on the current light.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                // Mounting mode turned on meanwhile (on at launch): its exposure stays automatic; its restore locks.
                guard !self.isExposureLocked, !self.isManualExposure, !self.mounting.isOn else { return }
                self.toggleExposureLock()
                CaptureDiagnostics.mark("settings \(resetOthers ? "applied" : "restored"): exposure locked again after settling")
            }
        }
        if !resetOthers, s.exposureBias != 0 { setExposureBias(s.exposureBias) }
        if let lens = s.lockedLensPosition { setLensPosition(lens) }
        setRaw(s.raw)
        setCaptureMode(s.captureMode)
        setLuckyTarget(s.luckyTarget ?? .moon)
        setStackFrames(s.stackFrames ?? Self.stackCount)
        setMotionTrigger(s.motionTrigger)
        if s.armed == true { setArmed(true) }
        // Photos' aspect ratio: the mode's own or the configuration's (none saved = the mode's default: Auto in Scope,
        // 4:3 in No scope; Design/Phone-Hold.md).
        setAspectRatio(AspectRatio.from(s.aspectRatio, scopeMode: scopeMode.rawValue), source: resetOthers ? "configuration" : "saved settings")
        // Metering and the bracket: the mode's own or the configuration's (none saved = Whole picture, off).
        setMetering(MeteringMode.from(s.metering), source: resetOthers ? "configuration" : "saved settings")
        setBracket(s.bracket, source: resetOthers ? "configuration" : "saved settings")
        // The autofocus range, then Macro (J16/J17), after the zoom and focus above (all queue in order). Scope never
        // applies either (MacroCamera.swift says why in the log).
        let from = resetOthers ? "configuration" : "saved settings"
        setFocusRange(FocusRange.from(s.focusRange), source: from)
        if (s.macro == true) != macroOn, scopeMode == .noScope || macroOn { setMacro(s.macro == true, source: from) }
    }

    /// Main. No automatic save of the settings until the camera has settled (after a restore or a
    /// configuration load: the exposure lock comes back 1.5 s later), then one check.
    func holdSettingsSave() {
        // A camera restart restores the saved focus itself and gets no "interruption ended": forget a pause's lens.
        lensLockedBeforePause = nil
        settingsSettleUntil = Date().addingTimeInterval(Self.settingsSettleTime)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settingsSettleTime + 0.1) {
            self.saveSettingsIfChanged()
        }
    }

    // MARK: - Load logging

    /// CPU time used and when, at the last load line (main).
    private var lastLoad: (wall: Date, cpu: Double)?

    // MARK: - Main thread load (MainThreadLoad.swift, Design/Main-Thread-Load.md)

    /// The camera's readouts waiting for the next paced main-thread update, and the pacer (any queue, under the lock).
    /// `latest`: every readout's last camera value, never cleared (the readout freshness check, ReadoutLag.swift).
    private let readouts = OSAllocatedUnfairLock(initialState: (pending: PendingReadouts(), pacer: ReadoutPacer(),
                                                                latest: PendingReadouts()))
    /// The freshness check of the readouts the panel shows (main): ISO, shutter, focus position, white balance.
    private var readoutLag = [ReadoutLagWatch(name: "ISO", relative: true, tolerance: 0.03),
                              ReadoutLagWatch(name: "shutter", relative: true, tolerance: 0.03),
                              ReadoutLagWatch(name: "focus", relative: false, tolerance: 0.006),
                              ReadoutLagWatch(name: "temperature", relative: true, tolerance: 0.02)]
    /// Published changes of this model since the last [MAIN_THREAD] line (each asks SwiftUI to rebuild the camera
    /// screen); counted by a sink on objectWillChange.
    private let modelChanges = OSAllocatedUnfairLock(initialState: 0)
    private var modelChangeCounter: AnyCancellable?
    /// The main thread, for its CPU time (taken when the model is made, on the main thread).
    private let mainThreadPort: thread_act_t? = Thread.isMainThread ? mach_thread_self() : nil
    /// Main-queue probe results since the last line (main), the time of the last probe posted (frameQueue), the last
    /// stall line (main) and the CPU readings at the last line (main).
    private var mainDelay = MainQueueDelay()
    private var lastMainProbe = 0.0
    private var lastStallLine = -Double.infinity
    private var lastMainLine: (at: Double, main: Double?, process: Double)?

    /// Any queue (the KVO callbacks): records a changed camera readout and schedules the paced main-thread update.
    private func offerReadout(_ change: (inout PendingReadouts) -> Void) {
        let now = CACurrentMediaTime()
        let wait = readouts.withLock { state -> Double? in
            change(&state.pending)
            change(&state.latest)
            return state.pacer.offer(now: now)
        }
        guard let wait else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.applyReadouts() }
    }

    /// Main: applies the latest readouts, each only when it differs from what is shown (a set of a published value
    /// rebuilds the screen even when the value is the same).
    private func applyReadouts() {
        let now = CACurrentMediaTime()
        let p = readouts.withLock { state -> PendingReadouts in
            state.pacer.flushed(now: now)
            defer { state.pending = PendingReadouts() }
            return state.pending
        }
        if let v = p.lens {
            if lensPosition != v { lensPosition = v }
            // Autofocus or mounting mode's focus ∞ moved the lens: the Camera Control focus slider follows
            // (throttled to a few updates a second inside the bridge).
            cameraControls.lensMovedByItself(v)
        }
        if !isManualExposure {
            if let v = p.duration, exposureDuration != v { exposureDuration = v }
            if let v = p.iso, iso != v { iso = v }
        }
        if let g = p.gains { whiteBalanceGains = g }
        if whiteBalance != .manual {
            if let v = p.temperature, temperature != v { temperature = v }
            if let v = p.tint, tint != v { tint = v }
        }
    }

    /// Main, once: counts the model's published changes for the [MAIN_THREAD] line.
    private func startMainThreadCount() {
        guard modelChangeCounter == nil else { return }
        modelChangeCounter = objectWillChange.sink { [weak self] _ in self?.modelChanges.withLock { $0 += 1 } }
    }

    /// frameQueue, with each frame: once a second posts a probe that records how long the main queue made it wait.
    private func probeMainQueueIfDue() {
        let posted = CACurrentMediaTime()
        guard posted - lastMainProbe >= 1 else { return }
        lastMainProbe = posted
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let waited = now - posted
            self.checkReadoutLag(now: now)
            guard self.mainDelay.record(waited), now - self.lastStallLine >= 10 else { return }
            self.lastStallLine = now
            CaptureDiagnostics.mark(MainThreadLoadLog.stallLine(waited), level: .warning)
        }
    }

    /// Main, once a second with the main-queue probe: does each readout the panel drew still follow the camera?
    /// (ReadoutLag.swift; build 13 gate round 3.) ISO and shutter only in auto exposure, temperature only in auto
    /// white balance: in manual the app shows its own (the photo's) values on purpose. Costs four comparisons a second.
    private func checkReadoutLag(now: Double) {
        let latest = readouts.withLock { $0.latest }
        let shown = ShownReadouts.shared
        // No panel on screen (full screen, another screen): nothing is shown, so nothing can lag.
        let panel = shown.drawings > 0 && shown.onScreen > 0
        let samples: [(Double?, Double?, Bool)] = [
            (latest.iso.map(Double.init), shown.iso, panel && !isManualExposure),
            (latest.duration, shown.duration, panel && !isManualExposure),
            (latest.lens.map(Double.init), shown.lens, panel),
            (latest.temperature.map(Double.init), shown.temperature, panel && whiteBalance != .manual),
        ]
        for i in readoutLag.indices {
            let (c, s, applies) = samples[i]
            if let r = readoutLag[i].sample(at: now, camera: c, shown: s, applies: applies) {
                CaptureDiagnostics.mark(r.line, level: r.error ? .error : .info)
            }
        }
        readoutChecks += 1
        if panel { readoutChecksApplied += 1 }
        // A summary with the [MAIN_THREAD] cadence, so a run shows the check is alive (it is silent while all is well).
        let interval = CaptureDiagnostics.isEnabled ? MainThreadLoadLog.testInterval : MainThreadLoadLog.interval
        if now - lastReadoutSummary >= interval {
            lastReadoutSummary = now
            let lagging = readoutLag.filter(\.reported).map(\.name)
            CaptureDiagnostics.mark(String(format: "readouts [%@] %d checks (%d with the panel on screen), panel drawings %d, shown now ISO %@ shutter %@ focus %@, camera ISO %@ shutter %@ focus %@; lagging: %@",
                                           ReadoutLagWatch.code, readoutChecks, readoutChecksApplied, shown.drawings,
                                           shown.iso.map { String(format: "%.0f", $0) } ?? "-", shown.duration.map { String(format: "%.5f", $0) } ?? "-",
                                           shown.lens.map { String(format: "%.3f", $0) } ?? "-",
                                           latest.iso.map { String(format: "%.0f", $0) } ?? "-", latest.duration.map { String(format: "%.5f", $0) } ?? "-",
                                           latest.lens.map { String(format: "%.3f", $0) } ?? "-",
                                           lagging.isEmpty ? "none" : lagging.joined(separator: ", ")),
                                    level: lagging.isEmpty ? .info : .warning)
            readoutChecks = 0
            readoutChecksApplied = 0
        }
    }
    private var readoutChecks = 0
    private var readoutChecksApplied = 0
    private var lastReadoutSummary = 0.0

    /// Main (motion handler): the always-on [MAIN_THREAD] line every 30 s, every 10 s with diagnostics on.
    private func logMainThreadIfDue() {
        let now = CACurrentMediaTime()
        let interval = CaptureDiagnostics.isEnabled ? MainThreadLoadLog.testInterval : MainThreadLoadLog.interval
        if let last = lastMainLine, now - last.at < interval { return }
        let main = mainThreadPort.flatMap { ThreadCPU.seconds($0) }
        let process = ThreadCPU.processSeconds()
        defer { lastMainLine = (now, main, process) }
        guard let last = lastMainLine else {
            // First call: start counting from here (the counts so far cover the launch, not a window).
            startMainThreadCount()
            _ = modelChanges.withLock { n -> Int in defer { n = 0 }; return n }
            _ = readouts.withLock { $0.pacer.takeCounts() }
            _ = mainDelay.take()
            return
        }
        let counts = readouts.withLock { $0.pacer.takeCounts() }
        let window = MainThreadLoadLog.Window(
            seconds: now - last.at,
            mainCPU: main.flatMap { m in last.main.map { m - $0 } },
            processCPU: process - last.process,
            modelChanges: modelChanges.withLock { n -> Int in defer { n = 0 }; return n },
            readoutsReceived: counts.received, readoutFlushes: counts.flushes,
            delay: mainDelay.take())
        CaptureDiagnostics.mark(MainThreadLoadLog.line(window), level: MainThreadLoadLog.isWarning(window) ? .warning : .info)
    }

    /// Every 10 s (diagnostics on): the app's CPU use since the last line, with what was switched
    /// on, the thermal state and battery. The operator asked why the phone warms with only this
    /// app running (2026-12-10); this makes the contributors measurable.
    private func logLoadIfDue(_ now: Date) {
        guard CaptureDiagnostics.isEnabled else { return }
        if let last = lastLoad, now.timeIntervalSince(last.wall) < 10 { return }
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let cpu = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
        defer { lastLoad = (now, cpu) }
        // Low-light investigation (worker-steady 077b5e0): what auto exposure chose, with the load line.
        logExposureState("tick")
        guard let last = lastLoad else { return }
        let percent = (cpu - last.cpu) / now.timeIntervalSince(last.wall) * 100
        let thermal = Self.thermalName(ProcessInfo.processInfo.thermalState)
        let battery = UIDevice.current.batteryLevel
        let charging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
        let haze = picture.haze.rawValue, neutral = picture.isNeutral
        let screenText = screenDark ? "dark (preview not drawn)" : "on"
        let locationText = captureGeo.powerSummary
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        frameQueue.async {
            let w = self.frameWork
            self.frameWork = FrameWork()
            func ms(_ total: Double, _ count: Int) -> Double { count > 0 ? total / Double(count) * 1000 : 0 }
            CaptureDiagnostics.mark(String(format: "load: CPU %.0f%% (100%% = one core), enhanced view %@, remote stream %@, picture %@ (haze %@), trigger %@, recording %@, thermal %@, battery %d%%%@; live view %d frames %.1f ms, stream %d frames %.1f ms, haze measure %d x %.1f ms, trigger %d checks grid %.1f ms + compare %.1f ms, picture steadiness %d x %.2f ms (CPU %.2f ms, %d by the slow path), live picture %.1f fps, peaking %d x %.2f ms, grey copy %d x %.2f ms (%d by Core Image), ring %d x %.2f ms, exposure %d x %.2f ms, focus %d x %.2f ms (%d shared by the loupe and the focus helper)",
                                           percent, self.localEnhanced ? "on" : "off", self.streamEnabled ? "on" : "off",
                                           neutral ? "neutral" : "adjusted", haze,
                                           self.detectSensitivity == .off ? "off" : "on", self.recordingActive ? "yes" : "no",
                                           thermal, Int(battery * 100), charging ? " charging" : "",
                                           w.localFrames, ms(w.local, w.localFrames), w.streamFrames, ms(w.stream, w.streamFrames),
                                           w.blackCount, ms(w.black, w.blackCount),
                                           w.detectCount, ms(w.detectGrid, w.detectCount), ms(w.detectFeed, w.detectCount),
                                           w.pictureCount, ms(w.picture, w.pictureCount), ms(w.pictureCPU, w.pictureCount),
                                           w.pictureSlowPath, self.liveFrameRate,
                                           w.peakingCount, ms(w.peaking, w.peakingCount),
                                           w.lumaCount, ms(w.luma, w.lumaCount), w.lumaFallback, w.ringCount, ms(w.ring, w.ringCount),
                                           w.exposureCount, ms(w.exposure, w.exposureCount),
                                           w.focusCount, ms(w.focus, w.focusCount), w.focusShared))
            // Battery package (2026-12-27): what each power lever is doing, for the measurement protocol (powersaver.sh).
            let window = max(now.timeIntervalSince(last.wall), 1)
            CaptureDiagnostics.mark(String(format: "power: screen %@, location %@, low power mode %@, camera %@, still scene %@, power saver %@, camera pressure %@, live picture asked %@ sent %.1f/s %.0f KB/s%@",
                                           screenText, locationText, lowPower ? "on" : "off",
                                           self.framePowerSaver ? "capped" : "full rate", self.stillReported ? "yes" : "no",
                                           self.framePowerSaver ? "on" : "off", self.framePressure.name,
                                           self.streamRequestedFPS.map { String(format: "%.0f/s", $0) } ?? "nothing",
                                           Double(w.streamFrames) / window, Double(w.streamBytes) / window / 1024,
                                           self.heavyRunActive ? ", paused for a Lucky or Stack run" : ""))
            // Self-check (build 4): the picture check must stay a small part of a core. Once per launch.
            let share = w.pictureCPU / max(now.timeIntervalSince(last.wall), 1) * 100
            if share > PictureSteadiness.cpuBudgetPercent, !self.pictureBudgetLogged {
                self.pictureBudgetLogged = true
                CaptureDiagnostics.mark(String(format: "log self-check: picture steadiness used %.1f%% of a core (budget %.0f%%; %d checks, CPU %.2f ms each)",
                                               share, PictureSteadiness.cpuBudgetPercent, w.pictureCount,
                                               ms(w.pictureCPU, w.pictureCount)), level: .warning)
            }
        }
    }

    // MARK: - Motion (shake meter, steady)

    private func startMotion() {
        motionMonitor.onSample = { [weak self] rotation, acceleration in
            self?.handleMotion(rotation: rotation, acceleration: acceleration)
        }
        motionMonitor.start()
    }

    /// Main queue, ~30 times a second.
    private func handleMotion(rotation: Double, acceleration: Double) {
        let now = Date()
        logLoadIfDue(now)
        logMainThreadIfDue()
        checkExposureAgainstMeter(now)
        recentRotation.append((now, rotation))
        recentRotation.removeAll { now.timeIntervalSince($0.0) > 0.3 }
        ringMotionPeak.withLock { $0 = max($0, rotation) }
        // Level from the largest rotation over the last 0.3 s, so the dot doesn't flicker. No scope: looser rotation
        // limits (ScopeAids.shakeScale; a hand or tripod at 1x is not a 40x scope), also for Steady below.
        let peak = recentRotation.map(\.1).max() ?? rotation
        let k = ScopeAids.of(scopeMode).shakeScale
        sensorLevel = peak < MotionMonitor.stillRotation * k && acceleration < MotionMonitor.stillAcceleration
            ? .still : peak < MotionMonitor.settlingRotation * k ? .settling : .shaking
        // The motion trigger keeps following the sensors only: it already cancels whole-picture
        // shifts itself (SceneMotionDetector), and must not pause for the tremor it was tuned with.
        let sensorsStill = sensorLevel == .still
        if sensorsStill != frameShakeStillMain {
            frameShakeStillMain = sensorsStill
            frameQueue.async { self.frameShakeStill = sensorsStill }
        }
        updateShakeLevel(now)
        updateLevelLine(now)
        refreshHold()
        // Smart suggestions (E29): twice a second from this handler, which already runs (no timer of its own).
        if now.timeIntervalSince(lastSuggestionTick) >= SmartSuggestions.tick - 0.02 {
            lastSuggestionTick = now
            let inputs = suggestionInputs(now)
            tickSuggestions(now, inputs: inputs)
            // The out-of-focus warning at the same twice a second (FocusWarningCamera.swift).
            tickFocusWarning(now, inputs: inputs)
        }
        let level = sensorLevel
        if level != .still {
            // Hold the motion trigger until 1 s after the phone is still again. Checking only at
            // its 5-a-second ticks missed short bumps entirely (operator, 2026-12-10: a bump fired it).
            let until = now.addingTimeInterval(Self.triggerHoldAfterMovement)
            frameQueue.async {
                if until > self.frameMotionHoldUntil { self.frameMotionHoldUntil = until }
            }
        }
        if isArmed, now.timeIntervalSince(lastArmedTick) >= 1 {
            lastArmedTick = now
            CaptureDiagnostics.mark(String(format: "armed tick: shake %@, peak rotation %.4f rad/s (still < %.3f), acceleration %.4f g (still < %.3f)",
                                           level.rawValue, peak, MotionMonitor.stillRotation,
                                           acceleration, MotionMonitor.stillAcceleration))
        }

        if rotation < MotionMonitor.stillRotation * k && acceleration < MotionMonitor.stillAcceleration {
            if calmSince == nil { calmSince = now }
        } else {
            calmSince = nil
        }
        resumeSteadyIfCalm(now)
    }

    /// Steady: the sensors still for steadyHold, and the picture too unless it can't be measured
    /// (no detail, or no frames); logs which signal held it up last (main).
    private func resumeSteadyIfCalm(_ now: Date) {
        guard let waiter = steadyWaiter, let calmSince, now.timeIntervalSince(calmSince) >= Self.steadyHold else { return }
        let pictureMeasured = pictureLevel != nil && now.timeIntervalSince(pictureLevelAt) < 0.5
        if pictureMeasured {
            guard let pictureCalmSince, now.timeIntervalSince(pictureCalmSince) >= Self.steadyHold else { return }
        }
        steadyWaiter = nil
        let speed = recentPictureSpeed.map(\.1).max()
        CaptureDiagnostics.mark(pictureMeasured
            ? String(format: "steady: sensors and picture still for %.1f s (picture %.1f photo px/s, exposure 1/%.0f s)",
                     Self.steadyHold, speed ?? -1, 1 / max(exposureDuration, 1e-6))
            : "steady: sensors still for \(Self.steadyHold) s; picture not measurable (no detail or no frames), sensors decided alone")
        waiter.resume(returning: true)
    }

    /// Shake dot: the less steady of the sensors and the picture (picture ignored when its last
    /// measurement is over 0.5 s old). Logs a change, with the signal that decided it, once the new level has held 1 s
    /// (shakeLog; the dot itself changes at once), and a "shake 10 s" line for every 10 s in which it changed: in wind
    /// every change was logged, 16 % of the field log on 2026-12-29 (main).
    private func updateShakeLevel(_ now: Date) {
        let picture = now.timeIntervalSince(pictureLevelAt) < 0.5 ? pictureLevel : nil
        let level = picture.map { sensorLevel.worse($0) } ?? sensorLevel
        let clock = now.timeIntervalSinceReferenceDate
        if level != shake {
            let decider = picture == nil ? "sensors (picture not measured)"
                : picture == sensorLevel ? "both" : level == sensorLevel ? "sensors" : "picture"
            shakeLog.change(to: level.rawValue, detail: String(format: "decided by %@: sensors %@, picture %@ (%.1f photo px/s at 1/%.0f s)",
                                                               decider, sensorLevel.rawValue, picture?.rawValue ?? "none",
                                                               recentPictureSpeed.map(\.1).max() ?? -1,
                                                               1 / max(exposureDuration, 1e-6)), now: clock)
            shake = level
        }
        let (held, summary) = shakeLog.tick(now: clock)
        if let held {
            CaptureDiagnostics.mark("shake \(held.from) -> \(held.to), \(held.detail)" + LogCoalescer.heldSuffix(held, hold: shakeLog.hold))
        }
        if let summary { CaptureDiagnostics.mark(LogCoalescer.summaryLine("shake", summary)) }
        // Also here (30 a second), so a flip is confirmed even when the picture checks pause.
        tickPictureMeasureLog(clock)
    }

    /// The picture became measurable or not (tiles with detail): logged once held 1 s (pictureMeasureLog; in wind the
    /// flips were 17 % of the field log on 2026-12-29) (main).
    private func notePictureMeasurable(_ measurable: Bool, tiles: Int, now: Date) {
        let clock = now.timeIntervalSinceReferenceDate
        pictureMeasureLog.change(to: measurable ? "measuring" : "not measurable",
                                 detail: "\(tiles) of 16 tiles with detail", now: clock)
        tickPictureMeasureLog(clock)
    }

    /// Writes the picture's measurable / not measurable change that has held, if any (main).
    private func tickPictureMeasureLog(_ clock: Double) {
        guard let held = pictureMeasureLog.tick(now: clock).held else { return }
        CaptureDiagnostics.mark("picture steadiness: \(held.to) (\(held.detail))"
                                + (held.to == "not measurable" ? "; sensors decide alone" : "")
                                + LogCoalescer.heldSuffix(held, hold: pictureMeasureLog.hold))
    }

    /// A picture-steadiness sample from the frame queue (main).
    /// frameQueue, once a second: the drift arrow from the drift reading (DriftArrow.swift). Logged on every change of
    /// state and every 10 s while shown, whether or not a screen shows it; published only when what is shown changes.
    private func updateDriftArrow(_ reading: PictureDrift.Reading?, now: Double) {
        let ring = driftRing.withLock { s in s.ring.map { EyepieceRing.mapToZoom($0, zoom: s.zoom) } }
        let field = DriftArrow.Field(width: Double(framePhotoShortSide), height: Double(framePhotoLongSide),
                                     circle: ring.map { ($0.centreX, $0.centreY, $0.radius) })
        let status = driftTracker.update(reading, now: now, field: field)
        if let line = driftLog.line(status, now: now, drift: reading) {
            CaptureDiagnostics.mark(line + (ring.map { String(format: "; field cut by the eyepiece circle (radius %.2f of the height)", $0.radius) } ?? ""))
        }
        // A fake drift (diagnostics) keeps its start-up arrow while the rules confirm it.
        let shown = status.reading ?? Self.fakeDriftStart
        DispatchQueue.main.async {
            if self.driftArrow != shown { self.driftArrow = shown }
        }
    }

    private func handlePictureSample(_ sample: PictureSteadiness.Sample) {
        let now = Date()
        if sample.jumped {
            // Test-mode log only (CaptureDiagnostics.testOnlyPrefixes): the always-on log counts jumps in "picture 10 s".
            CaptureDiagnostics.mark("picture steadiness: picture jumped (no tile matched, \(sample.tiles) of 16 with detail): shaking")
        }
        notePictureMeasurable(sample.measurable, tiles: sample.tiles, now: now)
        suggestionShimmer = sample.measurable && !sample.jumped ? Double(sample.shimmer) : nil
        guard sample.measurable else {
            pictureLevel = nil
            pictureCalmSince = nil
            updateShakeLevel(now)
            return
        }
        // Two checks in a row: the confirmed speed (see PictureSteadiness.Sample).
        recentPictureSpeed.append((now, sample.confirmedSpeed))
        recentPictureSpeed.removeAll { now.timeIntervalSince($0.0) > PictureSteadiness.window }
        let speed = recentPictureSpeed.map(\.1).max() ?? sample.confirmedSpeed
        let level = PictureSteadiness.level(speed: speed, exposure: exposureDuration)
        pictureLevel = level
        pictureLevelAt = now
        // Calm uses this sample's speed, not the window peak, as the sensors' calmSince does.
        if PictureSteadiness.level(speed: sample.confirmedSpeed, exposure: exposureDuration) == .still {
            if pictureCalmSince == nil { pictureCalmSince = now }
        } else {
            pictureCalmSince = nil
        }
        if (isWaitingForSteady || isArmed), now.timeIntervalSince(lastPictureTick) >= 1 {
            lastPictureTick = now
            CaptureDiagnostics.mark(String(format: "picture tick: %@, speed %.1f photo px/s (peak %.1f), blur at 1/%.0f s %.2f px (still < %.2f), shimmer %.2f px, tiles %d, %.2f ms",
                                           level.rawValue, sample.speed, speed, 1 / max(exposureDuration, 1e-6),
                                           speed * Float(exposureDuration), PictureSteadiness.stillBlur,
                                           sample.shimmer, sample.tiles, sample.cost * 1000))
        }
        updateShakeLevel(now)
        resumeSteadyIfCalm(now)
    }

    /// A remote shows this phone's picture (smart suggestions' log says the chip is on both phones). Main.
    var snapshotHasRemote: Bool { hasRemotePreview }

    /// What smart suggestions judge, from values this phone already keeps (E29; SmartSuggestions.swift). Main.
    func suggestionInputs(_ now: Date) -> SuggestionInputs {
        let mode: SuggestionInputs.Mode
        switch captureMode {
        case .single: mode = .single
        case .burst: mode = .burst
        case .stack: mode = .stack
        case .lucky: mode = .lucky
        case .video: mode = .video
        }
        let light = suggestionLight.withLock { $0 }
        let thermal = CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState
        let speed: Double? = pictureLevel == nil ? nil : recentPictureSpeed.map(\.1).max().map(Double.init)
        let press = lastShutterPress.flatMap { now.timeIntervalSince($0.at) <= 10 ? $0.source : nil }
        let ownPress = press == nil || press == CaptureSource.screenCommandSource || press == CaptureSource.sideButtonCommandSource
        return SuggestionInputs(
            mode: mode, stackFrames: stackFrames, luckyOffered: true,
            autoExposure: !isManualExposure, isoAuto: isoAuto, exposure: exposureDuration,
            deviceMaxExposure: deviceMaxDuration, iso: Double(iso), maxISO: Double(maxISO),
            mean: light?.mean, clipped: light?.clipped, meteringHighlights: metering == .highlights,
            bracketOn: bracket.isOn && captureMode == .single, zoom: Double(zoom), scope: scopeMode == .scope,
            ringFound: eyepieceRing != nil, sensorStill: sensorLevel == .still, veryShaky: shake == .shaking,
            pictureSpeed: speed, shimmer: suggestionShimmer, remotePressRecent: !ownPress,
            batteryUnplugged: unpluggedBatteryLevel, lowPowerMode: lowPowerMode,
            hot: thermal.rawValue >= ProcessInfo.ThermalState.serious.rawValue || cameraPressure >= .serious,
            powerSaverOn: fieldPowerSaver, mounting: mounting.isOn,
            busy: isCapturing || isRepeating || isRecording || isLongStacking || countdown != nil || isWaitingForSteady
                || exposingSeconds != nil,
            unseen: screenDark && !hasRemotePreview)
    }

    private func configureSession() {
        if session.isRunning { return }
        if device != nil {
            session.startRunning()
            // A restart keeps the device's state: Scope focus goes back to infinity (unless the profile chose it).
            DispatchQueue.main.async { self.applyScopeFocus(.restart) }
            return
        }
        // Scope: a physical camera, not a virtual multi-camera device, so iOS can never swap to ultra-wide / macro
        // behind our back. No scope (E23, Design/Scope-Modes.md): the phone's virtual camera, its lenses chosen by zoom.
        let startMode = ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key))
        guard let device = Self.scopeCamera(for: startMode) else {
            fail("No back wide camera found")
            return
        }
        let startLenses = Self.lensInfo(of: device)
        sessionLensInfo = startLenses
        do {
            let input = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            session.sessionPreset = .photo
            guard session.canAddInput(input), session.canAddOutput(photoOutput) else {
                session.commitConfiguration()
                fail("Camera could not be configured")
                return
            }
            session.addInput(input)
            session.addOutput(photoOutput)
            if let largest = device.activeFormat.supportedMaxPhotoDimensions.last {
                photoOutput.maxPhotoDimensions = largest
                let long = Float(max(largest.width, largest.height))
                let short = Float(min(largest.width, largest.height))
                frameQueue.async {
                    self.framePhotoLongSide = long
                    self.framePhotoShortSide = short
                }
            }
            photoOutput.maxPhotoQualityPrioritization = .quality
            // Shooting quickly (operator, 2026-12-11): let the next photo be taken while the
            // previous one is still being processed, and let iOS ease the per-photo processing
            // when presses come fast. Both need zero shutter lag.
            if photoOutput.isZeroShutterLagSupported { photoOutput.isZeroShutterLagEnabled = true }
            if photoOutput.isResponsiveCaptureSupported {
                photoOutput.isResponsiveCaptureEnabled = true
                if photoOutput.isFastCapturePrioritizationSupported {
                    photoOutput.isFastCapturePrioritizationEnabled = true
                }
            }
            // Deferred photo processing (iOS 17) stays off on purpose (Design/Shutter-Delay.md): iOS would hand back a proxy
            // to be finished in Photos later, while every justScope photo is adjusted, cropped and stamped with its setup
            // record before it is saved, and Review and the remote show it at once. Logged so the choice is visible.
            #if targetEnvironment(macCatalyst)
            let deferredSupported = false   // not offered on the Mac
            #else
            let deferredSupported = photoOutput.isAutoDeferredPhotoDeliverySupported
            if photoOutput.isAutoDeferredPhotoDeliveryEnabled { photoOutput.isAutoDeferredPhotoDeliveryEnabled = false }
            #endif
            // Shutter sound (iOS 18 suppression; not allowed in some regions): the switch shows only where it is.
            let soundSupported = photoOutput.isShutterSoundSuppressionSupported
            DispatchQueue.main.async { self.shutterSoundSwitchable = soundSupported }
            CaptureDiagnostics.mark("photo output: zero shutter lag \(photoOutput.isZeroShutterLagEnabled), responsive \(photoOutput.isResponsiveCaptureEnabled), fast prioritization \(photoOutput.isFastCapturePrioritizationEnabled), deferred processing off (supported \(deferredSupported)), shutter sound off allowed \(soundSupported)")
            CaptureDiagnostics.mark(photoOutputLine(when: "at start (\(startMode.rawValue))", device: device))
            log.info("Photo output: zero shutter lag \(self.photoOutput.isZeroShutterLagEnabled, privacy: .public), responsive \(self.photoOutput.isResponsiveCaptureEnabled, privacy: .public), fast prioritization \(self.photoOutput.isFastCapturePrioritizationEnabled, privacy: .public)")
            if session.canAddOutput(videoOutput) {
                session.addOutput(videoOutput)
                videoOutput.alwaysDiscardsLateVideoFrames = true
                videoOutput.setSampleBufferDelegate(self, queue: frameQueue)
            } else {
                log.error("Video data output unavailable; remote live picture disabled")
            }
            // In user zoom (E23: 1x = the main lens also on No scope's virtual camera).
            cameraControls.install(on: session, device: device, model: self, wideFactor: startLenses.wideFactor)
            enableProRAWWhereSupported()
            session.commitConfiguration()

            // Bayer RAW (DNG) and, on Pro iPhones, Apple ProRAW (J15); the photo sizes for Standard / Full.
            readRawAndSizes(device, when: "at start (\(startMode.rawValue))")

            self.device = device
            rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
            observe(device)
            // UI-test launches only: "wbcheck" typed into the test strip runs the white-balance self-check on this camera.
            if UITestSupport.enabled {
                DispatchQueue.main.async { [weak self] in
                    UITestBridgeModel.shared.registerCommand("wbcheck") { self?.whiteBalanceSelfCheck() }
                }
            }
            // Start-up configuration, recorded before the steps that have crashed before (a crash
            // in prepareCapture on 2026-12-10 left no trace of what it was configuring).
            let dims = photoOutput.maxPhotoDimensions
            // Low-light investigation (worker-steady 077b5e0): what the format really allows, at every start.
            for line in Self.formatReport(device) { CaptureDiagnostics.mark(line) }
            CaptureDiagnostics.mark("configuring: \(device.localizedName), format \(device.activeFormat.formatDescription.dimensions.width)x\(device.activeFormat.formatDescription.dimensions.height), max photo \(dims.width)x\(dims.height), RAW \(rawFormat.map { String($0) } ?? "none"), codecs \(photoOutput.availablePhotoCodecTypes.map(\.rawValue))")
            session.startRunning()
            CaptureDiagnostics.mark("session running: \(session.isRunning)")
            prepareCapture()
            warmUpProcessing()
            applyVideoStabilization()
            // Video settings: the camera's choices for the panel and remotes, and the video format if it starts in Video mode.
            DispatchQueue.main.async {
                self.startAudioLevels()
                self.applyVideoFormat(reason: "camera started")
            }
            applyFlip(FlipMode.current, reason: "camera started")
            // Losing the camera (call, another app, background) ends and saves a recording.
            interruptionObserver = NotificationCenter.default.addObserver(
                forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main
            ) { [weak self] note in
                let reason = (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int)
                    .flatMap(AVCaptureSession.InterruptionReason.init(rawValue:))
                self?.log.error("Camera interrupted: \(String(describing: reason), privacy: .public)")
                CaptureDiagnostics.mark("camera interrupted: \(reason.map { String(describing: $0) } ?? "unknown")")
                MainActor.assumeIsolated { self?.rememberLockedLensForPause() }
                MainActor.assumeIsolated {
                    self?.warningMonitor.cameraPaused(reason ?? .videoDeviceNotAvailableInBackground)
                    self?.cameraPausedReason = reason.map { String(describing: $0) } ?? "unknown"
                    // A shot in progress cannot finish until the camera is back: say so, instead of a silent wait.
                    if self?.isCapturing == true {
                        CaptureDiagnostics.mark("capture waiting: camera paused during the shot (\(self?.cameraPausedReason ?? "unknown")); it finishes only when the camera is back", level: .error)
                    }
                }
                self?.stopRecording()
                self?.stopRepeat(reason: "camera interrupted")
            }
            lifecycleObservers = [
                NotificationCenter.default.addObserver(
                    forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main
                ) { [weak self] _ in
                    CaptureDiagnostics.mark("camera interruption ended")
                    MainActor.assumeIsolated {
                        self?.warningMonitor.cameraPaused(nil)
                        self?.cameraPausedReason = nil
                        self?.restoreLockedLensAfterPause()
                    }
                },
                NotificationCenter.default.addObserver(
                    forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main
                ) { [weak self] note in
                    let error = note.userInfo?[AVCaptureSessionErrorKey] as? Error
                    self?.log.error("Camera runtime error: \(error?.localizedDescription ?? "unknown", privacy: .public)")
                    CaptureDiagnostics.mark("camera runtime error: \(error?.localizedDescription ?? "unknown")")
                },
                NotificationCenter.default.addObserver(
                    forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
                ) { [weak self] _ in
                    CaptureDiagnostics.mark("thermal state: \(Self.thermalName(ProcessInfo.processInfo.thermalState))")
                    MainActor.assumeIsolated { self?.checkVideoHeat(reason: "thermal state changed") }
                },
            ]
            CaptureDiagnostics.mark("thermal state: \(Self.thermalName(ProcessInfo.processInfo.thermalState))")

            let format = device.activeFormat
            // The app's zoom limit (15×), shared with the Camera Control slider so both stop at the same place.
            // In user zoom (1x = the main lens), also in No scope on a virtual camera that starts at the ultra wide.
            let maxZ = CGFloat(CameraControlMapping.appMaxZoom(deviceMax: Double(device.maxAvailableVideoZoomFactor) / startLenses.wideFactor))
            let startActive: ScopeLens.Kind = device.isVirtualDevice
                ? device.activePrimaryConstituent.map { Self.lensKind($0.deviceType) } ?? .wide : .wide
            let lens = device.lensPosition
            let minD = format.minExposureDuration.seconds
            let maxD = format.maxExposureDuration.seconds
            let minI = format.minISO
            let maxI = format.maxISO
            let custom = device.isExposureModeSupported(.custom)
            CaptureDiagnostics.mark("camera: custom exposure \(custom ? "supported" : "not supported (the full-screen shutter drag sets the shutter limit)") (\(device.localizedName))")
            CaptureDiagnostics.mark(String(format: "[SLOW_SHUTTER] camera's longest shutter %.3f s, manual shutters offered to %.0f s (Long exposure beyond), bracketed stills up to %d",
                                           maxD, Self.longestOffered(deviceMax: maxD, custom: custom), self.photoOutput.maxBracketedCapturePhotoCount))
            let raw = rawFormat != nil || proRAWFormat != nil
            let rawFacts = (bayer: rawFormat != nil, pro: proRAWFormat != nil, sizes: photoSizesQ, lenses: device.isVirtualDevice)
            DispatchQueue.main.async {
                self.customExposureSupported = custom
                self.maxZoom = maxZ
                self.lensInfo = startLenses
                self.minZoom = CGFloat(startMode == .noScope ? startLenses.minUserZoom : 1)
                self.activeLens = startActive
                self.lensPosition = lens
                self.minDuration = minD
                self.maxDuration = Self.longestOffered(deviceMax: maxD, custom: custom)
                self.deviceMaxDuration = maxD
                self.minISO = minI
                self.maxISO = maxI
                self.rawSupported = raw
                self.publishRawAndSizes(bayer: rawFacts.bayer, proRAW: rawFacts.pro, sizes: rawFacts.sizes, lensSwitching: rawFacts.lenses)
                self.status = .running
                MainActor.assumeIsolated { self.warningMonitor.start() }
                // Saved settings are put back once capture is prepared (prepareCapture); a
                // fallback after 3 s covers a preparation that never reports back.
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if self.settingsSaver == nil {
                        CaptureDiagnostics.mark("settings: capture preparation did not report back in 3 s, restoring anyway")
                        self.restoreSettings()
                    }
                }
                // Diagnostics mode/RAW switches are applied after the saved settings are put back
                // (restoreSettings); applied here, the restore overrode them (2026-12-10).
                CaptureDiagnostics.mark("camera running")
                // A (re)started camera is back at its full rate: put the power saver's cap back if it is on.
                self.startFrameCapWatch()
                self.startLowPowerWatch()
                if self.fieldPowerSaver { self.applyCameraFrameCap(reason: "camera started", force: true) }
                self.motionMonitor.setRate(PowerSaverPolicy.motionRate(saver: self.fieldPowerSaver))
                self.scheduleLensNudgeTestIfRequested()
                self.schedulePictureCheckTestIfRequested()
                self.scopeModeCameraStarted()
            }
        } catch {
            fail("Camera input failed: \(error.localizedDescription)")
        }
    }

    private func observe(_ device: AVCaptureDevice) {
        func onMain(_ body: @escaping (CameraModel) -> Void) {
            DispatchQueue.main.async { [weak self] in if let self { body(self) } }
        }
        observations = [
            // Lens, ISO, shutter and white balance change up to every frame in auto: each goes through the readout
            // pacer (at most 5 main-thread updates a second, latest value kept), not one main hop and one camera
            // screen rebuild per change (build 13 CPU report, MainThreadLoad.swift).
            device.observe(\.lensPosition, options: [.new]) { [weak self] dev, _ in
                let v = dev.lensPosition
                self?.lensMoved(dev)
                self?.offerReadout { $0.lens = v }
            },
            device.observe(\.focusMode, options: [.new]) { [weak self] dev, _ in
                self?.focusModeChanged(dev)
                let locked = dev.focusMode == .locked
                let mode = dev.focusMode
                onMain {
                    $0.isFocusLocked = locked
                    CaptureDiagnostics.mark("focus mode now \(Self.focusModeName(mode)) (lens \(String(format: "%.3f", dev.lensPosition)))")
                }
            },
            // Single-shot autofocus (tap, AF centre) ends in mode .autoFocus, not .locked: the lens
            // stays put but the app then counted focus as not held, saved no position, and the next
            // launch restored continuous autofocus, which hunts in low light (operator 2026-12-11,
            // at night: "it keeps trying to auto focus"). Lock it at the settled position.
            // Lock only after the scan has actually run: the camera reports "not adjusting" for a
            // moment before a single-shot scan starts, and locking then stopped the scan at the old
            // lens position (device test 2026-12-11 18:20: locked at 0.000 and 1.000 instantly).
            device.observe(\.isAdjustingFocus, options: [.new]) { [weak self] dev, _ in
                guard let self else { return }
                // Logged both ways: an AF centre that never locked (settings test 2026-12-11 21:23,
                // set B) left no trace of whether a scan started at all.
                if dev.isAdjustingFocus {
                    if dev.focusMode == .autoFocus {
                        self.autofocusScanRunning.withLock { $0 = true }
                        CaptureDiagnostics.mark(String(format: "focus adjusting started (single-shot, lens %.3f)", dev.lensPosition))
                    }
                    return
                }
                let ran = self.autofocusScanRunning.withLock { running -> Bool in
                    defer { running = false }
                    return running
                }
                if ran || dev.focusMode == .autoFocus {
                    CaptureDiagnostics.mark(String(format: "focus adjusting stopped (mode %@, lens %.3f, single-shot scan seen: %@)",
                                                   Self.focusModeName(dev.focusMode), dev.lensPosition, ran ? "yes" : "no"))
                }
                guard ran, dev.focusMode == .autoFocus else { return }
                self.lockFocusAfterAutofocus()
            },
            device.observe(\.exposureMode, options: [.new]) { dev, _ in
                let mode = dev.exposureMode
                onMain {
                    $0.isExposureLocked = mode == .locked
                    $0.isManualExposure = mode == .custom
                }
            },
            device.observe(\.exposureDuration, options: [.new]) { [weak self] dev, _ in
                let v = dev.exposureDuration.seconds
                self?.deviceExposureChanged(v)
                self?.offerReadout { $0.duration = v }
            },
            device.observe(\.iso, options: [.new]) { [weak self] dev, _ in
                let v = dev.iso
                self?.offerReadout { $0.iso = v }
            },
            device.observe(\.deviceWhiteBalanceGains, options: [.new]) { [weak self] dev, _ in
                let g = dev.deviceWhiteBalanceGains
                let tt = CameraModel.safeTemperatureAndTint(dev, g, at: "live colour")
                self?.offerReadout {
                    $0.gains = [g.redGain, g.greenGain, g.blueGain]
                    $0.temperature = tt.temperature
                    $0.tint = tt.tint
                }
            },
            // The camera's own pressure (heat, power, sensor): Apple's camera-specific signal (battery research
            // 2026-12-27, recommendation 6). Caps the stream and, when serious, spaces Lucky and Stack runs.
            device.observe(\.systemPressureState, options: [.initial, .new]) { [weak self] dev, _ in
                let level = CameraPressure.from(name: dev.systemPressureState.level.rawValue)
                let factors = dev.systemPressureState.factors
                self?.frameQueue.async { self?.framePressure = level }
                onMain {
                    guard $0.cameraPressure != level else { return }
                    let before = $0.cameraPressure
                    $0.cameraPressure = level
                    var why: [String] = []
                    if factors.contains(.systemTemperature) { why.append("temperature") }
                    if factors.contains(.peakPower) { why.append("peak power") }
                    if factors.contains(.depthModuleTemperature) { why.append("depth module") }
                    if factors.contains(.cameraTemperature) { why.append("camera temperature") }
                    CaptureDiagnostics.mark("camera pressure: \(before.name) -> \(level.name)\(why.isEmpty ? "" : " (\(why.joined(separator: ", ")))")",
                                            level: level >= .serious ? .warning : .info)
                }
            },
        ]
    }

    // MARK: Still scene (power saver at 10 fps, battery package 2026-12-27)

    /// frameQueue: one still-scene reading from the shared grey copy (48 × 64 grid against the last one, no shift) and
    /// the phone's own steadiness. When the verdict changes the camera's cap is re-applied on main and logged.
    private func updateStillScene(_ luma: LumaImage, now: Date) {
        let grid = SceneMotionDetector.grid(from: luma)
        let changed = stillGrid.map { SceneMotionDetector.changedFraction(grid, against: $0, shift: (0, 0)) } ?? 1
        stillGrid = grid
        stillTracker.feed(changed: changed, phoneStill: frameShakeStill, at: now)
        let still = stillTracker.isStatic(at: now)
        guard still != stillReported else { return }
        stillReported = still
        DispatchQueue.main.async {
            self.sceneStill = still
            self.applyCameraFrameCap(reason: still ? "scene still for 10 s" : "scene changed or touched")
        }
    }

    /// Main: someone used the phone or the remote: the still-scene count starts again.
    private func noteStillSceneTouch() {
        frameQueue.async {
            self.stillTracker.touched(at: Date())
            if self.stillReported {
                self.stillReported = false
                DispatchQueue.main.async {
                    self.sceneStill = false
                    self.applyCameraFrameCap(reason: "touched")
                }
            }
        }
    }

    // MARK: Lucky and Stack runs on a hot phone (battery package 2026-12-27)

    /// Runs a Lucky or Stack capture with the stream to the remote paused (the frames go to the run), after a cool-down
    /// pause when the phone is hot and the last such run ended less than HeavyRunCooldown.pause ago. Main.
    /// The cool-down wait was cancelled (the shutter pressed again, or Repeat stopped): the run is not started.
    struct HeavyRunCancelled: Error {}

    /// A Lucky or Stack run is waiting out its cool-down (main), and a press or Repeat stop asked to cancel it.
    private(set) var heavyRunCoolingDown = false
    private var heavyRunCancelRequested = false

    /// Cancels a cool-down wait (main): the run waiting for it is not started. Returns false when nothing waits.
    @discardableResult
    func cancelHeavyRunCooldown(_ why: String) -> Bool {
        guard heavyRunCoolingDown else { return false }
        heavyRunCancelRequested = true
        CaptureDiagnostics.mark("cool-down wait cancelled (\(why)): the run will not start")
        return true
    }

    /// On the main actor (2026-12-31): without it this async function ran on a Swift concurrency thread, and its "Phone
    /// hot" message there crashed build 12 on the iPhone 13 (OffMainUI.swift); its cool-down flags are read by the
    /// shutter on the main thread too. The waits are awaits, so the main thread is never held.
    @MainActor
    func heavyRun<T>(_ name: String, _ body: () async throws -> T) async throws -> T {
        let thermal = CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState
        let hot = thermal == .serious || thermal == .critical || cameraPressure >= .serious
        let wait = HeavyRunCooldown.wait(hot: hot, lastEnded: lastHeavyRunEnded, now: Date())
        if wait > 0 {
            CaptureDiagnostics.mark(String(format: "%@ waits %.0f s to cool down first (heat %@, camera pressure %@)", name, wait,
                                           Self.thermalName(thermal), cameraPressure.name), level: .warning)
            show("Phone hot – waiting a moment before the next run to let it cool")
            // In quarter-second steps, so the shutter or a Repeat stop can cancel it (review 2026-12-27: a 60 s sleep
            // that nothing could interrupt, after which a stopped Repeat still started another run).
            heavyRunCoolingDown = true
            heavyRunCancelRequested = false
            defer { heavyRunCoolingDown = false }
            let end = Date().addingTimeInterval(wait)
            while Date() < end {
                if heavyRunCancelRequested || Task.isCancelled || (isRepeating && repeatStopReason != nil) {
                    heavyRunCancelRequested = false
                    CaptureDiagnostics.mark("\(name) not started: its cool-down wait was cancelled")
                    throw HeavyRunCancelled()
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        frameQueue.async { self.heavyRunActive = true }
        defer {
            frameQueue.async { self.heavyRunActive = false }
            lastHeavyRunEnded = Date()
        }
        return try await body()
    }

    /// Temperature and tint for the camera's gains, never crashing: AVFoundation raises an uncatchable exception for any
    /// gain outside 1 ... maxWhiteBalanceGain, and the camera's own live gains can be outside it (build 1.1.0 (8)
    /// aborted ~4 s after every launch on an iPhone 13, iOS 27.2.1, 2026-12-25). The gains are limited first
    /// (WhiteBalanceGainLimits); each limiting is logged as a warning with the values the camera gave, the first time
    /// and then every 200th time, so a phone that does it on every frame does not flood the log.
    nonisolated static func safeTemperatureAndTint(_ d: AVCaptureDevice, _ g: AVCaptureDevice.WhiteBalanceGains,
                                                   at site: String) -> AVCaptureDevice.WhiteBalanceTemperatureAndTintValues {
        let m = d.maxWhiteBalanceGain
        let c = WhiteBalanceGainLimits.clamp(red: g.redGain, green: g.greenGain, blue: g.blueGain, maxGain: m)
        // Always-on: the first live gains of each launch, as the camera gave them (before any limiting or conversion), so
        // a phone whose gains sit near or outside the range shows it in a sent log even when nothing went wrong yet.
        if site == "live colour" {
            gainLimitLock.lock()
            let first = !firstLiveGainsLogged
            firstLiveGainsLogged = true
            gainLimitLock.unlock()
            if first {
                CaptureDiagnostics.mark(String(format: "white balance: first live gains red %.4f green %.4f blue %.4f, camera's max %.3f (%@)",
                                               g.redGain, g.greenGain, g.blueGain, m, c.adjusted ? "outside 1...max, limited" : "inside 1...max"),
                                        level: c.adjusted ? .warning : .info)
            }
        }
        if c.adjusted {
            gainLimitLock.lock()
            gainLimitCount += 1
            let n = gainLimitCount
            gainLimitLock.unlock()
            if n == 1 || n % 200 == 0 {
                CaptureDiagnostics.mark(String(format: "white balance: camera gave gains outside 1...%.3f (red %.4f green %.4f blue %.4f), limited before converting (%@, time %d)",
                                               m, g.redGain, g.greenGain, g.blueGain, site, n), level: .warning)
            }
        }
        return d.temperatureAndTintValues(for: .init(redGain: c.red, greenGain: c.green, blueGain: c.blue))
    }
    private nonisolated(unsafe) static var gainLimitCount = 0
    private nonisolated(unsafe) static var firstLiveGainsLogged = false
    private static let gainLimitLock = NSLock()

    /// UI-test launches only (test strip command "wbcheck", UITestSupport.swift): hands the real camera the kinds of gains
    /// that crashed build 8 on the iPhone 13 (green below 1, red above the camera's max, blue not a number) through
    /// safeTemperatureAndTint, then an in-range set. Without the limiting, AVFoundation raises and the app aborts here;
    /// with it, the result is a finite temperature and tint and a PASS line. Logged as
    /// "white balance self-check: PASS|FAIL – …" (WhiteBalanceSelfCheckTests asserts it on the device).
    func whiteBalanceSelfCheck() {
        sessionQueue.async {
            guard let d = self.device else {
                CaptureDiagnostics.mark("white balance self-check: FAIL – no camera", level: .error)
                return
            }
            let m = d.maxWhiteBalanceGain
            let bad = AVCaptureDevice.WhiteBalanceGains(redGain: m + 0.2, greenGain: 0.99, blueGain: .nan)
            let live = d.deviceWhiteBalanceGains
            CaptureDiagnostics.mark(String(format: "white balance self-check: start, camera's max %.3f, live gains red %.4f green %.4f blue %.4f; converting red %.4f green %.4f blue nan",
                                           m, live.redGain, live.greenGain, live.blueGain, bad.redGain, bad.greenGain))
            let out = CameraModel.safeTemperatureAndTint(d, bad, at: "white balance self-check")
            let good = AVCaptureDevice.WhiteBalanceGains(redGain: min(2, m), greenGain: 1, blueGain: min(1.5, m))
            let ref = CameraModel.safeTemperatureAndTint(d, good, at: "white balance self-check, in range")
            let finite = out.temperature.isFinite && out.tint.isFinite && ref.temperature.isFinite && ref.tint.isFinite
            CaptureDiagnostics.mark(String(format: "white balance self-check: %@ – out-of-range gains converted to %.0f K tint %.0f without a crash; in-range red %.2f blue %.2f gave %.0f K tint %.0f",
                                           finite ? "PASS" : "FAIL", out.temperature, out.tint, good.redGain, good.blueGain,
                                           ref.temperature, ref.tint),
                                    level: finite ? .info : .error)
            if UITestSupport.enabled {
                DispatchQueue.main.async { UITestBridgeModel.shared.testResults["wbcheck"] = finite ? "PASS" : "FAIL" }
            }
        }
    }

    // MARK: - Focus

    /// Focus was set by hand (slider, −/+, ∞, or restored from a saved locked position): a tap on
    /// the picture then leaves focus alone (operator, 2026-12-10: "clicking on the screen should
    /// not turn off manual focus"). Auto and AF centre clear it (main).
    private(set) var isManualFocus = false

    /// A single-shot autofocus scan has started and not yet finished (KVO thread).
    private let autofocusScanRunning = OSAllocatedUnfairLock(initialState: false)
    /// Counts autofocus requests, so a later request cancels an earlier one's recovery.
    private let autofocusGeneration = OSAllocatedUnfairLock(initialState: 0)
    /// Lens position when the last single-shot autofocus was asked for, to log how far it moved.
    private let autofocusStartLens = OSAllocatedUnfairLock<Float>(initialState: 0)

    /// 0 = closest, 1 = furthest the lens can go.
    func setLensPosition(_ position: Float) {
        guard scopeFocusTicket == nil else { return }
        let clamped = max(0, min(1, position))
        lensPosition = clamped
        cameraControls.showLens(clamped)
        isManualFocus = true
        endAEAFLock("manual focus")
        let source = commandSource
        withDevice { d in
            guard d.isLockingFocusWithCustomLensPositionSupported else {
                CaptureDiagnostics.mark("focus set to lens \(clamped) refused: this camera can't lock a lens position")
                return
            }
            // The lens stops at positions 1/255 apart and goes to the next one at or above what is
            // asked, and an exact position (a saved or restored focus, ∞) can round up one more
            // because of float error: restored focus crept +1/255 on every launch (device suite
            // 2026-12-11 23:34–23:35: 0.749, 0.753, 0.757, 0.761). An asked value on a position is
            // therefore sent a quarter-position below it, so it lands exactly there.
            let positions: Float = 255
            let k = (clamped * positions).rounded()
            let onPosition = abs(clamped * positions - k) < 0.05 && k > 0
            let sent = onPosition ? (k - 0.25) / positions : clamped
            // Log what the lens actually reached (not only what was asked), with the source, so
            // the remote's "link sent" and the camera's result can be matched by time.
            self.noteLensRequest()
            d.setFocusModeLocked(lensPosition: sent) { _ in
                let reached = d.lensPosition
                self.lensWatch.withLock { $0.locked(at: reached) }
                CaptureDiagnostics.mark(String(format: "focus set: asked %.4f, lens now %.4f, mode %@ (asked by %@)",
                                               clamped, reached, Self.focusModeName(d.focusMode), source))
                // Self-check: an exact position must be reached exactly (logged at error level).
                if onPosition, abs(reached * positions - k) > 0.5 {
                    CaptureDiagnostics.mark(String(format: "focus ERROR: asked lens position %.0f of 255 (%.4f), lens went to %.4f (asked by %@)",
                                                   k, clamped, reached, source))
                }
                // The lens stops only at positions 1/255 apart, so it may not move at all. The lens
                // observer fires only on a move; show where the lens really is, so both screens and
                // the next ± start from the truth (unless a newer position was asked meanwhile).
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.lensPosition == clamped, reached != clamped else { return }
                    self.lensPosition = reached
                }
            }
        }
    }

    func focusAtInfinity() {
        setLensPosition(1.0)
    }

    func setTapAction(_ action: TapAction) {
        guard action != tapAction else { return }
        tapAction = action
        CaptureDiagnostics.mark("tap action: \(action.rawValue) (asked by \(commandSource))")
    }

    // MARK: Focus lock across a camera pause

    /// The locked lens position when the camera was paused (main); nil: focus was not locked.
    private var lensLockedBeforePause: Float?

    /// Camera paused (background, call, another app): remember a locked lens and save nothing until it is put back.
    /// iOS moves the lens while the camera is paused and reports it still locked: on the iPhone 13 outdoors
    /// (2026-12-26 16:03–16:32) each return from the background moved a locked lens (1.000 → 0.592, 0.722 → 0.796,
    /// 0.694 → 0.404) and the app saved the moved position as the lock.
    func rememberLockedLensForPause() {
        guard lensLockedBeforePause == nil else { return }
        lensLockedBeforePause = isFocusLocked && scopeFocusTicket == nil ? lensPosition : nil
        settingsSettleUntil = .distantFuture
        if let lens = lensLockedBeforePause {
            CaptureDiagnostics.mark(String(format: "focus lock kept over the camera pause: lens %.3f", lens))
        }
    }

    /// Camera back: lock the lens where it was before the pause (logged with where iOS left it), then saving resumes.
    func restoreLockedLensAfterPause() {
        let wanted = lensLockedBeforePause
        // Saving resumes after the settle time, so the restore (or the camera's own settling) is what gets saved.
        holdSettingsSave()
        // Scope: back to infinity (or the profile's chosen focus), not to a temporary manual lens (2026-12-30).
        if scopeMode == .scope, !mounting.isOn, scopeFocus == nil {
            applyScopeFocus(.resume)
            return
        }
        guard let wanted else { return }
        let positions: Float = 255
        let k = (wanted * positions).rounded()
        let onPosition = abs(wanted * positions - k) < 0.05 && k > 0
        let sent = onPosition ? (k - 0.25) / positions : wanted
        lensPosition = wanted
        isFocusLocked = true
        withDevice { d in
            let found = d.lensPosition
            guard d.isLockingFocusWithCustomLensPositionSupported else {
                CaptureDiagnostics.mark(String(format: "focus lock after the camera pause not put back: this camera can't lock a lens position (lens %.3f, wanted %.3f)", found, wanted), level: .warning)
                return
            }
            self.noteLensRequest()
            d.setFocusModeLocked(lensPosition: sent) { _ in
                let reached = d.lensPosition
                self.lensWatch.withLock { $0.locked(at: reached) }
                let ok = abs(reached - wanted) <= 1.5 / positions
                CaptureDiagnostics.mark(String(format: "focus lock put back after the camera pause: wanted %.3f, iOS had left the lens at %.3f, now %.3f%@",
                                               wanted, found, reached, ok ? "" : " – ERROR: not reached"),
                                        level: ok ? .info : .error)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.lensPosition == wanted, reached != wanted else { return }
                    self.lensPosition = reached
                }
            }
        }
    }

    /// A tap starts a one-off auto-exposure or autofocus that ends locked about a second later. The settings are saved
    /// once it has settled, never the unlocked moment in between: device suite 2026-12-16 (Build 6, set B), an
    /// exposure-only tap saved "exposure auto" and then "exposure auto, locked" a second later, the app was closed
    /// (update) in between, and it came back with the exposure lock lost. Main only; never shortens a longer wait.
    private func holdSavesWhileSettling(_ what: String) {
        let until = Date().addingTimeInterval(Self.settingsSettleTime)
        guard settingsSettleUntil < until else { return }
        settingsSettleUntil = until
        CaptureDiagnostics.mark(String(format: "settings save waits %.1f s: %@ settling", Self.settingsSettleTime, what))
        // One check when the wait ends, as holdSettingsSave does: saves otherwise ran only on the next published change,
        // and with focus, exposure and white balance all locked there may be none before the app is closed (build 13
        // gate rerun 2027-01-01 13:01, iPhone 12: set B applied at 13:01:17, no "settings saved" in the 15 s before the
        // relaunch, set A came back; 15 settings checks FAILed).
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settingsSettleTime + 0.1) { [weak self] in
            guard let self, Date() >= self.settingsSettleUntil else { return }
            CaptureDiagnostics.mark("settings save check after settling (\(what)) [SETTINGS_SETTLED_CHECK]")
            self.saveSettingsIfChanged()
        }
    }

    /// Sets the exposure at a point and lets it lock once settled (unless exposure is manual).
    private func exposeAt(_ point: CGPoint) {
        holdSavesWhileSettling("exposure")
        noteSpot(point)
        withDevice { d in
            if d.isExposurePointOfInterestSupported, d.isExposureModeSupported(.autoExpose) {
                d.exposurePointOfInterest = point
                d.exposureMode = .autoExpose
            }
        }
    }

    /// A tap on the live picture (either phone), as the Tap setting says. With manual focus a
    /// tap never moves the focus: it only sets the exposure there (if the setting includes
    /// exposure and exposure isn't manual) and says focus was kept.
    func tapToFocus(atDevicePoint point: CGPoint) {
        // A tap ends a hold's AE/AF lock, then does what a tap does today (Design/Press-And-Hold.md).
        endAEAFLock("tap")
        if scopeFocusTicket != nil {
            let meterExposure = tapAction != .focusOnly && !isManualExposure
            CaptureDiagnostics.mark("focus helper: tap kept lens locked; exposure \(meterExposure ? "metered" : "unchanged") (asked by \(commandSource))")
            if meterExposure { exposeAt(point) }
            return
        }
        // Scope at infinity: a tap sets the exposure only, never the focus (ScopeFocusRule.tapSetsFocus, 2026-12-30).
        // Said on screen as the manual-focus tap below is: build 13's overlay sweep tapped in Scope at infinity and nothing
        // told the user what the tap did (overlays-remote: "overlay 'message' never reported").
        if scopeTapSetsExposureOnly() {
            // What the tap did, worded as every other tap branch ("exposure set there"): Tools/DeviceTests/settings.sh
            // counts exposure taps by it, and found 0 in regression 2 (2026-12-31) because this branch only showed its
            // message (settings-tap-settled FAIL "0 exposure taps").
            CaptureDiagnostics.mark(String(format: "tap at %.2f,%.2f (Scope at infinity): %@, focus stays at infinity (asked by %@)",
                                           point.x, point.y, isManualExposure ? "exposure is manual, nothing set" : "exposure set there",
                                           commandSource))
            if !isManualExposure {
                exposeAt(point)
                show("Exposure set here – focus stays at infinity")
            } else {
                show("Focus stays at infinity – exposure is manual")
            }
            return
        }
        if tapAction == .exposureOnly {
            if isManualExposure {
                CaptureDiagnostics.mark(String(format: "tap at %.2f,%.2f (exposure only): exposure is manual, nothing set", point.x, point.y))
                show("Exposure is manual – set it in Expo, or tap Auto there")
            } else {
                CaptureDiagnostics.mark(String(format: "tap at %.2f,%.2f (exposure only): exposure set there, focus untouched (asked by %@)",
                                               point.x, point.y, commandSource))
                exposeAt(point)
            }
            return
        }
        guard isManualFocus, isFocusLocked else {
            focusAndLock(atDevicePoint: point, exposure: tapAction == .focusAndExposure)
            return
        }
        if tapAction == .focusOnly {
            CaptureDiagnostics.mark(String(format: "tap at %.2f,%.2f (focus only): manual focus kept (lens %.3f), nothing set", point.x, point.y, lensPosition))
            show("Manual focus kept – tap Auto to focus by tapping")
            return
        }
        CaptureDiagnostics.mark(String(format: "tap at %.2f,%.2f: manual focus kept (lens %.3f)%@",
                                       point.x, point.y, lensPosition, isManualExposure ? "" : ", exposure set there"))
        if !isManualExposure { exposeAt(point) }
        show("Manual focus kept – tap Auto to focus by tapping")
    }

    /// Press and hold on the live picture (either phone): AE/AF lock at that point, whatever the Tap setting says. In
    /// manual focus (or while the focus helper holds the lens) only the exposure is locked, in manual exposure only the
    /// focus, and the message says so (HoldAEAF in PressAndHold.swift). The lock holds until a tap, Auto, Unlock or a
    /// manual change; the yellow label shows meanwhile.
    func lockAEAF(atDevicePoint point: CGPoint) {
        let plan = HoldAEAF.plan(manualFocus: isManualFocus, manualExposure: isManualExposure, focusHelper: scopeFocusTicket != nil)
        CaptureDiagnostics.mark(String(format: "%@: %@ at %.2f,%.2f (manual focus %@, manual exposure %@, focus helper %@; asked by %@)",
                                       HoldAction.livePicture.logName, plan.rawValue, point.x, point.y,
                                       isManualFocus ? "yes" : "no", isManualExposure ? "yes" : "no",
                                       scopeFocusTicket != nil ? "on" : "off", commandSource))
        switch plan {
        case .both:
            focusAndLock(atDevicePoint: point, exposure: true)
            show("AE/AF lock: focus and exposure locked here")
        case .focusOnly:
            focusAndLock(atDevicePoint: point, exposure: false)
            show("AF lock: focus locked here – exposure is manual")
        case .exposureOnly:
            exposeAt(point)
            show(scopeFocusTicket != nil ? "AE lock: exposure locked here – the focus helper holds the focus"
                                         : "AE lock: exposure locked here – focus is manual")
        case .none:
            show("Focus and exposure are both manual – nothing to lock")
        }
        aeafLock = plan == .none ? nil : plan
    }

    /// Ends a hold's AE/AF lock label (the lock itself is replaced by what ended it).
    func endAEAFLock(_ why: String) {
        guard let lock = aeafLock else { return }
        aeafLock = nil
        CaptureDiagnostics.mark("\(HoldAction.livePicture.logName): \(lock.rawValue) lock ended by \(why)")
    }

    /// Single-shot autofocus (and, with `exposure`, auto-exposure unless manual) at a point; both
    /// lock once settled.
    func focusAndLock(atDevicePoint point: CGPoint, exposure: Bool = true) {
        guard scopeFocusTicket == nil else { return }
        isManualFocus = false
        let manual = isManualExposure || !exposure
        CaptureDiagnostics.mark(String(format: "autofocus asked at %.2f,%.2f%@ (asked by %@)", point.x, point.y,
                                       exposure ? "" : ", exposure untouched", commandSource))
        let generation = autofocusGeneration.withLock { g -> Int in g += 1; return g }
        holdSavesWhileSettling(manual ? "autofocus" : "autofocus and exposure")
        if !manual { noteSpot(point) }
        withDevice { d in
            if d.isFocusPointOfInterestSupported, d.isFocusModeSupported(.autoFocus) {
                self.autofocusStartLens.withLock { $0 = d.lensPosition }
                self.autofocusScanRunning.withLock { $0 = false }
                d.focusPointOfInterest = point
                d.focusMode = .autoFocus
            }
            if !manual, d.isExposurePointOfInterestSupported, d.isExposureModeSupported(.autoExpose) {
                d.exposurePointOfInterest = point
                d.exposureMode = .autoExpose
            }
        }
        watchAutofocus(generation: generation, point: point)
    }

    /// Recovery for a single-shot autofocus that never finishes. Device suite 2026-12-11 (settings
    /// test set B, both passes): asked in the same instant as a zoom and exposure-mode change, the
    /// scan started and was still "adjusting" 10 s later with the lens unmoved, so focus was never
    /// locked; every autofocus asked on its own finished in 1–2.5 s. Root cause (zoom or exposure
    /// change at the scan's start) is still being isolated (-diagAFHangTest). Meanwhile: at 6 s
    /// ask once more; at 12 s hold focus where the lens is and say so. A newer request wins.
    private func watchAutofocus(generation: Int, point: CGPoint) {
        func check(after delay: Double, _ act: @escaping (AVCaptureDevice) -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.autofocusGeneration.withLock({ $0 }) == generation else { return }
                self.withDevice { d in
                    guard d.focusMode == .autoFocus else { return }
                    act(d)
                }
            }
        }
        check(after: 6) { d in
            let scanning = self.autofocusScanRunning.withLock { $0 }
            CaptureDiagnostics.mark(String(format: "autofocus not finished 6 s after asking (lens %.3f, adjusting %@, scan seen %@): asking again",
                                           d.lensPosition, d.isAdjustingFocus ? "yes" : "no", scanning ? "yes" : "no"))
            self.autofocusScanRunning.withLock { $0 = false }
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = point }
            d.focusMode = .autoFocus
        }
        check(after: 12) { d in
            guard d.isFocusModeSupported(.locked) else { return }
            let lens = d.lensPosition
            CaptureDiagnostics.mark(String(format: "autofocus did not finish in 12 s (adjusting %@): focus held where the lens is, %.3f",
                                           d.isAdjustingFocus ? "yes" : "no", lens))
            d.focusMode = .locked
            DispatchQueue.main.async { self.show("Autofocus did not finish – focus held where it is") }
        }
    }

    /// After a single-shot autofocus has settled: lock the lens where it is, so focus is held,
    /// saved and restored (a device still in .autoFocus reads as "not locked").
    private func lockFocusAfterAutofocus() {
        withDevice { d in
            guard d.focusMode == .autoFocus, d.isFocusModeSupported(.locked) else { return }
            let lens = d.lensPosition
            let start = self.autofocusStartLens.withLock { $0 }
            d.focusMode = .locked
            CaptureDiagnostics.mark(String(format: "autofocus settled at lens %.3f (started at %.3f): focus locked there", lens, start))
        }
    }

    static func focusModeName(_ mode: AVCaptureDevice.FocusMode) -> String {
        switch mode {
        case .locked: return "locked"
        case .autoFocus: return "auto once"
        case .continuousAutoFocus: return "continuous auto"
        @unknown default: return "other"
        }
    }

    /// Focus only back to continuous auto (the Focus tab's Auto); exposure is left as it is.
    func autoFocusOnly() {
        guard scopeFocusTicket == nil else { return }
        endAEAFLock("focus Auto")
        CaptureDiagnostics.mark("focus back to continuous auto, exposure unchanged (asked by \(commandSource))")
        isManualFocus = false
        withDevice { d in
            guard d.isFocusModeSupported(.continuousAutoFocus) else { return }
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5) }
            d.focusMode = .continuousAutoFocus
        }
    }

    /// Back to continuous auto focus and exposure.
    func unlock() {
        guard scopeFocusTicket == nil else { return }
        endAEAFLock("Unlock")
        CaptureDiagnostics.mark("focus and exposure back to continuous auto (asked by \(commandSource))")
        isManualFocus = false
        // Spot goes back to the centre with the rest (Metering.swift).
        noteSpot(CGPoint(x: 0.5, y: 0.5))
        withDevice { d in
            let centre = CGPoint(x: 0.5, y: 0.5)
            if d.isFocusModeSupported(.continuousAutoFocus) {
                if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = centre }
                d.focusMode = .continuousAutoFocus
            }
            if d.isExposureModeSupported(.continuousAutoExposure) {
                if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = centre }
                d.exposureMode = .continuousAutoExposure
            }
        }
    }

    // MARK: - Scope focus

    @Published private(set) var scopeFocus: ScopeFocusState?
    private var scopeFocusTicket: UUID?
    private var scopeFocusOwner: ScopeFocusOwner?
    private var scopeFocusSavedLens: Float?
    private var scopeFocusStopping = false
    private var scopeFocusLastReading = Date.distantPast
    private var scopeFocusHintAt = Date.distantPast
    private var scopeFocusShownHint: FocusHint?
    // The device and its previous focus mode belong to sessionQueue.
    private var scopeFocusPreviousMode: AVCaptureDevice.FocusMode?
    // The sampling state belongs to frameQueue.
    private var scopeFocusFrames: (ticket: UUID, owner: ScopeFocusOwner)?
    private var scopeFocusFrameAt = Date.distantPast
    private var scopeFocusCameraArea = LoupeArea.centre
    private var scopeFocusMeasuredArea: LoupeArea?
    private var scopeFocusTracker = FocusHelperTracker()

    private func startScopeFocus(owner: ScopeFocusOwner, source: String) {
        guard case .running = status, scopeFocusTicket == nil, !snapshot.isBusy, !isRecording, !isRepeating else {
            CaptureDiagnostics.mark("focus helper: start refused, camera unavailable, busy, or helper in use (asked by \(source))")
            show("The scope focus assistant needs a running, idle camera")
            return
        }
        let ticket = UUID()
        scopeFocusTicket = ticket
        scopeFocusOwner = owner
        scopeFocusSavedLens = isFocusLocked ? lensPosition : nil
        sessionQueue.async {
            guard let d = self.device, d.isFocusModeSupported(.locked) else {
                DispatchQueue.main.async { self.scopeFocusStartFailed(ticket, source: source, reason: "lens lock unavailable") }
                return
            }
            do {
                try d.lockForConfiguration()
                let previous = d.focusMode
                self.scopeFocusPreviousMode = previous
                self.autofocusGeneration.withLock { $0 += 1 }
                self.autofocusScanRunning.withLock { $0 = false }
                if previous != .locked { d.focusMode = .locked }
                let heldLens = d.lensPosition
                d.unlockForConfiguration()
                DispatchQueue.main.async {
                    guard self.scopeFocusTicket == ticket, !self.scopeFocusStopping else { return }
                    self.scopeFocusSavedLens = previous == .locked ? heldLens : nil
                    self.scopeFocus = ScopeFocusState(owner: owner)
                    self.scopeFocusLastReading = Date()
                    self.scopeFocusHintAt = .distantPast
                    self.scopeFocusShownHint = nil
                    CaptureDiagnostics.mark(String(format: "focus helper: on, lens %.3f locked (previous %@, asked by %@)",
                                                   heldLens, Self.focusModeName(previous), source))
                    self.frameQueue.async {
                        self.scopeFocusTracker.reset()
                        self.scopeFocusMeasuredArea = nil
                        self.scopeFocusFrameAt = .distantPast
                        self.scopeFocusFrames = (ticket, owner)
                    }
                    self.checkScopeFocusFrames(ticket)
                }
            } catch {
                DispatchQueue.main.async {
                    self.scopeFocusStartFailed(ticket, source: source, reason: error.localizedDescription)
                }
            }
        }
    }

    private func scopeFocusStartFailed(_ ticket: UUID, source: String, reason: String) {
        guard scopeFocusTicket == ticket, !scopeFocusStopping else { return }
        scopeFocusTicket = nil
        scopeFocusOwner = nil
        CaptureDiagnostics.mark("focus helper: could not lock lens (asked by \(source)): \(reason)", level: .error)
        show("The scope focus assistant could not lock the lens")
    }

    func stopScopeFocus(source: String) {
        guard let ticket = scopeFocusTicket, !scopeFocusStopping else { return }
        scopeFocusStopping = true
        frameQueue.async { self.scopeFocusFrames = nil }
        sessionQueue.async {
            let previous = self.scopeFocusPreviousMode
            do {
                if let previous, let d = self.device {
                    try d.lockForConfiguration()
                    if d.focusMode != previous { d.focusMode = previous }
                    d.unlockForConfiguration()
                }
                self.scopeFocusPreviousMode = nil
            } catch {
                DispatchQueue.main.async {
                    guard self.scopeFocusTicket == ticket else { return }
                    self.scopeFocusStopping = false
                    self.scopeFocus?.reading = nil
                    self.scopeFocus?.awaitingFrames = true
                    CaptureDiagnostics.mark("focus helper: could not restore focus (asked by \(source)): \(error.localizedDescription)", level: .error)
                    self.show("Focus could not be restored. Tap Done to retry.")
                }
                return
            }
            DispatchQueue.main.async {
                guard self.scopeFocusTicket == ticket else { return }
                self.scopeFocusStopping = false
                self.scopeFocus = nil
                self.scopeFocusOwner = nil
                self.scopeFocusTicket = nil
                CaptureDiagnostics.mark("focus helper: off, restored \(previous.map(Self.focusModeName) ?? "unchanged") (asked by \(source))")
            }
        }
    }

    func setScopeFocusCameraArea(_ area: LoupeArea) {
        frameQueue.async { self.scopeFocusCameraArea = area }
    }

    private func checkScopeFocusFrames(_ ticket: UUID) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.scopeFocusTicket == ticket, self.scopeFocus != nil, !self.scopeFocusStopping else { return }
            if Date().timeIntervalSince(self.scopeFocusLastReading) >= 3, self.scopeFocus?.awaitingFrames == false {
                self.scopeFocus?.awaitingFrames = true
                self.scopeFocus?.reading = nil
                CaptureDiagnostics.mark("focus helper: no readings for 3 s", level: .error)
            }
            self.checkScopeFocusFrames(ticket)
        }
    }

    /// `meter`: measures a crop of the frame (shared with the loupe's focus aid on the same frame and area).
    private func measureScopeFocus(_ frame: CIImage, at now: Date, meter: (CGRect) -> FocusMeter.Sample?) {
        guard let active = scopeFocusFrames else { return }
        scopeFocusFrameAt = now
        let area = active.owner == .remote ? streamLoupeArea : scopeFocusCameraArea
        if let old = scopeFocusMeasuredArea, abs(area.x - old.x) > 0.01 || abs(area.y - old.y) > 0.01 {
            scopeFocusTracker.reset()
            scopeFocusMeasuredArea = nil
        }
        if scopeFocusMeasuredArea == nil { scopeFocusMeasuredArea = area }
        guard let sample = meter(area.cropRect(in: frame.extent).intersection(frame.extent)) else { return }
        let previousBest = scopeFocusTracker.best
        let reading = scopeFocusTracker.add(score: Double(sample.score), starSize: sample.starSize.map(Double.init),
                                            brightness: Double(sample.brightness))
        let lightChanged = scopeFocusTracker.restartedForLight != nil
        DispatchQueue.main.async {
            guard self.scopeFocusTicket == active.ticket, !self.scopeFocusStopping else { return }
            if self.scopeFocus?.awaitingFrames == true {
                CaptureDiagnostics.mark("focus helper: readings resumed")
            }
            self.scopeFocusLastReading = Date()
            self.scopeFocus = ScopeFocusState(owner: active.owner, reading: reading)
            if lightChanged { CaptureDiagnostics.mark("focus helper: light changed, restarted best and trend") }
            if reading.best > 0, reading.best != previousBest {
                CaptureDiagnostics.mark(String(format: "focus helper: held best %.3f (%@)", reading.best, active.owner.rawValue))
            }
            if reading.hint != self.scopeFocusShownHint, now.timeIntervalSince(self.scopeFocusHintAt) >= 0.5 {
                self.scopeFocusShownHint = reading.hint
                self.scopeFocusHintAt = now
                CaptureDiagnostics.mark("focus helper: hint \(reading.hint.rawValue) (\(active.owner.rawValue))")
            }
        }
    }

    // MARK: - Exposure

    func toggleExposureLock() {
        let lock = !isExposureLocked
        endAEAFLock(lock ? "Lock AE" : "AE unlocked")
        withDevice { d in
            if lock, d.isExposureModeSupported(.locked) {
                d.exposureMode = .locked
            } else if !lock, d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposureMode = .continuousAutoExposure
            }
        }
    }

    /// Manual exposure. Pass nil to keep the current value of that parameter. `duration` and ISO are the photo's; the
    /// camera runs the live view's plan (SlowShutterRules.live: never slower than 1/15 s in photo modes, ISO raised to
    /// match), and the press takes the slower shutter (SlowShutter.swift, J3). `fromAutoISO`: the ISO Auto loop's own
    /// change (a person's ISO is otherwise taken as asked; with ISO Auto on the loop moves it again from the light).
    func setManualExposure(duration: Double?, iso newISO: Float?, fromAutoISO: Bool = false) {
        let dur = max(minDuration, min(maxDuration, duration ?? exposureDuration))
        var isoValue = max(minISO, min(maxISO, newISO ?? iso))
        if isoAuto, !fromAutoISO, let top = isoCeiling, Double(isoValue) > top { isoValue = max(minISO, Float(top)) }
        isManualExposure = true
        endAEAFLock("manual exposure")
        exposureDuration = dur
        iso = isoValue
        let live = slowShutterLive(duration: dur, iso: isoValue)
        updateAutoISOLoop()
        let sent = traceExposureCommand("manual")
        withDevice { d in
            guard d.isExposureModeSupported(.custom) else { return }
            // Clamped again to the camera in use now (E23 review: after a Scope / No scope swap the main-side ranges can
            // lag the new camera, and a value outside activeFormat raises an exception that cannot be caught).
            let f = d.activeFormat
            let safeDur = max(f.minExposureDuration.seconds, min(f.maxExposureDuration.seconds, live.duration))
            let safeISO = max(f.minISO, min(f.maxISO, Float(live.iso)))
            if abs(safeDur - live.duration) > 1e-9 || abs(safeISO - Float(live.iso)) > 0.5 {
                CaptureDiagnostics.mark(String(format: "manual exposure clamped to this camera: %@ s ISO %.0f -> %@ s ISO %.0f",
                                               SlowShutterRules.secondsText(live.duration), live.iso,
                                               SlowShutterRules.secondsText(safeDur), safeISO), level: .warning)
            }
            d.setExposureModeCustom(duration: CMTime(seconds: safeDur, preferredTimescale: 1_000_000),
                                    iso: safeISO) { [exposureResponse = self.exposureResponse] _ in exposureResponse.applied(sentAt: sent) }
        }
    }

    func setAutoExposure() {
        endAEAFLock("Auto exposure")
        isManualExposure = false
        withDevice { d in
            if d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposureMode = .continuousAutoExposure
            }
        }
    }

    func setExposureBias(_ bias: Float) {
        exposureBias = bias
        // The person's EV plus the app's metering correction (Metering.swift; 0 in Whole picture without a ring, and in Spot).
        let total = bias + meterBias
        let sent = traceExposureCommand("compensation")
        withDevice { [exposureResponse] d in
            let value = max(d.minExposureTargetBias, min(d.maxExposureTargetBias, total))
            d.setExposureTargetBias(value) { _ in exposureResponse.applied(sentAt: sent) }
        }
    }

    // MARK: - White balance

    func setAutoWhiteBalance() {
        // Auto is one of the white-balance presets (WhiteBalancePreset.swift): logged when it is chosen, not on repeats.
        if whiteBalance != .auto || wbPresetLogged != "auto" {
            wbPresetLogged = "auto"
            CaptureDiagnostics.mark(WhiteBalancePreset.logLine(preset: .auto, temperature: temperature, tint: tint,
                                                               asked: nil, given: nil, source: "was \(whiteBalance.rawValue)"))
        }
        whiteBalance = .auto
        withDevice { d in
            if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                d.whiteBalanceMode = .continuousAutoWhiteBalance
            }
        }
    }

    func lockWhiteBalance() {
        whiteBalance = .locked
        withDevice { d in
            if d.isWhiteBalanceModeSupported(.locked) {
                d.whiteBalanceMode = .locked
            }
        }
    }

    func setWhiteBalance(temperature t: Float, tint ti: Float) {
        whiteBalance = .manual
        temperature = t
        tint = ti
        // A preset (Daylight … Fluorescent) is logged each time it is chosen; slider moves only once, when they leave
        // a preset for Custom (the slider sends on every step).
        let preset = WhiteBalancePreset.matching(auto: false, manual: true, temperature: t, tint: ti)
        let presetKey = preset?.rawValue ?? "custom"
        let logPreset = preset != nil || wbPresetLogged != presetKey
        wbPresetLogged = presetKey
        withDevice { d in
            guard d.isWhiteBalanceModeSupported(.locked), self.customWhiteBalanceSupported(d, asked: "manual \(Int(t)) K") else { return }
            let values = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: t, tint: ti)
            let g = d.deviceWhiteBalanceGains(for: values)
            let c = WhiteBalanceGainLimits.clamp(red: g.redGain, green: g.greenGain, blue: g.blueGain,
                                                 maxGain: d.maxWhiteBalanceGain)
            if logPreset {
                CaptureDiagnostics.mark(WhiteBalancePreset.logLine(preset: preset, temperature: t, tint: ti,
                                                                   asked: (g.redGain, g.greenGain, g.blueGain),
                                                                   given: (c.red, c.green, c.blue),
                                                                   source: "\(d.localizedName), max gain \(String(format: "%.2f", d.maxWhiteBalanceGain))"))
            }
            d.setWhiteBalanceModeLocked(with: .init(redGain: c.red, greenGain: c.green, blueGain: c.blue),
                                        completionHandler: nil)
        }
    }

    /// Session queue, device locked. Setting custom white balance gains on a camera that can't take them raises an
    /// exception that cannot be caught (crash on start, iPhone 13 in No scope, 2026-12-30: the Back Dual Wide virtual
    /// camera reports isLockingWhiteBalanceWithCustomDeviceGainsSupported false and the saved 4469 K was restored).
    /// Not supported: the camera follows the scene (auto) for now, the saved setting is kept for a camera that can,
    /// and a warning is logged [WB_CUSTOM_UNSUPPORTED].
    func customWhiteBalanceSupported(_ d: AVCaptureDevice, asked: String) -> Bool {
        if d.isLockingWhiteBalanceWithCustomDeviceGainsSupported { return true }
        if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
        CaptureDiagnostics.mark("white balance: \(asked) not possible on \(d.localizedName) (custom gains not supported); auto for now, setting kept [WB_CUSTOM_UNSUPPORTED]",
                                level: .warning)
        return false
    }

    // MARK: - Zoom

    /// `factor` is a user zoom: 1x is the main lens in both modes; No scope with an ultra wide goes down to 0.5x
    /// (minZoom), and the camera's own zoom is the user zoom times the wide factor (ScopeLens, Design/Scope-Modes.md).
    func setZoom(_ factor: CGFloat) {
        // Macro on the main lens holds that lens (J16): nothing wider than 1x there.
        let lowest = macroOn && macroCapability.plan == .mainClosest ? max(minZoom, 1) : minZoom
        let clamped = max(lowest, min(maxZoom, factor))
        zoom = clamped
        cameraControls.showZoom(Double(clamped))
        // The picture jumps when zoom changes; start picture steadiness afresh.
        driftRing.withLock { $0.zoom = Double(clamped) }
        frameQueue.async {
            self.pictureSteadiness.reset()
            self.pictureDrift.reset()
            self.driftTracker.reset()
        }
        withDevice { d in
            d.videoZoomFactor = max(d.minAvailableVideoZoomFactor, min(self.deviceZoom(forUser: clamped), d.maxAvailableVideoZoomFactor))
            // Frames taken before this moment (and just after) still have the old zoom: the ring is not read in them.
            let applied = Double(d.videoZoomFactor), at = CACurrentMediaTime()
            self.frameQueue.async {
                self.scopeFocusTracker.reset()
                self.ringDeviceZoom = applied
                self.ringZoomChangedAt = at
            }
        }
    }

    /// Reads the device on the session queue without locking it (logging only; ExposureProbe.swift).
    func readDevice(_ body: @escaping (AVCaptureDevice) -> Void) {
        sessionQueue.async {
            guard let d = self.device else { return }
            body(d)
        }
    }

    /// Brightness of the latest picture check (0...1), nil before the first (any queue).
    var liveBrightness: Float? { liveLuma.withLock { $0 }.map { Float($0) } }

    /// Internal (not private): also used by the picture checks (CameraPictureChecks.swift).
    func withDevice(_ body: @escaping (AVCaptureDevice) -> Void) {
        sessionQueue.async {
            guard let d = self.device else { return }
            do {
                try d.lockForConfiguration()
                body(d)
                d.unlockForConfiguration()
            } catch {
                self.report("Camera settings could not be changed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Capture options

    func setRaw(_ on: Bool) {
        rawEnabled = on && rawSupported
        diagRawUnder = nil
    }

    func setCaptureMode(_ mode: CaptureMode) {
        guard !isRecording, !isRepeating else { return }
        let was = captureMode
        let videoChanged = (was == .video) != (mode == .video)
        captureMode = mode
        diagModeUnder = nil
        if mode != .video {
            lastPhotoMode = mode
            UserDefaults.standard.set(mode.rawValue, forKey: "lastPhotoMode")
        }
        // Into or out of Video mode: the camera's format follows (Design/Video-Settings.md).
        if videoChanged {
            applyVideoFormat(reason: mode == .video ? "Video mode" : "\(mode.rawValue) mode")
        } else {
            applyVideoStabilization()
        }
        // Video records the live frames, so it has no slow-shutter split: the live plan is worked out again (J3). Queued
        // on the session queue after the format change above, so it plans on the format in use.
        if videoChanged, isManualExposure { setManualExposure(duration: nil, iso: nil) }
    }

    /// The Photo / Video switch: Video mode, or back to the photo mode used last.
    func setPhotoVideo(_ video: Bool, source: String) {
        let target: CaptureMode = video ? .video : lastPhotoMode
        CaptureDiagnostics.mark("photo/video switch [PHOTO_VIDEO]: \(video ? "Video" : "Photo") -> \(target.rawValue) mode (was \(captureMode.rawValue)), from the \(source)")
        guard target != captureMode else { return }
        if isRecording || isRepeating {
            show("Stop first, then switch between photo and video")
            return
        }
        setCaptureMode(target)
    }

    // MARK: - Video settings (Design/Video-Settings.md)

    /// Stored settings; an existing user's "Stabilize video" turned off becomes Off (left on, the old default, the mode
    /// default).
    private static func loadVideoSettings() -> VideoSettings {
        if let data = UserDefaults.standard.data(forKey: VideoSettings.key) { return VideoSettings.load(data) }
        var s = VideoSettings()
        if UserDefaults.standard.object(forKey: stabilizeKey) as? Bool == false { s.stabilization = .off }
        return s
    }

    func setVideoSettings(_ new: VideoSettings, source: String) {
        guard new != videoSettings else { return }
        if isRecording {
            CaptureDiagnostics.mark("video settings [VIDEO_SETTINGS]: change refused while recording, from the \(source)", level: .warning)
            show("Video settings can't change while recording")
            return
        }
        if new.sound && !videoSettings.sound {
            // The microphone is asked for only now, when someone wants sound.
            Task { @MainActor in
                let allowed = await VideoAudio.requestPermission()
                CaptureDiagnostics.mark("video audio [VIDEO_AUDIO]: microphone access \(allowed ? "granted" : "refused")")
                if !allowed {
                    self.show("Allow the microphone in Settings to record sound")
                    return
                }
                self.storeVideoSettings(new, source: source)
            }
            return
        }
        storeVideoSettings(new, source: source)
    }

    /// The video settings read again from what is stored (the settings test's restore put the found key back, or its
    /// absence); nothing is written. Main.
    func reloadVideoSettings(reason: String) {
        let loaded = Self.loadVideoSettings()
        guard loaded != videoSettings else { return }
        videoSettings = loaded
        stabilizeVideo = loaded.effectiveStabilization(scopeMode: scopeMode.rawValue) != .off
        CaptureDiagnostics.mark("video settings [VIDEO_SETTINGS]: \(loaded.logText(scopeMode: scopeMode.rawValue)), read back (\(reason); not saved)")
        applyVideoFormat(reason: reason)
    }

    private func storeVideoSettings(_ new: VideoSettings, source: String) {
        videoSettings = new
        UserDefaults.standard.set(new.stored, forKey: VideoSettings.key)
        stabilizeVideo = new.effectiveStabilization(scopeMode: scopeMode.rawValue) != .off
        CaptureDiagnostics.mark("video settings [VIDEO_SETTINGS]: \(new.logText(scopeMode: scopeMode.rawValue)), from the \(source)")
        applyVideoFormat(reason: "video settings changed")
    }

    /// The camera's formats as the rules see them (session queue or any; reads only).
    nonisolated static func videoCandidates(_ d: AVCaptureDevice) -> [VideoFormatCandidate] {
        d.formats.enumerated().compactMap { i, f in
            let sub = CMFormatDescriptionGetMediaSubType(f.formatDescription)
            // 8-bit YUV only (not 10-bit HDR or ProRes): what the live-frame pipeline reads.
            guard sub == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || sub == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange else { return nil }
            let dims = f.formatDescription.dimensions
            let ranges = f.videoSupportedFrameRateRanges
            guard let top = ranges.map(\.maxFrameRate).max(), let bottom = ranges.map(\.minFrameRate).min() else { return nil }
            var stab: Set<VideoStabilization> = []
            if f.isVideoStabilizationModeSupported(.standard) { stab.insert(.standard) }
            if f.isVideoStabilizationModeSupported(.cinematic) { stab.insert(.cinematic) }
            return VideoFormatCandidate(index: i, width: Int(dims.width), height: Int(dims.height), minFPS: bottom, maxFPS: top,
                                        stabilization: stab, binned: f.isVideoBinned,
                                        fullRange: sub == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        }
    }

    /// The running camera's formats as the rules see them (the device test; a device's format list never changes).
    var cameraFormatsForTest: [VideoFormatCandidate] { device.map(Self.videoCandidates) ?? [] }

    /// Exactly `fps` frames a second (device locked).
    nonisolated static func setFrameRate(_ d: AVCaptureDevice, fps: Int, reason: String) {
        let fits = d.activeFormat.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= Double(fps) + 0.01 && Double(fps) - 0.01 <= $0.maxFrameRate }
        guard fits else {
            CaptureDiagnostics.mark("video frame rate \(fps) fps not possible on this format (\(reason))", level: .warning)
            return
        }
        let frame = CMTime(value: 1, timescale: CMTimeScale(fps))
        // Safe in every exposure state (crash 2026-12-31: a held custom ISO above the new format's maximum).
        setFrameDurations(d, min: frame, max: frame, reason: "video \(fps) fps, \(reason)")
        CaptureDiagnostics.mark("camera frame rate: video \(fps) fps exactly (\(reason))")
    }

    /// The only place the camera's frame durations are set (device locked; FrameRateExposure.swift). `.invalid` puts the
    /// format's default back. With a custom exposure, AVFoundation re-applies it inside the frame-duration setters and
    /// raises an exception that cannot be caught when its shutter or ISO is outside the active format (build 13 crash
    /// 2026-12-31 03:12:45, ISO 5804 on a video format whose maximum is 3168): the held values are brought inside the
    /// format and the longest frame first, the durations set with the exposure automatic, then the custom exposure put
    /// back. Nothing is touched when the durations asked are already the camera's. Logged with the values.
    nonisolated static func setFrameDurations(_ d: AVCaptureDevice, min minFrame: CMTime, max maxFrame: CMTime, reason: String) {
        func sec(_ t: CMTime) -> Double? { t.isValid && t.seconds > 0 ? t.seconds : nil }
        guard FrameRateExposure.needsChange(currentMin: sec(d.activeVideoMinFrameDuration), currentMax: sec(d.activeVideoMaxFrameDuration),
                                            askedMin: sec(minFrame), askedMax: sec(maxFrame)) else { return }
        let f = d.activeFormat
        let custom = d.exposureMode == .custom && d.isExposureModeSupported(.custom)
        var held: (duration: Double, iso: Float)?
        var plan: FrameRateExposure.Plan?
        // Held values that already fit are left exactly as they are: stepping through automatic then made the next call
        // read the automatic values still in flight (device run 2026-12-31 03:55: "held 1/120 s ISO 33") and put those
        // back as the person's manual exposure.
        if custom, !FrameRateExposure.safe(duration: d.exposureDuration.seconds, iso: d.iso,
                                           minDuration: f.minExposureDuration.seconds, maxDuration: f.maxExposureDuration.seconds,
                                           minISO: f.minISO, maxISO: f.maxISO, longestFrame: sec(maxFrame)).changed {
            held = (d.exposureDuration.seconds, d.iso)
        } else if custom {
            held = (d.exposureDuration.seconds, d.iso)
            plan = FrameRateExposure.safe(duration: d.exposureDuration.seconds, iso: d.iso,
                                          minDuration: f.minExposureDuration.seconds, maxDuration: f.maxExposureDuration.seconds,
                                          minISO: f.minISO, maxISO: f.maxISO, longestFrame: sec(maxFrame))
            if d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposureMode = .continuousAutoExposure
            } else if let plan {
                // No automatic mode to step through: the safe custom values before the durations change.
                d.setExposureModeCustom(duration: CMTime(seconds: plan.duration, preferredTimescale: 1_000_000), iso: plan.iso,
                                        completionHandler: nil)
            }
        }
        if sec(maxFrame) != nil {
            // The longest frame first when it grows, so the shortest never exceeds it (AVFoundation refuses that).
            if !d.activeVideoMaxFrameDuration.isValid || CMTimeCompare(d.activeVideoMaxFrameDuration, maxFrame) < 0 {
                d.activeVideoMaxFrameDuration = maxFrame
            }
            d.activeVideoMinFrameDuration = minFrame
            d.activeVideoMaxFrameDuration = maxFrame
        } else {
            d.activeVideoMinFrameDuration = minFrame
            d.activeVideoMaxFrameDuration = maxFrame
        }
        if custom, let plan, d.isExposureModeSupported(.custom) {
            d.setExposureModeCustom(duration: CMTime(seconds: plan.duration, preferredTimescale: 1_000_000), iso: plan.iso,
                                    completionHandler: nil)
        }
        CaptureDiagnostics.mark(FrameRateExposure.logLine(reason: reason, askedMin: sec(minFrame), askedMax: sec(maxFrame),
                                                          custom: custom, held: held, plan: plan),
                                level: plan?.changed == true ? .warning : .info)
    }

    /// What the person set on the camera, carried over a format change (which resets the device's exposure, white
    /// balance and focus).
    private struct CarriedCamera {
        var exposureMode: AVCaptureDevice.ExposureMode
        var duration: CMTime
        var iso: Float
        var bias: Float
        var whiteBalanceMode: AVCaptureDevice.WhiteBalanceMode
        var gains: AVCaptureDevice.WhiteBalanceGains
        var focusMode: AVCaptureDevice.FocusMode
        var lens: Float
        var zoom: CGFloat
    }

    nonisolated private static func carry(_ d: AVCaptureDevice) -> CarriedCamera {
        CarriedCamera(exposureMode: d.exposureMode, duration: d.exposureDuration, iso: d.iso, bias: d.exposureTargetBias,
                      whiteBalanceMode: d.whiteBalanceMode, gains: d.deviceWhiteBalanceGains, focusMode: d.focusMode,
                      lens: d.lensPosition, zoom: d.videoZoomFactor)
    }

    /// Puts the carried settings back on the new format (device locked); the shutter no longer than one frame at
    /// `fps`. Returns what was done, for the log.
    private func restore(_ c: CarriedCamera, on d: AVCaptureDevice, fps: Int?,
                         manualWB: (temperature: Float, tint: Float)? = nil) -> String {
        var parts: [String] = []
        d.videoZoomFactor = max(d.minAvailableVideoZoomFactor, min(d.maxAvailableVideoZoomFactor, c.zoom))
        if c.focusMode == .locked, d.isLockingFocusWithCustomLensPositionSupported {
            d.setFocusModeLocked(lensPosition: c.lens, completionHandler: nil)
            parts.append(String(format: "focus locked %.2f", c.lens))
        } else if d.isFocusModeSupported(c.focusMode) {
            d.focusMode = c.focusMode
        }
        let f = d.activeFormat
        if c.exposureMode == .custom || c.exposureMode == .locked, d.isExposureModeSupported(.custom) {
            var seconds = max(f.minExposureDuration.seconds, min(f.maxExposureDuration.seconds, c.duration.seconds))
            if let fps, let shorter = VideoFormatRules.shutterForRecording(seconds, fps: fps) { seconds = shorter }
            let iso = max(f.minISO, min(f.maxISO, c.iso))
            d.setExposureModeCustom(duration: CMTime(seconds: seconds, preferredTimescale: 1_000_000), iso: iso, completionHandler: nil)
            parts.append(String(format: "%@ 1/%.0f s ISO %.0f", c.exposureMode == .custom ? "manual" : "locked (held as set)", 1 / max(seconds, 1e-9), iso))
        } else if d.isExposureModeSupported(c.exposureMode) {
            d.exposureMode = c.exposureMode
            d.setExposureTargetBias(max(d.minExposureTargetBias, min(d.maxExposureTargetBias, c.bias)), completionHandler: nil)
        }
        if let manualWB, d.isWhiteBalanceModeSupported(.locked),
           customWhiteBalanceSupported(d, asked: "manual white balance carried over a format change") {
            // The person's manual white balance as set, not the gains the camera reported: a temperature set just before
            // (at launch) is not applied yet when carried (device run 2026-12-31 04:12: 4465 K set, the old gains 4095 K
            // carried back; ui-camera ZoomShootScreen "shown temperature: expected 4095, got 4465" on every step).
            let raw = d.deviceWhiteBalanceGains(for: .init(temperature: manualWB.temperature, tint: manualWB.tint))
            let g = WhiteBalanceGainLimits.clamp(red: raw.redGain, green: raw.greenGain, blue: raw.blueGain, maxGain: d.maxWhiteBalanceGain)
            d.setWhiteBalanceModeLocked(with: .init(redGain: g.red, greenGain: g.green, blueGain: g.blue), completionHandler: nil)
            parts.append(String(format: "white balance manual %.0f K tint %.0f (as set)", manualWB.temperature, manualWB.tint))
        } else if c.whiteBalanceMode == .locked, customWhiteBalanceSupported(d, asked: "locked white balance carried over a format change") {
            let g = WhiteBalanceGainLimits.clamp(red: c.gains.redGain, green: c.gains.greenGain, blue: c.gains.blueGain, maxGain: d.maxWhiteBalanceGain)
            d.setWhiteBalanceModeLocked(with: .init(redGain: g.red, greenGain: g.green, blueGain: g.blue), completionHandler: nil)
            parts.append("white balance locked")
        } else if d.isWhiteBalanceModeSupported(c.whiteBalanceMode) {
            d.whiteBalanceMode = c.whiteBalanceMode
        }
        return parts.isEmpty ? "all automatic" : parts.joined(separator: ", ")
    }

    /// Puts the camera on the video format for the settings in Video mode, or back on the photo format outside it,
    /// carrying over what the person set (exposure, white balance, focus, zoom). Main.
    func applyVideoFormat(reason: String) {
        let video = captureMode == .video, settings = videoSettings, scope = scopeMode.rawValue
        // Manual white balance as the person set it (carried by value, see restore).
        let manualWB: (temperature: Float, tint: Float)? = whiteBalance == .manual ? (temperature, tint) : nil
        sessionQueue.async {
            guard let d = self.device else { return }
            let candidates = Self.videoCandidates(d)
            let microphones = VideoAudio.microphones()
            let free = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
            let hevc = true
            let offered = VideoOffered.make(settings: settings, scopeMode: scope, candidates: candidates, hevc: hevc,
                                            microphones: microphones, freeBytes: free)
            var choice: VideoFormatChoice?
            if video {
                guard let made = VideoFormatRules.choose(settings, scopeMode: scope, candidates: candidates) else {
                    CaptureDiagnostics.mark("video format [VIDEO_FORMAT]: none usable on \(d.localizedName) (\(candidates.count) 4:3/16:9 YUV formats); the photo format records", level: .error)
                    DispatchQueue.main.async { self.videoOffered = offered; self.videoChoice = nil; self.videoCrop = nil }
                    return
                }
                choice = made
                let carried = Self.carry(d)
                let format = d.formats[made.candidate.index]
                self.session.beginConfiguration()
                do {
                    try d.lockForConfiguration()
                    if d.activeFormat != format { d.activeFormat = format }
                    Self.setFrameRate(d, fps: made.fps, reason: reason)
                    let restored = self.restore(carried, on: d, fps: made.fps, manualWB: manualWB)
                    d.unlockForConfiguration()
                    CaptureDiagnostics.mark("video format [VIDEO_FORMAT]: camera settings carried over: \(restored)")
                } catch {
                    CaptureDiagnostics.mark("video format [VIDEO_FORMAT]: camera could not be set: \(error.localizedDescription)", level: .error)
                }
                if let largest = format.supportedMaxPhotoDimensions.last { self.photoOutput.maxPhotoDimensions = largest }
                CaptureDiagnostics.mark(self.videoAudio.attach(settings.sound, session: self.session, microphone: settings.microphone))
                self.session.commitConfiguration()
                self.videoFormatActive = true
                CaptureDiagnostics.mark(VideoFormatRules.logLine(made, codec: "HEVC", hevc: hevc, sound: settings.sound && self.videoAudio.isAttached) + " (\(reason))")
            } else if self.videoFormatActive {
                let carried = Self.carry(d)
                self.session.beginConfiguration()
                self.videoAudio.attach(false, session: self.session, microphone: nil)
                if self.session.canSetSessionPreset(.photo) { self.session.sessionPreset = .photo }
                do {
                    try d.lockForConfiguration()
                    Self.setFrameDurations(d, min: .invalid, max: .invalid, reason: "back to the photo format, \(reason)")
                    let restored = self.restore(carried, on: d, fps: nil, manualWB: manualWB)
                    d.unlockForConfiguration()
                    CaptureDiagnostics.mark("video format [VIDEO_FORMAT]: back to the photo format \(d.activeFormat.formatDescription.dimensions.width)x\(d.activeFormat.formatDescription.dimensions.height), camera settings carried over: \(restored) (\(reason))")
                } catch {
                    CaptureDiagnostics.mark("video format [VIDEO_FORMAT]: photo format could not be restored: \(error.localizedDescription)", level: .error)
                }
                if let largest = d.activeFormat.supportedMaxPhotoDimensions.last { self.photoOutput.maxPhotoDimensions = largest }
                self.session.commitConfiguration()
                self.videoFormatActive = false
            }
            let crop = choice.map { c -> [Double] in
                let m = VideoFormatRules.uprightMask(frameWidth: c.candidate.width, frameHeight: c.candidate.height)
                return [m.x, m.y, m.width, m.height]
            }
            // The exposure ranges of the format now in use (build 13 regression 2026-12-31: the video format's ISO tops out
            // at 3168 on the iPhone 12, the photo format's higher; the screen kept showing ISO 5805 while the camera ran 3168).
            let af = d.activeFormat
            let ranges = (minD: af.minExposureDuration.seconds, maxD: af.maxExposureDuration.seconds, minI: af.minISO, maxI: af.maxISO,
                          custom: d.isExposureModeSupported(.custom))
            DispatchQueue.main.async {
                self.applyExposureRanges(minDuration: ranges.minD, deviceMaxDuration: ranges.maxD, minISO: ranges.minI, maxISO: ranges.maxI,
                                         custom: ranges.custom, reason: "video format, \(reason)")
                self.videoOffered = offered
                self.videoChoice = choice
                self.videoCrop = crop
                self.stabilizeVideo = settings.effectiveStabilization(scopeMode: scope) != .off
                self.applyVideoStabilization()
                self.applyFlip(FlipMode.current, reason: "video format")
                self.applyCameraFrameCap(reason: reason, force: true)
                // An armed pre-roll's writer was made for the format before: made again for this one (build 13 merge).
                if self.preRollArmed, !self.isRecording {
                    self.disarmPreRoll("video format changed (\(reason))")
                    self.updatePreRoll("video format changed")
                }
            }
        }
    }

    /// The exposure ranges of the camera's active format on the main side (main), after a video/photo format change. A
    /// manual exposure shown outside them is brought inside, as the camera already did (restore), so the screen, the
    /// remote and the saved settings show what the camera runs (FrameRateExposure.safe). Logged only when something moved.
    func applyExposureRanges(minDuration minD: Double, deviceMaxDuration maxD: Double, minISO minI: Float, maxISO maxI: Float,
                             custom: Bool, reason: String) {
        let offeredMax = Self.longestOffered(deviceMax: maxD, custom: custom)
        let rangesChanged = abs(minISO - minI) > 0.5 || abs(maxISO - maxI) > 0.5 || abs(minDuration - minD) > 1e-9 || abs(maxDuration - offeredMax) > 1e-9
        minDuration = minD
        maxDuration = offeredMax
        deviceMaxDuration = maxD
        minISO = minI
        maxISO = maxI
        var shown = ""
        if isManualExposure {
            let plan = FrameRateExposure.safe(duration: exposureDuration, iso: iso, minDuration: minD, maxDuration: offeredMax,
                                              minISO: minI, maxISO: maxI, longestFrame: nil)
            if plan.changed {
                shown = String(format: "; manual exposure shown %@ ISO %.0f -> %@ ISO %.0f (as the camera runs it)",
                               FrameRateExposure.SecondsText.text(exposureDuration), iso,
                               FrameRateExposure.SecondsText.text(plan.duration), plan.iso)
                exposureDuration = plan.duration
                iso = plan.iso
            }
        }
        if rangesChanged || !shown.isEmpty {
            CaptureDiagnostics.mark(String(format: "exposure ranges [EXPOSURE_RANGES]: 1/%.0f…%.2f s, ISO %.0f…%.0f (%@)%@",
                                           1 / max(minD, 1e-9), maxD, minI, maxI, reason, shown))
        }
    }

    /// The level meter and the recorder's sound (main, once at start).
    private func startAudioLevels() {
        videoAudio.onLevel = { [weak self] level in
            let q = AudioLevelRule.quantised(level)
            DispatchQueue.main.async {
                guard let self, self.isRecording, self.videoSettings.sound else {
                    if self?.audioLevel != nil { self?.audioLevel = nil }
                    return
                }
                if self.audioLevel != q { self.audioLevel = q }
            }
        }
    }

    /// Heat before iOS throttles (Design/Video-Settings.md): said once per step up, logged with the settings. Main.
    func checkVideoHeat(reason: String) {
        guard captureMode == .video else { videoHeatShown = nil; return }
        let state = ProcessInfo.processInfo.thermalState.rawValue
        let s = videoChoice.map { (r: $0.resolution, fps: $0.fps, stab: $0.stabilization) }
            ?? (r: videoSettings.resolution, fps: videoSettings.fps, stab: videoSettings.effectiveStabilization(scopeMode: scopeMode.rawValue))
        let advice = VideoFormatRules.heatAdvice(thermalState: state, resolution: s.r, fps: s.fps, stabilization: s.stab)
        defer { videoHeatShown = advice }
        guard let advice, advice != videoHeatShown else { return }
        let lighter = VideoFormatRules.lighter(videoSettings)
        CaptureDiagnostics.mark("video heat [VIDEO_HEAT]: thermal \(Self.thermalName(ProcessInfo.processInfo.thermalState)) with \(s.r.rawValue) \(s.fps) fps \(s.stab.rawValue): \(advice.rawValue)\(isRecording ? " while recording" : "") (lighter: \(lighter.resolution.rawValue) \(lighter.fps) fps) (\(reason))",
                                level: .warning)
        switch advice {
        case .warmHeavy: show("Phone warm: 4K, 60 fps or Cinematic may stop – 1080p 30 fps is cooler")
        case .hot: show("Phone hot: the video may drop frames – try 1080p 30 fps")
        case .critical: show("Phone too hot: iOS may stop the video")
        }
    }

    /// The flip a photo gets at this capture angle (nil: portrait, as the coordinator's default), logged when it differs
    /// from the menu's choice (held landscape).
    nonisolated func photoFlip(captureAngle: CGFloat?) -> FlipMode {
        let chosen = FlipMode.current
        let flip = chosen.forPhoto(captureAngle: captureAngle ?? 90)
        if flip != chosen {
            CaptureDiagnostics.mark(String(format: "flip: photo held landscape (capture angle %.0f°): %@ written as %@ to match the live picture",
                                           captureAngle ?? 90, chosen.logName, flip.logName))
        }
        return flip
    }

    /// The flip a photo taken now gets (the phone's present hold).
    func currentPhotoFlip() -> FlipMode {
        photoFlip(captureAngle: CGFloat(captureHoldAngle))
    }

    /// How to turn live-stream frames (sensor landscape) for a Lucky photo: at the phone's hold, as photos are
    /// (PhoneHold: Scope's calibrated hold, No scope's horizon level; the live view itself always uses portrait).
    func luckyOrientation() -> CGImagePropertyOrientation {
        frameOrientation(captureHoldAngle)
    }

    func setLuckyTarget(_ target: LuckyImaging.Target) {
        guard !isCapturing else { return }
        luckyTarget = target
    }

    /// The older on/off switch (configurations, older remotes): Standard or Off in the video settings; nothing changes
    /// when the stabilisation in effect is already on or off as asked (so Scope's mode default is not overwritten).
    func setStabilizeVideo(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.stabilizeKey)
        let effective = videoSettings.effectiveStabilization(scopeMode: scopeMode.rawValue)
        guard (effective != .off) != on else {
            stabilizeVideo = on
            return
        }
        var s = videoSettings
        s.stabilization = on ? .standard : .off
        setVideoSettings(s, source: commandSource)
    }

    /// Flip picture (E13, FlipMode.swift). The preview view, the live frames and the photos all change together.
    func setFlipMode(_ mode: FlipMode) {
        guard mode != flipMode else { return }
        // Not mid-run: a video clip, a stack, Lucky or dark frames taken half one way and half the other would not
        // line up (review E13 2026-12-27), and reconfiguring the frame connection mid-clip is a needless risk.
        // Repeat too: between its shots isBusy is false, and a timelapse would mix flips.
        if isRecording || isBusy || isRepeating {
            let why = isRecording ? "recording video" : isRepeating ? "Repeat is running" : "taking photos"
            CaptureDiagnostics.mark("flip: change to \(mode.logName) refused while \(why) (asked by \(commandSource))", level: .warning)
            show("Flip picture can't change while the camera is taking photos or video")
            NotificationCenter.default.post(name: FlipMode.changed, object: nil)
            return
        }
        let old = flipMode
        flipMode = mode
        FlipMode.current = mode
        UserDefaults.standard.set(mode.rawValue, forKey: FlipMode.key)
        CaptureDiagnostics.mark("flip: picture \(old.logName) -> \(mode.logName) (asked by \(commandSource))")
        NotificationCenter.default.post(name: FlipMode.changed, object: nil)
        applyFlip(mode, reason: "changed")
    }

    /// The live frames' connection (analysis, remote picture, Lucky, video): the camera pipeline mirrors and turns
    /// them, so no feature has to. Unsupported: the frames stay unflipped and the log says so (the preview and photos
    /// still flip, so the picture shown would disagree with what is measured: logged as an error to find on a device).
    private func applyFlip(_ mode: FlipMode, reason: String) {
        sessionQueue.async {
            guard let connection = self.videoOutput.connection(with: .video) else {
                CaptureDiagnostics.mark("flip: no live-frame connection yet (\(reason))", level: .warning)
                return
            }
            let want = mode.frameConnection
            var path: [String] = []
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = want.mirrored
                path.append("mirrored \(want.mirrored)")
            } else if want.mirrored {
                path.append("mirroring NOT supported")
            }
            if connection.isVideoRotationAngleSupported(want.rotation) {
                connection.videoRotationAngle = want.rotation
                path.append("rotation \(Int(want.rotation))°")
            } else {
                path.append("rotation \(Int(want.rotation))° NOT supported")
            }
            let ok = !path.contains { $0.contains("NOT") }
            CaptureDiagnostics.mark("flip: live frames \(mode.logName) by the camera pipeline: \(path.joined(separator: ", ")) (\(reason))",
                                    level: ok ? .info : .error)
        }
    }

    /// Video stabilization on the live frames, only in video mode (it adds a little delay and crops).
    private func applyVideoStabilization() {
        // The format's choice (a stabilisation the format lacks has already fallen back); Off outside Video mode.
        let wanted: VideoStabilization = captureMode == .video
            ? (videoChoice?.stabilization ?? videoSettings.effectiveStabilization(scopeMode: scopeMode.rawValue)) : .off
        sessionQueue.async {
            guard let connection = self.videoOutput.connection(with: .video) else { return }
            var mode: AVCaptureVideoStabilizationMode = wanted == .cinematic ? .cinematic : wanted == .standard ? .standard : .off
            if mode != .off && !connection.isVideoStabilizationSupported {
                self.log.error("Video stabilization not supported on this camera format")
                mode = .off
            }
            if connection.preferredVideoStabilizationMode != mode {
                connection.preferredVideoStabilizationMode = mode
            }
            CaptureDiagnostics.mark("video stabilization \(wanted.rawValue) asked, connection \(mode == .off ? "off" : mode == .cinematic ? "cinematic" : "standard")")
        }
    }

    // MARK: - Scene-motion trigger

    func setMotionTrigger(_ sensitivity: MotionSensitivity) {
        motionTrigger = sensitivity
        if sensitivity == .off { setArmed(false) } else { updateDetector() }
    }

    func setArmed(_ on: Bool) {
        // Arming and a Repeat run exclude each other: arming ends the run.
        if on && motionTrigger != .off && isRepeating {
            stopRepeat(reason: "motion trigger armed")
            show("Repeat stopped: motion trigger armed")
        }
        isArmed = on && motionTrigger != .off
        updateDetector()
        CaptureDiagnostics.mark("motion trigger \(isArmed ? "armed" : "disarmed") (\(motionTrigger.rawValue))")
    }

    private func updateDetector() {
        let sensitivity = isArmed ? motionTrigger : .off
        frameQueue.async {
            self.detectSensitivity = sensitivity
            self.detector.reset()
        }
    }

    /// The mounting self-test only (-diagMountingTest, MountingSelfTest.swift): the trigger firing as the detector would.
    func fireMotionTriggerForMountingTest() {
        guard CaptureDiagnostics.isEnabled else { return }
        motionTriggered()
    }

    /// Main queue: the detector saw motion while the phone was still.
    private func motionTriggered() {
        // Mounting mode: handling the phone moves the picture; the trigger stays armed but takes nothing.
        if mountingBlocks(.motionTrigger, source: .motionTrigger) {
            frameQueue.async {
                self.detectCooldownUntil = Date().addingTimeInterval(Self.triggerCooldown)
                self.detector.reset()
            }
            return
        }
        // The settings test arms the trigger; it must not take photos (it fired once,
        // 2026-12-10).
        let testing = Self.settingsTestRunning
        if testing { CaptureDiagnostics.mark("settings test: trigger would have fired, ignored") }
        guard !testing, scopeFocusTicket == nil, isArmed, !isBusy, !isRecording, !isRepeating, case .running = status else {
            // Not taken (busy or disarmed meanwhile): let the detector look again.
            frameQueue.async {
                self.detectCooldownUntil = Date()
                self.detector.reset()
            }
            return
        }
        show("Motion detected")
        CaptureDiagnostics.mark("motion trigger fired (mode \(captureMode.rawValue))")
        let fired = SetupTrigger(kind: .motionTrigger, motionSensitivity: motionTrigger.rawValue)
        if captureMode == .video {
            pendingTrigger = fired
            startRecording(maxSeconds: Self.triggeredVideoSeconds)
        } else {
            pendingTriggerOverride = fired
            shutter(delay: 0)
        }
        // Cooldown starts when the capture (or the 10 s video) has finished.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            while self.isBusy || self.isRecording {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            let until = Date().addingTimeInterval(Self.triggerCooldown)
            self.frameQueue.async {
                self.detectCooldownUntil = until
                self.detector.reset()
            }
        }
    }

    // MARK: - Video

    /// Starts recording from the live frames. maxSeconds stops it automatically (motion trigger).
    func startRecording(maxSeconds: Int? = nil, trigger: SetupTrigger? = nil) {
        if mountingBlocks(.video) { return }
        guard !isRecording, case .running = status else { return }
        MainActor.assumeIsolated { warningMonitor.checkStorage() }
        isRecording = true
        recordingSeconds = 0
        // The video's hold, as at the start (a pre-roll clip's too, set when it is exported).
        let videoHold = logHoldAtPress(preRollArmed ? "video (pre-roll)" : "video")
        recordingHold.withLock { $0 = videoHold }
        recordingMetadata = recordSetupInPhotos ? setupRecord(mode: .video, trigger: trigger).quickTimeMetadata : []
        CaptureDiagnostics.mark(recordSetupInPhotos
            ? "setup record for the video: \(recordingMetadata.count) QuickTime items" : "setup record off for the video")
        // Where and which way, at the start of the recording; independent of the setup record. Every capture path asks
        // for a fresh fix ("When I move"), the motion trigger's video too (review 2026-12-27). Main: no waiting; the file
        // gets the start's fix only if it is good for a photo, the Photos item the fix bound at the end (finishRecording).
        if recordLocation { captureGeo.wantFreshFix() }
        let shot = captureGeo.shotGeo()
        recordingShot = shot
        recordingGeo = captureGeo.resolve(shot)
        if let geo = recordingGeo {
            recordingMetadata += geo.quickTimeMetadata
            CaptureDiagnostics.mark("location for the video: \(geo.logText)")
        }
        recordingID += 1
        let id = recordingID
        let settings = picture
        show("Recording…")
        CaptureDiagnostics.beginCapture("video", detail: "limit \(maxSeconds.map { "\($0) s" } ?? "none")")
        CaptureDiagnostics.mark("recording start")
        recordingStopFlag.withLock { $0 = false }
        // The video settings' plan, the manual settings held, heat and the microphone (Design/Video-Settings.md), for a
        // pre-roll press too (its writer was made with the same plan when it was armed; its clip has no sound).
        prepareVideoRecording()
        if pressPreRoll(id: id, maxSeconds: maxSeconds) { return }
        frameQueue.async {
            self.recordingPicture = settings
            self.frameStats = FrameStats()
            // Queued before any frame of this recording, so it runs first on recordingQueue.
            let size = self.lastFrameSize
            self.recordingPendingMax.withLock { $0 = 0 }
            let requested = CACurrentMediaTime()
            self.recordingQueue.async {
                self.recordingFinished = false
                self.recordingWork = (0, 0)
                self.recordingSlowest = (0, 0)
                self.recordingWriterSetupMs = 0
                self.recordingHazeBlack = nil
                // The writer is made now, not on the first frame: its set-up (30-70 ms on an
                // iPhone 12) on the first frame let frames pile up behind it.
                if self.recorder == nil, let size {
                    guard self.makeRecorder(width: size.width, height: size.height, when: "at start") else { return }
                }
                // Frames are fed only once the writer is ready. Feeding them while it was being
                // made (205 ms in daylight, iPhone 12, 2026-12-11) filled the 6-frame queue and
                // skipped frames 7-9 of every clip ("Video skipped 5 frames").
                self.frameQueue.async {
                    let waited = (CACurrentMediaTime() - requested) * 1000
                    // Stopped while the writer was being made: stopRecording has already queued
                    // the finish, so don't start feeding frames.
                    guard !self.recordingStopFlag.withLock({ $0 }) else {
                        CaptureDiagnostics.mark(String(format: "recording stopped before the writer was ready (+%.0f ms)", waited))
                        return
                    }
                    CaptureDiagnostics.mark(String(format: "recording frames start after the writer is ready (+%.0f ms)", waited))
                    self.recordingActive = true
                }
            }
        }
        Task { @MainActor in
            while self.isRecording && self.recordingID == id {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard self.isRecording && self.recordingID == id else { break }
                self.recordingSeconds += 1
                if let maxSeconds, self.recordingSeconds >= maxSeconds { self.stopRecording() }
            }
        }
    }

    /// The recording's size, rate, bitrate and sound from the video settings; the manual settings it holds; heat;
    /// the microphone's buffers to the writer (main, at start; Design/Video-Settings.md).
    private func prepareVideoRecording() {
        recordingThermalStart = Self.thermalName(ProcessInfo.processInfo.thermalState)
        guard let c = videoChoice else {
            recordingPlan = nil
            CaptureDiagnostics.mark("video format [VIDEO_FORMAT]: no video format applied; recording the live frames as they are", level: .warning)
            return
        }
        let sound = videoSettings.sound && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let rate = VideoFormatRules.bitrate(width: c.resolution.width, height: c.resolution.height, fps: c.fps, hevc: true)
        recordingPlan = VideoRecorder.Plan(width: c.resolution.width, height: c.resolution.height, fps: c.fps, bitrate: rate, sound: sound)
        // A manual shutter longer than a frame cannot be: one frame long, said once.
        if isManualExposure, let shorter = VideoFormatRules.shutterForRecording(exposureDuration, fps: c.fps) {
            setManualExposure(duration: shorter, iso: nil)
            show("Shutter 1/\(c.fps) s for \(c.fps) fps video")
        }
        let exposure = isManualExposure ? String(format: "manual 1/%.0f s ISO %.0f", 1 / max(exposureDuration, 1e-9), iso)
            : isExposureLocked ? "locked" : "automatic"
        let wb = whiteBalance == .auto ? "automatic" : whiteBalance == .locked ? "locked" : "manual \(Int(temperature)) K"
        let focus = isFocusLocked ? String(format: "locked %.2f", lensPosition) : "automatic"
        CaptureDiagnostics.mark("video exposure held [VIDEO_EXPOSURE]: exposure \(exposure), white balance \(wb), focus \(focus); automatics are not switched back on while recording")
        CaptureDiagnostics.mark(String(format: "video recording plan: %dx%d %d fps, %.1f Mb/s, sound %@, thermal %@",
                                       c.resolution.width, c.resolution.height, c.fps, Double(rate) / 1_000_000,
                                       sound ? "on" : "off", recordingThermalStart))
        checkVideoHeat(reason: "recording start")
        if sound {
            videoAudio.setSink { [weak self] buffer in
                guard let self else { return }
                self.recordingQueue.async { self.recorder?.appendAudio(buffer) }
            }
        }
    }

    /// While recording, a command handing exposure, white balance or focus back to the automatics is refused when the
    /// person set it by hand (VideoRecordingHold). Logged and said.
    func refusedWhileRecording(_ command: RemoteCommand, source: String) -> Bool {
        guard isRecording else { return false }
        let kind = MountingRules.kind(ofLogText: command.logText)
        guard let held = VideoRecordingHold.refusal(kind: kind, manualExposure: isManualExposure, exposureLocked: isExposureLocked,
                                                    whiteBalanceAuto: whiteBalance == .auto, focusLocked: isFocusLocked) else { return false }
        CaptureDiagnostics.mark(VideoRecordingHold.logLine(held, kind: kind, source: source), level: .warning)
        switch held {
        case .exposure: show("Exposure stays as set while recording")
        case .whiteBalance: show("White balance stays as set while recording")
        case .focus: show("Focus stays as set while recording")
        }
        return true
    }

    /// Stops recording, finishes the file and saves it to Photos (any thread; safe to call when not recording).
    func stopRecording() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.stopRecording() }
            return
        }
        guard isRecording else { return }
        isRecording = false
        CaptureDiagnostics.mark("recording stop requested")
        recordingStopFlag.withLock { $0 = true }
        // Backup for when no frames are arriving; normally the next frame ends the recording first.
        frameQueue.async { self.endRecording(reportIfEmpty: true) }
    }

    /// Stops feeding frames and queues the finish behind any frames still being encoded (frameQueue).
    private func endRecording(reportIfEmpty: Bool) {
        let wasActive = recordingActive
        recordingActive = false
        preRollActive = false
        let summary = frameStats.summary + ", most waiting \(recordingPendingMax.withLock { $0 }) of \(Self.recordingQueueLimit)"
        let skipped = frameStats.encoderBusy + frameStats.dropped
        recordingQueue.async {
            self.finishRecording(reportIfEmpty: reportIfEmpty && wasActive, frameSummary: summary,
                                 skippedFrames: skipped)
        }
    }

    /// Finishes the file and saves it (recordingQueue). Safe to call more than once.
    private func finishRecording(reportIfEmpty: Bool, frameSummary: String, skippedFrames: Int) {
        guard let recorder = recorder else {
            if reportIfEmpty && !recordingFinished {
                if let capture = CaptureDiagnostics.currentCapture, capture.hasPrefix("video-") {
                    CaptureDiagnostics.endCapture(capture, outcome: "no video recorded (no frames)", level: .warning)
                }
                DispatchQueue.main.async { self.show("No video was recorded") }
            }
            return
        }
        if let ring = recorder.ring {
            finishPreRollRecording(recorder, ring: ring, frameSummary: frameSummary, skippedFrames: skippedFrames)
            return
        }
        // The recording's capture ID, for its file and save lines (a new capture may start meanwhile).
        let capture = CaptureDiagnostics.currentCapture.flatMap { $0.hasPrefix("video-") ? $0 : nil }
        recordingFinished = true
        self.recorder = nil
        let encodeMean = recordingWork.frames > 0 ? recordingWork.total / Double(recordingWork.frames) * 1000 : 0
        videoAudio.setSink(nil)
        let thermalEnd = Self.thermalName(ProcessInfo.processInfo.thermalState)
        let droppedAll = recorder.framesDropped + skippedFrames
        let stats = "written \(recorder.framesWritten), dropped \(recorder.framesDropped), unadjusted \(recorder.framesUnadjusted), passed through \(recorder.framesPassedThrough)"
            + String(format: ", encode mean %.1f ms, slowest %.1f ms (frame %d), writer set-up %.1f ms",
                     encodeMean, recordingSlowest.ms, recordingSlowest.frame, recordingWriterSetupMs)
            + String(format: ", dropped in all %d (%.1f %% of %d fps), %dx%d, audio buffers %d (dropped %d), thermal %@ -> %@",
                     droppedAll, VideoFormatRules.droppedPercent(dropped: droppedAll, seconds: recorder.duration, fps: recorder.fps),
                     recorder.fps, recorder.width, recorder.height, recorder.audioBuffers, recorder.audioDropped,
                     recordingThermalStart, thermalEnd)
        log.info("Video finished: \(stats, privacy: .public); \(frameSummary, privacy: .public)")
        CaptureDiagnostics.mark("recording finished: \(stats); \(frameSummary)")
        if recorder.adjustmentsDisabled {
            log.error("Video adjustments were too slow; part of the recording is unadjusted")
        }
        let seconds = Int(recorder.duration.rounded())
        // Set on main before this recording started (like recordingMetadata); read before a new one can begin. A start
        // that waited for a fresh fix ("When I move") binds it now for the Photos item (review 2026-12-27).
        let geo = recordingShot.map { captureGeo.resolve($0) } ?? recordingGeo
        recorder.finish { result in
            switch result {
            case .success(let url):
                CaptureDiagnostics.mark("recording file written", capture: capture)
                CaptureDiagnostics.keepCopy(of: url)
                Task {
                    // What the file really holds (size, fps, bitrate, sound), read back before it goes to Photos.
                    let facts = await VideoRecorder.fileFacts(url)
                    CaptureDiagnostics.mark(facts, capture: capture)
                    await MainActor.run {
                        self.lastVideoFileFacts = facts
                        self.videoFilesFinished += 1
                    }
                    let error = await PhotoLibrary.saveVideo(url, capture: capture, geo: geo)
                    CaptureDiagnostics.mark(error == nil ? "video saved" : "video save failed: \(error ?? "")", capture: capture)
                    if let capture {
                        CaptureDiagnostics.endCapture(capture, outcome: error == nil ? "video saved (\(seconds) s)" : "video not saved: \(error ?? "")",
                                                      level: error == nil ? .info : .error)
                    }
                    await MainActor.run {
                        if let error {
                            self.warningMonitor.saveFailed("Video not saved – \(Self.shownReason(error))")
                        } else {
                            self.show("Saved video (\(String(format: "%d:%02d", seconds / 60, seconds % 60)))")
                        }
                        self.warningMonitor.videoSkipped(skippedFrames)
                    }
                }
            case .failure(let error):
                CaptureDiagnostics.mark("video file failed: \(error.localizedDescription)", capture: capture)
                if let capture {
                    CaptureDiagnostics.endCapture(capture, outcome: "video file failed: \(error.localizedDescription)", level: .error)
                }
                if let url = recorder.url { try? FileManager.default.removeItem(at: url) }
                DispatchQueue.main.async {
                    self.warningMonitor.saveFailed("Video not saved – \(error.localizedDescription)")
                }
            }
        }
    }

    /// Makes the video writer for frames of this size (recordingQueue). false = could not start.
    private func makeRecorder(width: Int, height: Int, when: String) -> Bool {
        let setupStarted = CACurrentMediaTime()
        defer { recordingWriterSetupMs = (CACurrentMediaTime() - setupStarted) * 1000 }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("DigiScope-\(UUID().uuidString).mov")
        do {
            // Back camera frames are landscape; the track is turned to the phone's hold at the start (PhoneHold:
            // portrait 90° as before; No scope sideways 0° or 180°).
            let hold = recordingHold.withLock { $0 }
            let made = try VideoRecorder(url: url, sourceWidth: width, sourceHeight: height,
                                         transform: CGAffineTransform(rotationAngle: PhoneHold.trackRotation(hold)),
                                         metadata: recordingMetadata, plan: recordingPlan)
            recorder = made
            CaptureDiagnostics.mark("recording writer \(width)x\(height) -> \(made.width)x\(made.height) \(made.codec.rawValue), hold \(hold)° [PHONE_HOLD], crop \(Int(made.sourceCrop.width))x\(Int(made.sourceCrop.height)) at \(Int(made.sourceCrop.minX)),\(Int(made.sourceCrop.minY)), \(made.fps) fps, bitrate \(made.bitrate.map { String(format: "%.1f Mb/s", Double($0) / 1_000_000) } ?? "encoder's choice"), audio \(made.hasAudio ? "AAC" : "none"), made \(when)")
            return true
        } catch {
            frameQueue.async { self.recordingActive = false }
            log.error("Video could not start: \(error.localizedDescription, privacy: .public)")
            CaptureDiagnostics.mark("recording writer failed (\(when)): \(error.localizedDescription)")
            DispatchQueue.main.async {
                self.isRecording = false
                self.show("Video could not start: \(error.localizedDescription)")
            }
            return false
        }
    }

    // MARK: - Video pre-roll (PreRoll.swift, J11)

    /// Sets the pre-roll length (0 = off). Choosing a length again also re-arms after an automatic disarm.
    func setPreRoll(_ seconds: Int) {
        let applied = PreRollRules.rounded(seconds)
        CaptureDiagnostics.mark("pre-roll setting: asked \(seconds) s, applied \(applied == 0 ? "off" : "\(applied) s") (from the \(commandSource))")
        UserDefaults.standard.set(applied, forKey: PreRollSettings.secondsKey)
        let now = PreRollSettings.seconds   // a launch argument (-preRollSeconds) wins for that launch
        preRollDisarmed = nil
        if now != preRollSeconds {
            if preRollArmed && !isRecording { disarmPreRoll("length changed") }
            preRollSeconds = now
        }
        updatePreRoll("setting")
    }

    /// Main: arms or disarms pre-roll for the current mode, camera, heat and battery. Called on every change that matters
    /// and every 5 s while a length is chosen.
    func updatePreRoll(_ reason: String) {
        guard preRollSeconds > 0 || preRollArmed else { return }
        startPreRollWatch()
        let video = captureMode == .video
        if video || preRollArmed, let why = preRollHazard() {
            if preRollArmed && !isRecording {
                disarmPreRoll("\(why.rawValue) (\(reason))")
            }
            if preRollDisarmed == nil {
                preRollDisarmed = why
                CaptureDiagnostics.mark("pre-roll: not armed – \(why == .heat ? "phone hot" : "battery low"); stays off until a length is chosen again",
                                        level: .warning)
                show(why == .heat ? "Pre-roll off – phone hot" : "Pre-roll off – battery low")
            }
            return
        }
        var running = false
        if case .running = status { running = true }
        let want = preRollSeconds > 0 && preRollDisarmed == nil && video && running && !mounting.isOn && scopeFocusTicket == nil
        // Why a chosen length is not armed, logged once per change (device run 2026-12-30: mounting mode left on by an
        // earlier test kept it off with nothing in the log).
        let waiting: String? = want || preRollSeconds == 0 ? nil
            : !video ? "not in Video mode" : !running ? "camera not running" : mounting.isOn ? "mounting mode on"
            : scopeFocusTicket != nil ? "scope focus assistant running" : preRollDisarmed != nil ? "disarmed until a length is chosen again" : nil
        if waiting != preRollWaiting {
            preRollWaiting = waiting
            if let waiting { CaptureDiagnostics.mark("pre-roll: \(preRollSeconds) s chosen, not armed (\(waiting))") }
        }
        if want, !preRollArmed, !isRecording {
            armPreRoll(reason)
        } else if !want, preRollArmed, !isRecording {
            disarmPreRoll(reason)
        }
    }

    /// Serious heat or a low battery not charging (PreRollRules.disarmReason).
    private func preRollHazard() -> PreRollRules.DisarmReason? {
        updateBattery()
        let state = UIDevice.current.batteryState
        let charging = CaptureDiagnostics.fakeBattery == nil && (state == .charging || state == .full)
        return PreRollRules.disarmReason(batteryPercent: batteryPercent, charging: charging, heat: Self.preRollHeat())
    }

    private static func preRollHeat() -> PreRollRules.Heat {
        switch CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        default: return .critical
        }
    }

    private func armPreRoll(_ reason: String) {
        let keep = Double(preRollSeconds)
        let ring = PreRollRing(keepSeconds: keep)
        preRollRing = ring
        preRollArmed = true
        preRollArmedAt = Date()
        preRollBatteryAtArm = batteryPercent
        let generation = preRollGeneration.withLock { g -> Int in g += 1; return g }
        CaptureDiagnostics.mark("pre-roll armed: keeping the last \(Int(keep)) s of video (\(reason)); battery \(batteryPercent.map { "\($0)%" } ?? "unknown"), thermal \(Self.preRollHeat().name)")
        applyCameraFrameCap(reason: "pre-roll armed")
        let settings = picture
        // The video settings' crop, size, rate and bitrate (Design/Video-Settings.md); no sound in the segments.
        let plan = preRollPlan()
        frameQueue.async {
            self.recordingPicture = settings
            self.frameStats = FrameStats()
            let size = self.lastFrameSize
            self.recordingPendingMax.withLock { $0 = 0 }
            self.recordingQueue.async {
                guard self.preRollGeneration.withLock({ $0 }) == generation else { return }
                guard let size, self.recorder == nil else {
                    CaptureDiagnostics.mark("pre-roll: not armed yet (\(size == nil ? "no camera frame yet" : "a recording is still finishing")); trying again shortly")
                    DispatchQueue.main.async { if self.preRollRing === ring { self.preRollArmed = false; self.preRollRing = nil } }
                    return
                }
                self.recordingFinished = false
                self.recordingWork = (0, 0)
                self.recordingSlowest = (0, 0)
                self.recordingHazeBlack = nil
                let started = CACurrentMediaTime()
                do {
                    let made = try VideoRecorder(ring: ring, segmentSeconds: PreRollRules.segmentSeconds, sourceWidth: size.width,
                                                 sourceHeight: size.height, transform: CGAffineTransform(rotationAngle: .pi / 2),
                                                 plan: plan)
                    self.recorder = made
                    self.recordingWriterSetupMs = (CACurrentMediaTime() - started) * 1000
                    CaptureDiagnostics.mark(String(format: "pre-roll writer %dx%d -> %dx%d %@, crop %dx%d, %d fps, bitrate %@, %.0f s segments, made in %.1f ms",
                                                   size.width, size.height, made.width, made.height, made.codec.rawValue,
                                                   Int(made.sourceCrop.width), Int(made.sourceCrop.height), made.fps,
                                                   made.bitrate.map { String(format: "%.1f Mb/s", Double($0) / 1_000_000) } ?? "encoder's choice",
                                                   PreRollRules.segmentSeconds, self.recordingWriterSetupMs))
                } catch {
                    CaptureDiagnostics.mark("pre-roll writer failed: \(error.localizedDescription)", level: .error)
                    DispatchQueue.main.async {
                        self.preRollArmed = false
                        self.preRollRing = nil
                        self.preRollSeconds = 0
                        UserDefaults.standard.set(0, forKey: PreRollSettings.secondsKey)
                        self.show(verbatim: error.localizedDescription)
                    }
                    return
                }
                self.frameQueue.async {
                    guard self.preRollGeneration.withLock({ $0 }) == generation else { return }
                    self.preRollActive = true
                }
            }
        }
    }

    /// The video settings' crop, size, rate and bitrate for the pre-roll's writer (main); nil without a video format
    /// (the live frames as they are). Never sound: the segments carry video only (build 13 merge).
    private func preRollPlan() -> VideoRecorder.Plan? {
        guard let c = videoChoice else { return nil }
        let rate = VideoFormatRules.bitrate(width: c.resolution.width, height: c.resolution.height, fps: c.fps, hevc: true)
        return VideoRecorder.Plan(width: c.resolution.width, height: c.resolution.height, fps: c.fps, bitrate: rate, sound: false)
    }

    /// Stops an armed pre-roll that has not been pressed; what it held is discarded.
    private func disarmPreRoll(_ reason: String) {
        guard preRollArmed else { return }
        preRollArmed = false
        preRollRing = nil
        preRollGeneration.withLock { $0 += 1 }
        let armedFor = preRollArmedAt.map { Date().timeIntervalSince($0) } ?? 0
        CaptureDiagnostics.mark(String(format: "pre-roll disarmed: %@ (armed %.0f s)", reason, armedFor))
        applyCameraFrameCap(reason: "pre-roll disarmed")
        frameQueue.async {
            guard !self.recordingActive else { return }   // pressed: the recording goes on and is saved
            self.preRollActive = false
            self.recordingQueue.async {
                guard let r = self.recorder, let ring = r.ring, !ring.pressed else { return }
                r.cancelSegments()
                self.recorder = nil
            }
        }
    }

    /// The press while pre-roll is armed: the kept seconds and everything until the stop become one clip. false: not armed.
    private func pressPreRoll(id: Int, maxSeconds: Int?) -> Bool {
        guard preRollArmed, let ring = preRollRing, !ring.pressed else { return false }
        let press = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        let held = ring.held
        let plan = ring.press(at: press, directory: FileManager.default.temporaryDirectory)
        CaptureDiagnostics.mark(String(format: "pre-roll press: %.2f s from before the press kept (asked %d s; ring held %d segments, %.1f s, %.1f MB), clip starts %.2f s into its first segment",
                                       plan.preRollSeconds, preRollSeconds, held.segments, held.seconds, Double(held.bytes) / 1_048_576,
                                       PreRollRules.trimOffset(plan)))
        if recordingPlan?.sound == true {
            CaptureDiagnostics.mark("pre-roll clip: no sound (the pre-roll records video only; sound is on in the video settings)", level: .warning)
        }
        frameQueue.async {
            // The segmented recorder keeps running and now also ends with the stop.
            self.recordingActive = true
        }
        Task { @MainActor in
            while self.isRecording && self.recordingID == id {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard self.isRecording && self.recordingID == id else { break }
                self.recordingSeconds += 1
                if let maxSeconds, self.recordingSeconds >= maxSeconds { self.stopRecording() }
            }
        }
        return true
    }

    /// Finishes a pressed pre-roll (recordingQueue): the last segment, the trimmed .mov with the setup record, Photos.
    /// Pre-roll is armed again at once, so the next moment is caught while this clip is being saved.
    private func finishPreRollRecording(_ recorder: VideoRecorder, ring: PreRollRing, frameSummary: String, skippedFrames: Int) {
        let capture = CaptureDiagnostics.currentCapture.flatMap { $0.hasPrefix("video-") ? $0 : nil }
        recordingFinished = true
        self.recorder = nil
        guard ring.pressed else {
            recorder.cancelSegments()
            return
        }
        let stats = "written \(recorder.framesWritten), dropped \(recorder.framesDropped), unadjusted \(recorder.framesUnadjusted), segments \(recorder.segmentsOut)"
        CaptureDiagnostics.mark("recording finished (pre-roll): \(stats); \(frameSummary)")
        let lastFrame = recorder.lastFrameSeconds ?? 0
        let geo = recordingShot.map { captureGeo.resolve($0) } ?? recordingGeo
        let metadata = recordingMetadata
        DispatchQueue.main.async {
            if self.preRollRing === ring {
                self.preRollArmed = false
                self.preRollRing = nil
            }
            self.updatePreRoll("re-armed after the press")
        }
        recorder.finishSegments { error in
            let closed = ring.close()
            func failed(_ why: String) {
                CaptureDiagnostics.mark("pre-roll clip failed: \(why)", level: .error, capture: capture)
                if let capture { CaptureDiagnostics.endCapture(capture, outcome: "video not saved: \(why)", level: .error) }
                if let url = closed.url { try? FileManager.default.removeItem(at: url) }
                DispatchQueue.main.async { self.warningMonitor.saveFailed("Video not saved – \(why)") }
            }
            guard error == nil, closed.error == nil, let file = closed.url, let plan = closed.plan else {
                failed(error?.localizedDescription ?? closed.error ?? "no pre-roll file")
                return
            }
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("DigiScope-\(UUID().uuidString).mov")
            Task {
                let seconds: Double
                do {
                    seconds = try await VideoRecorder.exportPreRoll(file: file, trimOffset: PreRollRules.trimOffset(plan), metadata: metadata, to: out,
                                                                    rotation: PhoneHold.trackRotation(self.recordingHold.withLock { $0 }))
                } catch {
                    failed(error.localizedDescription)
                    return
                }
                try? FileManager.default.removeItem(at: file)
                let expected = PreRollRules.expectedSeconds(plan, lastFrame: lastFrame)
                CaptureDiagnostics.mark(String(format: "pre-roll clip: %.2f s saved = %.2f s before the press + %.2f s after (expected %.2f s)",
                                               seconds, plan.preRollSeconds, max(0, seconds - plan.preRollSeconds), expected),
                                        level: abs(seconds - expected) > 0.5 ? .warning : .info, capture: capture)
                CaptureDiagnostics.keepCopy(of: out)
                let saveError = await PhotoLibrary.saveVideo(out, capture: capture, geo: geo)
                CaptureDiagnostics.mark(saveError == nil ? "video saved" : "video save failed: \(saveError ?? "")", capture: capture)
                let whole = Int(seconds.rounded()), before = Int(plan.preRollSeconds.rounded())
                if let capture {
                    CaptureDiagnostics.endCapture(capture, outcome: saveError == nil ? "video saved (\(whole) s, \(before) s pre-roll)" : "video not saved: \(saveError ?? "")",
                                                  level: saveError == nil ? .info : .error)
                }
                await MainActor.run {
                    if let saveError {
                        self.warningMonitor.saveFailed("Video not saved – \(Self.shownReason(saveError))")
                    } else {
                        self.show("Saved video (\(String(format: "%d:%02d", whole / 60, whole % 60))) with \(before) s before the press")
                    }
                    self.warningMonitor.videoSkipped(skippedFrames)
                }
            }
        }
    }

    /// While a length is chosen: re-checks every 5 s (mode, camera, heat, battery) and, while armed, writes the
    /// once-a-minute heat and battery line (the 10-minute measurement, Design/Pre-Capture.md section 4).
    private func startPreRollWatch() {
        guard preRollWatch == nil else { return }
        preRollWatch = Task { @MainActor in
            var ticks = 0
            while !Task.isCancelled, self.preRollSeconds > 0 || self.preRollArmed {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                ticks += 1
                self.updatePreRoll("check")
                if self.preRollArmed, !self.isRecording {
                    let settings = self.picture
                    self.frameQueue.async { if self.preRollActive && !self.recordingActive { self.recordingPicture = settings } }
                }
                if ticks % 12 == 0, self.preRollArmed, let since = self.preRollArmedAt, let ring = self.preRollRing {
                    let minutes = Date().timeIntervalSince(since) / 60
                    let battery = self.batteryPercent, start = self.preRollBatteryAtArm
                    let held = ring.held
                    let heat = Self.preRollHeat().name
                    var fall = "change unknown"
                    if let battery, let start {
                        fall = String(format: "%+d%% since arming, %.2f %%/min", battery - start, Double(battery - start) / max(minutes, 0.01))
                    }
                    let batteryText = battery.map { "\($0)%" } ?? "unknown"
                    self.frameQueue.async {
                        let s = self.frameStats
                        let bitRate = held.seconds > 0 ? Double(held.bytes) * 8 / held.seconds / 1e6 : 0
                        CaptureDiagnostics.mark(String(format: "pre-roll measure: armed %.1f min, battery %@ (%@), thermal %@, ring %d segments %.1f s %.1f MB (%.1f Mbit/s), frames offered %d, skipped (encoder busy) %d, dropped by the camera %d",
                                                       minutes, batteryText, fall, heat, held.segments, held.seconds,
                                                       Double(held.bytes) / 1_048_576, bitRate, s.offered, s.encoderBusy, s.dropped))
                    }
                }
            }
            self.preRollWatch = nil
        }
    }

    /// One live frame into the recording (recordingQueue).
    private func recordFrame(_ pixelBuffer: CVPixelBuffer, time: CMTime, settings: PictureSettings) {
        let started = CACurrentMediaTime()
        defer {
            let spent = CACurrentMediaTime() - started
            recordingWork.total += spent
            recordingWork.frames += 1
            if spent * 1000 > recordingSlowest.ms { recordingSlowest = (spent * 1000, recordingWork.frames) }
        }
        if recorder == nil {
            // Normally made at start; here only if no frame size was known then.
            guard makeRecorder(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer),
                               when: "on the first frame") else { return }
        }
        let context = recordingContext
        recorder?.append(pixelBuffer, time: time, context: context, frameInterval: 1 / Double(max(1, recorder?.fps ?? 30)),
                         adjust: settings.isNeutral ? nil : { image in
                             // Haze's black levels are measured twice a second, not every frame:
                             // the read-back is the slow part, and the scene's haze changes slowly.
                             var black: HazeFilter.BlackLevels?
                             if settings.haze != .off {
                                 if self.recordingHazeBlack == nil || self.recordingWork.frames % 15 == 0 {
                                     self.recordingHazeBlack = HazeFilter.blackLevels(of: image, context: context)
                                 }
                                 black = self.recordingHazeBlack
                             }
                             return PictureFilter.apply(image, settings: settings, context: context, hazeBlack: black)
                         })
    }

    func setPicture(_ settings: PictureSettings) {
        let value = settings.clamped
        guard value != picture else { return }
        picture = value
        pictureNeutralNow.withLock { $0 = value.isNeutral }
        frameQueue.async { self.framePicture = value }
        // Each mode its own adjustments (ScopeModeSettings.pictureKey): Scope's never reach No scope's photos.
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: ScopeModeSettings.pictureKey(scopeMode))
        }
    }

    /// The adjustments of `mode` (the saved mode at launch); No scope without its own: none (the photo as the camera
    /// made it, never re-encoded).
    static func loadPicture(_ mode: ScopeMode = ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key))) -> PictureSettings {
        guard let data = UserDefaults.standard.data(forKey: ScopeModeSettings.pictureKey(mode)),
              let value = try? JSONDecoder().decode(PictureSettings.self, from: data) else { return PictureSettings() }
        return value.clamped
    }

    /// This phone's own live view: adjusted frames are delivered to localFrameSink while on.
    func setLocalEnhanced(_ on: Bool, reason: String) {
        frameQueue.async {
            if self.localEnhanced != on {
                CaptureDiagnostics.mark("adjusted live view \(on ? "on" : "off") (\(reason))")
            }
            self.localEnhanced = on
        }
    }

    /// Exposure warnings on this phone (histogram + blown-highlight overlay).
    func setExposureAnalysis(_ on: Bool) {
        frameQueue.async { self.analysisEnabled = on }
        if !on { exposure = nil }
    }

    // MARK: - Repeat (interval shooting)

    func setRepeat(_ settings: RepeatSettings) {
        let value = settings.clamped
        guard value != repeatSettings, !isRepeating else { return }
        repeatSettings = value
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.repeatKey)
        }
    }

    private static func loadRepeat() -> RepeatSettings {
        if let override = CaptureDiagnostics.repeatOverride { return override.clamped }
        guard let data = UserDefaults.standard.data(forKey: repeatKey),
              let value = try? JSONDecoder().decode(RepeatSettings.self, from: data) else { return RepeatSettings() }
        return value.clamped
    }

    /// Starts a run in the current photo mode. delay: timer before the first shot only, or
    /// steadyDelay to wait for the phone to be still before every shot.
    func startRepeat(delay: Int) {
        if mountingBlocks(.repeatRun) { return }
        if scopeFocusTicket != nil {
            show("Finish the scope focus assistant before starting Repeat")
            return
        }
        guard !isRepeating, !isRecording, !isBusy, case .running = status else {
            CaptureDiagnostics.mark("repeat start ignored (busy, recording or already running)")
            return
        }
        if let paused = cameraPausedReason {
            CaptureDiagnostics.mark("repeat not started: camera paused (\(paused))", level: .error)
            show("Camera paused – Repeat not started")
            return
        }
        MainActor.assumeIsolated { warningMonitor.checkStorage() }
        guard captureMode != .video else {
            show("Repeat isn't available in Video mode")
            return
        }
        let settings = repeatSettings.clamped
        if isArmed {
            setArmed(false)
            show("Motion trigger switched off while repeating")
        }
        repeatRunID += 1
        let runID = repeatRunID
        repeatRunSettings = settings
        repeatStopReason = nil
        repeatFrames = []
        trailRun = settings.trails == true ? TrailBuilder(queue: timelapseQueue, context: timelapseContext) : nil
        if let trail = trailRun {
            CaptureDiagnostics.mark("star trails on for this run (photos lightened together\(settings.timelapse ? "; the timelapse shows the trail building" : ""))")
            // Watch the trail build up (J18): the live composite on screen and on the remote after each photo.
            let composite = MainActor.assumeIsolated { beginLiveComposite(.starTrails) }
            let context = timelapseContext
            trail.queue.async {
                trail.liveComposite = composite
                trail.onAdded = { added, image in
                    if composite.frameCombined(total: added) { composite.render(image, context: context) }
                }
            }
        }
        repeatShots = 0
        repeatElapsed = 0
        repeatNextIn = nil
        isRepeating = true
        // One phone hold for the whole run: a timelapse and a star trail need every frame the same size
        // (Design/Phone-Hold.md). Ended in finishRepeat.
        refreshHold()
        beginHoldRun("Repeat")
        UIDevice.current.isBatteryMonitoringEnabled = true
        updateBattery()
        let limits = [settings.limitCount ? "\(settings.count) photos" : nil,
                      settings.limitTime ? "\(settings.minutes) min" : nil].compactMap { $0 }.joined(separator: ", ")
        CaptureDiagnostics.mark("repeat start: every \(settings.interval) s, stop after \(limits), battery stop \(settings.batteryStop)%, timelapse \(settings.timelapse ? "\(settings.timelapseFPS) fps" : "off"), mode \(captureMode.rawValue), delay \(delay)")

        Task { @MainActor in
            let reason = await self.runRepeat(settings: settings, delay: delay, runID: runID)
            self.finishRepeat(runID: runID, reason: reason)
        }
    }

    /// Ends the current run after the shot in progress (any thread). Photos taken are kept.
    func stopRepeat(reason: LocalizedStringResource) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.stopRepeat(reason: reason) }
            return
        }
        guard isRepeating, repeatStopReason == nil else { return }
        repeatStopReason = reason
        CaptureDiagnostics.mark("repeat stop requested: \(reason.english)")
    }

    /// The run loop. Returns why it ended.
    @MainActor
    private func runRepeat(settings: RepeatSettings, delay: Int, runID: Int) async -> LocalizedStringResource {
        if delay > 0 {
            for remaining in stride(from: delay, to: 0, by: -1) {
                if let reason = repeatStopReason { countdown = nil; return reason }
                countdown = remaining
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            countdown = nil
        }
        let start = Date()
        let interval = Double(settings.interval)
        var lastBatteryCheck = Date.distantPast
        var index = 0
        while true {
            // Limits are checked before each shot and once a second while waiting.
            if let reason = repeatStopReason { return reason }
            if settings.limitCount && index >= settings.count { return "\(settings.count) photos taken" }
            let planned = start.addingTimeInterval(Double(index) * interval)
            while true {
                let now = Date()
                repeatElapsed = Int(now.timeIntervalSince(start))
                if let reason = repeatStopReason { repeatNextIn = nil; return reason }
                if settings.limitTime && now.timeIntervalSince(start) >= Double(settings.minutes * 60) {
                    repeatNextIn = nil
                    return "\(settings.minutes) min reached"
                }
                if now.timeIntervalSince(lastBatteryCheck) >= 5 {
                    lastBatteryCheck = now
                    updateBattery()
                    if settings.batteryStop > 0, let battery = batteryPercent, battery <= settings.batteryStop {
                        repeatNextIn = nil
                        return "battery at \(battery)%"
                    }
                }
                let wait = planned.timeIntervalSince(now)
                if wait <= 0 { break }
                repeatNextIn = Int(wait.rounded(.up))
                try? await Task.sleep(nanoseconds: UInt64(min(wait, 0.25) * 1_000_000_000))
            }
            repeatNextIn = nil
            let steadyWait: Double?
            if delay == Self.steadyDelay {
                steadyWait = await waitUntilSteady()
                if let reason = repeatStopReason { return reason }
            } else {
                steadyWait = nil
            }
            index += 1
            repeatShots = index
            let late = Date().timeIntervalSince(planned)
            CaptureDiagnostics.mark(String(format: "repeat shot %d: due +%.1f s, taken +%.1f s (%.1f s late)",
                                           index, planned.timeIntervalSince(start),
                                           Date().timeIntervalSince(start), late))
            if index > 1 && late >= interval {
                log.info("Repeat shot \(index) started \(late, format: .fixed(precision: 1)) s late: the previous shot took longer than the interval")
            }
            var fired = SetupTrigger(kind: .repeatRun, repeatShot: index,
                                     repeatTotal: settings.limitCount ? settings.count : nil,
                                     repeatIntervalSeconds: Double(settings.interval))
            fired.steadyWaitSeconds = steadyWait
            pendingTrigger = fired
            await runCapture(trigger: fired)
            guard repeatRunID == runID else { return "superseded" }
        }
    }

    @MainActor
    private func finishRepeat(runID: Int, reason shownReason: LocalizedStringResource) {
        let reason = shownReason.english
        guard repeatRunID == runID, isRepeating else { return }
        let shots = repeatShots
        let settings = repeatRunSettings
        let frames = repeatFrames
        updateBattery()
        CaptureDiagnostics.mark("repeat finished: \(reason); \(shots) shots, \(frames.count) timelapse frames, battery \(batteryPercent.map { "\($0)%" } ?? "unknown")")
        isRepeating = false
        // The trail photo's crop below is still taken at the run's hold (aspectCropAtPress reads it), then it ends.
        defer { endHoldRun() }
        repeatNextIn = nil
        repeatStopReason = nil
        repeatFrames = []
        // The battery reading stays (the remote's Scope phone ring shows it); monitoring stays on for the warning too.
        let photos: LocalizedStringResource = "\(shots) photos"
        if let trail = trailRun {
            trailRun = nil
            // The setup record (the run's camera settings, Repeat with its shot count and interval) and location,
            // stamped on the trail photo like every other photo (build 5).
            let trailTrigger = SetupTrigger(kind: .repeatRun, repeatTotal: shots, repeatIntervalSeconds: Double(settings.interval))
            var trailSetup = recordSetupInPhotos ? setupRecord(mode: .starTrails, trigger: trailTrigger) : nil
            let trailGeo = captureGeo.snapshot()
            // The trail photo is cropped to the aspect ratio set when the run ends (its timelapse stays whole).
            let trailCrop = aspectCropAtPress("star trails")
            // On the timelapse queue: after every photo has been added, before the timelapse is made.
            trail.queue.async {
                let data = trail.finish()
                let composite = trail.liveComposite as? LiveCompositeSession
                Task { @MainActor in
                    if let composite { self.endLiveComposite(composite, resultMean: nil) }
                    guard let data else {
                        CaptureDiagnostics.mark("star trails: nothing to save (\(trail.added) photos added)", level: .warning)
                        return
                    }
                    trailSetup?.framesTaken = shots
                    trailSetup?.framesUsed = trail.added
                    let stamped = await self.stampCombined(data, record: trailSetup, geo: trailGeo, label: "star trails", crop: trailCrop)
                    let error = await PhotoLibrary.save([stamped.photo])
                    CaptureDiagnostics.mark(error == nil ? "star trails saved (\(trail.added) photos)" : "star trails save failed: \(error ?? "")",
                                            level: error == nil ? .info : .error)
                    if let error {
                        self.warningMonitor.saveFailed("Star trails not saved – \(Self.shownReason(error))")
                    } else if let problem = stamped.problem {
                        self.show("Star trails saved – setup not recorded: \(problem)")
                    }
                }
            }
        }

        guard settings.timelapse else {
            show("Repeat done (\(shownReason)): saved \(photos)")
            return
        }
        guard frames.count >= 2 else {
            show("Repeat done (\(shownReason)): saved \(photos); a timelapse needs at least 2")
            timelapseQueue.async { Self.removeFiles(frames) }
            return
        }
        show("Making timelapse from \(frames.count) photos…")
        let capture = CaptureDiagnostics.beginCapture("timelapse", detail: "\(frames.count) frames")
        let context = timelapseContext
        let fps = settings.timelapseFPS
        var timelapseRecord = setupRecord(mode: .timelapse, framesUsed: frames.count)
        timelapseRecord.repeatTotal = shots
        timelapseRecord.repeatShot = nil
        timelapseRecord.repeatIntervalSeconds = Double(settings.interval)
        let timelapseGeo = captureGeo.snapshot()
        if let timelapseGeo { CaptureDiagnostics.mark("location for the timelapse: \(timelapseGeo.logText)", capture: capture) }
        let timelapseMetadata = (recordSetupInPhotos ? timelapseRecord.quickTimeMetadata : []) + (timelapseGeo?.quickTimeMetadata ?? [])
        // After the frame files queued before it have been written (same serial queue).
        timelapseQueue.async {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("DigiScope-timelapse-\(UUID().uuidString).mov")
            let started = Date()
            let result = Result(catching: { try TimelapseWriter.write(photos: frames, fps: fps, to: url, context: context,
                                                                         metadata: timelapseMetadata,
                                                                         progress: { CaptureDiagnostics.mark($0, capture: capture) }) })
            Self.removeFiles(frames)
            switch result {
            case .success(let video):
                CaptureDiagnostics.mark(String(format: "timelapse written: %d frames, %dx%d %@, %.2f s long, took %.2f s",
                                               video.frames, video.width, video.height, video.codec.rawValue,
                                               video.duration, Date().timeIntervalSince(started)), capture: capture)
                CaptureDiagnostics.keepCopy(of: video.url)
                Task {
                    let error = await PhotoLibrary.saveVideo(video.url, capture: capture, geo: timelapseGeo)
                    CaptureDiagnostics.mark(error == nil ? "timelapse saved" : "timelapse save failed: \(error ?? "")", capture: capture)
                    CaptureDiagnostics.endCapture(capture, outcome: error == nil ? "timelapse saved" : "timelapse not saved: \(error ?? "")",
                                                  level: error == nil ? .info : .error)
                    let length = Int(video.duration.rounded())
                    await MainActor.run {
                        if let error {
                            self.show("Saved \(photos)")
                            self.warningMonitor.saveFailed("Timelapse not saved – \(Self.shownReason(error))")
                        } else {
                            self.show("Saved \(photos) + timelapse (\(RepeatSettings.clock(max(length, 1))))")
                        }
                    }
                }
            case .failure(let error):
                CaptureDiagnostics.mark("timelapse failed: \(error.localizedDescription)", capture: capture)
                CaptureDiagnostics.endCapture(capture, outcome: "timelapse not made: \(error.localizedDescription)", level: .error)
                DispatchQueue.main.async {
                    self.show("Saved \(photos)")
                    self.warningMonitor.saveFailed("Timelapse not made – \((error as? TimelapseWriter.WriterError)?.shownText ?? "\(error.localizedDescription)")")
                }
            }
        }
    }

    /// Keeps a saved photo for the run's timelapse (main). Written to a temporary file on
    /// timelapseQueue, so frames stay on disk, not in memory.
    @MainActor
    func collectTimelapseFrame(_ data: Data) {
        guard isRepeating else { return }
        if let trail = trailRun {
            // Star trails: the photo is lightened into the trail; the timelapse frame is the trail so far.
            var snapshot: URL?
            if repeatRunSettings.timelapse {
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("DigiScope-trail-\(repeatRunID)-\(repeatFrames.count).heic")
                repeatFrames.append(url)
                snapshot = url
            }
            trail.queue.async { trail.add(data, snapshot: snapshot) }
            return
        }
        guard repeatRunSettings.timelapse else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("DigiScope-repeat-\(repeatRunID)-\(repeatFrames.count).heic")
        repeatFrames.append(url)
        timelapseQueue.async {
            do {
                try data.write(to: url)
            } catch {
                self.log.error("Timelapse frame could not be kept: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private static func removeFiles(_ urls: [URL]) {
        for url in urls { try? FileManager.default.removeItem(at: url) }
    }

    func updateBattery() {
        // -diagFakeBattery N also drives the Repeat battery stop, so it can be tested on a
        // charged phone (the stop levels go no higher than 50%).
        let level = CaptureDiagnostics.fakeBattery.map { Float($0) / 100 } ?? UIDevice.current.batteryLevel
        batteryPercent = level >= 0 ? Int((level * 100).rounded()) : nil
    }

    // MARK: - Shutter

    var isBusy: Bool {
        countdown != nil || isWaitingForSteady || isCapturing || savesFull
    }

    /// As many photos are waiting to be saved as the app holds in memory.
    var savesFull: Bool { pendingSaveLoad >= Self.maxPendingSaves }

    /// Why a press is not taken now, for the log (nil: it is taken). ShutterRules.swift, tested on the Mac:
    /// a Single press overlaps a picture still being taken (field test 2026-12-12); Burst and Stack finish
    /// their frames first; only full-size photos waiting to be saved hold the shutter (pendingSaves), not
    /// pre-capture's live frames (Astro device run 2026-12-14).
    private var busyReason: String? {
        ShutterRules.busyReason(countingDown: countdown != nil, waitingForSteady: isWaitingForSteady,
                                capturing: isCapturing, single: captureMode == .single,
                                heldPhotos: pendingSaves, load: pendingSaveLoad, limit: Self.maxPendingSaves)
    }

    /// delay: seconds (0 = now), or CameraModel.steadyDelay to wait until the phone is steady.
    func shutter(delay: Int) {
        // Shutter delay is measured from here (ShutterDelay.swift, SHUTTER_TIMING lines).
        let pressedAt = Self.hostNow()
        lastShutterPress = (Date(), commandSource)
        if recordLocation { captureGeo.wantFreshFix() }
        if mountingBlocks(delay == Self.steadyDelay ? .steady : (delay > 0 ? .timer : .shutter)) {
            pendingTriggerOverride = nil
            return
        }
        if scopeFocusTicket != nil {
            show("Finish the scope focus assistant before shooting")
            return
        }
        if isRecording {
            stopRecording()
            return
        }
        if isLongStacking {
            // The shutter stops a long stack; what was combined is kept and saved.
            MainActor.assumeIsolated { stopLongStack(reason: "stopped from the \(commandSource)") }
            return
        }
        // The shutter during a Lucky or Stack cool-down wait cancels that run (review 2026-12-27).
        if cancelHeavyRunCooldown("shutter from the \(commandSource)") { return }
        if isRepeating {
            // A run is started and stopped only by explicit repeat commands.
            CaptureDiagnostics.mark("shutter ignored: repeat running")
            return
        }
        guard case .running = status else {
            log.info("Shutter press ignored: camera not running")
            CaptureDiagnostics.mark("shutter ignored: camera not running")
            return
        }
        var trigger = pendingTriggerOverride
            ?? SetupTrigger(kind: commandSource == CaptureSource.screenCommandSource ? .shutter
                                : (commandSource == CaptureSource.sideButtonCommandSource ? .volumeButton : .remote))
        pendingTriggerOverride = nil
        // A Burst press during a running burst is kept (one at most) and starts when that burst
        // ends, rather than refused (the remote no longer holds a second press back).
        if captureMode == .burst, isCapturing, delay == 0, !savesFull {
            if burstQueued != nil {
                CaptureDiagnostics.mark("shutter ignored: a burst is already waiting to start")
            } else {
                burstQueued = trigger
                CaptureDiagnostics.mark("burst queued: starts when the current burst ends")
            }
            return
        }
        if let reason = busyReason {
            log.info("Shutter press ignored: \(reason, privacy: .public)")
            CaptureDiagnostics.mark("shutter ignored: \(reason)")
            return
        }
        CaptureDiagnostics.mark("shutter pressed (mode \(captureMode.rawValue), delay \(delay), \(pendingSaves) saving\(isCapturing ? ", overlapping the picture still being taken" : ""))")
        if delay == Self.steadyDelay {
            trigger.kind = .steady
        } else if delay > 0 {
            trigger.kind = .timer
            trigger.timerSeconds = Double(delay)
        }
        // A Single press with the timer off asks the camera now, in this call, before the shot's bookkeeping
        // (Design/Shutter-Delay.md): the task below can wait behind screen work on the main actor (~65 ms in two of five
        // baseline presses, iPhone 12, 2026-12-25). Mounting mode was checked at the top of this call.
        var early: StartedPhoto?
        var earlyRaw: RawRule.Plan?
        #if !targetEnvironment(simulator)
        // Only a plain Single (build 13 merge): a Long exposure (J3) and a bracket (J13) take their own captures, so a
        // photo asked here would be a stray one.
        if ShutterDelay.asksAtPress(single: captureMode == .single, delay: delay, cameraPaused: cameraPausedReason != nil),
           MainActor.assumeIsolated({ longExposurePlan() == nil && !bracket.isOn }) {
            let clock = ShutterDelay.Clock(reference: "press", exposure: exposureKindForTiming, start: pressedAt)
            let fast = fastShutter
            // J15: the RAW plan (kind, zoom, storage) and Full resolution decided here, so the photo asked at the press is
            // the one runCapture saves (it reuses this plan).
            let asked = MainActor.assumeIsolated { () -> (StartedPhoto, RawRule.Plan) in
                let shotKind: RawShot = isRepeating ? .repeatSingle : .single
                let plan = rawPlanNow(shotKind)
                let full = fullResolutionNow(shotKind)
                return (beginPhoto(raw: plan.inCapture != nil, fast: fast, rawKind: plan.inCapture ?? .bayer, full: full,
                                   timing: clock), plan)
            }
            early = asked.0
            earlyRaw = asked.1
        }
        #endif
        let started = early
        let startedRaw = earlyRaw
        // What the press saw, read here and not when the capture task runs (build 13 leftovers, 2026-12-31): that task
        // can wait behind an earlier capture. R12 (remote): shutter, haze High, shutter arrived within 4 ms, and both photos
        // were taken with High because the first task ran after the change. And pre-capture's window ended when the task
        // ran, up to 1.23 s after the press (C05-precapture), so it saved frames from after the press as "before" it.
        // Timer and Steady keep reading them at the shot (the photo is taken then).
        let pictureAtPress: PictureSettings? = delay == 0 ? picture : nil
        let preCaptureAtPress = delay == 0 && (captureMode == .single || captureMode == .burst)
            ? preCaptureTake(at: pressedAt) : nil
        Task { @MainActor in
            if delay == Self.steadyDelay {
                trigger.steadyWaitSeconds = await waitUntilSteady()
            } else if delay > 0 {
                for remaining in stride(from: delay, to: 0, by: -1) {
                    countdown = remaining
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
                countdown = nil
            }
            if captureMode == .video {
                startRecording(trigger: trigger)
            } else {
                // Timer off: measured from the press; after a timer or Steady wait, from the shot's start.
                await runCapture(trigger: trigger, pressedAt: delay == 0 ? pressedAt : nil, early: started, earlyRaw: startedRaw,
                                 pictureAtPress: pictureAtPress, preCaptureAtPress: preCaptureAtPress)
            }
        }
    }

    /// Pre-capture frames claimed and fetched at the press (`PreCaptureAtPress`).
    struct PreCaptureAtPress {
        let press: Double
        let window: (from: Double, to: Double)
        let frames: Task<[KeptFrame], Never>
    }

    /// At a photo press with pre-capture on: claims the window ending at the press and starts fetching its frames from the
    /// ring at once (off the main actor), so a capture task that starts late still saves the frames from before the press.
    /// The ring keeps only the pre-capture length, so fetching later could also find them gone. nil: pre-capture off.
    private func preCaptureTake(at press: Double) -> PreCaptureAtPress? {
        let seconds = refreshFrameSettings().preCapture
        guard seconds > 0 else { return nil }
        let window = preCaptureClaims.claim(now: press, duration: seconds)
        let collector = frameCollector, queue = frameQueue
        let frames = Task.detached { await collector.preCapture(from: window.from, to: window.to, on: queue) }
        return PreCaptureAtPress(press: press, window: window, frames: frames)
    }

    /// The host clock in seconds (the clock AVFoundation's frame times convert to), for SHUTTER_TIMING.
    static func hostNow() -> Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    /// The exposure as the SHUTTER_TIMING line names it (manual exposure loses zero shutter lag).
    var exposureKindForTiming: String { isManualExposure ? "manual" : (isExposureLocked ? "locked" : "auto") }

    /// Waits until the motion sensors report the phone has been still for 0.6 s (max 15 s).
    /// Uses the shared motion feed (handleMotion resumes the waiter).
    @MainActor
    private func waitUntilSteady() async -> Double? {
        guard motionMonitor.isAvailable else {
            show("No motion sensor; shooting now")
            return nil
        }
        isWaitingForSteady = true
        defer { isWaitingForSteady = false }
        steadyWaitID += 1
        let waitID = steadyWaitID
        let waitStarted = Date()
        let settled = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            steadyWaiter = continuation
            // Already calm (sensors and picture): resumes at once.
            resumeSteadyIfCalm(Date())
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if self.steadyWaitID == waitID, let waiter = self.steadyWaiter {
                    self.steadyWaiter = nil
                    waiter.resume(returning: false)
                }
            }
        }
        let waited = Date().timeIntervalSince(waitStarted)
        if settled {
            CaptureDiagnostics.mark(String(format: "steady: waited %.1f s", waited))
        } else {
            let sensorsCalm = calmSince.map { Date().timeIntervalSince($0) >= Self.steadyHold } ?? false
            CaptureDiagnostics.mark(String(format: "steady: gave up after 15 s; sensors %@ (%@), picture %@ (%.1f photo px/s at 1/%.0f s)",
                                           sensorLevel.rawValue, sensorsCalm ? "calm" : "not calm",
                                           pictureLevel?.rawValue ?? "not measured", recentPictureSpeed.map(\.1).max() ?? -1,
                                           1 / max(exposureDuration, 1e-6)))
            show(sensorsCalm && pictureLevel != nil
                 ? "Picture never fully steady; shot anyway"
                 : "Never fully steady; shot anyway")
        }
        return waited
    }

    @MainActor
    /// `early`: the Single photo the press already asked for (shutter(delay:), Design/Shutter-Delay.md); nil: asked here.
    /// `earlyRaw`: the J15 RAW plan that photo was asked with.
    /// `pictureAtPress`, `preCaptureAtPress`: the picture adjustments and pre-capture frames as at the press (shutter(delay:)).
    private func runCapture(trigger: SetupTrigger, pressedAt: Double? = nil, early: StartedPhoto? = nil,
                            earlyRaw: RawRule.Plan? = nil, pictureAtPress: PictureSettings? = nil,
                            preCaptureAtPress: PreCaptureAtPress? = nil) async {
        #if targetEnvironment(simulator)
        // No camera in the Simulator (used for layout checks, including a Repeat run's status).
        show("No camera in the Simulator")
        return
        #endif
        // A timer or Steady wait started before mounting mode, a queued burst or a Repeat shot ends here.
        if mountingBlocks(.capture(captureMode.rawValue, trigger.kind.rawValue), source: Self.captureSource(of: trigger)) {
            burstQueued = nil
            // Should never happen: the press checked mounting mode in the same call that asked the camera.
            if early != nil { CaptureDiagnostics.mark("photo asked at the press dropped: mounting mode came on before its shot", level: .error) }
            return
        }
        if let paused = cameraPausedReason {
            if early != nil { CaptureDiagnostics.mark("photo asked at the press dropped: camera paused before its shot", level: .error) }
            CaptureDiagnostics.mark("shot not taken: camera paused (\(paused))", level: .error)
            show("Camera paused – shot not taken")
            return
        }
        // Shutter delay per photo (ShutterDelay.swift): from the press, or from here after a timer, Steady, Repeat or trigger.
        let timing = ShutterDelay.Clock(reference: pressedAt != nil ? "press" : "shot start", exposure: exposureKindForTiming,
                                         start: pressedAt ?? Self.hostNow())
        // Every capture path asks "When I move" for a fresh fix, Repeat and the motion trigger too, not only the shutter
        // (review 2026-12-27); a press without a fix good for a photo also waits for it when saved (shotGeo/resolve).
        if recordLocation { captureGeo.wantFreshFix() }
        isCapturing = true
        // "fired by": what started it (Shutter, VolumeButton, Remote, Timer, Steady, MotionTrigger, Repeat), so a photo
        // nobody meant to take can be traced (the iPhone 13 while being mounted, 2026-12-26).
        let captureID = CaptureDiagnostics.beginCapture(captureMode.rawValue.lowercased(),
                                                        detail: "RAW \(rawEnabled ? "on" : "off"), zoom \(String(format: "%.2f", zoom)), mode \(scopeMode.rawValue), lens \(activeLens.rawValue), fired by \(trigger.kind.rawValue)")
        var outcome = "taken"
        defer {
            isCapturing = false
            burstProgress = nil
            shotsTaken += 1
            CaptureDiagnostics.endCapture(captureID, outcome: outcome, level: outcome == "taken" ? .info : .error)
            if let queued = burstQueued {
                burstQueued = nil
                CaptureDiagnostics.mark("burst queued: starting now")
                Task { @MainActor in
                    self.pendingTriggerOverride = queued
                    self.shutter(delay: 0)
                }
            }
        }
        // The picture adjustments in force at the press (or at the shot after a timer or Steady), not when it is saved.
        let adjustments = pictureAtPress ?? picture
        CaptureDiagnostics.mark("shot \(shotsTaken + 1) (\(captureMode.rawValue)) taken with picture \(adjustments.logText)")
        if let pictureAtPress, pictureAtPress != picture {
            CaptureDiagnostics.mark(String(format: "picture changed between the press and the shot's start (%.0f ms; now %@): this shot keeps the press's %@",
                                           ((Self.hostNow() - (pressedAt ?? Self.hostNow())) * 1000), picture.logText, pictureAtPress.logText))
        }
        // The shot's own settings for an assistant's picture tools (ShotRecords.swift), before anything can change them.
        if captureMode != .video {
            ShotHistory.shared.begin(number: shotsTaken + 1, state: snapshot, picture: adjustments.logText)
        }
        // Likewise the setup record (what fired it, framing, camera, adjustments): saving runs behind the
        // shutter, so a later press or a settings change must not end up in this photo's record. Each
        // photo's own shutter time and movement are added when it is saved.
        let fast = refreshFrameSettings()
        let burstPlan = burst
        let highSpeed = captureMode == .burst && fast.highSpeed
        let setup = recordSetupInPhotos && (captureMode == .single || captureMode == .burst)
            ? setupRecord(mode: captureMode == .burst ? (highSpeed ? .highSpeedBurst : .burst) : .single,
                          framesTaken: captureMode == .burst ? burstPlan.shots : nil, trigger: trigger)
            : nil
        // Photos' aspect ratio as at the press (AspectRatioCapture.swift): applied when they are saved.
        let crop = aspectCropAtPress(captureMode == .single || captureMode == .burst ? "\(captureMode.rawValue.lowercased())" : nil)
        // The phone hold at the press (logged by aspectCropAtPress): photos made from the live picture are turned to it.
        let pressHold = captureHoldAngle
        // Where and which way at the press, for photos made from the live picture (pre-capture, high-speed
        // burst). Camera photos take their own snapshot when the camera is asked (takePhoto).
        // "When I move" without a fix good for a photo at the press: bound when the photos are saved (resolve; no wait
        // on the main thread), review 2026-12-27.
        let frameShot = (captureMode == .single || captureMode == .burst) && (fast.preCapture > 0 || highSpeed)
            ? captureGeo.shotGeo() : nil
        if let frameGeo = frameShot?.geo {
            CaptureDiagnostics.mark("location for live-picture photos: \(frameGeo.logText)\(frameShot?.pending == true ? " (waiting for a fresh fix)" : "")")
        }
        // Pre-capture: the frames kept from just before now (the press, or the motion trigger firing),
        // saved first, as they come first in time.
        if fast.preCapture > 0, captureMode == .single || captureMode == .burst {
            let started = CMClockGetTime(CMClockGetHostTimeClock()).seconds
            // Only frames no earlier press took: the window is claimed before the fetch is awaited, so two presses 1 ms
            // apart (from the remote) never get the same frames. A press claimed and fetched it already (shutter(delay:)),
            // ending at the press; a timer, Steady, Repeat or trigger shot claims it here, ending now.
            let now: Double
            let window: (from: Double, to: Double)
            let before: [KeptFrame]
            if let atPress = preCaptureAtPress {
                now = atPress.press
                window = atPress.window
                before = await atPress.frames.value
            } else {
                now = started
                window = preCaptureClaims.claim(now: now, duration: fast.preCapture)
                before = await frameCollector.preCapture(from: window.from, to: window.to, on: frameQueue)
            }
            let earliest = window.from
            let sharedWindow = earliest > now - fast.preCapture
            CaptureDiagnostics.mark(String(format: "pre-capture: %d frames from the last %.1f s%@%@%@", before.count, fast.preCapture,
                                           before.first.map { String(format: " (oldest %.2f s before)", now - $0.time) } ?? "",
                                           sharedWindow ? String(format: "; frames before %.2f s ago already saved with the previous press", now - earliest) : "",
                                           preCaptureAtPress != nil
                                               ? String(format: "; window ends at the press, newest %@, capture started %.2f s after the press",
                                                        before.last.map { String(format: "%.2f s before it", now - $0.time) } ?? "none",
                                                        started - now)
                                               : "; window ends at the shot's start"))
            if !before.isEmpty {
                let preSetup = recordSetupInPhotos ? setupRecord(mode: .preCapture, framesTaken: before.count, trigger: trigger) : nil
                await queueSave("pre-capture", photos: before.count, kind: .preCaptureFrames) {
                    await self.savePreCapture(before, adjustments: adjustments, setup: preSetup,
                                              geo: frameShot.flatMap { self.captureGeo.resolve($0) }, crop: crop, hold: pressHold)
                }
            }
        }
        // Sharpest from before the press (J11): Burst, or Single with Fast shutter. Not again when pre-capture saved them all.
        if preCaptureBestOn.withLock({ $0 }), captureMode == .burst || (captureMode == .single && fastShutter) {
            let press = CMClockGetTime(CMClockGetHostTimeClock()).seconds
            let alsoAll = fast.preCapture > 0
            let bestGeo = frameShot ?? captureGeo.shotGeo()
            let bestSetup = recordSetupInPhotos ? setupRecord(mode: .preCaptureSharpest, framesTaken: nil, trigger: trigger) : nil
            Task { @MainActor in
                await self.savePreCaptureSharpest(press: press, alsoSavedAll: alsoAll, adjustments: adjustments, setup: bestSetup,
                                                  geo: self.captureGeo.resolve(bestGeo), crop: crop, hold: pressHold)
            }
        }
        do {
            switch captureMode {
            case .video:
                // Recording is started by shutter(), not here.
                break
            case .stack:
                try await heavyRun("Stack") { try await runStack(trigger: trigger) }
            case .burst where highSpeed:
                try await runHighSpeedBurst(plan: burstPlan, adjustments: adjustments, setup: setup,
                                            geo: frameShot.flatMap { captureGeo.resolve($0) }, crop: crop, hold: pressHold)
            case .lucky:
                try await heavyRun("Lucky") { await runLucky(trigger: trigger) }
            case .burst:
                // Each frame is started as soon as the sensor has taken the one before it;
                // their processing overlaps, and the shutter is free once the last is taken.
                // Settings read once: a change during the burst applies to the next one.
                let plan = burstPlan
                CaptureDiagnostics.mark("burst start: \(plan.summary), \(plan.saved) to save")
                // J15: RAW in each frame (up to 10 frames; Bayer at 1x only, ProRAW at any zoom). RAW frames never
                // overlap, so a RAW burst is slower; the log's rate line shows it.
                let burstRaw = rawPlanNow(.burst, burstShots: plan.shots)
                switch burstRaw.skipped {
                case .burstTooLong?: show("Burst without RAW: RAW in bursts of up to 10 photos")
                case .zoomedBurst?: show("Burst without RAW: RAW needs 1× zoom in Burst")
                case .lowStorage?: show("Burst without RAW: storage low")
                default: break
                }
                let burstStarted = Date()
                var frames: [Task<CapturedPhoto, Error>] = []
                for i in 1...plan.shots {
                    burstProgress = i
                    frames.append(await startPhoto(raw: burstRaw.inCapture != nil, fast: true, rawKind: burstRaw.inCapture ?? .bayer,
                                                   timing: timing))
                }
                burstProgress = nil
                CaptureDiagnostics.mark(String(format: "burst taken: %d frames in %.2f s (%.1f per second)", frames.count,
                                               Date().timeIntervalSince(burstStarted),
                                               Double(frames.count) / max(Date().timeIntervalSince(burstStarted), 0.001)))
                // Counted in the save queue as the photos it will save (memory bound).
                await queueSave("burst", photos: plan.saved, raw: burstRaw.inCapture != nil) {
                    var shots: [CapturedPhoto] = []
                    for frame in frames {
                        do {
                            shots.append(try await frame.value)
                        } catch {
                            self.log.error("Burst frame failed: \(error.localizedDescription, privacy: .public)")
                            CaptureDiagnostics.mark("burst frame failed: \(error.localizedDescription)")
                        }
                    }
                    guard !shots.isEmpty else {
                        self.show("Capture failed: no burst frames")
                        return
                    }
                    CaptureDiagnostics.mark("burst frames ready: \(shots.count) of \(plan.shots)")
                    if plan.keepsAll {
                        await self.finishAndSave(shots, adjustments: adjustments, setup: setup,
                                                 success: "Saved all \(shots.count) of \(plan.shots)", crop: crop)
                        return
                    }
                    self.show("Picking the sharpest…")
                    let context = self.processingContext
                    let ranked = await Task.detached(priority: .userInitiated) { () -> [CapturedPhoto] in
                        let scored = shots.map { shot in
                            let sharpness = shot.processed.map { PhotoTools.sharpness($0, context: context) } ?? 0
                            return (shot: shot, sharpness: sharpness, score: Self.motionAdjusted(sharpness, moved: shot.moved))
                        }
                        Self.logRanking("burst", scored, keep: plan.keep)
                        let order = scored.indices.sorted { scored[$0].score > scored[$1].score }
                        // Each frame's score and whether it was kept, with a thumbnail (assistant picture tools).
                        let keptFrames = Set(order.prefix(plan.keep))
                        ShotHistory.shared.frames(
                            scored.indices.map { FrameInfo(frame: $0 + 1, score: scored[$0].score, motionPeak: scored[$0].shot.motionPeak,
                                                           kept: keptFrames.contains($0)) },
                            thumbnails: scored.compactMap { $0.shot.processed.flatMap { ShotHistory.thumbnail($0, context: context) } })
                        return order.map { scored[$0].shot }
                    }.value
                    let kept = Array(ranked.prefix(plan.keep))
                    await self.finishAndSave(kept, adjustments: adjustments, setup: setup,
                                             success: "Saved sharpest \(kept.count) of \(plan.shots)", crop: crop)
                }
            case .single where longExposurePlan() != nil:
                // Beyond the camera's longest shutter (J3): frames at that longest, averaged by the long stack. Ahead of
                // the bracket: a shutter past the camera's longest cannot be bracketed by the camera.
                let plan = longExposurePlan()!
                try await heavyRun("Long exposure") { await runLongStack(trigger: trigger, longExposure: plan) }
            case .single where bracket.isOn:
                // Exposure bracketing (Design/Bracketing.md): each photo of the bracket saved on its own.
                try await runBracket(bracket, adjustments: adjustments, setup: setup, crop: crop)
            case .single where bracket.isFocusOn:
                // Focus bracketing (E14, Design/Focus-Bracketing.md): near to far around the focus now, each saved on its own.
                try await runFocusBracket(bracket.focusShots ?? 3, adjustments: adjustments, setup: setup, crop: crop)
            case .single:
                let rawWanted = rawEnabled
                // Fast shutter: speed over quality (iOS ignores the choice with RAW, see photoSettings).
                let fast = fastShutter
                CaptureDiagnostics.mark("single: \(fast ? "fast shutter (speed)" : "quality")\(fast && rawWanted ? ", RAW on so iOS uses its RAW pipeline" : "")")
                // J15: the RAW plan (kind, zoom, storage) and Full resolution for this shot; a photo asked at the press
                // (shutter(delay:), Design/Shutter-Delay.md) was asked with its plan already.
                let shotKind: RawShot = isRepeating ? .repeatSingle : .single
                let singleRaw: RawRule.Plan
                let photo: Task<CapturedPhoto, Error>
                if let early, let earlyRaw {
                    // The shutter is free once the sensor has taken it, as below.
                    singleRaw = earlyRaw
                    await early.taken.wait()
                    photo = early.task
                } else {
                    singleRaw = rawPlanNow(shotKind)
                    let full = fullResolutionNow(shotKind)
                    photo = await startPhoto(raw: singleRaw.inCapture != nil, fast: fast, rawKind: singleRaw.inCapture ?? .bayer,
                                             full: full, timing: timing)
                }
                // Zoomed with Bayer RAW: the whole sensor's RAW right after, once the photo is in (the shutter is held
                // until then, so the next photo is never taken during the moment at 1x).
                var sensorRaw: Data?
                if singleRaw.sensorFrameAfter {
                    _ = await photo.result
                    sensorRaw = await takeSensorRaw()
                }
                let wholeSensorRaw = sensorRaw
                await queueSave("single", raw: singleRaw.inCapture != nil || wholeSensorRaw != nil) {
                    var shot: CapturedPhoto
                    do {
                        shot = try await photo.value
                        if let wholeSensorRaw {
                            shot.raw = wholeSensorRaw
                            shot.rawKind = .bayer
                            shot.rawNote = "whole sensor at 1x, taken right after the zoomed photo"
                        }
                    } catch {
                        self.log.error("Capture failed: \(error.localizedDescription, privacy: .public)")
                        CaptureDiagnostics.mark("single photo not saved: \(error.localizedDescription)")
                        // Sticky on both phones: a lost photo must not pass unnoticed.
                        self.warningMonitor.saveFailed("Photo not saved – \(error.localizedDescription)")
                        return
                    }
                    ShotHistory.shared.motion(peak: shot.motionPeak, moved: shot.moved)
                    let success: LocalizedStringResource = !rawWanted ? "Saved to Photos"
                        : wholeSensorRaw != nil && shot.raw != nil ? "Saved photo + RAW of the whole sensor (1×)"
                        : shot.raw != nil ? "Saved photo + RAW"
                        : singleRaw.skipped == .lowStorage ? "Saved photo – no RAW: storage low"
                        : "Saved photo – no RAW: RAW needs 1× zoom"
                    await self.finishAndSave([shot], adjustments: adjustments, setup: setup, success: shot.moved
                                             ? "Moved during the shot – may be blurred" : success, crop: crop)
                }
            }
        } catch is HeavyRunCancelled {
            outcome = "cancelled during its cool-down wait"
            show("Run cancelled")
        } catch {
            log.error("Capture failed: \(error.localizedDescription, privacy: .public)")
            let nsError = error as NSError
            outcome = "failed: \(nsError.domain) \(nsError.code) \(error.localizedDescription)"
            show("Capture failed: \(error.localizedDescription)")
        }
    }

    /// Stack: takes stackCount frames with focus, exposure and white balance held, combines the
    /// sharpest stackKeep (aligned and averaged), applies the picture adjustments, saves one photo.
    @MainActor
    private func runStack(trigger: SetupTrigger) async throws {
        if (CaptureDiagnostics.stackFrames ?? stackFrames) > Self.stackCount {
            await runLongStack(trigger: trigger)
            return
        }
        CaptureDiagnostics.mark("stack start")
        // Photos' aspect ratio as at the press: the combined photo is cropped when it is saved (AspectRatioCapture.swift).
        let stackCrop = aspectCropAtPress("stack")
        // Every frame at one phone hold (Design/Phone-Hold.md); a Repeat run already keeps its own.
        let ownHoldRun = holdForRun.withLock { $0 } == nil
        if ownHoldRun { beginHoldRun("stack") }
        defer { if ownHoldRun { endHoldRun() } }
        let stackHold = captureHoldAngle
        warningMonitor.checkStorage()
        // J15: with RAW on, the combined result is saved as a 16-bit TIFF too (storage allowing).
        let wantsTIFF = rawPlanNow(.stack).stackTIFF
        let held = await holdCameraSettings()
        CaptureDiagnostics.mark("settings held")
        var shots: [CapturedPhoto] = []
        // When each photo was asked for (seconds): the stack's drift line is fitted over these, so uneven gaps between
        // photos don't bend a linear drift (independent review M3). The request moment stands in for the exposure: the
        // photos are taken one after another with the same settings, so the delay to the exposure is about constant.
        var takenAt: [Double] = []
        // Watch it build up (J18, LiveComposite.swift): a preview-size mean of the frames taken so far (not yet lined
        // up), about once a second; Stop and keep combines the frames taken (at least 2).
        let composite = beginLiveComposite(.stack)
        let previewMean = StackPreviewMean(context: processingContext)
        do {
            for i in 1...Self.stackCount {
                if composite.isStopAsked, shots.count >= 2 {
                    CaptureDiagnostics.mark("stack stopped early: Stop and keep after \(shots.count) of \(Self.stackCount) frames")
                    break
                }
                burstProgress = i
                let asked = CACurrentMediaTime()
                let shot = try await takePhoto(raw: false, fast: true)
                shots.append(shot)
                takenAt.append(asked)
                if let data = shot.processed { previewMean.add(data, composite: composite) }
                CaptureDiagnostics.mark("frame \(i) done")
            }
        } catch {
            await previewMean.drain()
            endLiveComposite(composite, resultMean: nil)
            restoreCameraSettings(held)
            throw error
        }
        await previewMean.drain()
        endLiveComposite(composite, resultMean: nil)
        restoreCameraSettings(held)
        burstProgress = nil
        let takenCount = shots.count

        let withData = shots.filter { $0.processed != nil }
        let stackTimes = zip(shots, takenAt).filter { $0.0.processed != nil }.map(\.1)
        let frames = withData.compactMap(\.processed)
        let moved = withData.map(\.moved)
        let peaks = withData.map(\.motionPeak)
        CaptureDiagnostics.mark("combining start (\(moved.filter { $0 }.count) frames moved)")
        show("Combining \(min(Self.stackKeep, frames.count)) frames…")
        let settings = picture
        let context = processingContext
        let sink = reviewSink
        let dark = darkForStack()
        let (shutter, sensitivity) = (exposureDuration, iso)
        // One setup record per frame (main); the reference frame's is stamped on the result.
        let records0 = recordSetupInPhotos ? withData.map {
            setupRecord(mode: .stack, shot: $0, framesTaken: takenCount, trigger: trigger)
        } : []
        // The whole lists under other names, so the size check below can keep the frames of one size under the old ones.
        let (withDataAll, framesAll, peaksAll, stackTimesAll, records0All) = (withData, frames, peaks, stackTimes, records0)
        // Lined up over the whole frame (no eyepiece circle found in the frames): with none seen live this session either,
        // the save message says so in Scope (operator 2027-01-01).
        let stackWholeFrame = OSAllocatedUnfairLock(initialState: false)
        let outcome = await Task.detached(priority: .userInitiated) { () -> (data: Data?, used: Int, dropped: Int, setupProblem: String?, geo: CaptureGeo?, native: Data?, tiff: Data?, name: String?) in
            let decodedAll = framesAll.compactMap { PhotoTools.uprightImage($0) }
            guard decodedAll.count == framesAll.count else { return (nil, 0, 0, nil, nil, nil, nil, nil) }
            // Size check (Design/Phone-Hold.md): a frame of another size than the first (the phone turned mid-run) is
            // left out and logged, as long stack and trails do; the stack crops to the first frame's size.
            let sizes = decodedAll.map { (Int($0.extent.width), Int($0.extent.height)) }
            let same = PhotoStacker.sameSizeIndices(sizes)
            for k in decodedAll.indices where !same.contains(k) {
                CaptureDiagnostics.mark("stack frame \(k + 1): skipped (size \(sizes[k].0)x\(sizes[k].1), the first frame's \(sizes[0].0)x\(sizes[0].1)) [PHONE_HOLD]",
                                        level: .warning)
            }
            let decoded = same.map { decodedAll[$0] }
            let withData = same.map { withDataAll[$0] }
            let frames = same.map { framesAll[$0] }
            let peaks = same.map { peaksAll[$0] }
            let stackTimes = stackTimesAll.count == decodedAll.count ? same.map { stackTimesAll[$0] } : stackTimesAll
            let records0 = records0All.count == decodedAll.count ? same.map { records0All[$0] } : records0All
            // Dark frames (build 5) subtracted when shutter, ISO, size and hold match (audit D3).
            let images = Self.applyDark(decoded, dark: dark, exposure: shutter, iso: sensitivity, hold: stackHold, context: context)
            // The Lucky measure inside the eyepiece circle (brightness-normalised; research review recommendation 8),
            // on the decoded frames the stack combines. The circle is found once, on the first frame.
            let circle = images.first.flatMap { FrameAlignment.circle(in: $0, context: context) }
            let scored = withData.indices.map { k in
                let sharpness = FrameAlignment.sharpness(images[k], context: context, circle: .some(circle))
                return (shot: withData[k], sharpness: sharpness, score: Self.motionAdjusted(sharpness, moved: withData[k].moved))
            }
            Self.logRanking("stack", scored, keep: Self.stackKeep)
            let scores = scored.map(\.score)
            // Each frame's score and whether it was among the sharpest combined, with a thumbnail (assistant tools).
            let combined = Set(scores.enumerated().sorted { $0.element > $1.element }.prefix(Self.stackKeep).map(\.offset))
            ShotHistory.shared.frames(
                scores.enumerated().map { FrameInfo(frame: $0.offset + 1, score: $0.element, motionPeak: peaks[$0.offset], kept: combined.contains($0.offset)) },
                thumbnails: frames.compactMap { ShotHistory.thumbnail($0, context: context) })
            // A frame that does not line up is replaced by the next sharpest (plan B6); matches off the drift line
            // through the others are left out.
            guard let result = PhotoStacker.stack(images, scores: scores, keep: Self.stackKeep, times: stackTimes, context: context)
            else { return (nil, 0, 0, nil, nil, nil, nil, nil) }
            stackWholeFrame.withLock { $0 = result.circle == nil }
            CaptureDiagnostics.mark("stack lined up:\(result.used) of \(Self.stackKeep) wanted, from spares \(result.fromSpares), off the drift line \(result.offLine), dropped \(result.dropped), \(result.circle.map { String(format: "inside the eyepiece circle r %.0f px", $0.radius) } ?? "whole frame (no ring)")")
            for r in result.records { CaptureDiagnostics.mark("stack align \(r.line)") }
            CaptureDiagnostics.mark("stack align summary: fine window \(result.windowPlacement); times \(stackTimes.count == images.count ? "photo times" : "order taken"); \(FrameAlignment.Record.psrMargin(result.records))")
            let adjusted = PictureFilter.apply(result.image, settings: settings, context: context)
            var data = PhotoTools.encode(adjusted, likeOriginal: frames[result.reference], context: context)
            // The whole picture, for a Repeat timelapse (photos only are cropped to the aspect ratio).
            let native = data
            // J15: the 16-bit TIFF from the same floating-point result (whole, like RAW), before 8-bit encoding.
            let tiffStarted = CACurrentMediaTime()
            let tiff = wantsTIFF ? StackTIFF.encode(adjusted, likeOriginal: frames[result.reference], context: context) : nil
            if wantsTIFF {
                CaptureDiagnostics.mark(tiff.map { String(format: "stack 16-bit TIFF: %@ in %.0f ms", LargeFileGuard.megabytes(Int64($0.count)),
                                                          (CACurrentMediaTime() - tiffStarted) * 1000) } ?? "stack 16-bit TIFF could not be made",
                                        level: tiff == nil ? .error : .info)
            }
            var name: String?
            // One place, before saving: every save path gets the stamped bytes.
            var setupProblem: String?
            // The reference frame's location (PhotoTools.encode keeps its EXIF GPS) and setup record.
            if let encoded = data {
                var records: [SetupRecord] = []
                if result.reference < records0.count {
                    var record = records0[result.reference]
                    record.framesUsed = result.used
                    records = [record]
                }
                var photo = CapturedPhoto(processed: encoded, raw: nil)
                photo.geo = withData[result.reference].geo
                let stamped = Self.stampSetup([photo], records: records, crop: stackCrop)
                data = stamped.shots[0].processed
                name = stamped.shots[0].photoName
                setupProblem = stamped.problems.first
            }
            if let data, let review = PhotoTools.reviewPayload(data, context: context) {
                ShotHistory.shared.review(review)
                sink?(review)
            }
            return (data, result.used, takenCount - result.used, setupProblem, withData[result.reference].geo, native, tiff, name)
        }.value
        guard let data = outcome.data else {
            log.error("Stack failed: frames could not be decoded or combined (\(frames.count, privacy: .public) frames)")
            CaptureDiagnostics.mark("stack failed: \(frames.count) frames could not be decoded or combined")
            show("Stack failed: the frames could not be combined")
            return
        }
        CaptureDiagnostics.mark("combining done")
        var stacked = CapturedPhoto(processed: data, raw: nil)
        stacked.geo = outcome.geo
        // The name given when its setup was stamped (the record inside says it), so the save does not take a new one.
        stacked.photoName = outcome.name
        let saveError = await PhotoLibrary.save([stacked])
        CaptureDiagnostics.mark(saveError == nil ? "stack saved" : "stack save failed: \(saveError ?? "")")
        if saveError == nil, let tiff = outcome.tiff {
            await saveStackTIFF(tiff, photoName: outcome.name, geo: outcome.geo)
        }
        if let saveError {
            warningMonitor.saveFailed("Stack photo not saved – \(Self.shownReason(saveError))")
        } else {
            collectTimelapseFrame(outcome.native ?? data)
            // The stack keeps its sharpest (stackCount - 3) frames; fewer than half of those lining up is worth saying.
            let intended = Self.stackCount - 3
            let few = FewFramesLinedUp.isFew(used: outcome.used, intended: intended)
            if few {
                CaptureDiagnostics.mark("stack WARNING: only \(outcome.used) of \(intended) frames lined up (the view moved or too little detail); person told",
                                        level: .warning)
            }
            let saved: LocalizedStringResource = few
                ? "Saved stack of only \(outcome.used) frames: the rest didn't line up (the view moved, or too little detail)."
                : "Saved stack of \(outcome.used) (\(outcome.dropped) dropped)"
            if let problem = outcome.setupProblem { show("\(saved) – setup not recorded: \(problem)") } else {
                showSaved(saved, noTelescope: noTelescopeSaveNote(wholeFrame: stackWholeFrame.withLock { $0 }), label: "stack")
            }
        }
    }

    /// J15: Stack's 16-bit TIFF as its own Photos item, named after the stack photo with "_16bit". A failure is shown as a
    /// warning but never touches the stack photo, which is already saved.
    @MainActor
    func saveStackTIFF(_ tiff: Data, photoName: String?, geo: CaptureGeo?) async {
        var item = CapturedPhoto(processed: tiff, raw: nil)
        item.isTIFF16 = true
        item.geo = geo
        item.photoName = photoName.map { $0 + "_16bit" }
        let error = await PhotoLibrary.save([item])
        CaptureDiagnostics.mark(error == nil ? "stack 16-bit TIFF saved (\(LargeFileGuard.megabytes(Int64(tiff.count))))"
                                             : "stack 16-bit TIFF save failed: \(error ?? "")", level: error == nil ? .info : .error)
        if let error { warningMonitor.saveFailed("16-bit TIFF not saved – \(Self.shownReason(error))") }
    }

    /// Sharpness score used to rank burst and stack frames: halved for frames taken while the phone
    /// moved (sensors) or the picture moved enough to blur them at their shutter speed.
    static func motionAdjusted(_ sharpness: Float, moved: Bool) -> Float {
        moved ? sharpness * 0.5 : sharpness
    }

    /// One log line per frame: sharpness, both movement signals, score, rank, kept or not. On the
    /// 2026-12-11 railing test the frames' sharpness differed by only 0.6%, so the movement signals
    /// are what separate a blurred frame; this shows which one did.
    static func logRanking(_ what: String, _ scored: [(shot: CapturedPhoto, sharpness: Float, score: Float)], keep: Int) {
        let rank = scored.indices.sorted { scored[$0].score > scored[$1].score }
        for (place, i) in rank.enumerated() {
            let s = scored[i].shot
            CaptureDiagnostics.mark(String(format: "%@ frame %d: rank %d%@, sharpness %.5f, score %.5f, sensors %.3f rad/s%@, picture %@%@",
                                           what, i + 1, place + 1, place < keep ? " KEPT" : "", scored[i].sharpness,
                                           scored[i].score, s.motionPeak,
                                           s.motionPeak > MotionMonitor.movedRotation ? " (moved)" : "",
                                           s.pictureSpeed.map { String(format: "%.1f photo px/s, blur %.2f px at 1/%.0f s", $0, s.pictureBlur ?? 0, 1 / max(s.exposureSeconds, 1e-6)) } ?? "not measured",
                                           s.pictureMoved ? " (moved)" : ""))
        }
    }

    /// Focus, exposure and white balance modes before a stack, so they can be restored.
    struct HeldModes {
        var focus: AVCaptureDevice.FocusMode
        var exposure: AVCaptureDevice.ExposureMode
        var whiteBalance: AVCaptureDevice.WhiteBalanceMode
    }

    /// Locks focus, exposure and white balance where they are continuous, so every frame of a stack
    /// matches. Runs before the first frame (same serial queue as the captures).
    func holdCameraSettings() async -> HeldModes? {
        await withCheckedContinuation { (continuation: CheckedContinuation<HeldModes?, Never>) in
            sessionQueue.async {
                guard let d = self.device else {
                    continuation.resume(returning: nil)
                    return
                }
                let held = HeldModes(focus: d.focusMode, exposure: d.exposureMode, whiteBalance: d.whiteBalanceMode)
                do {
                    try d.lockForConfiguration()
                    if d.focusMode == .continuousAutoFocus, d.isFocusModeSupported(.locked) { d.focusMode = .locked }
                    if d.exposureMode == .continuousAutoExposure, d.isExposureModeSupported(.locked) { d.exposureMode = .locked }
                    if d.whiteBalanceMode == .continuousAutoWhiteBalance, d.isWhiteBalanceModeSupported(.locked) {
                        d.whiteBalanceMode = .locked
                    }
                    d.unlockForConfiguration()
                } catch {
                    self.report("Camera settings could not be held for the stack: \(error.localizedDescription)")
                }
                continuation.resume(returning: held)
            }
        }
    }

    /// Puts back only the modes that were continuous before the stack. One-shot (tap) focus and
    /// exposure, manual exposure and anything already locked stay as they are.
    func restoreCameraSettings(_ held: HeldModes?) {
        guard let held else { return }
        withDevice { d in
            if held.focus == .continuousAutoFocus, d.isFocusModeSupported(.continuousAutoFocus) {
                d.focusMode = .continuousAutoFocus
            }
            if held.exposure == .continuousAutoExposure, d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposureMode = .continuousAutoExposure
            }
            if held.whiteBalance == .continuousAutoWhiteBalance, d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                d.whiteBalanceMode = .continuousAutoWhiteBalance
            }
        }
    }

    /// High-speed burst (build 4): burstCount frames straight from the live picture (every frame), ranked
    /// like Burst (sharpness, halved if the picture moved enough to blur the frame), the sharpest kept.
    @MainActor
    private func runHighSpeedBurst(plan: BurstSettings, adjustments: PictureSettings, setup: SetupRecord?,
                                   geo: CaptureGeo?, crop: AspectCrop?, hold: Int) async throws {
        let orientation = frameOrientation(hold)
        let count = plan.shots
        let started = Date()
        let frames = await frameCollector.collect(count: count, timeout: 1 + Double(count) / 15, on: frameQueue)
        let seconds = Date().timeIntervalSince(started)
        CaptureDiagnostics.mark(String(format: "high-speed burst taken: %d frames in %.2f s (%.1f per second)%@",
                                       frames.count, seconds, Double(frames.count) / max(seconds, 0.001),
                                       frames.first.map { String(format: ", %dx%d", CVPixelBufferGetHeight($0.buffer), CVPixelBufferGetWidth($0.buffer)) } ?? ""))
        guard !frames.isEmpty else { throw CaptureError.noData }
        await queueSave("high-speed burst", photos: min(plan.saved, frames.count)) {
            if !plan.keepsAll { self.show("Picking the sharpest…") }
            let context = self.processingContext
            let ranked = await Task.detached(priority: .userInitiated) { () -> [CapturedPhoto] in
                let shots = frames.compactMap { FrameSaving.photo($0, context: context, geo: geo, orientation: orientation) }
                if shots.count < frames.count {
                    CaptureDiagnostics.mark("high-speed burst: \(frames.count - shots.count) frames could not be made into photos")
                }
                if plan.keepsAll { return shots }
                let scored = shots.map { shot in
                    let sharpness = shot.processed.map { PhotoTools.sharpness($0, context: context) } ?? 0
                    return (shot: shot, sharpness: sharpness, score: Self.motionAdjusted(sharpness, moved: shot.moved))
                }
                Self.logRanking("high-speed burst", scored, keep: plan.keep)
                return scored.sorted { $0.score > $1.score }.map(\.shot)
            }.value
            guard !ranked.isEmpty else {
                self.show("Capture failed: no burst frames")
                return
            }
            let kept = plan.keepsAll ? ranked : Array(ranked.prefix(plan.keep))
            let success: LocalizedStringResource = plan.keepsAll ? "Saved all \(kept.count) of \(frames.count) (high speed)"
                : "Saved sharpest \(kept.count) of \(frames.count) (high speed)"
            await self.finishAndSave(kept, adjustments: adjustments, setup: setup, success: success, crop: crop)
        }
    }

    /// Pre-capture (build 4): the kept frames from before the press, all saved, oldest first.
    @MainActor
    private func savePreCapture(_ frames: [KeptFrame], adjustments: PictureSettings, setup: SetupRecord?, geo: CaptureGeo?,
                                crop: AspectCrop?, hold: Int) async {
        let context = processingContext
        let orientation = frameOrientation(hold)
        let shots = await Task.detached(priority: .userInitiated) {
            frames.compactMap { FrameSaving.photo($0, context: context, geo: geo, orientation: orientation) }
        }.value
        if shots.count < frames.count {
            CaptureDiagnostics.mark("pre-capture: \(frames.count - shots.count) frames could not be made into photos", level: .error)
        }
        guard !shots.isEmpty else { return }
        await finishAndSave(shots, adjustments: adjustments, setup: setup,
                            success: "Saved \(shots.count) photos from before the press", timelapse: false, crop: crop)
    }

    /// Sharpest from before the press (J11): scores the ring's frames from the last second before `press` with the burst's
    /// sharpness measure, compares the best with the frame at the press (same live-picture size), logs the running tally,
    /// and saves the best marked "from before the press" (setup record mode PreCaptureSharpest, secondsBeforePress).
    @MainActor
    private func savePreCaptureSharpest(press: Double, alsoSavedAll: Bool, adjustments: PictureSettings, setup: SetupRecord?,
                                        geo: CaptureGeo?, crop: AspectCrop?, hold: Int) async {
        let orientation = frameOrientation(hold)
        let before = await frameCollector.preCapture(from: press - PreCaptureBest.windowSeconds, to: press, on: frameQueue)
        // The ring runs at 10 a second: wait for the first frame after the press, to compare with.
        try? await Task.sleep(nanoseconds: 150_000_000)
        let after = await frameCollector.preCapture(from: press + 0.000_1, to: press + 0.25, on: frameQueue).first
        guard !before.isEmpty else {
            CaptureDiagnostics.mark("sharpest from before the press: no frames kept yet (the ring fills in 1 s)")
            return
        }
        let context = processingContext
        let started = CACurrentMediaTime()
        let scored = await Task.detached(priority: .userInitiated) { () -> (scores: [Float], atPress: Float?) in
            func score(_ f: KeptFrame) -> Float { PhotoTools.sharpness(image: CIImage(cvPixelBuffer: f.buffer).oriented(.right), context: context) }
            return (before.map(score), after.map(score))
        }.value
        guard let best = PreCaptureBest.sharpest(scored.scores) else { return }
        preCaptureBestTally.add(before: scored.scores[best], atPress: scored.atPress)
        let ago = press - before[best].time
        CaptureDiagnostics.mark(String(format: "sharpest from before the press: frame %d of %d, %.2f s before, sharpness %.4f vs %@ at the press (%@); scored in %.0f ms; %@",
                                       best + 1, before.count, ago, scored.scores[best],
                                       scored.atPress.map { String(format: "%.4f", $0) } ?? "no frame",
                                       scored.atPress.map { scored.scores[best] > $0 ? "before is sharper" : "the press is as sharp or sharper" } ?? "not compared",
                                       (CACurrentMediaTime() - started) * 1000, preCaptureBestTally.line))
        if alsoSavedAll {
            CaptureDiagnostics.mark("sharpest from before the press: not saved again (pre-capture saved every frame from before the press)")
            return
        }
        var record = setup
        record?.secondsBeforePress = (ago * 100).rounded() / 100
        let frame = before[best]
        await queueSave("sharpest from before the press", photos: 1, kind: .preCaptureFrames) {
            let shot = await Task.detached(priority: .userInitiated) { FrameSaving.photo(frame, context: context, geo: geo, orientation: orientation) }.value
            guard let shot else {
                CaptureDiagnostics.mark("sharpest from before the press: the frame could not be made into a photo", level: .error)
                return
            }
            await self.finishAndSave([shot], adjustments: adjustments, setup: record,
                                     success: "Saved the sharpest photo from before the press", timelapse: false, crop: crop)
        }
    }

    /// Runs a taken photo's adjusting and saving behind the shutter, after any saves queued
    /// before it (so photos reach Photos in the order taken). A Repeat run waits for its save,
    /// because the run's end collects the timelapse frames and reports the result.
    @MainActor
    private func queueSave(_ label: String, photos: Int = 1, kind: ShutterRules.SaveKind = .photos, raw: Bool = false,
                           _ work: @escaping @MainActor () async -> Void) async {
        // A burst counts as the photos it saves, so a large keep-all burst holds the shutter
        // until there is room (maxPendingSaves bounds the memory held by waiting photos). Pre-capture's
        // live frames are already in memory and never hold the shutter (ShutterRules.holdsShutter).
        let held = ShutterRules.holdsShutter(kind, items: photos)
        pendingSaves += held
        let load = ShutterRules.load(kind, items: photos, raw: raw)
        pendingSaveLoad += load
        pendingFrameSaves += photos - held
        CaptureDiagnostics.mark("save queued: \(label), \(photos) photo\(photos == 1 ? "" : "s") (\(pendingSaves) waiting\(pendingFrameSaves > 0 ? ", \(pendingFrameSaves) live frames" : ""); load \(pendingSaveLoad) of \(Self.maxPendingSaves)\(raw ? ", RAW counts \(ShutterRules.rawWeight)" : ""))")
        let previous = saveChain
        let started = Date()
        // The save runs after the capture has ended: its lines keep the capture's ID.
        let capture = CaptureDiagnostics.currentCapture
        let task = Task { @MainActor in
            await previous?.value
            await CaptureDiagnostics.$savingCapture.withValue(capture) {
                await work()
            }
            self.pendingSaves -= held
            self.pendingSaveLoad -= load
            self.pendingFrameSaves -= photos - held
            // Outside the block above, so the capture's ID is given here (device test 2026-12-11:
            // "save done" lines had none).
            CaptureDiagnostics.mark(String(format: "save done: %@ after %.2f s (%d waiting)",
                                           label, Date().timeIntervalSince(started), self.pendingSaves),
                                    capture: capture)
        }
        saveChain = task
        if isRepeating { await task.value }
    }

    /// Applies the picture adjustments, sends a review to the remote, saves to Photos. Returns the first photo's bytes as
    /// saved (adjusted, cropped and stamped) when the save worked: Merge bracket (E3) merges those.
    @MainActor @discardableResult
    private func finishAndSave(_ shots: [CapturedPhoto], adjustments: PictureSettings, setup: SetupRecord?,
                               success: LocalizedStringResource, timelapse: Bool = true, crop: AspectCrop? = nil) async -> Data? {
        let settings = adjustments
        // A Repeat timelapse or star trail takes the whole picture: with adjustments and a crop it is encoded once more.
        let wantsWhole = timelapse && isRepeating && (trailRun != nil || repeatRunSettings.timelapse)
        CaptureDiagnostics.mark("adjusting \(shots.count) photo(s) with picture \(settings.logText)")
        let context = processingContext
        let sink = reviewSink
        // Read here: a detached task does not carry the capture's ID.
        let capture = CaptureDiagnostics.currentCapture
        // The setup record per photo: the one taken when the shot was taken, plus this photo's own
        // shutter time, movement and place among the kept photos.
        let records = setup.map { base in
            shots.indices.map { i in
                base.forShot(shots[i], keptIndex: base.mode.numbersKept ? i + 1 : nil,
                             keptCount: base.mode.numbersKept ? shots.count : nil)
            }
        } ?? []
        let (outcome, native, setupProblem, savedBytes) = await Task.detached(priority: .userInitiated) { () -> (String?, Data?, String?, Data?) in
            var output = shots
            // Adjusted and cropped in one encoding when both apply (AspectRatioCapture.swift); the timelapse keeps the
            // whole picture (photos only are cropped to the aspect ratio).
            var native: Data?
            if !settings.isNeutral {
                for i in output.indices {
                    if let processed = output[i].processed {
                        let done = Self.adjustAndCrop(processed, settings: settings, crop: crop, context: context,
                                                      wholeToo: i == 0 && wantsWhole)
                        if let adjusted = done.adjusted { output[i].processed = adjusted }
                        if i == 0 { native = done.native ?? done.adjusted }
                        if let applied = done.applied { output[i].aspectApplied = applied }
                    }
                }
            }
            if native == nil { native = output.first?.processed }
            // One place, before saving: every save path gets the stamped bytes (cropped there when not done above).
            var problems: [String] = []
            (output, problems) = Self.stampSetup(output, records: records, crop: crop)
            if let best = output.first?.processed, let review = PhotoTools.reviewPayload(best, context: context) {
                ShotHistory.shared.review(review)
                sink?(review)
            }
            let saveOutcome = await PhotoLibrary.save(output, capture: capture)
            // Shutter delay per photo, press to in Photos (ShutterDelay.swift): one SHUTTER_TIMING line each.
            let savedAt = Self.hostNow()
            for shot in output {
                if let clock = shot.timing {
                    CaptureDiagnostics.mark(ShutterDelay.line(capture: shot.captureID, clock: clock,
                                                               saved: saveOutcome == nil ? savedAt : nil), capture: capture)
                }
            }
            return (saveOutcome, native, problems.first, output.first?.processed)
        }.value
        if let outcome {
            // Sticky on-screen warning (both phones), not a message that disappears.
            warningMonitor.saveFailed("Photo not saved – \(Self.shownReason(outcome))")
            return nil
        } else {
            if let native, timelapse {
                // Burst: the sharpest of the kept photos; Single: the photo. Not pre-capture frames.
                collectTimelapseFrame(native)
            }
            if let problem = setupProblem { show("\(success) – setup not recorded: \(problem)") } else { show(success) }
            return savedBytes
        }
    }

    /// "Save failed: X" -> "X", for the shorter warning text.
    static func reason(_ message: String) -> String {
        message.hasPrefix("Save failed: ") ? String(message.dropFirst("Save failed: ".count)) : message
    }

    /// `reason` on screen: PhotoLibrary's English messages in the phone's language. The system's own error text
    /// inside them is already in the phone's language.
    static func shownReason(_ message: String) -> LocalizedStringResource {
        let plain = reason(message)
        switch plain {
        case "Allow Photos access in Settings to save pictures":
            return LocalizedStringResource("Allow Photos access in Settings to save pictures", comment: "Why a photo was not saved")
        case "Allow Photos access in Settings to save videos":
            return LocalizedStringResource("Allow Photos access in Settings to save videos", comment: "Why a video was not saved")
        default:
            let prefix = "Saving the video failed: "
            if plain.hasPrefix(prefix) {
                return LocalizedStringResource("Saving the video failed: \(String(plain.dropFirst(prefix.count)))",
                                               comment: "The argument is the system's error text")
            }
            // The system's error text (or a test's fake one): shown as it is.
            return "\(plain)"
        }
    }

    /// Photo settings for one capture (sessionQueue). HEIC, like Apple's Camera app: Photos/iCloud
    /// rewrites JPEG metadata to add a thumbnail and garbled it (2026-12-10, IMG_8538-8559: blank
    /// make/model/dates, shutter/aperture/focal length all 2.0013), proven by comparing the bytes
    /// handed to Photos (intact) with the library copy (rewritten APP1, misplaced IFD1).
    private func photoSettings(raw: Bool, fast: Bool, rawKind: RawKind = .bayer, full: Bool = false) -> AVCapturePhotoSettings {
        let available = photoOutput.availablePhotoCodecTypes
        let codec = CaptureDiagnostics.photoCodec(preferred: available.contains(.hevc) ? .hevc : .jpeg,
                                                  available: available)
        let settings: AVCapturePhotoSettings
        if raw, let format = rawPixelFormat(for: rawKind) {
            settings = AVCapturePhotoSettings(rawPixelFormatType: format,
                                              processedFormat: [AVVideoCodecKey: codec])
        } else {
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: codec])
        }
        settings.flashMode = .off
        // iOS throws "setPhotoQualityPrioritization: Unsupported when capturing RAW" (seen on iPhone 12,
        // iOS 26.6.2, 2026-12-10: crashed every launch via prepareCapture, and any Single + RAW shot).
        // The rule in one place (PhotoQuality, checked on the Mac): .quality unless Fast shutter, a Burst frame or an
        // overlapped capture asks for speed. No scope's Photo default has Fast shutter off, so its Single photos get the
        // system's full processing (Deep Fusion / Smart HDR), as the Camera app's.
        // The rule is Bayer's only (AVCapturePhotoOutput.h "Bayer RAW rules"): ProRAW keeps the full processing (J15).
        let bayer = settings.rawPhotoPixelFormatType != 0 && AVCapturePhotoOutput.isBayerRAWPixelFormat(settings.rawPhotoPixelFormatType)
        switch PhotoQuality.prioritization(fast: fast, overlapped: false, raw: bayer,
                                           speedDiagnostics: CaptureDiagnostics.singleSpeedPriority) {
        case .quality: settings.photoQualityPrioritization = .quality
        case .speed: settings.photoQualityPrioritization = .speed
        case .none: break
        }
        settings.maxPhotoDimensions = photoDimensions(full: full)
        // "Shutter sound" off (ShutterSound, release plan R4): only where iOS allows it (setting it elsewhere throws).
        let soundOn = UserDefaults.standard.object(forKey: ShutterSound.key) as? Bool ?? true
        if ShutterSound.suppress(soundOn: soundOn, supported: photoOutput.isShutterSoundSuppressionSupported) {
            settings.isShutterSoundSuppressionEnabled = true
        }
        return settings
    }

    /// The RAW pixel format for a kind (sessionQueue): the kind asked, else the other the camera has (RawRule.kind).
    private func rawPixelFormat(for kind: RawKind) -> OSType? {
        switch RawRule.kind(chosen: kind, bayer: rawFormat != nil, proRAW: proRAWFormat != nil) {
        case .proRAW?: return proRAWFormat
        case .bayer?: return rawFormat
        case nil: return nil
        }
    }

    /// Per-photo size (sessionQueue): Standard (~12 MP) unless Full is asked and offered (ResolutionRule), always one of
    /// the format's supportedMaxPhotoDimensions and never above the output's maximum.
    private func photoDimensions(full: Bool) -> CMVideoDimensions {
        let outMax = photoOutput.maxPhotoDimensions
        guard let want = ResolutionRule.size(for: full ? .single : .burst, choice: full ? .full : .standard, sizes: photoSizesQ),
              let supported = device?.activeFormat.supportedMaxPhotoDimensions,
              let match = supported.first(where: { Int($0.width) == want.width && Int($0.height) == want.height }),
              Int(match.width) * Int(match.height) <= Int(outMax.width) * Int(outMax.height) else { return outMax }
        return match
    }

    /// Session queue, inside the configuration: Apple ProRAW on where the output supports it (Pro iPhones; adds the
    /// ProRAW formats after the Bayer ones, AVCapturePhotoOutput.h). Never on other phones.
    private func enableProRAWWhereSupported() {
        if photoOutput.isAppleProRAWSupported {
            photoOutput.isAppleProRAWEnabled = true
        }
    }

    /// Session queue, after the configuration: the RAW formats and photo sizes of this camera, logged.
    private func readRawAndSizes(_ device: AVCaptureDevice, when: String) {
        let formats = photoOutput.availableRawPhotoPixelFormatTypes
        rawFormat = formats.first { AVCapturePhotoOutput.isBayerRAWPixelFormat($0) }
        proRAWFormat = photoOutput.isAppleProRAWEnabled ? formats.first { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) } : nil
        photoSizesQ = device.activeFormat.supportedMaxPhotoDimensions.map { PixelSize(width: Int($0.width), height: Int($0.height)) }
        CaptureDiagnostics.mark("raw formats [RAW_PLAN] \(when): Bayer \(rawFormat.map { String($0) } ?? "none"), ProRAW \(proRAWFormat.map { String($0) } ?? "none") (supported \(photoOutput.isAppleProRAWSupported), enabled \(photoOutput.isAppleProRAWEnabled)), camera \(device.localizedName)\(device.isVirtualDevice ? " (switches lenses)" : "")")
        let mode = ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key)).rawValue
        CaptureDiagnostics.mark(ResolutionRule.line(mode: mode, choice: PhotoResolution.from(UserDefaults.standard.string(forKey: PhotoResolution.key(mode: mode))),
                                                    sizes: photoSizesQ, when: when))
    }

    /// Main: what the camera has, for the panel and the remote.
    private func publishRawAndSizes(bayer: Bool, proRAW: Bool, sizes: [PixelSize], lensSwitching: Bool) {
        bayerRawSupported = bayer
        proRAWSupported = proRAW
        photoSizes = sizes
        cameraSwitchesLenses = lensSwitching
    }

    func setRawKind(_ kind: RawKind) {
        rawKind = kind
        UserDefaults.standard.set(kind.rawValue, forKey: RawKind.key)
        CaptureDiagnostics.mark("raw kind: \(kind.logName) (camera has Bayer \(bayerRawSupported), ProRAW \(proRAWSupported))")
    }

    /// The resolution choice of the current Scope mode (kept per mode).
    func setPhotoResolution(_ choice: PhotoResolution) {
        photoResolution = choice
        UserDefaults.standard.set(choice.rawValue, forKey: PhotoResolution.key(mode: scopeMode.rawValue))
        CaptureDiagnostics.mark(ResolutionRule.line(mode: scopeMode.rawValue, choice: choice, sizes: photoSizes, when: "changed"))
    }

    /// Free storage in bytes (nil: unreadable); -diagFakeStorageMB in test mode.
    nonisolated static func freeStorageBytes() -> Int64? {
        if let fake = CaptureDiagnostics.fakeStorageMB { return Int64(fake) * 1_000_000 }
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    }

    /// Main: the RAW plan for one shot (RawRule), refused when the large files would leave under 1 GB free. Logged.
    func rawPlanNow(_ shot: RawShot, burstShots: Int = 0) -> RawRule.Plan {
        let deviceZoom = ScopeLens.deviceZoom(user: Double(zoom), wideFactor: lensInfo.wideFactor)
        var plan = RawRule.plan(shot: shot, wanted: rawEnabled, chosen: rawKind, bayer: bayerRawSupported, proRAW: proRAWSupported,
                                zoomed: abs(deviceZoom - 1) > 0.001, lensSwitching: cameraSwitchesLenses, burstShots: burstShots)
        let pixels = (photoSizes.last ?? PixelSize(width: 4032, height: 3024)).pixels
        let count = shot == .burst ? max(1, burstShots) : 1
        let needed = plan.stackTIFF
            ? LargeFileGuard.estimate(rawKind: nil, rawPixels: 0, tiffPixels: ResolutionRule.standard(photoSizes)?.pixels ?? pixels)
            : LargeFileGuard.estimate(rawKind: plan.kind, rawPixels: pixels) * Int64(count)
        if plan.takesRaw || plan.stackTIFF {
            let free = Self.freeStorageBytes()
            if !LargeFileGuard.allows(freeBytes: free, needed: needed) {
                CaptureDiagnostics.mark("raw plan [RAW_PLAN] refused: \(LargeFileGuard.megabytes(needed)) needed, \(free.map { LargeFileGuard.megabytes($0) } ?? "?") free (1 GB must stay free)",
                                        level: .warning)
                plan = RawRule.Plan(skipped: .lowStorage)
            }
        }
        CaptureDiagnostics.mark(RawRule.planLine(shot, plan, zoom: Double(zoom)))
        return plan
    }

    /// Main: whether this shot asks for Full resolution (offered, chosen in this mode, Single / Repeat, storage allows).
    private func fullResolutionNow(_ shot: RawShot) -> Bool {
        guard photoResolution == .full, ResolutionRule.appliesFull(to: shot), let full = ResolutionRule.full(photoSizes) else { return false }
        let free = Self.freeStorageBytes()
        guard LargeFileGuard.allows(freeBytes: free, needed: LargeFileGuard.estimate(rawKind: nil, rawPixels: 0, fullPhotoPixels: full.pixels)) else {
            CaptureDiagnostics.mark("photo resolution [PHOTO_RESOLUTION] Full refused: storage low (\(free.map { LargeFileGuard.megabytes($0) } ?? "?") free); Standard used",
                                    level: .warning)
            show("Storage low – photo taken at standard resolution")
            return false
        }
        CaptureDiagnostics.mark("photo resolution [PHOTO_RESOLUTION] shot=\(shot.rawValue): Full \(full.text)")
        return true
    }

    /// For the PHOTO_QUALITY lines.
    static func prioritizationName(_ p: AVCapturePhotoOutput.QualityPrioritization) -> String {
        switch p { case .quality: return "quality"; case .balanced: return "balanced"; default: return "speed" }
    }

    /// For the PHOTO_QUALITY lines: how the virtual camera switches lenses now.
    static func lensSwitchingName(_ d: AVCaptureDevice) -> String {
        guard d.isVirtualDevice else { return "one lens" }
        switch d.activePrimaryConstituentDeviceSwitchingBehavior {
        case .auto: return "automatic"
        case .restricted: return "restricted"
        case .locked: return "locked"
        default: return "unsupported"
        }
    }

    /// Session queue: the photo output's quality facts, for the log at start and after a camera swap.
    private func photoOutputLine(when: String, device: AVCaptureDevice) -> String {
        let o = photoOutput
        let max = Self.prioritizationName(o.maxPhotoQualityPrioritization)
        let switching = Self.lensSwitchingName(device)
        return "photo output [PHOTO_QUALITY] \(when): max prioritization \(max), max photo \(o.maxPhotoDimensions.width)x\(o.maxPhotoDimensions.height), session preset \(session.sessionPreset.rawValue), format \(device.activeFormat.formatDescription.dimensions.width)x\(device.activeFormat.formatDescription.dimensions.height), zero shutter lag \(o.isZeroShutterLagEnabled), responsive \(o.isResponsiveCaptureEnabled), fast prioritization \(o.isFastCapturePrioritizationEnabled), constituent photos \(o.isVirtualDeviceConstituentPhotoDeliveryEnabled), lens switching \(switching), camera \(device.localizedName)"
    }

    /// Readies the capture pipeline for the kinds of photo the app takes, so the first press
    /// after launch doesn't pay the setup cost (sessionQueue, after the session starts).
    private func prepareCapture() {
        var kinds = [photoSettings(raw: false, fast: false), photoSettings(raw: false, fast: true)]
        if rawFormat != nil { kinds.append(photoSettings(raw: true, fast: false)) }
        // J15: ProRAW and Full resolution, where this camera has them, so their first shot does not pay the setup.
        if proRAWFormat != nil { kinds.append(photoSettings(raw: true, fast: false, rawKind: .proRAW)) }
        if ResolutionRule.offersFull(photoSizesQ) { kinds.append(photoSettings(raw: false, fast: false, full: true)) }
        photoOutput.setPreparedPhotoSettingsArray(kinds) { [log] prepared, error in
            if let error {
                log.error("Preparing photo settings failed: \(error.localizedDescription, privacy: .public)")
            }
            CaptureDiagnostics.mark("capture prepared (\(prepared))")
            // Restoring before this point lost manual exposure, exposure compensation and white
            // balance: the camera reported them set, but auto values took over (iPhone 12,
            // 2026-12-10; seen only by reading the camera back in the settings test).
            DispatchQueue.main.async { self.restoreSettings() }
        }
    }

    /// Runs the picture adjustments, stacking and encoding once on tiny images, so Core Image and
    /// the alignment set themselves up before the first real shot (measured: +0.4 s on the first Stack).
    private func warmUpProcessing() {
        let context = processingContext
        Task.detached(priority: .utility) {
            let tiny = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.3))
                .cropped(to: CGRect(x: 0, y: 0, width: 256, height: 192))
            let warm = PictureSettings(haze: .low, detail: 3, contrast: 1, shadows: 2, highlights: 2)
            let adjusted = PictureFilter.apply(tiny, settings: warm, context: context)
            _ = context.createCGImage(adjusted, from: tiny.extent)
            if let stacked = PhotoStacker.stack([tiny, tiny, tiny], scores: [1, 1, 1], keep: 3, context: context) {
                _ = context.createCGImage(stacked.image, from: tiny.extent)
            }
            CaptureDiagnostics.mark("processing warmed up")
        }
    }

    /// Starts a photo and returns once the sensor has taken it; the returned task finishes when
    /// the photo's data is ready. Lets the shutter be pressed again during processing.
    @MainActor
    private func startPhoto(raw: Bool, fast: Bool, rawKind: RawKind = .bayer, full: Bool = false,
                            timing: ShutterDelay.Clock? = nil) async -> Task<CapturedPhoto, Error> {
        let started = beginPhoto(raw: raw, fast: fast, rawKind: rawKind, full: full, timing: timing)
        await started.taken.wait()
        return started.task
    }

    /// A photo the camera has been asked for: `taken` is fulfilled once the sensor has taken it (or it failed), `task`
    /// finishes with the photo's data.
    struct StartedPhoto: Sendable {
        let task: Task<CapturedPhoto, Error>
        let taken: OneShot<Void>
    }

    /// Asks the camera for a photo now, without waiting (main actor, synchronous): with nothing to wait for, the request
    /// reaches the session queue in this call, with no hop to another task first (Design/Shutter-Delay.md: the
    /// baseline's press waited up to ~65 ms for the main actor before the camera heard of it, 2026-12-25).
    @MainActor
    private func beginPhoto(raw: Bool, fast: Bool, rawKind: RawKind = .bayer, full: Bool = false,
                            timing: ShutterDelay.Clock?) -> StartedPhoto {
        // A RAW request waits for every earlier photo. Other requests can overlap unless
        // an earlier RAW photo is queued or still in flight.
        let waiting = photosInFlight.values.filter { raw || $0.raw }.map(\.task)
        let id = UUID()
        let taken = OneShot<Void>()
        let request: Task<CapturedPhoto, Error>
        if waiting.isEmpty {
            let result = OneShot<Result<CapturedPhoto, Error>>()
            askCamera(raw: raw, fast: fast, rawKind: rawKind, full: full, timing: timing,
                      onCaptured: { taken.fulfil(()) }) { result.fulfil($0) }
            request = Task { @MainActor in
                defer { self.photosInFlight[id] = nil }
                return try await result.wait().get()
            }
        } else {
            request = Task { @MainActor in
                defer { self.photosInFlight[id] = nil }
                CaptureDiagnostics.mark("\(raw ? "RAW photo" : "photo") waits for \(waiting.count) earlier photo request(s) (RAW never overlaps)")
                for earlier in waiting { _ = await earlier.result }
                return try await self.takePhoto(raw: raw, fast: fast, rawKind: rawKind, full: full, timing: timing,
                                                onCaptured: { taken.fulfil(()) })
            }
        }
        // Registered before anything can suspend, so rapid presses see queued requests too (the task cannot run first:
        // it is on the main actor, which this call holds).
        photosInFlight[id] = (request, raw)
        return StartedPhoto(task: request, taken: taken)
    }

    /// Queued and in-flight photo requests (main actor).
    private var photosInFlight: [UUID: (task: Task<CapturedPhoto, Error>, raw: Bool)] = [:]

    /// A zoomed Single with Bayer RAW (J15, RawRule.Plan.sensorFrameAfter): iOS takes Bayer RAW only at zoom 1, so the
    /// camera's zoom is set to 1 for one RAW capture of the whole sensor (its processed partner dropped), and the zoom put back when it is delivered
    /// (the live picture shows 1x for a moment). Waits for every photo still in flight first (RAW
    /// never overlaps). Returns the DNG, or nil (logged) if the camera could not take it; the photo is kept either way.
    /// Only on a camera that does not switch lenses (Scope), where zoom 1 is the same lens.
    @MainActor
    private func takeSensorRaw() async -> Data? {
        for earlier in photosInFlight.values.map(\.task) { _ = await earlier.result }
        if (try? mountingRefusesPhoto()) == nil { return nil }
        return await withCheckedContinuation { (done: CheckedContinuation<Data?, Never>) in
            sessionQueue.async {
                guard let d = self.device, let format = self.rawFormat, !d.isVirtualDevice else {
                    CaptureDiagnostics.mark("whole-sensor RAW not taken: no Bayer RAW on this camera, or it switches lenses", level: .warning)
                    done.resume(returning: nil)
                    return
                }
                let before = d.videoZoomFactor
                do {
                    try d.lockForConfiguration()
                    d.videoZoomFactor = 1
                    d.unlockForConfiguration()
                } catch {
                    CaptureDiagnostics.mark("whole-sensor RAW not taken: zoom could not be set to 1 (\(error.localizedDescription))", level: .error)
                    done.resume(returning: nil)
                    return
                }
                // Let the frames reach zoom 1 before the RAW is asked: asked at once, iOS delivered a RAW pixel buffer
                // its DNG writer gave no data for (iPhone 12, 2026-12-30, three runs). Session queue only, 0.3 s.
                Thread.sleep(forTimeInterval: 0.3)
                // The phone hold (PhoneHold.swift): Scope's calibrated hold, No scope's horizon level, a run's own.
                let captureAngle: CGFloat? = CGFloat(self.captureHoldAngle)
                if let connection = self.photoOutput.connection(with: .video), let angle = captureAngle,
                   connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
                // RAW with a small processed partner (thrown away): a RAW-only request delivered a RAW whose file writer
                // gave no data (pixel buffer present, iPhone 12, 2026-12-30, twice); RAW + processed is the pairing every
                // Single + RAW already uses successfully.
                let codecs = self.photoOutput.availablePhotoCodecTypes
                let settings = AVCapturePhotoSettings(rawPixelFormatType: format,
                                                      processedFormat: [AVVideoCodecKey: codecs.contains(.hevc) ? AVVideoCodecType.hevc : .jpeg])
                settings.flashMode = .off
                settings.maxPhotoDimensions = self.photoDimensions(full: false)
                // "Shutter sound" off applies to this second capture too (ShutterSound, R4; build 13 merge).
                if ShutterSound.suppress(soundOn: UserDefaults.standard.object(forKey: ShutterSound.key) as? Bool ?? true,
                                         supported: self.photoOutput.isShutterSoundSuppressionSupported) {
                    settings.isShutterSoundSuppressionEnabled = true
                }
                let id = settings.uniqueID
                let started = CACurrentMediaTime()
                CaptureDiagnostics.mark(String(format: "capture %lld: whole-sensor RAW at 1x (zoom %.2fx -> 1 for this capture)", id, before))
                // Put back when the capture has finished (delivered, failed or given up); never over a zoom the person
                // changed meanwhile (then it is no longer 1).
                let putBack = {
                    self.sessionQueue.async {
                        guard abs(d.videoZoomFactor - 1) < 0.001, abs(before - 1) > 0.001 else { return }
                        do {
                            try d.lockForConfiguration()
                            d.videoZoomFactor = before
                            d.unlockForConfiguration()
                            CaptureDiagnostics.mark(String(format: "capture %lld: zoom put back to %.2fx after %.0f ms", id, before,
                                                           (CACurrentMediaTime() - started) * 1000))
                        } catch {
                            CaptureDiagnostics.mark("capture \(id): zoom NOT put back (\(error.localizedDescription))", level: .error)
                        }
                        let at = CACurrentMediaTime()
                        self.frameQueue.async {
                            self.pictureSteadiness.reset()
                            self.scopeFocusTracker.reset()
                            self.ringDeviceZoom = Double(before)
                            self.ringZoomChangedAt = at
                        }
                    }
                }
                // The zoom goes back only once the RAW is delivered: iOS says "don't change the zoom during RAW capture", and
                // putting it back when the sensor had taken it (69 ms) lost the RAW ("no image data", iPhone 12, 2026-12-30).
                let processor = PhotoCaptureProcessor(geo: nil, flip: self.photoFlip(captureAngle: captureAngle), rawKind: .bayer) { result in
                    putBack()
                    self.sessionQueue.async { self.processors[id] = nil }
                    switch result {
                    case .success(let shot):
                        CaptureDiagnostics.mark("capture \(id): whole-sensor RAW \(shot.raw.map { LargeFileGuard.megabytes(Int64($0.count)) } ?? "missing")")
                        done.resume(returning: shot.raw)
                    case .failure(let error):
                        CaptureDiagnostics.mark("capture \(id): whole-sensor RAW failed: \(error.localizedDescription)", level: .error)
                        done.resume(returning: nil)
                    }
                }
                self.processors[id] = processor
                self.photoOutput.capturePhoto(with: settings, delegate: processor)
                self.sessionQueue.asyncAfter(deadline: .now() + 15) {
                    guard let stuck = self.processors[id] else { return }
                    CaptureDiagnostics.mark("capture \(id): whole-sensor RAW NOT DELIVERED in 15 s: given up", level: .error)
                    if stuck.abandon() { self.processors[id] = nil }
                }
            }
        }
    }

    /// Internal (not private): dark frames and long stacks take their frames with it, as Stack does.
    func takePhoto(raw: Bool, fast: Bool, rawKind: RawKind = .bayer, full: Bool = false, timing: ShutterDelay.Clock? = nil,
                   onCaptured: (() -> Void)? = nil) async throws -> CapturedPhoto {
        // The last guard before the camera is asked (any queue): every path above it should have stopped already.
        // A refusal still frees whoever waits for the sensor (startPhoto would otherwise wait for ever).
        do { try mountingRefusesPhoto() } catch { onCaptured?(); throw error }
        let result = OneShot<Result<CapturedPhoto, Error>>()
        askCamera(raw: raw, fast: fast, rawKind: rawKind, full: full, timing: timing, onCaptured: onCaptured) { result.fulfil($0) }
        return try await result.wait().get()
    }

    /// Asks the camera for one photo (any queue; returns at once): the session queue sets up and calls capturePhoto
    /// before anything else (the per-shot log lines come after it). `completion` gets the photo or the error, once.
    /// `rawKind` / `full`: J15's RAW kind and Full resolution for this photo.
    func askCamera(raw: Bool, fast: Bool, rawKind: RawKind = .bayer, full: Bool = false, timing: ShutterDelay.Clock?,
                   onCaptured: (() -> Void)?, completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        do { try mountingRefusesPhoto() } catch { onCaptured?(); completion(.failure(error)); return }
        var timing = timing
        timing?.requested = Self.hostNow()
        // (The block keeps its earlier indentation, from when it sat inside a continuation, so the change stays readable.)
            sessionQueue.async { [timing] in
                // Where a press's wait goes (SHUTTER_TIMING): the session queue may be busy with camera settings.
                var timing = timing
                timing?.onQueue = Self.hostNow()
                // The phone hold (PhoneHold.swift): Scope's calibrated hold, No scope's horizon level, a run's own.
                let captureAngle: CGFloat? = CGFloat(self.captureHoldAngle)
                if let connection = self.photoOutput.connection(with: .video), let angle = captureAngle,
                   connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
                // Flip picture at the press, in the photo's own space: held landscape, Mirror and Upside down trade
                // places so the photo matches the live frames, Lucky and the preview (review E13 2026-12-27).
                let photoFlip = self.photoFlip(captureAngle: captureAngle)
                // iOS throws (and the app closed) for Bayer RAW at any zoom but 1x: "When
                // specifying Bayer raw capture, the videoZoomFactor of the video device must be
                // set to 1.0" (iPhone 12, 2026-12-10). Zoomed in, the photo is taken without RAW.
                // The rule is Bayer's only: ProRAW is taken at any zoom (AVCapturePhotoOutput.h, J15).
                var raw = raw
                let rawFormatAsked = raw ? self.rawPixelFormat(for: rawKind) : nil
                if raw, let f = rawFormatAsked, AVCapturePhotoOutput.isBayerRAWPixelFormat(f),
                   let zoom = self.device?.videoZoomFactor, abs(zoom - 1) > 0.001 {
                    raw = false
                    CaptureDiagnostics.mark(String(format: "RAW skipped: zoom %.2fx (RAW needs 1x)", zoom))
                }
                let rawKindTaken: RawKind? = raw ? rawFormatAsked.map { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) ? .proRAW : .bayer } : nil
                // A quality photo asked while another capture is still in flight is taken with
                // speed priority: overlapped quality captures were once never delivered (device
                // suite 2026-12-11 21:57), while speed captures never failed (22:08-22:18 runs).
                let overlapped = !self.processors.isEmpty
                var settings = self.photoSettings(raw: raw, fast: fast || overlapped, rawKind: rawKind, full: full)
                // A manual shutter slower than the live view's 1/15 s (J3): one bracketed manual still at the photo's
                // shutter and ISO, so the session's own exposure (the live view) is not touched.
                var slowAsk: SlowStillAsk?
                if let d = self.device,
                   let slow = Self.slowStillSettings(request: self.slowStill.withLock { $0 }, output: self.photoOutput, device: d,
                                                     codec: (settings.format?[AVVideoCodecKey] as? AVVideoCodecType) ?? .hevc,
                                                     rawFormat: settings.rawPhotoPixelFormatType != 0 ? settings.rawPhotoPixelFormatType : nil) {
                    settings = slow.settings
                    // "Shutter sound" off applies to the slow still too (ShutterSound, R4).
                    if ShutterSound.suppress(soundOn: UserDefaults.standard.object(forKey: ShutterSound.key) as? Bool ?? true,
                                             supported: self.photoOutput.isShutterSoundSuppressionSupported) {
                        settings.isShutterSoundSuppressionEnabled = true
                    }
                    slowAsk = slow.ask
                    let live = d.exposureDuration.seconds
                    CaptureDiagnostics.mark(String(format: "[SLOW_SHUTTER] capture %lld asks %@ s ISO %.0f (%@, bracketed manual still), live view stays %@ s ISO %.0f, processing asked %@ (output max %@)",
                                                   settings.uniqueID, SlowShutterRules.secondsText(slow.ask.duration), slow.ask.iso, slow.ask.plan,
                                                   SlowShutterRules.secondsText(live), d.iso, slow.ask.prioritization,
                                                   Self.prioritizationName(self.photoOutput.maxPhotoQualityPrioritization)))
                    let seconds = slow.ask.duration
                    DispatchQueue.main.async { self.beginExposing(seconds) }
                }
                let id = settings.uniqueID
                let motionToken = self.motionMonitor.beginPeak()
                let pictureToken = self.picturePeaks.begin()
                let exposure = slowAsk?.duration ?? self.device?.exposureDuration.seconds ?? 0
                // Where and which way when the camera is asked (written by the camera's own file writer,
                // so the photo is not re-encoded; the RAW file is left exactly as the camera made it).
                // "When I move" without a fix good for a photo at the press: the position is bound when the photo
                // arrives (a fix within 60 s and 50 m, waiting at most 1.5 s after the press on iOS's photo queue).
                let shotGeo = self.captureGeo.shotGeo()
                let geo = shotGeo.geo
                let resolveGeo: (() -> CaptureGeo?)? = shotGeo.pending ? { [captureGeo = self.captureGeo] in captureGeo.resolve(shotGeo) } : nil
                let processor = PhotoCaptureProcessor(geo: geo, resolveGeo: resolveGeo, flip: photoFlip, rawKind: rawKindTaken,
                                                      timing: timing, frameClock: self.session.synchronizationClock,
                                                      onCaptured: onCaptured) { result in
                    self.sessionQueue.async { self.processors[id] = nil }
                    let peak = self.motionMonitor.endPeak(motionToken)
                    // Picture speed: the peak during the capture; a quick capture can fall between two
                    // picture checks (every ~67 ms), so then the latest check if under 0.3 s old.
                    let latest = self.latestPicture.withLock { $0 }
                    let fresh = latest.flatMap { CACurrentMediaTime() - $0.time < 0.3 && $0.measurable ? $0 : nil }
                    let duringCapture = self.picturePeaks.end(pictureToken)
                    let pictureSpeed = duringCapture ?? fresh?.confirmedSpeed
                    CaptureDiagnostics.mark(String(format: "capture %lld motion peak %.3f rad/s, picture %@ (%@), shimmer %@, shutter 1/%.0f s",
                                                   id, peak,
                                                   pictureSpeed.map { String(format: "%.1f photo px/s, blur %.2f px", $0, $0 * Float(exposure)) } ?? "not measured",
                                                   duringCapture != nil ? "peak during capture" : fresh != nil ? "latest check" : "no recent usable check",
                                                   fresh.map { String(format: "%.2f px, %d tiles", $0.shimmer, $0.tiles) } ?? "n/a",
                                                   1 / max(exposure, 1e-6)))
                    if let slowAsk {
                        DispatchQueue.main.async { self.endExposing() }
                        switch result {
                        case .success(let shot):
                            Self.logSlowDelivery(shot.processed, ask: slowAsk,
                                                 maxQuality: Self.prioritizationName(self.photoOutput.maxPhotoQualityPrioritization), id: id)
                        case .failure(let error):
                            CaptureDiagnostics.mark("[SLOW_SHUTTER] capture \(id) failed: \(error.localizedDescription)", level: .error)
                        }
                    }
                    completion(result.map { shot in
                        var shot = shot
                        shot.motionPeak = peak
                        shot.pictureSpeed = pictureSpeed
                        shot.shimmer = fresh?.shimmer
                        shot.exposureSeconds = exposure
                        // The position bound to the press by the processor (resolveGeo), else the press snapshot.
                        shot.geo = shot.geo ?? geo
                        return shot
                    })
                }
                self.processors[id] = processor
                // The camera is asked before any per-shot log line is written (Design/Shutter-Delay.md; the Mac check
                // ShutterDelayCheck keeps capturePhoto ahead of them).
                self.photoOutput.capturePhoto(with: settings, delegate: processor)
                processor.asked(at: Self.hostNow())
                if let geo { CaptureDiagnostics.mark("capture \(id) location: \(geo.logText)\(shotGeo.pending ? " (waiting for a fresh fix)" : "")") }
                // Which processing was asked for: RAW captures get none (iOS refuses quality prioritisation
                // with Bayer RAW), so their processed photo loses Apple's multi-frame low-light processing
                // (worker-steady ef9f8e4, low-light investigation 2026-12-11).
                CaptureDiagnostics.mark("capture \(id) asks for processing: \(settings.rawPhotoPixelFormatType != 0 ? "none (RAW too)" : fast || overlapped ? "speed" : "quality")\(settings.isShutterSoundSuppressionEnabled ? ", shutter sound off" : "")")
                if overlapped && !fast {
                    CaptureDiagnostics.mark("capture \(id): speed priority (\(self.processors.count) captures still in flight)")
                }
                // Per shot (2026-12-30, No scope worse than the Camera app): what quality was asked and what shaped it.
                if let d = self.device {
                    // Only Bayer RAW changes the processing asked (ProRAW keeps it).
                    let isRaw = rawKindTaken == .bayer
                    let asked = PhotoQuality.prioritization(fast: fast, overlapped: overlapped, raw: isRaw,
                                                            speedDiagnostics: CaptureDiagnostics.singleSpeedPriority)
                    let maxQ = Self.prioritizationName(self.photoOutput.maxPhotoQualityPrioritization)
                    let switching = Self.lensSwitchingName(d)
                    let lens = d.isVirtualDevice ? d.activePrimaryConstituent.map { Self.lensKind($0.deviceType).rawValue } ?? "unknown" : "wide"
                    let codec = (settings.format?[AVVideoCodecKey] as? AVVideoCodecType)?.rawValue ?? (isRaw ? "RAW + processed" : "default")
                    CaptureDiagnostics.mark(PhotoQuality.line(
                        // The mode as saved (thread-safe here; saved once its camera is in), the run that asked.
                        id: id, mode: ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key)),
                        kind: CaptureDiagnostics.currentCapture ?? "photo", asked: asked, maxQuality: maxQ,
                        codec: codec, width: Int(settings.maxPhotoDimensions.width), height: Int(settings.maxPhotoDimensions.height),
                        zeroShutterLag: self.photoOutput.isZeroShutterLagEnabled, responsive: self.photoOutput.isResponsiveCaptureEnabled,
                        fastPrioritization: self.photoOutput.isFastCapturePrioritizationEnabled,
                        constituentDelivery: self.photoOutput.isVirtualDeviceConstituentPhotoDeliveryEnabled,
                        lensSwitching: switching, lens: lens,
                        zoom: ScopeLens.userZoom(device: Double(d.videoZoomFactor), wideFactor: self.sessionLensInfo.wideFactor),
                        deviceZoom: Double(d.videoZoomFactor), shutter: d.exposureDuration.seconds, iso: d.iso,
                        pictureNeutral: self.pictureNeutralNow.withLock { $0 },
                        why: PhotoQuality.why(fast: fast, overlapped: overlapped, raw: isRaw,
                                              speedDiagnostics: CaptureDiagnostics.singleSpeedPriority)))
                }
                // A capture iOS never finishes leaves its save, and every save queued after it,
                // waiting for ever (fast shutter, device suite 2026-12-11 21:57: captures 8 and 9
                // taken by the sensor, never delivered). Say so in the log.
                // Give it up after 15 s plus 4 exposures (long manual shutters), so the shutter
                // and every later save carry on, and the user is told a photo was lost.
                // (exposure: this capture's shutter time, read above.)
                self.capturesAsked += 1
                let forced = CaptureDiagnostics.giveUpCapture == self.capturesAsked
                if forced { CaptureDiagnostics.mark("capture \(id): will be given up at once (-diagGiveUpCapture \(self.capturesAsked))") }
                let limit = forced ? 0.01 : 15 + 4 * max(0, exposure.isFinite ? exposure : 0)
                self.sessionQueue.asyncAfter(deadline: .now() + limit) {
                    guard let stuck = self.processors[id] else { return }
                    CaptureDiagnostics.mark(String(format: "capture %lld NOT DELIVERED %.0f s after it was asked (%@, RAW %@, %d captures in flight: %@): given up",
                                                   id, limit, settings.photoQualityPrioritization == .speed ? "speed" : "quality",
                                                   settings.rawPhotoPixelFormatType != 0 ? "on" : "off", self.processors.count,
                                                   "\(self.processors.keys.sorted())"))
                    self.log.error("Capture \(id, privacy: .public) not delivered after \(limit, format: .fixed(precision: 0)) s; given up")
                    if stuck.abandon() { self.processors[id] = nil }
                }
            }
    }

    // MARK: - Exposure bracketing (Design/Bracketing.md; rules in Bracketing.swift)

    /// Single with the bracket on: the photos of one bracket, each saved as its own photo with the bracket's id and its
    /// place and EV in the setup record. Taken as AVCapturePhotoBracketSettings requests of at most
    /// maxBracketedCapturePhotoCount photos each (3 on an iPhone 12/13: 5 photos are 3 + 2), one after another. RAW is
    /// not taken in a bracket; the photos get speed priority (no multi-frame fusion: iOS requires it for brackets, and
    /// a later merge (E3) wants each photo's own exposure).
    @MainActor
    private func runBracket(_ b: BracketSettings, adjustments: PictureSettings, setup: SetupRecord?, crop: AspectCrop?) async throws {
        let id = Bracketing.newId()
        if rawEnabled { CaptureDiagnostics.mark("bracket \(id): RAW not taken in a bracket (processed photos only) [BRACKET]") }
        CaptureDiagnostics.mark("bracket \(id) start: \(b.summary), exposure \(isManualExposure ? "manual" : "auto")\(isExposureLocked ? " (locked)" : ""), metering \(metering.recordName) [BRACKET]")
        let started = Date()
        var parts: [(shot: Bracketing.Shot, photo: CapturedPhoto)] = []
        let plan = try await bracketPlan(b, id: id)
        guard let requests = plan.requests else {
            // A camera format that takes no bracket at all: one photo, said so.
            CaptureDiagnostics.mark("bracket \(id): this camera takes no bracket (max 0 photos per bracket); one photo taken instead [BRACKET]", level: .warning)
            show("This camera cannot bracket – one photo taken")
            let photo = try await takePhoto(raw: false, fast: false)
            await queueSave("single") {
                await self.finishAndSave([photo], adjustments: adjustments, setup: setup, success: "Saved to Photos", crop: crop)
            }
            return
        }
        for (r, request) in requests.enumerated() {
            burstProgress = request.first?.index
            let delivered = try await takeBracketRequest(request, manual: plan.manual, id: id, request: r + 1, of: requests.count)
            // Matched by the order iOS delivered them (its sequence number), which is the order asked.
            let sorted = delivered.bracketParts.sorted { $0.sequence < $1.sequence }
            for (i, part) in sorted.enumerated() where i < request.count { parts.append((request[i], part)) }
            if sorted.count < request.count {
                CaptureDiagnostics.mark("bracket \(id): request \(r + 1) delivered \(sorted.count) of \(request.count) photos [BRACKET]", level: .error)
            }
        }
        burstProgress = nil
        CaptureDiagnostics.mark(String(format: "bracket %@ taken: %d of %d photos in %.2f s [BRACKET]", id, parts.count, plan.shots.count,
                                       Date().timeIntervalSince(started)))
        guard !parts.isEmpty else {
            warningMonitor.saveFailed("Photo not saved – the camera returned no bracket photos")
            return
        }
        let count = plan.shots.count
        // Merge bracket (E3, Design/Merge-Exposures.md): the bytes of each photo as saved, merged after the saves.
        let saved = BracketSavedPhotos()
        await queueSave("bracket", photos: parts.count) {
            var delivered: [Bracketing.Delivered] = []
            defer {
                self.lastBracket = delivered
                let verdict = Bracketing.checkDelivered(delivered)
                CaptureDiagnostics.mark("bracket \(id): exposures \(verdict == nil ? "as asked" : "NOT as asked: \(verdict!)") ("
                                        + delivered.map { String(format: "%@ EV → %+.2f", Bracketing.evText($0.offsetEV),
                                                                 $0.exposureEV - (delivered.first?.exposureEV ?? 0)) }.joined(separator: ", ")
                                        + ") [BRACKET]", level: verdict == nil ? .info : .warning)
            }
            for (shot, photo) in parts {
                var photo = photo
                // The photo's own exposure as the camera wrote it (EXIF), for the record and the log.
                let exif = photo.processed.flatMap(Self.exifExposure)
                photo.exposureSeconds = exif?.seconds ?? 0
                if let exif {
                    delivered.append(Bracketing.Delivered(offsetEV: shot.offsetEV, seconds: exif.seconds, iso: exif.iso,
                                                          exifBias: exif.bias,
                                                          limited: shot.limited || plan.range.atLimit(seconds: exif.seconds, iso: exif.iso,
                                                                                                      towards: shot.offsetEV)))
                }
                CaptureDiagnostics.mark(String(format: "bracket %@: photo %d of %d at %@ EV delivered: %@ [BRACKET]", id, shot.index, count,
                                               Bracketing.evText(shot.offsetEV),
                                               exif.map { String(format: "EXIF 1/%.0f s ISO %.0f bias %+.2f", 1 / max($0.seconds, 1e-9), $0.iso, $0.bias) } ?? "no EXIF exposure"))
                var record = setup
                record?.mode = .bracket
                record?.bracketId = id
                record?.bracketIndex = shot.index
                record?.bracketCount = count
                record?.bracketEV = (shot.offsetEV * 100).rounded() / 100
                let bytes = await self.finishAndSave([photo], adjustments: adjustments, setup: record,
                                                     success: "Saved bracket \(shot.index) of \(count)", crop: crop)
                if b.mergesExposures, let bytes {
                    saved.inputs.append(BracketMerge.Input(data: bytes, index: shot.index, ev: shot.offsetEV,
                                                           name: SetupRecord.readFields(from: bytes).fields["photoName"]))
                    if saved.geo == nil { saved.geo = photo.geo }
                }
            }
        }
        if b.mergesExposures {
            await queueSave("merged bracket", photos: 1) {
                await self.saveMergedBracket(saved, id: id, setup: setup)
            }
        }
    }

    // MARK: - Focus bracketing (E14, Design/Focus-Bracketing.md; rules in FocusBracket.swift)

    /// The camera that can hold a lens position (session queue), nil when it cannot. No scope's virtual camera on the
    /// iPhone 12 refuses a custom lens position; locking its streaming wide lens instead was tried and dropped: on the
    /// iPhone 12 (device run 2026-12-31 00:37 UTC) iOS answered after 81 s and the lens had not moved, so No scope there
    /// falls back to one photo at once.
    private func focusBracketDevice() -> (device: AVCaptureDevice, name: String)? {
        guard let d = device, d.isLockingFocusWithCustomLensPositionSupported else { return nil }
        return (d, d.isVirtualDevice ? "virtual camera" : "main lens")
    }

    /// Longest wait for a lens move (the main lens takes about 0.25 s, iPhone 12 2026-12-31): past it the lens counts as
    /// not reached, so a camera that never answers cannot hang the bracket.
    static let lensLockTimeout = 2.5

    /// Session queue -> async: locks `dev`'s lens at `position` (a quarter-stop below a stop, as setLensPosition does) and
    /// returns where the lens is when iOS says it has arrived (or after lensLockTimeout), with the time taken; nil if the
    /// camera could not be locked.
    private func lockLensForBracket(_ dev: AVCaptureDevice, at position: Double) async -> (reached: Double, ms: Int)? {
        await withCheckedContinuation { continuation in
            sessionQueue.async {
                let started = Date()
                let answered = OSAllocatedUnfairLock(initialState: false)
                func finish(_ value: (reached: Double, ms: Int)?) {
                    let first = answered.withLock { done -> Bool in defer { done = true }; return !done }
                    if first { continuation.resume(returning: value) }
                }
                let positions = Float(FocusBracket.lensPositions)
                let k = (Float(position) * positions).rounded()
                let sent = k > 0 ? (k - 0.25) / positions : 0
                guard dev.isLockingFocusWithCustomLensPositionSupported else {
                    CaptureDiagnostics.mark("focus bracket: this camera can't lock a lens position [FOCUS_BRACKET]", level: .warning)
                    finish(nil)
                    return
                }
                do {
                    try dev.lockForConfiguration()
                } catch {
                    CaptureDiagnostics.mark("focus bracket: camera could not be locked for focus: \(error.localizedDescription) [FOCUS_BRACKET]", level: .error)
                    finish(nil)
                    return
                }
                self.noteLensRequest()
                dev.setFocusModeLocked(lensPosition: sent) { _ in
                    finish((Double(dev.lensPosition), Int(Date().timeIntervalSince(started) * 1000)))
                }
                dev.unlockForConfiguration()
                self.sessionQueue.asyncAfter(deadline: .now() + Self.lensLockTimeout) {
                    finish((Double(dev.lensPosition), Int(Date().timeIntervalSince(started) * 1000)))
                }
            }
        }
    }

    /// Single with the focus bracket on: `shots` photos with the lens stepped from near to far around where it is now
    /// (Scope small steps, No scope wider), each saved on its own with the bracket's id and its lens position. A camera
    /// that cannot hold a lens position, or refuses the first one, takes one ordinary photo, said on screen and logged.
    /// Afterwards the focus is put back as it was. No RAW (as the exposure bracket).
    @MainActor
    private func runFocusBracket(_ shots: Int, adjustments: PictureSettings, setup: SetupRecord?, crop: AspectCrop?) async throws {
        let id = FocusBracket.newId()
        let scope = scopeMode == .scope
        let step = FocusBracket.step(scope: scope)
        lastFocusBracket = []
        lastFocusBracketFallback = nil
        if rawEnabled { CaptureDiagnostics.mark("focus bracket \(id): RAW not taken in a bracket (processed photos only) [FOCUS_BRACKET]") }
        // Where the lens and focus are now, and which camera holds a lens position.
        let found: (dev: AVCaptureDevice, name: String, lens: Double, mode: AVCaptureDevice.FocusMode)? = await withCheckedContinuation { c in
            sessionQueue.async {
                guard let pick = self.focusBracketDevice() else { c.resume(returning: nil); return }
                c.resume(returning: (pick.device, pick.name, Double(pick.device.lensPosition), pick.device.focusMode))
            }
        }
        func fallback(_ why: String) async throws {
            lastFocusBracketFallback = why
            CaptureDiagnostics.mark("focus bracket \(id): \(why); one photo taken instead [FOCUS_BRACKET]", level: .warning)
            show("This camera cannot focus-bracket – one photo taken")
            let photo = try await takePhoto(raw: false, fast: false)
            await queueSave("single") {
                await self.finishAndSave([photo], adjustments: adjustments, setup: setup, success: "Saved to Photos", crop: crop)
            }
        }
        guard let found else {
            let virtual = device?.isVirtualDevice ?? false
            try await fallback("unsupported: this camera can't lock a lens position (\(virtual ? "virtual camera" : "one lens"), \(scope ? "Scope" : "No scope"))")
            return
        }
        let positions = FocusBracket.plan(shots: shots, current: found.lens, step: step)
        CaptureDiagnostics.mark(FocusBracket.planLine(id: id, current: found.lens, step: step, positions: positions, camera: found.name, scope: scope))
        let started = Date()
        var taken: [(FocusBracket.Taken, CapturedPhoto)] = []
        defer { burstProgress = nil }
        do {
            for (i, position) in positions.enumerated() {
                burstProgress = i + 1
                guard let lock = await lockLensForBracket(found.dev, at: position) else { break }
                let t = FocusBracket.Taken(index: i + 1, asked: position, reached: lock.reached)
                CaptureDiagnostics.mark(FocusBracket.shotLine(id: id, t, of: positions.count, settleMs: lock.ms),
                                        level: t.reachedOK ? .info : .warning)
                if i == 0 && !t.reachedOK {
                    // Refused (No scope's lens lock, 2026-12-30 macro worker: "focus set to lens refused"): one photo.
                    await restoreFocusAfterBracket(found.dev, mode: found.mode, lens: found.lens, id: id)
                    try await fallback(String(format: "refused: asked lens %.3f, the lens stayed at %.3f (%@)", position, lock.reached, found.name))
                    return
                }
                let photo = try await takePhoto(raw: false, fast: false)
                taken.append((t, photo))
            }
        } catch {
            await restoreFocusAfterBracket(found.dev, mode: found.mode, lens: found.lens, id: id)
            throw error
        }
        await restoreFocusAfterBracket(found.dev, mode: found.mode, lens: found.lens, id: id)
        lastFocusBracket = taken.map(\.0)
        let verdict = FocusBracket.check(taken.map(\.0))
        CaptureDiagnostics.mark(String(format: "focus bracket %@ taken: %d of %d photos in %.2f s; lens positions %@ [FOCUS_BRACKET]", id, taken.count,
                                       positions.count, Date().timeIntervalSince(started), verdict == nil ? "as asked" : "NOT as asked: \(verdict!)"),
                                level: verdict == nil ? .info : .warning)
        guard !taken.isEmpty else {
            warningMonitor.saveFailed("Photo not saved – the camera returned no bracket photos")
            return
        }
        let count = positions.count
        await queueSave("focus bracket", photos: taken.count) {
            for (t, photo) in taken {
                var record = setup
                record?.mode = .focusBracket
                record?.bracketId = id
                record?.bracketIndex = t.index
                record?.bracketCount = count
                record?.focusBracketLens = t.asked
                record?.focusBracketStep = (step * 10000).rounded() / 10000
                record?.lensPosition = t.reached.map { ($0 * 10000).rounded() / 10000 }
                record?.focusMode = "Locked"
                await self.finishAndSave([photo], adjustments: adjustments, setup: record,
                                         success: "Saved focus bracket \(t.index) of \(count)", crop: crop)
            }
        }
    }

    /// Puts the focus back as it was before the focus bracket (auto modes as they were, a locked lens where it was),
    /// logged with where the lens is then.
    private func restoreFocusAfterBracket(_ dev: AVCaptureDevice, mode: AVCaptureDevice.FocusMode, lens: Double, id: String) async {
        if mode == .locked {
            let back = await lockLensForBracket(dev, at: lens)
            CaptureDiagnostics.mark(String(format: "focus bracket %@: focus put back, locked at %.3f (lens now %@) [FOCUS_BRACKET]", id, lens,
                                           back.map { String(format: "%.3f", $0.reached) } ?? "unknown"))
            return
        }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            sessionQueue.async {
                do {
                    try dev.lockForConfiguration()
                    if dev.isFocusModeSupported(mode) { dev.focusMode = mode }
                    dev.unlockForConfiguration()
                    CaptureDiagnostics.mark(String(format: "focus bracket %@: focus put back to %@ (lens %.3f) [FOCUS_BRACKET]", id,
                                                   Self.focusModeName(mode), dev.lensPosition))
                } catch {
                    CaptureDiagnostics.mark("focus bracket \(id): focus could not be put back: \(error.localizedDescription) [FOCUS_BRACKET]", level: .error)
                }
                c.resume()
            }
        }
    }

    /// Merge bracket (E3): the bracket's saved photos merged into one more photo (BracketMerge.swift), saved after
    /// them; the bracket's photos are kept whatever happens. Off the main thread; logged with time and memory.
    @MainActor
    private func saveMergedBracket(_ saved: BracketSavedPhotos, id: String, setup: SetupRecord?) async {
        let inputs = saved.inputs
        guard inputs.count >= ExposureMerge.countRange.lowerBound else {
            CaptureDiagnostics.mark("merged bracket \(id): not made, \(inputs.count) photo(s) saved (2 or more needed) [MERGE_BRACKET]", level: .warning)
            show("Merged photo not made – too few bracket photos saved")
            return
        }
        var record = setup
        record?.photoName = PhotoNaming.next(mode: SetupRecord.Mode.mergedBracket.rawValue)
        let base = record
        let geo = saved.geo
        lastMergedBracket = nil
        let outcome = await Task.detached(priority: .utility) { () -> BracketMerge.Outcome in
            let context = CIContext(options: [.cacheIntermediates: false])
            return BracketMerge.merge(inputs, id: id, setup: base, context: context,
                                      available: { Double(os_proc_available_memory()) / 1_048_576 },
                                      log: { CaptureDiagnostics.mark("merged bracket \(id): \($0) [MERGE_BRACKET]") })
        }.value
        let line = BracketMerge.doneLine(id: id, photos: inputs.count, outcome)
        CaptureDiagnostics.mark(line + " [MERGE_BRACKET]", level: outcome.data == nil ? .warning : .info)
        lastMergedBracket = outcome
        guard let data = outcome.data else {
            if let r = outcome.refusal {
                show("Merged photo not made: \(MergeExposuresRun.message(r))")
            } else {
                show("Merged photo not made")
            }
            return
        }
        var photo = CapturedPhoto(processed: data)
        photo.geo = geo
        photo.photoName = record?.photoName
        if let failed = await PhotoLibrary.save([photo]) {
            warningMonitor.saveFailed("Photo not saved – \(Self.shownReason(failed))")
            CaptureDiagnostics.mark("merged bracket \(id): save FAILED: \(failed) [MERGE_BRACKET]", level: .error)
        } else {
            // The source list without the photos' names (they can hold the typed session name; never in the log).
            let fields = ExposureMerge.readProvenance(data)
            let record = SetupRecord.readFields(from: data).fields
            CaptureDiagnostics.mark("merged bracket \(id): saved, \(fields["mergeSourceCount"] ?? "?") sources ("
                                    + inputs.map { "#\($0.index) \(Bracketing.evText($0.ev)) EV" }.joined(separator: ", ")
                                    + "), record mode \(record["mode"] ?? "none"), bracketId \(record["bracketId"] ?? "none") [MERGE_BRACKET]")
            show("Saved merged photo")
        }
    }

    /// The bracket's photos as the camera can take them now (session queue reads the device), logged per photo.
    private func bracketPlan(_ b: BracketSettings, id: String) async throws -> (shots: [Bracketing.Shot], manual: Bool, requests: [[Bracketing.Shot]]?,
                                                                                 range: Bracketing.Range) {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                guard let d = self.device else {
                    continuation.resume(throwing: CaptureError.noData)
                    return
                }
                let manual = d.exposureMode == .custom
                let f = d.activeFormat
                let shots = manual
                    ? Bracketing.manualPlan(b, duration: d.exposureDuration.seconds, iso: Double(d.iso),
                                            minDuration: f.minExposureDuration.seconds, maxDuration: f.maxExposureDuration.seconds,
                                            minISO: Double(f.minISO), maxISO: Double(f.maxISO))
                    : Bracketing.autoPlan(b, currentBias: Double(d.exposureTargetBias), minBias: Double(d.minExposureTargetBias),
                                          maxBias: Double(d.maxExposureTargetBias))
                let maxCount = self.photoOutput.maxBracketedCapturePhotoCount
                for s in shots { CaptureDiagnostics.mark(Bracketing.shotLine(id: id, s, of: shots.count)) }
                CaptureDiagnostics.mark("bracket \(id): camera takes at most \(maxCount) photos per bracket request [BRACKET]")
                // How far the camera can go: auto exposure stops at its longest auto shutter, manual at the format's.
                let range = Bracketing.Range(minSeconds: f.minExposureDuration.seconds,
                                             maxSeconds: manual ? f.maxExposureDuration.seconds : d.activeMaxExposureDuration.seconds,
                                             minISO: Double(f.minISO), maxISO: Double(f.maxISO))
                CaptureDiagnostics.mark(String(format: "bracket %@: camera range 1/%.0f–1/%.0f s, ISO %.0f–%.0f [BRACKET]", id,
                                               1 / max(range.minSeconds, 1e-9), 1 / max(range.maxSeconds, 1e-9), range.minISO, range.maxISO))
                continuation.resume(returning: (shots, manual, Bracketing.requests(shots, maxPerRequest: maxCount), range))
            }
        }
    }

    /// One bracket request (session queue): returns when iOS has delivered every photo of it. Given up like a single
    /// capture if never delivered.
    private func takeBracketRequest(_ shots: [Bracketing.Shot], manual: Bool, id: String, request: Int, of requests: Int) async throws -> CapturedPhoto {
        try mountingRefusesPhoto()
        return try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                // The phone hold (PhoneHold.swift): Scope's calibrated hold, No scope's horizon level, a run's own.
                let captureAngle: CGFloat? = CGFloat(self.captureHoldAngle)
                if let connection = self.photoOutput.connection(with: .video), let angle = captureAngle,
                   connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
                let photoFlip = self.photoFlip(captureAngle: captureAngle)
                let available = self.photoOutput.availablePhotoCodecTypes
                let codec = CaptureDiagnostics.photoCodec(preferred: available.contains(.hevc) ? .hevc : .jpeg, available: available)
                let each: [AVCaptureBracketedStillImageSettings] = shots.map { s in
                    if manual, let dur = s.duration, let iso = s.iso {
                        return AVCaptureManualExposureBracketedStillImageSettings.manualExposureSettings(
                            exposureDuration: CMTime(seconds: dur, preferredTimescale: 1_000_000), iso: Float(iso))
                    }
                    return AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: Float(s.targetBias ?? 0))
                }
                let settings = AVCapturePhotoBracketSettings(rawPixelFormatType: 0, processedFormat: [AVVideoCodecKey: codec],
                                                             bracketedSettings: each)
                // iOS: brackets get no multi-frame processing; speed is always allowed (never above the output's maximum).
                settings.photoQualityPrioritization = .speed
                // Standard size like every photo but a Full-resolution Single (J15: the output's maximum is the 48 MP size on
                // phones that have it; build 13 merge).
                settings.maxPhotoDimensions = self.photoDimensions(full: false)
                if self.photoOutput.isLensStabilizationDuringBracketedCaptureSupported { settings.isLensStabilizationEnabled = true }
                // "Shutter sound" off applies to the bracket too (ShutterSound, R4; build 13 merge).
                if ShutterSound.suppress(soundOn: UserDefaults.standard.object(forKey: ShutterSound.key) as? Bool ?? true,
                                         supported: self.photoOutput.isShutterSoundSuppressionSupported) {
                    settings.isShutterSoundSuppressionEnabled = true
                }
                let uid = settings.uniqueID
                CaptureDiagnostics.mark("bracket \(id): request \(request) of \(requests) (capture \(uid)): \(shots.count) photos, \(manual ? "manual" : "auto") exposure, codec \(codec.rawValue), lens stabilization \(settings.isLensStabilizationEnabled ? "on" : "off") [BRACKET]")
                let shotGeo = self.captureGeo.shotGeo()
                let resolveGeo: (() -> CaptureGeo?)? = shotGeo.pending ? { [captureGeo = self.captureGeo] in captureGeo.resolve(shotGeo) } : nil
                let motionToken = self.motionMonitor.beginPeak()
                // keepsBracketParts: only this request's photos are kept apart (the slow still is a one-photo bracket too,
                // and is the photo itself; SlowShutterRules.photoPart, build 13 fix 2026-12-31).
                let processor = PhotoCaptureProcessor(geo: shotGeo.geo, resolveGeo: resolveGeo, flip: photoFlip,
                                                      keepsBracketParts: true, onCaptured: nil) { result in
                    self.sessionQueue.async { self.processors[uid] = nil }
                    let peak = self.motionMonitor.endPeak(motionToken)
                    continuation.resume(with: result.map { shot in
                        var shot = shot
                        shot.bracketParts = shot.bracketParts.map { var p = $0; p.motionPeak = peak; return p }
                        return shot
                    })
                }
                self.processors[uid] = processor
                self.photoOutput.capturePhoto(with: settings, delegate: processor)
                self.capturesAsked += 1
                let longest = shots.compactMap(\.duration).max() ?? (self.device?.exposureDuration.seconds ?? 0) * 4
                let limit = 15 + 4 * Double(shots.count) * max(0, longest.isFinite ? longest : 0)
                self.sessionQueue.asyncAfter(deadline: .now() + limit) {
                    guard let stuck = self.processors[uid] else { return }
                    CaptureDiagnostics.mark(String(format: "bracket %@: capture %lld NOT DELIVERED %.0f s after it was asked: given up [BRACKET]", id, uid, limit), level: .error)
                    if stuck.abandon() { self.processors[uid] = nil }
                }
            }
        }
    }

    /// The exposure the camera wrote into a photo's EXIF: shutter (s), ISO and exposure bias (EV).
    nonisolated static func exifExposure(_ data: Data) -> (seconds: Double, iso: Double, bias: Double)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let t = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue else { return nil }
        let iso = ((exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.doubleValue) ?? 0
        let bias = (exif[kCGImagePropertyExifExposureBiasValue] as? NSNumber)?.doubleValue ?? 0
        return (t, iso, bias)
    }

    // MARK: - Remote control

    /// Current state, shown by the control panel and mirrored to a connected remote phone.
    var snapshot: RemoteState {
        RemoteState(
            lensPosition: lensPosition,
            isFocusLocked: isFocusLocked,
            isManualExposure: isManualExposure,
            isExposureLocked: isExposureLocked,
            exposureBias: exposureBias,
            exposureDuration: exposureDuration,
            iso: iso,
            minDuration: minDuration,
            maxDuration: maxDuration,
            minISO: minISO,
            maxISO: maxISO,
            whiteBalance: whiteBalance,
            temperature: temperature,
            tint: tint,
            zoom: Double(zoom),
            maxZoom: Double(maxZoom),
            rawSupported: rawSupported,
            rawEnabled: rawEnabled,
            captureMode: captureMode,
            stabilizeVideo: stabilizeVideo,
            isRecording: isRecording,
            recordingSeconds: recordingSeconds,
            motionTrigger: motionTrigger,
            isArmed: isArmed,
            triggerStatus: triggerStatus,
            repeatSettings: repeatSettings,
            isRepeating: isRepeating,
            repeatShots: repeatShots,
            repeatNextIn: repeatNextIn,
            repeatElapsed: repeatElapsed,
            batteryPercent: batteryPercent,
            picture: picture,
            countdown: countdown,
            isWaitingForSteady: isWaitingForSteady,
            shake: shake,
            burstProgress: burstProgress,
            // A full save queue holds the shutter too; older remotes only read isCapturing.
            isCapturing: isCapturing || savesFull,
            message: message,
            warnings: warnings,
            viewEnhanced: viewEnhanced && !fieldPowerSaver,
            viewEnhancementPaused: viewEnhancementPaused,
            nightMode: nightMode,
            screenDark: screenDark,
            fieldPowerSaver: fieldPowerSaver,
            fieldPowerThreshold: fieldPowerThresholdForOlderRemotes,
            fieldPowerMode: fieldPowerMode.rawValue,
            setups: setupsState,
            loupeAreaSupported: true,
            controlsReadback: controlsReadback,
            pendingSaves: pendingSaves,
            shotsTaken: shotsTaken,
            tapAction: tapAction,
            focusAutoOnly: true,
            eyepieceRing: eyepieceRing.map { r in
                EyepieceRingInfo(fitZoom: EyepieceRing.fitZoom(r, maxZoom: Double(maxZoom)), offsetX: r.offsetX,
                                 offsetY: r.offsetY, meteringCorrection: Double(meterBias),
                                 flip: flipMode == .off ? nil : flipMode.rawValue)
            },
            fitToEyepieceSupported: true,
            diagnosticsSupported: true,
            fastShooting: FastShootingState(burst: burst, fastShutter: fastShutter, shutterLimit: shutterLimit,
                                            preCaptureSeconds: FrameBurstSettings.preCaptureSeconds,
                                            highSpeedBurst: FrameBurstSettings.highSpeedBurst,
                                            preRollSeconds: preRollSeconds, preRollArmed: preRollArmed,
                                            preCaptureBest: preCaptureBest),
            luckyTarget: luckyTarget,
            focusReading: focusReading,
            viewBoost: fieldPowerSaver ? 0 : viewBoost,
            darkFrame: darkFrame,
            darkFramesSupported: true,
            darkProgress: darkProgress,
            stackFrames: stackFrames,
            isLongStacking: isLongStacking,
            lastShot: lastShot,
            scopeFocusSupported: true,
            scopeFocus: scopeFocus,
            aeafLockSupported: true,
            lastPhotoActionsSupported: true,
            aeafLock: aeafLock?.rawValue,
            theme: ThemeStore.chosenNow,
            driftArrow: driftArrow,
            driftArrowSupported: true,
            mounting: mounting.isOn,
            mountingSupported: true,
            scopeMode: scopeMode.rawValue,
            lensZooms: scopeMode == .noScope && !lensInfo.lensButtons.isEmpty ? lensInfo.lensButtons : nil,
            minZoom: Double(minZoom),
            activeLens: activeLens.rawValue,
            levelTilt: remoteLevelTilt,
            levelPitch: remoteLevelPitch,
            levelPitchCalibrated: remoteLevelPitchCalibrated,
            tipMean: tipLight?.mean,
            tipClipped: tipLight?.clipped,
            customExposureSupported: customExposureSupported,
            aspectRatio: usableAspectRatio.rawValue,
            aspectCrop: aspectMaskNow?.sent,
            hold: remoteHold,
            metering: metering.rawValue,
            meteringCorrection: (Double(meterBias) * 10).rounded() / 10,
            bracket: bracket,
            bracketExtras: true,
            videoSettings: videoSettings,
            videoOffered: videoOffered,
            audioLevel: isRecording && videoSettings.sound ? audioLevel : nil,
            videoCrop: captureMode == .video ? videoCrop : nil,
            bayerRawSupported: bayerRawSupported,
            proRAWSupported: proRAWSupported,
            rawKind: rawKind.rawValue,
            fullResolutionPixels: ResolutionRule.full(photoSizes),
            photoResolution: photoResolution.rawValue,
            slowShutter: slowShutterState,
            macro: MacroState(on: macroOn, plan: macroCapability.plan.rawValue, focusRange: focusRange.rawValue,
                              focusRangeSupported: focusRangeSupported),
            liveComposite: liveComposite.map {
                var state = $0.state
                state.elapsedSeconds = Date().timeIntervalSince($0.started)
                return state
            },
            suggestion: suggestion,
            focusWarning: focusWarning
        )
    }

    /// Where the command being handled came from, for the log ("remote" or "camera phone").
    private(set) var commandSource = "camera phone"

    func handle(_ command: RemoteCommand, from source: String = "camera phone") {
        commandSource = source
        if command.countsAsRemoteUse, fieldPowerSaver { noteStillSceneTouch() }
        // When I move: someone is using the phone or the remote, a photo may follow: a fresh precise fix for 15 s.
        if command.countsAsRemoteUse, recordLocation { captureGeo.wantFreshFix() }
        // An exact repeat within half a second is ignored, whatever its source (remote, this
        // phone's buttons, volume buttons or a Bluetooth clicker).
        if command != .frameAck {
            let now = Date()
            // Shutter presses are never de-duplicated here: the link doesn't duplicate messages,
            // and two real presses sent 50 ms apart can arrive bunched closer than any window
            // (field build, remote over Wi-Fi, 2026-12-12 09:22: 2 of 8 dropped). The phone that is
            // tapped keeps its own 30 ms bounce guard (RemoteLink.send).
            var isShutter = false
            if case .shutter = command { isShutter = true }
            if !isShutter, command == lastHandledCommand, now.timeIntervalSince(lastHandledTime) < RemoteLink.duplicateWindow(for: command) {
                CaptureDiagnostics.mark("ignored duplicate \(command.logText)")
                return
            }
            lastHandledCommand = command
            lastHandledTime = now
            logCommand(command, source: source)
        }
        // Mounting mode: nothing that takes a picture or changes the camera (MountingRules; logged either way).
        if refusedWhileMounting(command) { return }
        // No scope: the scope's own aids are not carried out (ScopeModeRules; logged and said).
        if refusedInScopeMode(command, source: source) { return }
        // Recording: what the person set by hand stays (VideoRecordingHold; logged and said).
        if refusedWhileRecording(command, source: source) { return }
        switch command {
        case .setVideoSettings(let settings): setVideoSettings(settings, source: source)
        case .setPhotoVideo(let video): setPhotoVideo(video, source: source)
        case .setMounting(let on): setMounting(on, source: source)
        case .setScopeMode(let raw): setScopeMode(raw: raw, source: source)
        case .shutter(let delay): shutter(delay: delay)
        case .dismissWarning(let id): MainActor.assumeIsolated { warningMonitor.dismiss(id) }
        case .record(let start, let delay):
            // Idempotent: a start while recording (or a stop while not) is ignored.
            if start {
                if isRecording {
                    CaptureDiagnostics.mark("record start ignored: already recording")
                } else {
                    shutter(delay: delay)
                }
            } else if isRecording {
                stopRecording()
            } else {
                CaptureDiagnostics.mark("record stop ignored: not recording")
            }
        case .repeatRun(let start, let delay):
            // Idempotent like .record: a start while running (or a stop while not) is ignored.
            if start {
                if isRepeating {
                    CaptureDiagnostics.mark("repeat start ignored: already running")
                } else {
                    startRepeat(delay: delay)
                }
            } else if isRepeating {
                stopRepeat(reason: "stopped")
            } else {
                CaptureDiagnostics.mark("repeat stop ignored: not running")
            }
        case .setRepeat(let settings): setRepeat(settings)
        case .setLensPosition(let value): noteScopeFocusByUser(value); setLensPosition(value)
        case .setScopeFocus(let on):
            if on {
                startScopeFocus(owner: source == "camera phone" ? .camera : .remote, source: source)
            } else {
                stopScopeFocus(source: source)
            }
        case .focusAtInfinity: noteScopeFocusByUser(1); focusAtInfinity()
        case .setTapAction(let action): setTapAction(action)
        case .setBurst(let shots, let keep): setBurst(BurstSettings(shots: shots, keep: keep))
        case .setFastShutter(let on): setFastShutter(on)
        case .setShutterLimit(let limit): traceExposureCommand("shutter limit"); setShutterLimit(limit)
        case .setPreCapture(let seconds): setPreCapture(seconds)
        case .setHighSpeedBurst(let enabled): setHighSpeedBurst(enabled)
        case .setPreRoll(let seconds): setPreRoll(seconds)
        case .setPreCaptureBest(let on): setPreCaptureBest(on)
        case .focusAndLockCentre: focusAndLock(atDevicePoint: CGPoint(x: 0.5, y: 0.5)); noteScopeFocusByUser(nil)
        case .unlock: unlock(); noteScopeFocusByUser(nil)
        case .autoFocusOnly: autoFocusOnly(); noteScopeFocusByUser(nil)
        case .fitZoomToEyepiece: fitZoomToEyepiece()
        case .toggleExposureLock: toggleExposureLock()
        case .setExposureBias(let value): setExposureBias(value)
        case .setManualExposure(let duration, let iso): setManualExposure(duration: duration, iso: iso)
        case .setISOAuto(let on): setISOAuto(on)
        case .setISOCeiling(let ceiling): setISOCeiling(ceiling)
        case .stopAndKeep: MainActor.assumeIsolated { stopAndKeepLiveComposite(source: source) }
        case .setMacro(let on): setMacro(on, source: source)
        case .setFocusRange(let raw): setFocusRange(raw: raw, source: source)
        case .autoExposure: setAutoExposure()
        case .autoWhiteBalance: setAutoWhiteBalance()
        case .lockWhiteBalance: lockWhiteBalance()
        case .setWhiteBalance(let t, let ti): setWhiteBalance(temperature: t, tint: ti)
        case .setZoom(let value): setZoom(CGFloat(value))
        case .focusAt(let x, let y):
            // Portrait picture point as the remote shows it (flipped when Flip picture is on) -> camera sensor point
            // (back camera, sensor landscape, never flipped). Review E13 2026-12-27: the hardcoded (y, 1 - x) focused
            // the opposite side of the frame with Mirror, Upside down or Turned round.
            tapToFocus(atDevicePoint: LoupeArea.devicePoint(fromPicturePoint: CGPoint(x: x, y: y), flip: flipMode))
        case .setPreviewLoupe(let on):
            // A remote on an older build: its loupe is always the centre.
            setStreamLoupe(on, area: .centre)
        case .setPreviewLoupeArea(let on, let x, let y):
            setStreamLoupe(on, area: LoupeArea(x: x, y: y))
        case .moveLoupe(let x, let y):
            setStreamLoupe(nil, area: LoupeArea(x: x, y: y))
        case .frameAck:
            frameQueue.async { self.awaitingAck = false }
        case .setStreamRate(let fps):
            let wanted = min(max(fps.isFinite ? fps : Self.streamMaxFPS, 0), Self.streamMaxFPS)
            let watching = wanted > 0
            if remoteWatching != watching {
                remoteWatching = watching
                CaptureDiagnostics.mark("remote \(watching ? "showing the live picture again" : "not showing the live picture (asks for none)")\(fieldPowerSaver ? ": power saver screen \(watching ? "dark" : "on")" : "")")
            }
            frameQueue.async {
                guard self.streamRequestedFPS != wanted else { return }
                self.streamRequestedFPS = wanted
                CaptureDiagnostics.mark(String(format: "live picture: the remote asks for %.0f a second", wanted))
            }
        case .setRaw(let on): setRaw(on)
        case .setCaptureMode(let mode): setCaptureMode(mode)
        case .suggestion(let kind, let answer): answerSuggestion(kind: kind, answer: answer, source: source)
        case .dismissFocusWarning: dismissFocusWarning(source: source)
        case .setLuckyTarget(let target): setLuckyTarget(target)
        case .resetFocusBest: focusAid.requestReset(from: source)
        case .logFocusReading: focusAid.requestLog(from: source)
        case .setViewBoost(let stops): setViewBoost(stops)
        case .setStackFrames(let n): setStackFrames(n)
        case .darkFrames(let take):
            if take {
                Task { @MainActor in await self.takeDarkFrames() }
            } else {
                MainActor.assumeIsolated { removeDarkFrames() }
            }
        case .setStabilizeVideo(let on): setStabilizeVideo(on)
        case .setAspectRatio(let raw): setAspectRatio(raw: raw, source: source)
        case .setMetering(let raw): setMetering(raw: raw, source: source)
        case .setBracket(let b): setBracket(b, source: source)
        case .setRawKind(let raw):
            guard let kind = RawKind(rawValue: raw) else { CaptureDiagnostics.mark("raw kind: unknown value \"\(raw)\" ignored"); break }
            setRawKind(kind)
        case .setPhotoResolution(let raw):
            guard let choice = PhotoResolution(rawValue: raw) else { CaptureDiagnostics.mark("photo resolution: unknown value \"\(raw)\" ignored"); break }
            setPhotoResolution(choice)
        case .setMotionTrigger(let sensitivity): setMotionTrigger(sensitivity)
        case .setArmed(let on): setArmed(on)
        case .setPicture(let settings): setPicture(settings)
        case .setPreviewEnhanced(let on): setViewEnhanced(on)
        case .setNightMode(let on): setNightMode(on)
        case .setScreenDark(let on): setScreenDark(on)
        case .setFieldPowerSaver(let on): setFieldPowerSaver(on)
        case .setFieldPowerThreshold(let percent): setFieldPowerThreshold(percent)
        case .setFieldPowerMode(let raw):
            if let mode = FieldPowerMode(rawValue: raw) { setFieldPowerMode(mode) }
            else { CaptureDiagnostics.mark("field power saver setting \"\(raw)\" not known; ignored", level: .warning) }
        case .setups(let action):
            switch action {
            case .loadConfiguration, .selectFraming:
                if scopeFocusTicket != nil {
                    show("Finish the scope focus assistant before loading saved settings")
                    return
                }
            default: break
            }
            handleSetup(action)
        case .controlsTestStep(let id, let check): controlsTestStep(id, check: check, source: source)
        case .lockAEAFAt(let x, let y):
            // Portrait picture point as shown -> camera sensor point, un-flipped, as focusAt.
            lockAEAF(atDevicePoint: LoupeArea.devicePoint(fromPicturePoint: CGPoint(x: x, y: y), flip: flipMode))
        case .lastPhoto(let action):
            let model = self
            Task { @MainActor in
                let shown = await LastPhotoActions.perform(action, from: source)
                if let shown { model.show(shown) }
            }
        case .setTheme(let theme):
            // From the remote's Appearance: this phone's theme for Night off (Night itself is setNightMode).
            let refused = ThemeStore.onMain("a theme from the \(source)") { ThemeStore.shared.adopt(theme, from: source) }
            if let message = refused ?? nil { show(message) } else if refused != nil, nightMode { setNightMode(false) }
        }
    }

    /// Last time each slider's command was logged, and the newest one not yet logged (main).
    private var commandLogAt: [String: Date] = [:]
    private var commandLogPending: [String: RemoteCommand] = [:]

    /// One log line for every command this phone carries out, with where it came from, so a
    /// control that "does nothing" can be traced on the phone that executes it (device test
    /// 2026-12-11: exposure, white balance, zoom, RAW, mode, trigger, picture and Repeat changes
    /// had no such line). Always on (worker-logging, 2026-12-11), including this phone's own
    /// controls ("asked by camera phone"). Slider commands at most 2 a second (4 in test mode);
    /// the last value of a move always. Setups names appear as tags (logText).
    private func logCommand(_ command: RemoteCommand, source: String) {
        if case .controlsTestStep = command { return }
        // A command that takes a picture names its source (on-screen shutter, side button, remote, Siri/Shortcuts, …):
        // the iPhone 13's unwanted photos (2026-12-26) all read "asked by camera phone", screen or side button alike.
        if MountingRules.isCapture(kind: MountingRules.kind(ofLogText: command.logText)) {
            CaptureDiagnostics.mark(MountingLog.shutterCommand(command.logText, commandSource: source))
            return
        }
        guard let key = command.sliderKey else {
            CaptureDiagnostics.mark("command \(command.logText) (asked by \(source))")
            return
        }
        let now = Date()
        let interval = CaptureDiagnostics.isEnabled ? 0.25 : 0.5
        if now.timeIntervalSince(commandLogAt[key] ?? .distantPast) >= interval {
            commandLogAt[key] = now
            commandLogPending[key] = nil
            CaptureDiagnostics.mark("command \(command.logText) (asked by \(source))")
            return
        }
        let first = commandLogPending[key] == nil
        commandLogPending[key] = command
        guard first else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, let last = self.commandLogPending.removeValue(forKey: key) else { return }
            self.commandLogAt[key] = Date()
            CaptureDiagnostics.mark("command \(last.logText) (asked by \(source), last of a slider move)")
        }
    }

    /// The remote's loupe as the stream actually crops it (frameQueue's values), for the controls test.
    func streamLoupeReadback(_ completion: @escaping (Bool, LoupeArea) -> Void) {
        frameQueue.async {
            let on = self.streamLoupe, area = self.streamLoupeArea
            DispatchQueue.main.async { completion(on, area) }
        }
    }

    /// The remote's loupe: on/off (nil keeps it) and the area cropped for its stream. Moves are
    /// logged at most twice a second; on/off and where it is always.
    private func setStreamLoupe(_ on: Bool?, area: LoupeArea) {
        if let on {
            CaptureDiagnostics.mark("stream loupe \(on ? "on" : "off") at \(area.logText) (asked by \(commandSource))")
        } else {
            LoupeLog.moving(area, phone: "camera phone, stream for remote")
        }
        frameQueue.async {
            if let on {
                self.streamLoupe = on
                self.loggedCropArea = nil
            }
            self.streamLoupeArea = area
        }
    }

    /// Start or stop streaming the live picture to a connected remote.
    func setStreaming(_ on: Bool) {
        let wasStreaming = hasRemotePreview
        if hasRemotePreview != on { hasRemotePreview = on }
        if !remoteWatching { remoteWatching = true }
        if !on, scopeFocusOwner == .remote { stopScopeFocus(source: "remote disconnected") }
        // The remote went away while the camera phone's screen was off: wake it, since nothing else shows the picture
        // now (battery package 2026-12-27). The power saver's own darkening ends by itself (screenDark needs a remote).
        if !on, wasStreaming, prefersDarkScreen {
            prefersDarkScreen = false
            UserDefaults.standard.set(false, forKey: "cameraScreenDark")
            CaptureDiagnostics.mark("camera phone screen on: the remote disconnected while it was dark")
        }
        frameQueue.async {
            self.streamEnabled = on
            self.streamRequestedFPS = nil
            self.awaitingAck = false
            if !on {
                self.streamLoupe = false
                self.streamLoupeArea = .centre
            }
        }
    }

    // MARK: - Messages

    /// The camera could not start: the screen says why (in the phone's language), the log in English.
    private func fail(_ text: LocalizedStringResource) {
        log.error("\(text.english, privacy: .public)")
        let shown = text.shown
        DispatchQueue.main.async { self.status = .failed(shown) }
    }

    /// Messages reporting a failure are logged as errors, the rest as info.
    private static func messageLevel(_ text: String) -> DiagLevel {
        let lower = text.lowercased()
        return lower.contains("fail") || lower.contains("not saved") || lower.contains("allow ") || lower.contains("no video")
            || lower.contains("different version") ? .error : .info
    }

    private func report(_ text: LocalizedStringResource) {
        log.error("\(text.english, privacy: .public)")
        DispatchQueue.main.async { self.show(text) }
    }

    /// Short on-screen message (both phones), in this phone's language; logged in English with the code path that
    /// raised it. A literal passed here is translatable (Localizable.xcstrings).
    func show(_ text: LocalizedStringResource, file: String = #fileID, line: Int = #line) {
        show(shown: text.shown, english: text.english, file: file, line: line)
    }

    /// A message already in the phone's language (the system's own error texts, a text from the camera phone).
    func show(verbatim text: String, file: String = #fileID, line: Int = #line) {
        show(shown: text, english: text, file: file, line: line)
    }

    /// A save message with the "No telescope eyepiece seen" note after it when `noTelescope` (operator 2027-01-01: a
    /// Stack or Lucky in Scope lined up over the whole frame and no eyepiece circle was seen this session), shown 6 s
    /// instead of 2 so it can be read. `label` names the mode in the log.
    func showSaved(_ text: LocalizedStringResource, noTelescope: Bool, label: String, file: String = #fileID, line: Int = #line) {
        guard noTelescope else { show(text, file: file, line: line); return }
        let note: LocalizedStringResource = "No telescope eyepiece seen: focus is fixed at infinity in Scope. Switch to No scope?"
        CaptureDiagnostics.mark("\(label) saved over the whole frame in Scope, no eyepiece circle seen this session: "
                                + "the save message says so [NO_TELESCOPE_SAVE]")
        show(shown: text.shown + " " + note.shown, english: text.english + " " + note.english, seconds: 6, file: file, line: line)
    }

    /// Debug builds and test launches (-diagCapture YES), once per launch: any published value of this model written
    /// off the main thread is logged as "[OFF_MAIN_UI] SELF-CHECK FAIL: CameraModel.<name> …" (device tests fail on it).
    /// -diagOffMainProbe YES also proves both halves 4 s later: a message raised on a background queue (expect the
    /// "[OFF_MAIN_UI] message from …" line, then "message shown: Off-main test message"), and a write to an unobserved
    /// probe model (expect "[OFF_MAIN_UI] SELF-CHECK PROBE OK").
    private func startOffMainSelfCheck() {
        guard offMainSelfCheck == nil, OffMainUI.selfCheckWanted(testLaunch: CaptureDiagnostics.isEnabled) else { return }
        offMainSelfCheck = OffMainSelfCheck(watching: self, name: "CameraModel") { line in
            CaptureDiagnostics.mark(line, level: .error)
        }
        CaptureDiagnostics.mark("[OFF_MAIN_UI] self-check on: published values written off the main thread are reported")
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagOffMainProbe") else { return }
        let probe = OffMainProbeModel()
        let probeCheck = OffMainSelfCheck(watching: probe, name: "OffMainProbe", probe: true) { line in
            CaptureDiagnostics.mark(line)
        }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 4) {
            CaptureDiagnostics.mark("[OFF_MAIN_UI] probe: raising a message and a probe write on a background queue")
            self.show(verbatim: "Off-main test message")
            probe.value += 1
            // The probe model too: the self-check holds it weakly and names the change on the main queue after the write
            // (device run 2026-12-31 20:5x: released with this closure, the check found it gone and said nothing).
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withExtendedLifetime((probe, probeCheck)) {} }
        }
    }

    private func show(shown text: String, english: String, seconds: Double = 2, file: String, line: Int) {
        // On the main thread only (OffMainUI.swift): set from any other thread, SwiftUI rebuilt the control panel on
        // that thread and overflowed its small stack (build 12, iPhone 13, 2026-12-31 16:06:32 UTC, Stack cool-down).
        guard Thread.isMainThread else {
            OffMainUI.onMain("message", file: file, line: line, log: { CaptureDiagnostics.mark($0, level: .warning, file: file, line: line) }) {
                self.show(shown: text, english: english, seconds: seconds, file: file, line: line)
            }
            return
        }
        CaptureDiagnostics.mark("message shown: \(english)", level: Self.messageLevel(english), file: file, line: line)
        message = text
        // 2 s: over the photo in full screen, a message must be brief (operator 2026-12-11 23:34). The no-telescope save
        // note is longer and stays 6 s (showSaved).
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if message == text { message = nil }
        }
    }
}

extension CameraModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Runs on frameQueue for every preview frame.
    /// - Exposure analysis: ~5 times a second while warnings are on (always on the original frame).
    /// - This phone's adjusted live view: up to 30 frames a second while it is on.
    /// - Remote stream: at most one frame in flight (waits for the remote's ack, or 1 s if an ack
    ///   was lost), so the remote picture never lags behind a slow link.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard recordingActive else {
            handleFrame(sampleBuffer)
            return
        }
        let started = CACurrentMediaTime()
        handleFrame(sampleBuffer)
        frameStats.record(CACurrentMediaTime() - started)
    }

    /// Frames iOS discarded because the previous one was still being handled (counted while recording, and during a
    /// Lucky run: scoring straight from the camera's buffers must not starve its pool; independent review M2).
    func captureOutput(_ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        if recordingActive || preRollActive { frameStats.dropped += 1 }
        if lucky.isActive { lucky.noteDropped() }
    }

    private func handleFrame(_ sampleBuffer: CMSampleBuffer) {
        probeMainQueueIfDue()
        checkPicture(sampleBuffer)
        // Lucky mode (build 5) takes its frames straight from the live stream.
        if lucky.isActive, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            lucky.offer(pixelBuffer, time: CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds,
                        attitude: motionMonitor.latestMatrix)
        }
        // Pre-capture ring and high-speed burst (not while recording a video).
        if !recordingActive, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) {
            let t = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
            if t.isFinite {
                let pre = max(frameSettings.withLock { $0.preCapture },
                              preCaptureBestOn.withLock { $0 } ? PreCaptureBest.windowSeconds : 0)
                let speed = latestPicture.withLock { $0 }.flatMap { $0.measurable ? $0.confirmedSpeed : nil }
                frameCollector.offer(pb, time: t, exposure: { FrameSaving.exposure(of: sampleBuffer) },
                                     pictureSpeed: speed, preCaptureSeconds: pre)
                if let line = frameCollector.lineIfDue(now: t, preCaptureSeconds: pre) { CaptureDiagnostics.mark(line) }
            }
        }
        if !recordingActive, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) {
            lastFrameSize = (CVPixelBufferGetWidth(pb), CVPixelBufferGetHeight(pb))
        }
        if recordingActive || preRollActive {
            if recordingActive, recordingStopFlag.withLock({ $0 }) {
                endRecording(reportIfEmpty: false)
            } else if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                // At most 3 frames waiting for the encoder; beyond that the camera's buffer pool
                // would run dry, so skip the frame (counted) rather than stall the camera.
                let accepted = recordingPending.withLock { pending -> Bool in
                    guard pending < Self.recordingQueueLimit else { return false }
                    pending += 1
                    return true
                }
                if accepted {
                    let depth = recordingPending.withLock { $0 }
                    recordingPendingMax.withLock { $0 = max($0, depth) }
                }
                let now = CACurrentMediaTime()
                frameStats.offered += 1
                if frameStats.firstOffered == nil { frameStats.firstOffered = now }
                if accepted {
                    let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                    let settings = recordingPicture
                    recordingQueue.async {
                        self.recordFrame(pixelBuffer, time: time, settings: settings)
                        self.recordingPending.withLock { $0 -= 1 }
                    }
                } else {
                    frameStats.encoderBusy += 1
                    if frameStats.skipPlaces.count < 20 {
                        let ms = (now - (frameStats.firstOffered ?? now)) * 1000
                        frameStats.skipPlaces.append(String(format: "#%d +%.0f ms", frameStats.offered, ms))
                    }
                }
            }
        }
        let now = Date()
        if now.timeIntervalSince(frameThermalRead) >= 1 {
            frameThermalRead = now
            let thermal = CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState
            if thermal != frameThermal {
                let paused = Self.pausesViewEnhancement(thermal)
                let (local, stream) = Self.liveRates(thermal: thermal, recording: recordingActive || preRollActive, fieldPowerSaver: framePowerSaver)
                CaptureDiagnostics.mark(String(format: "live view: thermal %@ -> enhanced views %@, adjusted live view %.0f fps, remote stream %.0f fps",
                                               Self.thermalName(thermal), paused || framePowerSaver ? "PAUSED (photos still adjusted)" : "allowed",
                                               local, stream))
                frameThermal = thermal
                DispatchQueue.main.async {
                    if self.viewEnhancementPaused != paused { self.viewEnhancementPaused = paused }
                }
            }
        }
        let hot = Self.pausesViewEnhancement(frameThermal)
        let (localFPS, streamFPS) = Self.liveRates(thermal: frameThermal, recording: recordingActive || preRollActive, fieldPowerSaver: framePowerSaver)
        let wantDetect = scopeFocusFrames == nil && detectSensitivity != .off && now >= detectCooldownUntil
            && now.timeIntervalSince(lastDetect) >= Self.detectInterval
        // Also for Protect highlights (Metering.swift): its loop reads the blown share, even with the warnings off.
        let wantAnalysis = (analysisEnabled || frameMetering.needsBlownShare) && now.timeIntervalSince(lastAnalysis) >= Self.analysisInterval
        let wantLocal = localEnhanced && !framePowerSaver && !hot && localFrameSink != nil && (!framePicture.isNeutral || frameBoost > 0)
            && now.timeIntervalSince(lastLocalFrame) >= 1.0 / localFPS
        let sinceLast = now.timeIntervalSince(lastFrameSent)
        // The remote's request under heat, camera pressure and the power saver; nothing during a Lucky or Stack run
        // (battery package 2026-12-27, StreamRate). An older remote asks nothing: build 11's caps apply.
        let streamRate = StreamRate.camera(requested: streamRequestedFPS, thermalCap: streamFPS,
                                           pressureCap: StreamRate.pressureCap(framePressure),
                                           saverCap: framePowerSaver ? 6 : nil, heavyRun: heavyRunActive)
        if streamEnabled, streamRate != loggedStreamRate {
            loggedStreamRate = streamRate
            CaptureDiagnostics.mark(String(format: "live picture to the remote: %.0f a second (asked %@, heat %@, camera pressure %@%@%@)",
                                           streamRate, streamRequestedFPS.map { String(format: "%.0f", $0) } ?? "nothing (older remote)",
                                           Self.thermalName(frameThermal), framePressure.name,
                                           framePowerSaver ? ", power saver" : "", heavyRunActive ? ", paused for a Lucky or Stack run" : ""))
        }
        let wantStream = streamEnabled && frameSink != nil && streamRate > 0 && !liveCompositeOnRemote
            && !(awaitingAck && sinceLast < 1.0)
            && sinceLast >= 1.0 / streamRate
        let frameTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let wantPicture = pictureCadence.take(frameTime, rate: PictureSteadiness.rate(hot: hot))
        var focusPick = focusAid.area(remoteLoupe: streamEnabled && streamLoupe, remoteArea: streamLoupeArea, now: now)
        if focusShown, !focusAid.isOn {
            focusShown = false
            DispatchQueue.main.async { self.focusReading = nil }
        }
        // Focus peaking: at half rate while the phone is hot.
        let peaking = peakingSink == nil ? nil : peakingRequest.withLock { $0 }
        let wantPeaking = peaking != nil && frameTime.isFinite
            && frameTime - lastPeaking >= 1 / (FocusPeaking.rate / (hot ? 2 : 1)) - 0.005
        // Scope focus helper: 5 readings a second while it runs (ScopeFocus / FocusHelper.swift).
        var wantScopeFocus = scopeFocusFrames != nil && now.timeIntervalSince(scopeFocusFrameAt) >= 0.2
        let wantRing = now.timeIntervalSince(lastRingCheck) >= 0.5
        guard wantAnalysis || wantLocal || wantStream || wantDetect || wantPicture || focusPick != nil || wantPeaking
                || wantScopeFocus || wantRing,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // Sensor frames are landscape; rotate to the portrait the app uses.
        let frame = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)

        // One upright grey copy of the frame from its own Y plane, shared by the ring, the Armed trigger and the exposure
        // histogram (LiveLuma; research 2026-12-27, live analysis item 3), made only when one of them runs on this frame.
        // Up to build 11 each ran its own Core Image render (colour conversion, GPU submit, blocking read back).
        let triggerRuns = wantDetect && frameShakeStill && now >= frameMotionHoldUntil
        var sharedLuma: LumaImage?
        if wantRing || triggerRuns || wantAnalysis {
            let t0 = CACurrentMediaTime()
            sharedLuma = LiveLuma.upright(pixelBuffer)
            frameWork.luma += CACurrentMediaTime() - t0
            frameWork.lumaCount += 1
            if sharedLuma == nil {
                frameWork.lumaFallback += 1
                // Why the copy fell back to Core Image, logged once per reason (review 2026-12-27: an unknown tone curve
                // must not be silently treated as BT.709).
                if let reason = LiveLuma.unsupportedReason(pixelBuffer), !lumaFallbackLogged.contains(reason) {
                    lumaFallbackLogged.insert(reason)
                    CaptureDiagnostics.mark("live grey copy: \(reason); the ring, trigger and histogram use Core Image for these frames")
                }
            }
        }
        // Power saver: is the scene still (StaticScene)? Twice a second, on the ring check's grey copy.
        if framePowerSaver, wantRing, let luma = sharedLuma { updateStillScene(luma, now: now) }

        // The loupe's focus aid and the scope focus helper on the same area: one measurement serves both (item 8). When
        // one of them is due and the other reads the same area, the other is measured now too, so the two stay in step
        // and the area is measured once per frame instead of twice.
        let scopeArea = scopeFocusFrames.map { $0.owner == .remote ? streamLoupeArea : scopeFocusCameraArea }
        func sameArea(_ a: LoupeArea, _ b: LoupeArea) -> Bool { abs(a.x - b.x) <= 0.01 && abs(a.y - b.y) <= 0.01 }
        if wantScopeFocus, focusPick == nil, let scopeArea,
           let forced = focusAid.area(remoteLoupe: streamEnabled && streamLoupe, remoteArea: streamLoupeArea, now: now, ignoringRate: true),
           sameArea(forced.area, scopeArea) {
            focusPick = forced
        }
        if let pick = focusPick, !wantScopeFocus, let scopeArea, sameArea(pick.area, scopeArea) { wantScopeFocus = true }
        // Shared only for exactly the same crop of this same frame (review 2026-12-27); anything else is measured.
        var focusShare = FocusMeter.SharedMeasurement()
        let meterFocus: (CGRect) -> FocusMeter.Sample? = { [self] rect in
            if let cached = focusShare.reuse(frame: frameTime, rect: rect) {
                frameWork.focusShared += 1
                return cached
            }
            let t0 = CACurrentMediaTime()
            let sample = FocusMeter.measure(frame.cropped(to: rect), context: ciContext)
            frameWork.focus += CACurrentMediaTime() - t0
            frameWork.focusCount += 1
            focusShare.store(frame: frameTime, rect: rect, sample: sample)
            return sample
        }

        if wantPicture {
            let frameLong = Float(max(CVPixelBufferGetWidth(pixelBuffer), CVPixelBufferGetHeight(pixelBuffer)))
            let sample = pictureSteadiness.analyse(pixelBuffer, fallback: { frame }, time: frameTime,
                                                   photoScale: framePhotoLongSide / max(frameLong, 1),
                                                   context: ciContext)
            if let sample {
                frameWork.picture += sample.cost
                frameWork.pictureCPU += sample.cpuCost
                frameWork.pictureCount += 1
                if !sample.fastPath { frameWork.pictureSlowPath += 1 }
                if sample.measurable { picturePeaks.record(sample.confirmedSpeed) }
                latestPicture.withLock { $0 = sample }
                pictureSecond.add(sample)
                pictureTen.add(sample)
                pictureDrift.add(sample)
                func driftText(_ measured: PictureDrift.Reading?) -> String {
                    measured.map {
                        String(format: "; drift %.1f, %.1f photo px/s (%.0f s, %d checks, scatter %.0f)", $0.x, $0.y, $0.seconds, $0.checks, $0.spread)
                    } ?? "; drift not measured"
                }
                if let line = pictureSecond.lineIfDue(now: frameTime) {
                    // Test-mode log only (CaptureDiagnostics.testOnlyPrefixes): the always-on log gets the 10 s line.
                    let measured = pictureDrift.reading()
                    CaptureDiagnostics.mark(line + driftText(measured))
                    updateDriftArrow(Self.fakeDrift ?? measured, now: frameTime)
                }
                if let line = pictureTen.lineIfDue(now: frameTime) {
                    CaptureDiagnostics.mark(line + driftText(pictureDrift.reading()))
                }
                // Nil (first frame, warm-up) changes nothing: the dot keeps the sensors' level until a
                // measurement arrives, and a stale one is ignored after 0.5 s.
                DispatchQueue.main.async { self.handlePictureSample(sample) }
            }
        }

        if wantPeaking, let peaking, let sink = peakingSink {
            lastPeaking = frameTime
            let started = CACurrentMediaTime()
            if let result = FocusPeaking.marks(from: pixelBuffer, crop: peaking.crop, rim: peaking.rim, buffers: peakingBuffers) {
                let spent = CACurrentMediaTime() - started
                frameWork.peaking += spent
                frameWork.peakingCount += 1
                peakingTally.add(seconds: spent, result: result)
                sink(result.image, peaking.crop)
            } else {
                peakingTally.failed += 1
            }
            if let line = peakingTally.lineIfDue("camera phone", now: now) {
                CaptureDiagnostics.mark(line + ", frame thread QoS \(Self.qosName(qos_class_self()))")
                if let problem = peakingTally.problem { CaptureDiagnostics.mark("log self-check: \(problem)", level: .error) }
            }
        }

        if wantScopeFocus { measureScopeFocus(frame, at: now, meter: meterFocus) }

        if wantDetect {
            lastDetect = now
            if frameShakeStill && now >= frameMotionHoldUntil {
                let t0 = CACurrentMediaTime()
                let grid = sharedLuma.map { SceneMotionDetector.grid(from: $0) } ?? SceneMotionDetector.grid(from: frame, context: ciContext)
                let t1 = CACurrentMediaTime()
                // Only inside the eyepiece circle when one is seen (its edge stays put while the scene drifts). The ring
                // is in the upright frame: centre as fractions, radius as a fraction of the height.
                let aspect = sharedLuma.map { Float($0.width) / Float(max($0.height, 1)) }
                    ?? Float(frame.extent.width / max(frame.extent.height, 1))
                let circle = frameRing.map { SceneMotionDetector.Circle(centreX: Float($0.centreX), centreY: Float($0.centreY),
                                                                       radius: Float($0.radius), aspect: aspect) }
                let result = detector.feed(grid, sensitivity: detectSensitivity, circle: circle)
                frameWork.detectGrid += t1 - t0
                frameWork.detectFeed += CACurrentMediaTime() - t1
                frameWork.detectCount += 1
                if result.pictureMoved {
                    setTriggerStatus(.pausedPictureMoved)
                    CaptureDiagnostics.mark(String(format: "detect: whole picture shifted %.2f,%.2f cells — phone/scope moved or light changed, starting afresh",
                                                   result.shift.dx, result.shift.dy))
                } else {
                    setTriggerStatus(.watching)
                }
                // Always-on (drift fix 2026-12-27): the whole-picture shift taken out (cells; one cell is 1/48 of 70% of
                // the picture's width), the change left after it, the threshold, and whether it fired.
                if now.timeIntervalSince(lastDetectTick) >= 1 {
                    lastDetectTick = now
                    CaptureDiagnostics.mark(String(format: "detect tick: shift %.2f,%.2f cells, score %.4f (threshold %.4f), fired %@, circle %@",
                                                   result.shift.dx, result.shift.dy, result.score, detectSensitivity.threshold ?? -1,
                                                   result.fire ? "yes" : "no", circle == nil ? "none" : "\(result.insideCells) cells"))
                }
                if let threshold = detectSensitivity.threshold, result.score > threshold / 2 || result.fire {
                    CaptureDiagnostics.mark(String(format: "motion score %.4f (threshold %.4f), shift %.2f,%.2f cells, change at %@%@",
                                                   result.score, threshold, result.shift.dx, result.shift.dy,
                                                   result.change.map { String(format: "%.2f,%.2f of the picture", $0.x, $0.y) } ?? "none",
                                                   result.fire ? " FIRE" : ""))
                }
                if result.fire {
                    // Held off until the main queue sets the real cooldown after the capture.
                    detectCooldownUntil = now.addingTimeInterval(3600)
                    DispatchQueue.main.async { self.motionTriggered() }
                }
            } else {
                // The phone is moving, or was within the last second: everything shifts, so
                // start the background afresh once it has settled.
                if triggerStatus != .pausedPhoneMoving {
                    CaptureDiagnostics.mark("detect: paused, phone moving (still \(frameShakeStill), hold \(String(format: "%.1f", max(0, frameMotionHoldUntil.timeIntervalSince(now)))) s)")
                }
                setTriggerStatus(.pausedPhoneMoving)
                detector.reset()
            }
        }

        if let pick = focusPick,
           let reading = focusAid.measure(frame, area: pick.area, whose: pick.whose,
                                          zoom: Double(device?.videoZoomFactor ?? 1), now: now, meter: meterFocus) {
            focusShown = true
            DispatchQueue.main.async {
                // Published when what is shown changes, not on every reading (the state goes to the remote).
                if self.focusReading?.text != reading.text || self.focusReading?.atBest != reading.atBest {
                    self.focusReading = reading
                }
            }
        }

        // The eyepiece ring, twice a second (EyepieceRing.swift): cheap (a 120 px wide grey copy). Not in No scope (no
        // eyepiece there: the whole frame is metered and lined up, and the search's cost is saved; E23).
        // Twice a second in both modes. Up to build 12 the time was noted only when the ring was searched, so in No scope
        // every frame counted as due and got the grey copy (about 30 a second for nothing; found 2026-12-30).
        if wantRing { lastRingCheck = now }
        if wantRing && frameRingSearch {
            let t0 = CACurrentMediaTime()
            checkRing(frame, frameTime: frameTime, luma: sharedLuma)
            frameWork.ring += CACurrentMediaTime() - t0
            frameWork.ringCount += 1
        }
        // Out-of-focus warning (FocusWarning.swift): the edge width of a 160 × 160 window at the centre of the Y plane,
        // at the ring's twice a second, only while the focus is fixed (main sets focusBlurWanted).
        if wantRing, focusBlurWanted.withLock({ $0 }) {
            let zoomNow = Double(device?.videoZoomFactor ?? 1)
            if let r = FocusBlur.read(pixelBuffer, zoom: zoomNow, at: Date().timeIntervalSinceReferenceDate) {
                focusBlurReading.withLock { $0 = r }
            }
        }

        if wantAnalysis {
            lastAnalysis = now
            // Inside the eyepiece's circle only, when there is one: the black edge is not part of the picture.
            let circle = frameRing.map { ExposureAnalysis.Circle(centreX: $0.centreX, centreY: $0.centreY, radius: $0.radius) }
            let t0 = CACurrentMediaTime()
            let level = frameZebraLevel
            let analysis = sharedLuma.flatMap { ExposureAnalysis.analyze(pixelBuffer: pixelBuffer, luma: $0, circle: circle, level: level) }
                ?? ExposureAnalysis.analyze(frame, context: ciContext, circle: circle, level: level)
            frameWork.exposure += CACurrentMediaTime() - t0
            frameWork.exposureCount += 1
            if let analysis { frameBlown = Double(analysis.clippedFraction) }
            DispatchQueue.main.async {
                if self.analysisEnabled { self.exposure = analysis }
            }
        }

        // The metering choice (Metering.swift), at the ring's twice a second, on the same grey copy: Centre-weighted and
        // Spot measure their area, Protect highlights takes the latest blown share. Whole picture needs nothing here.
        if wantRing, frameMetering != .whole {
            meterFrame(sharedLuma)
        }

        if wantLocal, let localSink = localFrameSink {
            let localStarted = CACurrentMediaTime()
            defer {
                let spent = CACurrentMediaTime() - localStarted
                frameWork.local += spent
                frameWork.localFrames += 1
                if recordingActive { frameStats.localViewTotal += spent }
            }
            lastLocalFrame = now
            let e = frame.extent
            let scale = min(1, Self.localLongSide / max(e.width, e.height))
            let small = frame
                .transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            var black: HazeFilter.BlackLevels?
            // With Bright view on and Original chosen, the local view is brightened but not adjusted.
            let adjustLocal = streamEnhanced && !framePicture.isNeutral
            if adjustLocal, framePicture.haze != .off {
                if let cached = localHazeBlack, now.timeIntervalSince(cached.at) < Self.hazeBlackInterval {
                    black = cached.levels
                } else {
                    let levels = measureHazeBlack(small)
                    localHazeBlack = (levels, now)
                    black = levels
                }
            }
            let adjusted = BrightView.apply(adjustLocal ? PictureFilter.apply(small, settings: framePicture, context: ciContext, hazeBlack: black)
                                                        : small, stops: frameBoost)
            if let image = ciContext.createCGImage(adjusted, from: small.extent) {
                localSink(image)
            }
        }

        guard wantStream, let sink = frameSink else { return }
        let streamStarted = CACurrentMediaTime()
        defer {
            frameWork.stream += CACurrentMediaTime() - streamStarted
            frameWork.streamFrames += 1
        }
        var image = frame
        let full = image.extent
        if streamLoupe {
            // A quarter of the frame each way, at the remote's chosen area, at the live frame's own
            // resolution (not the sensor's: 1128x1504 frames on an iPhone 12), for judging focus.
            let crop = streamLoupeArea.cropRect(in: full)
            image = image.cropped(to: crop)
            if streamLoupeArea != loggedCropArea, now.timeIntervalSince(loggedCropAt) >= 0.5 {
                loggedCropArea = streamLoupeArea
                loggedCropAt = now
                CaptureDiagnostics.mark(String(format: "stream loupe crop: area %@ -> x %.0f y %.0f (from bottom) %.0fx%.0f of %.0fx%.0f",
                                               streamLoupeArea.logText, crop.minX - full.minX, crop.minY - full.minY,
                                               crop.width, crop.height, full.width, full.height))
            }
        }
        let scale = min(1, Self.streamWidth / image.extent.width)
        image = image
            .transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        if streamEnhanced && !framePowerSaver && !hot {
            var black: HazeFilter.BlackLevels?
            if framePicture.haze != .off {
                if let cached = streamHazeBlack, cached.loupe == streamLoupe,
                   now.timeIntervalSince(cached.at) < Self.hazeBlackInterval {
                    black = cached.levels
                } else {
                    let levels = measureHazeBlack(image)
                    streamHazeBlack = (levels, now, streamLoupe)
                    black = levels
                }
            }
            image = PictureFilter.apply(image, settings: framePicture, context: ciContext, hazeBlack: black)
        }
        if frameBoost > 0 && !framePowerSaver && !hot { image = BrightView.apply(image, stops: frameBoost) }
        guard let colourSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = ciContext.jpegRepresentation(
                of: image, colorSpace: colourSpace,
                options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.5])
        else { return }
        awaitingAck = true
        lastFrameSent = now
        frameWork.streamBytes += jpeg.count
        sink(jpeg)
    }

    /// J18 (LiveComposite.swift): while a run's result builds up, the remote gets that picture instead of live frames.
    func setLiveCompositeOnRemote(_ on: Bool) {
        frameQueue.async { self.liveCompositeOnRemote = on }
    }

    /// Sends one preview of the result so far to the remote (at most one a second), when the remote takes the stream.
    func sendLiveCompositeFrame(_ jpeg: Data) {
        frameQueue.async {
            guard self.streamEnabled, let sink = self.frameSink else { return }
            self.lastFrameSent = Date()
            self.frameWork.streamBytes += jpeg.count
            sink(jpeg)
        }
    }

    /// Haze black levels of a live frame, timed for the load line (frameQueue).
    private func measureHazeBlack(_ image: CIImage) -> HazeFilter.BlackLevels {
        let started = CACurrentMediaTime()
        defer {
            frameWork.black += CACurrentMediaTime() - started
            frameWork.blackCount += 1
        }
        return HazeFilter.blackLevels(of: image, context: ciContext)
    }

    /// A hot phone shows the original picture on both screens; photos and videos keep their
    /// adjustments. Operator rule 2026-12-10: when overheating, enhancement goes into the photos
    /// only, and the user is told why. The adjusted live view and the adjusted stream were most of
    /// the app's CPU on an iPhone 12 (load test 2026-12-10: 52% with the enhanced view, ~5% without).
    static func pausesViewEnhancement(_ thermal: ProcessInfo.ThermalState) -> Bool {
        thermal == .serious || thermal == .critical
    }

    /// Frame-rate caps (adjusted live view, remote stream) for the phone's temperature; a hot
    /// phone also sends the remote fewer frames. The plain camera preview is unaffected.
    static func liveRates(thermal: ProcessInfo.ThermalState, recording: Bool, fieldPowerSaver: Bool = false) -> (local: Double, stream: Double) {
        let local = recording ? localRecordingFPS : localMaxFPS
        let stream: Double
        switch thermal {
        case .critical: stream = 4
        case .serious: stream = 8
        default: stream = streamMaxFPS
        }
        return (local, fieldPowerSaver ? min(stream, 6) : stream)
    }
}

// MARK: - Eyepiece ring (EyepieceRing.swift)

extension CameraModel {
    /// Frame queue: looks for the ring in a frame whose zoom has settled, keeps a ring seen at a lower zoom while too
    /// little of it is in view (RingKeeper), and hands the reading to the main queue.
    /// `luma`: the frame's shared upright grey copy (LiveLuma), halved to the ring's 120 px; nil: Core Image's copy.
    private func checkRing(_ frame: CIImage, frameTime: Double, luma: LumaImage?) {
        // The zoom this frame was taken at: the device's, once a change has had time to reach the picture. Frame times
        // are host seconds (CACurrentMediaTime's clock); an unreadable one counts as now.
        let host = CACurrentMediaTime()
        let taken = frameTime.isFinite && abs(frameTime - host) < 5 ? frameTime : host
        let ramping = device?.isRampingVideoZoom ?? false
        let deviceZoom = Double(device?.videoZoomFactor ?? 1)
        if abs(deviceZoom - ringDeviceZoom) > 0.001 {
            // Changed without setZoom (or before its note arrived): counted from now.
            ringDeviceZoom = deviceZoom
            ringZoomChangedAt = host
        }
        if !EyepieceRing.zoomSettled(frameTime: taken, changedAt: ringZoomChangedAt, ramping: ramping) {
            // Logged once per zoom change.
            if ringSkipLogged != ringZoomChangedAt {
                ringSkipLogged = ringZoomChangedAt
                CaptureDiagnostics.mark(String(format: "eyepiece ring: reading skipped, frame taken %.2f s after the zoom changed to %.2f%@",
                                               taken - ringZoomChangedAt, deviceZoom, ramping ? " (zoom still moving)" : ""))
            }
            return
        }
        let rotation = ringMotionPeak.withLock { peak -> Double in
            let v = peak
            peak = 0
            return v
        }
        guard let small = luma.map({ l -> (luma: [UInt8], width: Int, height: Int) in
            let half = LiveLuma.halved(l)
            return (half.pixels, half.width, half.height)
        }) ?? Self.eyepieceLuma(frame, context: ciContext) else { return }
        let found = EyepieceRing.find(luma: small.luma, width: small.width, height: small.height)
        let reading = ringKeeper.next(found, frameZoom: deviceZoom, now: host, rotation: rotation,
                                      luma: small.luma, width: small.width, height: small.height)
        frameRing = reading.frame
        DispatchQueue.main.async { self.ringMeasured(reading, frameZoom: deviceZoom, found: found) }
    }

    /// Frame queue: the frame searched for the ring (EyepieceRing.find).
    nonisolated static func findEyepieceRing(_ image: CIImage, context: CIContext, width: Int = 120) -> EyepieceRing.Result {
        guard let small = eyepieceLuma(image, context: context, width: width) else { return .none("no frame") }
        return EyepieceRing.find(luma: small.luma, width: small.width, height: small.height)
    }

    /// Frame queue: a small grey copy of the frame, `width` px wide.
    nonisolated static func eyepieceLuma(_ image: CIImage, context: CIContext, width: Int = 120) -> (luma: [UInt8], width: Int, height: Int)? {
        let extent = image.extent
        guard extent.width > 1, extent.height > 1 else { return nil }
        let scale = CGFloat(width) / extent.width
        let height = max(1, Int((extent.height * scale).rounded()))
        let small = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rowBytes = width * 4
        var pixels = [UInt8](repeating: 0, count: rowBytes * height)
        context.render(small, toBitmap: &pixels, rowBytes: rowBytes, bounds: CGRect(x: 0, y: 0, width: width, height: height),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        var luma = [UInt8](repeating: 0, count: width * height)
        for i in 0..<(width * height) {
            let r = Int(pixels[i * 4]), g = Int(pixels[i * 4 + 1]), b = Int(pixels[i * 4 + 2])
            luma[i] = UInt8((r * 54 + g * 183 + b * 19) >> 8)
        }
        return (luma, width, height)
    }

    /// Main: publishes the ring (in zoom-1 terms) when it changes noticeably, logs it, and keeps the metering on the
    /// image only (RingWatch). `frameZoom`: the zoom the frame read was taken at.
    func ringMeasured(_ reading: RingKeeper.Reading, frameZoom: Double, found: EyepieceRing.Result) {
        // No telescope (operator 2027-01-01): the finder's own reading (before a kept ring stands in for it), as a typed
        // reason, for NoTelescopeWatch; any ring seen or kept counts as a telescope for this session's save note.
        let now = Date().timeIntervalSinceReferenceDate
        var reasonName = "ring"
        switch found {
        case .ring: ringFinderNoTelescope = (now, false)
        case .none(let why):
            ringFinderNoTelescope = (now, why.kind.saysNoTelescope)
            // partialArc by how dark its dark side is (tens of levels): a real eyepiece surround is near black.
            reasonName = why.kind.rawValue + (why.dark.map { "(dark \(Int($0 / 10) * 10)s)" } ?? "")
        }
        // A telescope counts as seen only when the finder itself finds a circle in 3 of its last 10 readings (5 s): a desk
        // gave one stray "circle" in 58 readings, kept 3 s by RingKeeper (iPhone 12, 2027-01-01 20:52), which would have
        // stopped the No telescope count for the whole stay in Scope.
        if case .ring = found { ringFinderHits.append(true) } else { ringFinderHits.append(false) }
        if ringFinderHits.count > 10 { ringFinderHits.removeFirst(ringFinderHits.count - 10) }
        if ringFinderConfirmed { ringSeenThisSession = true }
        ringReasonTally[reasonName, default: 0] += 1
        if let since = ringReasonTallySince {
            if now - since >= 30 {
                // [RING_REASONS]: what the finder said over 30 s in Scope (tuning the no-telescope reasons; device check).
                let parts = ringReasonTally.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
                CaptureDiagnostics.mark("eyepiece ring: finder readings over 30 s [RING_REASONS]: \(parts); zoom \(String(format: "%.1f", frameZoom))")
                ringReasonTally = [:]
                ringReasonTallySince = now
            }
        } else {
            ringReasonTallySince = now
        }
        // Metering on the image only: with auto exposure and a ring seen, the phone is told the difference between the
        // whole frame and the image; otherwise no correction.
        let out = ringWatch.measured(reading.result, frame: reading.frame, frameZoom: frameZoom, maxZoom: Double(maxZoom),
                                     autoExposure: !isManualExposure && !isExposureLocked)
        for line in reading.lines + out.lines { CaptureDiagnostics.mark(line) }
        // The ring correction is one part of the metering choice's correction (Metering.swift MeteringWatch).
        if out.biasChanged { updateMetering(area: nil, blown: nil) }
        // Published (and sent to the remote) only on a real change, not on every reading.
        if out.publishedChanged || out.biasChanged { eyepieceRing = ringWatch.published }
        let ringNow = ringWatch.published
        driftRing.withLock { $0.ring = ringNow }
        // The hint the Zoom tab shows (ControlPanel.ringHint), logged with the screen offset each time it changes.
        let side = ringWatch.published.flatMap { EyepieceRing.side(offsetX: $0.offsetX, offsetY: $0.offsetY) }
        let hintKey = side?.rawValue ?? "none"
        if hintKey != lastRingHint {
            lastRingHint = hintKey
            let offset = ringWatch.published.map { String(format: "%+.2f,%+.2f", $0.offsetX, $0.offsetY) } ?? "none"
            let flipNote = flipMode == .off ? "" : ", flip \(flipMode.logName)"
            CaptureDiagnostics.mark("eyepiece ring: hint \(side.map { "\"\(flipMode.ringHintEnglish($0))\"" } ?? "none") (screen offset \(offset)\(flipNote))")
        }
    }

    /// Main: zoom just far enough to crop the ring away (the Zoom tab's and the remote's "Fit to eyepiece"). The button
    /// is always shown (as on Android); without a ring it says so.
    func fitZoomToEyepiece() {
        guard let r = eyepieceRing else {
            CaptureDiagnostics.mark("eyepiece ring: Fit to eyepiece – no ring seen, zoom left at \(String(format: "%.2f", zoom))")
            show("No eyepiece ring seen")
            return
        }
        // The published ring is in zoom-1 terms, so its fit factor is the zoom to set, from any zoom (in or out).
        let target = CGFloat(EyepieceRing.fitZoom(r, maxZoom: Double(maxZoom)))
        CaptureDiagnostics.mark(String(format: "eyepiece ring: Fit to eyepiece, zoom %.2f → %.2f (circle off-centre %+.2f,%+.2f)%@",
                                       zoom, target, r.offsetX, r.offsetY, target >= maxZoom ? "; limited by the maximum zoom" : ""))
        setZoom(target)
    }
}

// MARK: - Scope / No scope (ScopeMode.swift, Design/Scope-Modes.md, plan E23)

extension CameraModel {
    /// The back camera for a mode: Scope the main (wide) lens alone, as before (it never switches lens); No scope the
    /// phone's virtual camera with the most lenses (ScopeLens.deviceChoice), or the main lens when it has none.
    nonisolated static func scopeCamera(for mode: ScopeMode) -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera,
                                                   .builtInWideAngleCamera]
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back).devices
        let choice = ScopeLens.deviceChoice(mode, available: Set(found.map(\.deviceType.rawValue)))
        return found.first { $0.deviceType.rawValue == choice }
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    nonisolated static func lensKind(_ type: AVCaptureDevice.DeviceType) -> ScopeLens.Kind {
        switch type {
        case .builtInUltraWideCamera: return .ultraWide
        case .builtInTelephotoCamera: return .telephoto
        default: return .wide
        }
    }

    /// The lenses of a camera, ultra wide first, with the zooms where each next one takes over.
    nonisolated static func lensInfo(of d: AVCaptureDevice) -> ScopeLens.Info {
        guard d.isVirtualDevice else { return .mainOnly }
        let order = ScopeLens.Kind.allCases
        let kinds = d.constituentDevices.map { lensKind($0.deviceType) }
            .sorted { (order.firstIndex(of: $0) ?? 0) < (order.firstIndex(of: $1) ?? 0) }
        return ScopeLens.Info(lenses: kinds, switchOvers: d.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue),
                              isVirtual: true)
    }

    /// Main, with each motion reading: No scope's level line from that reading's gravity. Nothing is worked out while
    /// nobody can see it (Scope, this screen's line off or dark, and no remote showing the picture); a new step only
    /// past the hysteresis band; the remote's copy at most twice a second (review 2026-12-29).
    private func updateLevelLine(_ now: Date) {
        let shows = ScopeAids.of(scopeMode).levelIndicator
        let local = shows && levelLineOn && !screenDark
        let remote = shows && hasRemotePreview && remoteWatching
        // The phone lying nearly flat (rollDeg nil, audit D6): no line (it spun), but the front/back tilt stays (the
        // scope's elevation matters most when it points high; Design/Phone-Hold.md).
        guard local || remote, motionMonitor.rollDeg != nil || motionMonitor.pitchDeg != nil else {
            levelRoll = nil
            levelPitchShown = nil
            if levelTilt != nil { levelTilt = nil }
            if remoteLevelTilt != nil { remoteLevelTilt = nil }
            if levelPitch != nil { levelPitch = nil }
            if remoteLevelPitch != nil { remoteLevelPitch = nil }
            if remoteLevelPitchCalibrated != nil { remoteLevelPitchCalibrated = nil }
            return
        }
        let next = motionMonitor.rollDeg.map { ScopeLevel.updated(levelRoll, rollDeg: $0) }
        levelRoll = next
        // Scope with a scope calibration: the scope's own elevation, else the phone camera's (No scope ignores it).
        let isScope = scopeMode == .scope
        let reading = ScopePitch.reading(isScope: isScope, cameraDeg: motionMonitor.pitchDeg, scopeDeg: motionMonitor.scopePitchDeg)
        if levelPitchSourceLogged != reading.calibrated {
            // A switch of source starts the steps afresh (the two elevations differ by the eyepiece's angle).
            if levelPitchSourceLogged != nil { levelPitchShown = nil }
            levelPitchSourceLogged = reading.calibrated
            CaptureDiagnostics.mark(ScopePitch.sourceLogText(calibrated: reading.calibrated,
                                                             offsetDeg: captureGeo.aimCalibration?.offsetDeg, isScope: isScope))
        }
        let nextPitch = reading.deg.map { ScopePitch.updated(levelPitchShown, pitchDeg: $0) }
        levelPitchShown = nextPitch
        let shown: Double? = local ? next : nil
        if levelTilt != shown { levelTilt = shown }
        let shownPitch: Double? = local ? nextPitch : nil
        if levelPitch != shownPitch { levelPitch = shownPitch }
        if levelPitchCalibrated != reading.calibrated { levelPitchCalibrated = reading.calibrated }
        if !remote {
            if remoteLevelTilt != nil { remoteLevelTilt = nil }
            if remoteLevelPitch != nil { remoteLevelPitch = nil }
            if remoteLevelPitchCalibrated != nil { remoteLevelPitchCalibrated = nil }
        } else if remoteLevelTilt != next || remoteLevelPitch != nextPitch || remoteLevelPitchCalibrated != reading.calibrated,
                  now.timeIntervalSince(remoteLevelAt) >= ScopeLevel.remoteInterval {
            remoteLevelTilt = next
            remoteLevelPitch = nextPitch
            remoteLevelPitchCalibrated = reading.calibrated
            remoteLevelAt = now
        }
    }

    /// Main: the lenses of a mode's camera (the current ones for the current mode, else looked up).
    func lensInfoForMode(_ mode: ScopeMode) -> ScopeLens.Info {
        if mode == scopeMode && (lensInfo.isVirtual || mode == .scope) { return lensInfo }
        return Self.scopeCamera(for: mode).map(Self.lensInfo(of:)) ?? .mainOnly
    }

    /// The busy state that refuses a switch (ScopeModeRules.refusal).
    private var scopeModeBusy: ScopeModeRules.Busy {
        ScopeModeRules.Busy(mounting: mounting.isOn, capturing: isCapturing, recording: isRecording, repeating: isRepeating,
                            longStacking: isLongStacking, countingDown: countdown != nil || isWaitingForSteady,
                            // Photos still being processed and saved (isCapturing clears before that ends), and an armed
                            // motion trigger, which may fire at any moment (review 2026-12-29).
                            photosInFlight: pendingSaves > 0 || pendingFrameSaves > 0, armed: isArmed)
    }

    /// Main: the remote's (or an assistant's) setScopeMode, by raw value. An unknown value is refused and logged.
    func setScopeMode(raw: String, source: String) {
        guard let mode = ScopeMode(rawValue: raw) else {
            CaptureDiagnostics.mark(ScopeModeLog.refused(to: raw, by: source, reason: "unknown mode"), level: .warning)
            return
        }
        setScopeMode(mode, source: source)
    }

    /// Main: switches Scope / No scope. Refused (logged, said on screen) while mounting or while anything takes pictures;
    /// returns whether the mode is `mode` afterwards. `carrySettings`: put the focus, exposure and white balance back on
    /// the new camera (false when a configuration is loaded right after, which sets its own).
    @discardableResult
    func setScopeMode(_ mode: ScopeMode, source: String, carrySettings: Bool = true) -> Bool {
        guard mode != scopeMode else {
            CaptureDiagnostics.mark(ScopeModeLog.alreadyIn(mode, by: source))
            return true
        }
        if let reason = ScopeModeRules.refusal(scopeModeBusy) {
            CaptureDiagnostics.mark(ScopeModeLog.refused(to: mode.rawValue, by: source, reason: reason), level: .warning)
            switch reason {
            case "mounting": show("Mode not switched while mounting – tap Done first")
            case "recording": show("Mode not switched while recording – try again after it")
            case "repeating": show("Mode not switched while Repeat is running – try again after it")
            case "long stack": show("Mode not switched while the long stack runs – try again after it")
            case "timer": show("Mode not switched during the timer – try again after it")
            case "saving": show("Mode not switched while photos are being saved – try again in a moment")
            case "armed": show("Mode not switched while the motion trigger is armed – disarm it first")
            default: show("Mode not switched while taking a photo – try again after it")
            }
            return false
        }
        let from = scopeMode
        CaptureDiagnostics.mark(ScopeModeLog.switched(from: from, to: mode, by: source, lens: activeLens, zoom: Double(zoom)))
        // The person's RAW choice in the mode being left, put back when they return (review 2026-12-29).
        UserDefaults.standard.set(rawEnabled, forKey: ScopeModeRules.rawKey(from))
        // Each mode its own last settings (operator 2026-12-30: Scope's Action carried into No scope made its photos worse
        // than the Camera app's). The mode being left keeps its own (and its selected configuration); nothing is saved
        // while the camera swaps (the new mode's settings arrive with the new camera).
        // Only once the saved settings were put back at start (before that the model holds defaults, not the person's).
        let leaving = currentSettings()
        if settingsSaver != nil {
            leaving.save(from)
            savedSettings = leaving
            UserDefaults.standard.set(setups.selectedConfiguration, forKey: ScopeModeSettings.selectedKey(from))
            CaptureDiagnostics.mark(ScopeModeSettingsLog.kept(from, summary: leaving.summary))
        }
        holdSettingsSave()
        // Macro is No scope's (J16): it ends here and comes back with No scope's settings (saved above with macro on).
        if macroOn { endMacroForModeSwitch(to: mode) }
        // The new mode's own, or the Photo default the first time in No scope; a configuration loaded right after
        // (carrySettings false) sets everything itself.
        let entering = SavedCameraSettings.load(mode)
        let enterSource = ScopeModeSettings.source(for: mode, hasSaved: entering != nil, loadingConfiguration: !carrySettings)
        let enter: SavedCameraSettings? = carrySettings
            ? entering ?? (mode == .noScope ? SavedCameraSettings.photoDefault : SavedCameraSettings()) : nil
        // The new camera's lenses known now (not only once it runs), so a zoom set right after (a configuration's 0.5x)
        // is not clamped to the old camera's range. Saved only once the new camera is in (switchScopeCamera); a failed
        // swap puts all of this back (rollBackScopeMode).
        let rollback = ScopeModeRollback(mode: from, lensInfo: lensInfo, minZoom: minZoom)
        let info = lensInfoForMode(mode)
        scopeMode = mode
        lensInfo = info
        minZoom = CGFloat(mode == .noScope ? info.minUserZoom : 1)
        applyScopeAids(mode, reason: "switched by \(source)")
        holdModeChanged("the switch to \(mode == .scope ? "Scope" : "No scope")")
        if !carrySettings {
            CaptureDiagnostics.mark(ScopeModeSettingsLog.entered(mode, source: enterSource, event: "switch", summary: "set by the configuration"))
        }
        switchScopeCamera(to: mode, carrySettings: enter, source: enterSource, rollback: rollback)
        return true
    }

    /// Main: the configuration shown as selected in `mode`: the current one if it belongs to the mode, else the one
    /// remembered for the mode (if it still exists there), else none – never the other mode's ("Action" stayed selected
    /// in No scope, operator 2026-12-30).
    func selectConfigurationForMode(_ mode: ScopeMode, event: String) {
        let was = setups.selectedConfiguration
        let existing = setups.configurations.map { (name: $0.name, mode: ScopeMode.from($0.mode)) }
        let remembered = UserDefaults.standard.string(forKey: ScopeModeSettings.selectedKey(mode))
        let now = ScopeModeSettings.selectedOnEntry(remembered: was, existing: existing, mode: mode)
            ?? ScopeModeSettings.selectedOnEntry(remembered: remembered, existing: existing, mode: mode)
        guard now != was else { return }
        setups.selectedConfiguration = now
        CaptureDiagnostics.mark(ScopeModeSettingsLog.selected(mode, name: now.map { DiagnosticsText.userText($0) },
                                                              was: was.map { DiagnosticsText.userText($0) }) + " (\(event))")
    }

    /// What a failed swap puts back.
    struct ScopeModeRollback {
        var mode: ScopeMode
        var lensInfo: ScopeLens.Info
        var minZoom: CGFloat
    }

    /// Main: the new camera could not be opened: the mode, lenses and lowest zoom go back, the aids follow, nothing new
    /// is saved, and the person is told.
    private func rollBackScopeMode(_ r: ScopeModeRollback, failed: ScopeMode, why: String) {
        CaptureDiagnostics.mark("scope mode: switch to \(failed.rawValue) rolled back [SCOPE_MODE_REFUSED] reason=camera (\(why)); mode stays \(r.mode.rawValue)", level: .error)
        scopeMode = r.mode
        lensInfo = r.lensInfo
        minZoom = r.minZoom
        UserDefaults.standard.set(r.mode.rawValue, forKey: ScopeMode.key)
        applyScopeAids(r.mode, reason: "rolled back")
        show("Mode not switched – the camera could not change")
    }

    /// Main: the aids the mode shows or hides on this phone (the panels follow RemoteState.scopeMode themselves).
    private func applyScopeAids(_ mode: ScopeMode, reason: String) {
        let aids = ScopeAids.of(mode)
        frameQueue.async {
            self.frameRingSearch = aids.eyepieceRing
            if !aids.eyepieceRing { self.frameRing = nil; self.ringKeeper = RingKeeper() }
        }
        FrameAlignment.circleSearch = aids.eyepieceRing
        if !aids.eyepieceRing {
            // No ring in No scope: no metering correction, no ring on screen or on the remote, the drift arrow's field
            // is the whole picture.
            ringWatch = RingWatch()
            // No telescope: the finder's readings start again in the next stay in Scope.
            ringFinderHits = []
            ringFinderNoTelescope = nil
            // The metering choice's correction without the ring part (Metering.swift).
            updateMetering(area: nil, blown: nil)
            if eyepieceRing != nil { eyepieceRing = nil }
            driftRing.withLock { $0.ring = nil }
        }
        if !aids.scopeFocusAssistant, scopeFocus != nil { stopScopeFocus(source: "scope mode (\(reason))") }
        // Scope aim: No scope records the camera's own direction; the saved calibration waits for Scope.
        captureGeo.useAimCalibration(aids.scopeAimCalibration, reason: reason)
        refreshLocationStatus()
    }

    /// Session queue: swaps the camera input for the mode's camera (one input, never two cameras at once: design §9),
    /// then puts the zoom (and with `carrySettings` the focus, exposure and white balance) back. Logged with the time.
    private func switchScopeCamera(to mode: ScopeMode, carrySettings: SavedCameraSettings?, source settingsSource: ScopeModeSettings.Source,
                                   rollback: ScopeModeRollback) {
        let userZoom = Double(zoom)
        let fail: (String) -> Void = { why in DispatchQueue.main.async { self.rollBackScopeMode(rollback, failed: mode, why: why) } }
        sessionQueue.async {
            let t0 = CACurrentMediaTime()
            guard let old = self.device else {
                CaptureDiagnostics.mark("scope mode: camera not running yet; it starts on the \(mode.rawValue) camera")
                DispatchQueue.main.async { UserDefaults.standard.set(mode.rawValue, forKey: ScopeMode.key) }
                return
            }
            guard let next = Self.scopeCamera(for: mode) else {
                CaptureDiagnostics.mark(ScopeModeLog.cameraFailed(mode: mode, device: "none", error: "no back camera found"), level: .error)
                fail("no back camera found")
                return
            }
            if next.uniqueID != old.uniqueID {
                self.session.beginConfiguration()
                let oldInputs = self.session.inputs.compactMap { $0 as? AVCaptureDeviceInput }.filter { $0.device.uniqueID == old.uniqueID }
                for input in oldInputs { self.session.removeInput(input) }
                do {
                    let input = try AVCaptureDeviceInput(device: next)
                    guard self.session.canAddInput(input) else {
                        throw NSError(domain: "ScopeMode", code: 1, userInfo: [NSLocalizedDescriptionKey: "the session cannot take this camera"])
                    }
                    self.session.addInput(input)
                } catch {
                    for input in oldInputs where self.session.canAddInput(input) { self.session.addInput(input) }
                    self.session.commitConfiguration()
                    CaptureDiagnostics.mark(ScopeModeLog.cameraFailed(mode: mode, device: next.localizedName, error: error.localizedDescription), level: .error)
                    fail(error.localizedDescription)
                    return
                }
                if let largest = next.activeFormat.supportedMaxPhotoDimensions.last {
                    self.photoOutput.maxPhotoDimensions = largest
                    let long = Float(max(largest.width, largest.height)), short = Float(min(largest.width, largest.height))
                    self.frameQueue.async {
                        self.framePhotoLongSide = long
                        self.framePhotoShortSide = short
                    }
                }
                // The iPhone 16 Camera Control's sliders, for this camera's range in user zoom (inside the configuration,
                // as install requires).
                self.cameraControls.install(on: self.session, device: next, model: self,
                                            wideFactor: Self.lensInfo(of: next).wideFactor)
                // The quality ceiling with the new camera (2026-12-30): .quality lets a shot ask for Deep Fusion / Smart
                // HDR (Apple, AVCapturePhotoOutput.maxPhotoQualityPrioritization; a shot cannot ask above it).
                self.photoOutput.maxPhotoQualityPrioritization = .quality
                self.enableProRAWWhereSupported()
                self.session.commitConfiguration()
                CaptureDiagnostics.mark(self.photoOutputLine(when: "after the camera swap (\(mode.rawValue))", device: next))
                self.readRawAndSizes(next, when: "after the camera swap (\(mode.rawValue))")
                self.device = next
                self.rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: next, previewLayer: nil)
                self.observe(next)
                self.prepareCapture()
                self.applyVideoStabilization()
                self.applyFlip(FlipMode.current, reason: "camera switched (\(mode.rawValue))")
                // The new camera starts on the photo format; Video mode puts its own video format on it (below).
                self.videoFormatActive = false
            }
            let info = Self.lensInfo(of: next)
            self.sessionLensInfo = info
            self.lensLockApplied = nil
            self.observeActiveLens(next, mode: mode)
            let deviceMax = Double(next.maxAvailableVideoZoomFactor)
            let maxUser = CGFloat(CameraControlMapping.appMaxZoom(deviceMax: deviceMax / info.wideFactor))
            let raw = self.rawFormat != nil || self.proRAWFormat != nil
            let rawFacts = (bayer: self.rawFormat != nil, pro: self.proRAWFormat != nil, sizes: self.photoSizesQ, lenses: next.isVirtualDevice)
            let active: ScopeLens.Kind = next.isVirtualDevice
                ? next.activePrimaryConstituent.map { Self.lensKind($0.deviceType) } ?? info.lens(atUserZoom: userZoom) : .wide
            // This camera's exposure ranges (review 2026-12-29: read only at start, so manual exposure clamped to the
            // old camera's).
            let format = next.activeFormat
            let minD = format.minExposureDuration.seconds, maxD = format.maxExposureDuration.seconds
            let minI = format.minISO, maxI = format.maxISO
            let custom = next.isExposureModeSupported(.custom)
            CaptureDiagnostics.mark("camera: custom exposure \(custom ? "supported" : "not supported (the full-screen shutter drag sets the shutter limit)") (\(next.localizedName))")
            let seconds = CACurrentMediaTime() - t0
            CaptureDiagnostics.mark(ScopeModeLog.camera(mode: mode, device: next.localizedName, info: info, raw: raw, seconds: seconds))
            CaptureDiagnostics.mark(String(format: "scope mode: exposure ranges 1/%.0f…%.2f s, ISO %.0f…%.0f (%@)",
                                           1 / max(minD, 1e-9), maxD, minI, maxI, next.localizedName))
            DispatchQueue.main.async {
                // The new camera is in: the mode is saved now (a failed swap saved nothing).
                UserDefaults.standard.set(mode.rawValue, forKey: ScopeMode.key)
                self.lensInfo = info
                // Video settings for this camera and mode (its formats, the mode's default stabilisation).
                DispatchQueue.main.async { self.applyVideoFormat(reason: "camera switched (\(mode.rawValue))") }
                self.minZoom = CGFloat(mode == .noScope ? info.minUserZoom : 1)
                self.maxZoom = maxUser
                self.activeLens = active
                self.minDuration = minD
                self.maxDuration = Self.longestOffered(deviceMax: maxD, custom: custom)
                self.deviceMaxDuration = maxD
                self.minISO = minI
                self.maxISO = maxI
                self.customExposureSupported = custom
                self.rawSupported = raw
                self.publishRawAndSizes(bayer: rawFacts.bayer, proRAW: rawFacts.pro, sizes: rawFacts.sizes, lensSwitching: rawFacts.lenses)
                // The resolution choice is kept per mode.
                self.photoResolution = PhotoResolution.from(UserDefaults.standard.string(forKey: PhotoResolution.key(mode: mode.rawValue)))
                // The new preview connection starts unrotated and drawing: portrait rotation and a dark screen back.
                SharedPreview.inputChanged(session: self.session, reason: "camera switched to \(mode.rawValue)")
                // The new mode's own settings (ScopeModeSettings: its last ones, or the Photo default the first time in
                // No scope) on the new camera, everything else returned to what they say (resetOthers), and its own
                // picture adjustments; a configuration loaded right after (carrySettings nil) sets its own.
                if var carry = carrySettings {
                    // Into Scope: the focus per ScopeFocusRule (infinity unless the profile chose it), in the same move.
                    let lensWas = self.lensPosition
                    let scopeFocusSwitch = mode == .scope ? self.scopeFocusAdjust(&carry) : nil
                    self.applySavedSettings(carry, resetOthers: true)
                    if let scopeFocusSwitch { self.scopeFocusApplied(scopeFocusSwitch, .modeSwitch, lensWas: lensWas) }
                    self.setPicture(Self.loadPicture(mode))
                    self.selectConfigurationForMode(mode, event: "switch")
                    // What was put back counts as saved; the first check after the camera settles writes real changes.
                    self.savedSettings = carry
                    self.holdSettingsSave()
                    CaptureDiagnostics.mark(ScopeModeSettingsLog.entered(mode, source: settingsSource, event: "switch", summary: carry.summary,
                                                                         notPhoto: ScopeModeSettings.differences(fromPhoto: carry.asPhotoTerms))
                                            + ", picture \(self.picture.logText)")
                }
                // RAW: the person's choice for this mode where the camera has RAW; said on screen when it has none.
                let savedRaw = UserDefaults.standard.object(forKey: ScopeModeRules.rawKey(mode)) as? Bool
                let r = ScopeModeRules.rawAfterSwitch(saved: savedRaw, current: carrySettings?.raw ?? self.rawEnabled, available: raw)
                if self.rawEnabled != r.on { self.setRaw(r.on) }
                CaptureDiagnostics.mark("scope mode: RAW \(r.on ? "on" : "off") in \(mode.rawValue) (saved choice \(savedRaw.map { $0 ? "on" : "off" } ?? "none"), camera RAW \(raw ? "yes" : "no"))")
                if r.notice && mode == .noScope {
                    self.show("RAW is not available in No scope on this phone – it comes back in Scope")
                }
                if self.fieldPowerSaver { self.applyCameraFrameCap(reason: "camera switched", force: true) }
                // A new camera starts at its own default shutter range: the user's limit goes back on.
                self.applyShutterLimit(reason: "camera switched")
                self.applyLensLock(running: self.isCapturing || self.isRecording || self.isRepeating || self.isLongStacking)
                // Macro's plan and the autofocus range on the new camera (J16/J17, MacroCamera.swift).
                self.refreshMacroCapability(reason: "camera switched to \(mode.rawValue)")
                self.applyFocusRange(reason: "camera switched to \(mode.rawValue)")
                self.scopeModeSelfCheck()
            }
        }
    }

    /// Main, when the camera first runs: the camera chosen for the saved mode, its lenses, the lens lock watch.
    /// configureSession already opened the mode's camera and set its lenses (so the saved zoom is put back right).
    func scopeModeCameraStarted() {
        let mode = scopeMode
        CaptureDiagnostics.mark(ScopeModeLog.launch(mode, saved: UserDefaults.standard.string(forKey: ScopeMode.key)))
        applyScopeAids(mode, reason: "launch")
        // Macro's plan and the autofocus range on the starting camera (J16/J17, MacroCamera.swift).
        refreshMacroCapability(reason: "camera start")
        applyFocusRange(reason: "camera start")
        sessionQueue.async {
            guard let d = self.device else { return }
            self.observeActiveLens(d, mode: mode)
            CaptureDiagnostics.mark(ScopeModeLog.camera(mode: mode, device: d.localizedName, info: self.sessionLensInfo,
                                                        raw: self.rawFormat != nil, seconds: 0))
        }
        scopeModeRunWatch = Publishers.CombineLatest4($isCapturing, $isRecording, $isRepeating, $isLongStacking)
            .map { $0 || $1 || $2 || $3 }
            .removeDuplicates()
            .sink { [weak self] running in self?.applyLensLock(running: running) }
    }

    /// Main -> session queue: the virtual camera's lens switching, locked while anything takes pictures (a run never
    /// jumps lens), automatic otherwise (design §9). Logged on each change.
    func applyLensLock(running: Bool) {
        let mode = scopeMode
        sessionQueue.async {
            guard let d = self.device else { return }
            let locked = ScopeModeRules.lensLocked(mode: mode, running: running, macro: self.macroLensHeld)
            guard self.lensLockApplied != locked else { return }
            self.lensLockApplied = locked
            // Older wide + tele phones report .unsupported: setting a behaviour there raises (review 2026-12-29).
            guard d.isVirtualDevice, d.activePrimaryConstituentDeviceSwitchingBehavior != .unsupported else {
                if mode == .noScope { CaptureDiagnostics.mark(ScopeModeLog.lensLock(locked, lens: .wide, mode: mode, supported: false)) }
                return
            }
            let lens = d.activePrimaryConstituent.map { Self.lensKind($0.deviceType) } ?? .wide
            do {
                try d.lockForConfiguration()
                d.setPrimaryConstituentDeviceSwitchingBehavior(locked ? .locked : .auto, restrictedSwitchingBehaviorConditions: [])
                d.unlockForConfiguration()
                CaptureDiagnostics.mark(ScopeModeLog.lensLock(locked, lens: lens, mode: mode, supported: true))
            } catch {
                CaptureDiagnostics.mark("scope mode: lens switching could not be set [SCOPE_MODE_LENS_LOCK]: \(error.localizedDescription)", level: .error)
            }
        }
    }

    /// Session queue: logs each change of the lens streaming (with the time since the zoom was asked) and publishes it.
    private func observeActiveLens(_ d: AVCaptureDevice, mode: ScopeMode) {
        activeLensObservation = nil
        guard d.isVirtualDevice else {
            DispatchQueue.main.async { if self.activeLens != .wide { self.activeLens = .wide } }
            return
        }
        activeLensObservation = d.observe(\.activePrimaryConstituent, options: [.old, .new]) { [weak self] dev, change in
            guard let self, let now = dev.activePrimaryConstituent else { return }
            let to = Self.lensKind(now.deviceType)
            let from = (change.oldValue ?? nil).map { Self.lensKind($0.deviceType) }
            guard from != to else { return }
            let deviceZoom = Double(dev.videoZoomFactor)
            self.sessionQueue.async {
                let zoom = ScopeLens.userZoom(device: deviceZoom, wideFactor: self.sessionLensInfo.wideFactor)
                let took = self.lensZoomAskedAt.map { CACurrentMediaTime() - $0 }.flatMap { $0 < 3 ? $0 : nil }
                CaptureDiagnostics.mark(ScopeModeLog.lens(from: from, to: to, zoom: zoom, seconds: took, mode: mode))
            }
            DispatchQueue.main.async { if self.activeLens != to { self.activeLens = to } }
        }
    }

    /// Session queue (inside withDevice): the camera's zoom for a user zoom, noting when it was asked.
    fileprivate func deviceZoom(forUser user: CGFloat) -> CGFloat {
        lensZoomAskedAt = CACurrentMediaTime()
        return CGFloat(ScopeLens.deviceZoom(user: Double(user), wideFactor: sessionLensInfo.wideFactor))
    }

    /// Session queue: the user zoom of the camera's zoom (readbacks).
    fileprivate func userZoom(ofDevice d: AVCaptureDevice) -> Double {
        ScopeLens.userZoom(device: Double(d.videoZoomFactor), wideFactor: sessionLensInfo.wideFactor)
    }

    /// Main: a command No scope does not carry out (a scope aid), logged and said on screen. False: go ahead.
    func refusedInScopeMode(_ command: RemoteCommand, source: String) -> Bool {
        // Scope refuses nothing: no text is made for the commands that stream in (frame acknowledgements, sliders).
        guard scopeMode == .noScope else { return false }
        // The two refused commands matched directly: no log text is built for the commands streaming in.
        let kind: String, startsFocus: Bool
        switch command {
        case .fitZoomToEyepiece: kind = "fitZoomToEyepiece"; startsFocus = false
        case .setScopeFocus(let on): kind = "setScopeFocus"; startsFocus = on
        default: return false
        }
        guard ScopeModeRules.refuses(kind: kind, startsScopeFocus: startsFocus, in: scopeMode) else { return false }
        CaptureDiagnostics.mark(ScopeModeLog.commandRefused(kind, by: source), level: .warning)
        show("Not available in No scope – switch to Scope")
        return true
    }

    /// Main, after a switch: in No scope Fit to eyepiece and the scope focus assistant are hidden and the ring search is
    /// off; in Scope the camera is the main lens alone. The panels decide from the same state (ControlPanel).
    func scopeModeSelfCheck() {
        // A second after the switch, once the screen has redrawn: what is actually drawn (ScopeAidsOnScreen, counted by
        // the buttons themselves), the frame queue's ring search and the camera in use, each read where it lives, not
        // the rule that decides them (review 2026-12-29).
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            let mode = self.scopeMode
            let fit = ScopeAidsOnScreen.count(.fitToEyepiece) > 0
            let helper = ScopeAidsOnScreen.count(.scopeFocusAssistant) > 0
            let alignment = FrameAlignment.circleSearch
            self.frameQueue.async {
                let ring = self.frameRingSearch || alignment
                self.sessionQueue.async {
                    let mainOnly = !(self.device?.isVirtualDevice ?? false)
                    let check = ScopeModeLog.selfCheck(mode: mode, fitShown: fit, focusHelperShown: helper, ringSearch: ring,
                                                       cameraIsMainOnly: mainOnly)
                    CaptureDiagnostics.mark(check.line, level: check.ok ? .info : .error)
                }
            }
        }
    }
}

/// Merge bracket (E3): the bracket's photos as saved, filled by the bracket's save and read by the merged photo's save
/// that is queued after it (main actor only).
final class BracketSavedPhotos {
    var inputs: [BracketMerge.Input] = []
    var geo: CaptureGeo?
}
