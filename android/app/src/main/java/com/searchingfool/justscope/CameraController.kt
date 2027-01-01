// File: android/app/src/main/java/com/searchingfool/justscope/CameraController.kt
// Description: The camera engine of justScope Android, on Camera2 (the only Android camera API that reaches
//              manual focus distance, ISO, shutter time and the white-balance lock).
//              - Opens the back camera and stays on its main lens: zoom never goes below 1x (ultra-wide) and
//                stops just short of the ratio where a Pixel switches to its telephoto lens.
//              - Focus: continuous auto, a tap that focuses there and locks, or a manual distance.
//              - Exposure: auto with EV compensation, a tap that meters there and locks, or manual ISO/shutter.
//              - White balance: auto or locked.
//              - Photo: optional 2/5/10 s timer, then a full-resolution JPEG saved to the gallery.
//              - Works on cameras without manual controls (emulator, some phones): those controls are
//                reported unavailable and hidden rather than failing.
//              Every state change, error and photo is logged through DiagnosticsLog; errors shown to the user
//              carry a code and the log reference.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ring follow-ups):
//              the eyepiece hint logged with the screen offset each time it changes
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code):
//              ready-made configurations: ids migrated on load, shown names in messages and the photo caption, a
//              ready-made configuration's name in any language refused for a new or renamed one
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): logPresets, the shutter hold's preset list in the log
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               scopemodeandroid): Scope / No scope (plan E23, ScopeMode.kt). Scope keeps the main lens as above; No
//               scope uses the logical camera's whole zoom ratio range (its lenses via the lens buttons), locked during
//               runs, without the eyepiece ring, Fit to eyepiece, the scope focus assistant; its own drift arrow switch
//               (off by default), looser shake limits and the level. Switches, lens changes (with their time), the
//               migration and a self-check are logged; mounting offers the mode's presets after Done (Q9)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               "Saved Lucky: best N of M" names no target (the setup record's target is LuckyImaging.Target.label)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               geofix): location.written says what went into each photo; a press waiting for a fresh fix logs "atPress"
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): Scope focus at infinity (ScopeFocusRule) on camera start, resume, restart, a switch
//               into Scope and a configuration load, unless the profile chose another focus; a tap at ∞ in Scope sets
//               exposure only; read back after 1 s with a self-check; the one-time migration at start
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): each mode keeps its own camera settings and selected configuration (No scope without
//               any: the Photo default; a configuration being loaded wins; at launch too), a No scope Single without fast
//               shutter is taken at full quality (NR/edge HIGH_QUALITY, no ZSL frame, JPEG 100), PHOTO_QUALITY and
//               SCOPE_MODE_SETTINGS log lines (ScopeModeSettings.kt)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the level's front/back tilt (operator 2026-12-30): levelPitch next to levelRoll (cleared when
//               the level stops), its own switch "Front/back tilt" (levelPitchOn, key levelPitch, on by default) and pitchDeg
//               in level.state
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): ⋯ "Calibrate scope level" (startScopeLevelCalibration: 3 s countdown with the level
//               sensor on, then GeoSource.calibrateLevel; level.calibrate_start / _cancel logged, the result as a message);
//               in Scope with a calibration the tilt is the scope's elevation (levelPitchCalibrated, level.pitch_source)
//               feat/aspectratio): photos' aspect ratio (AspectRatio.kt; operator 2026-12-30 "we need to be able to change
//               the aspect ratio too"): setAspectRatio (Eyepiece square in No scope used as 1:1, logged), the crop taken at
//               each press (shotCrop; a Repeat series keeps its first press's), applied to every saved photo (Single,
//               Burst, Stack, Lucky, long stack, pre-capture, high-speed burst, the remote's seen frame), never to RAW,
//               video or a timelapse (a Repeat timelapse gets whole-picture copies); aspectRatio / cropRect / cropSource
//               in the setup record; the live mask (aspectMask)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J6): volume-up hold to lock (volumeHold setting, volumeHoldToggleLock, volumeUpReleased; event
//               side_button.volume_hold with heldMs)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): metering choice (meterStep twice a second; meterBiasEv in the AE compensation, Spot
//               as a full-weight AE region at the tap point), exposure bracketing in Single (takeBracket: one burst of
//               manual exposures, or stepped compensation without manual sensor control; each photo saved with its
//               bracket fields), the zebra level in the statistics' mask; [METERING] / [BRACKET] / [ZEBRA_LEVEL] lines
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): video settings (J10 + E11, Design/Video-Settings.md, VideoControls.kt): the recording
//               uses VideoFormatRules' choice (16:9 recorder size, exact frame rate as the AE target range, bitrate, HEVC
//               where there is an encoder, stabilisation Off / Standard / Cinematic, sound with the chosen microphone);
//               setVideoSettings (refused while recording), setPhotoVideo (the Photo / Video switch); manual exposure,
//               white balance and focus held while recording (shutter at most 1/fps, the switch back to auto refused:
//               VideoRecordingHold); the level meter 5 a second (getMaxAmplitude → dBFS) with a per-second log line;
//               the thermal status while recording with the heat warning before throttling (heatAdvice); the
//               "recording finished" line with frames, dropped frames, thermal start -> end, file size, codec, audio
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): shot.timing gains pressToAskedMs and pressToPreviewMs; a Single photo's
//               quick preview on the thumbnail before it is saved (showQuickPreview, shot.preview / shot.preview_failed)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and Sharpest from before the press (J11, PreRoll.kt)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a): slow shutter J3 (Design/Slow-Shutter.md, SlowShutterRules.kt): in manual
//               exposure the repeating request never runs slower than 1/15 s (ISO raised, liveExposure); the press takes a
//               slower shutter as its own TEMPLATE_STILL_CAPTURE request (AE off, the photo's shutter and ISO, frame
//               duration at least as long), Burst / Stack / long-stack / dark frames too; beyond the camera's longest a
//               Single is a Long exposure (n frames at that longest, ISO raised, the long stack's running mean); "Exposing
//               N s" / "Long exposure k of n" countdown (exposing); [SLOW_SHUTTER] lines for the live view, the press and
//               each delivery (CaptureResult exposure and ISO, kept / CLAMPED). ISO Auto J14 (Design/Shutter-Priority.md):
//               Android 16's CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY where offered (ISO read back, the app
//               loop above the ceiling), else the app loop on checkPicture's twice-a-second mean luma; [AUTO_ISO] lines
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): Merge bracket (after a bracket's saves, on the save thread:
//               BracketMerge.merge, the merged photo saved with mode MergedBracket and the merge fields; [MERGE_BRACKET]);
//               focus bracket (takeFocusBracket: per position AF off + LENS_FOCUS_DISTANCE on the repeating request, wait for
//               LENS_STATE STATIONARY or 600 ms, one still, LENS_FOCUS_DISTANCE read back from its result; focus put back
//               after; unsupported camera or first position not reached: one normal photo; [FOCUS_BRACKET])
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): Macro J16 and the autofocus range J17 (MacroRules.kt, Design/Macro.md,
//               Design/Focus-Range-Limit.md): the plan from CameraCharacteristics at the first open (computeMacroPlan);
//               Macro on opens a standalone close-focus camera id (cropped to the main lens's framing), or holds the
//               logical camera at its ultra wide zoom, or holds the main lens at LENS_INFO_MINIMUM_FOCUS_DISTANCE with
//               peaking; No scope only (setMacro refuses Scope / mounting / busy; Scope and mounting turn it off); zoom that
//               would change lens refused while Macro holds it; the app-side range clamp from the readout results
//               (rangeTick: AF off at the edge for 2 s, manual hold after 3 clamps in 20 s; not offered when UNCALIBRATED);
//               [MACRO] and [FOCUS_RANGE] lines, Macro's self-check 1.5 s after it starts
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): Burst RAW (per-frame DNGs paired by sensor timestamp, kept photos' DNGs published),
//               long-stack / Long exposure 16-bit TIFF, Full resolution (maximum-resolution stream and capture), Scope
//               Single HIGH_QUALITY and Burst FAST (PhotoQuality), RAW reader slots by BurstRawRule
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): watch a long exposure build up (LiveComposite.kt): long stack /
//               Long exposure (the running mean), the 12-frame Stack (preview-size mean; Stop and keep cancels the rest of
//               its burst), star-trail series (preview-size lighten fed as each photo is saved); stopAndKeep()
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): smart suggestions (SmartSuggestions.kt): the engine stepped on the
//               main thread twice a second, posted from the analysis callback's existing twice-a-second checks; inputs
//               from values kept here (shimmer always null: no shimmer measure on Android); the chip as `suggestion`;
//               answers carried out through updateSettings / powerSaver with source "suggestion"; the Suggestions switch
//               (prefs "suggestions", on by default; back on restores turned-off kinds); suggest.* log lines; the debug
//               launch extras diagFakeSuggestion / diagSuggestionAnswer; remote / clicker / trigger presses remembered
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): a tap in Scope at infinity says what it did, as on the iPhone
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 Android press queue): timer-off presses queue with the picture adjustments read at the press
//               (PressQueue, shot.picture / shot.picture_changed), the shot's adjustments used by its saves (shotPicture),
//               a queued press's pre-capture window ends at the press; parity with the iPhone's 88c768c (R12)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): the phone's hold at each press (PhoneHold.kt: Scope from the scope level
//               calibration, never live gravity; No scope horizon level from HoldMonitor) written into every output
//               (JPEG_ORIENTATION, live-frame JPEGs, Lucky, long stack / Long exposure, brackets, RAW and Burst RAW, video
//               and pre-roll; a Repeat series keeps its first press's), logged hold.press [PHONE_HOLD]; D5: the camera's
//               upright orientation is the sensor's less the display's rotation (setDisplayRotation), the level's roll
//               on the screen; Aspect ratio Auto (AutoAspect; ASPECT_RATIO / ASPECT_CROP) with the crop at the shot's hold;
//               phoneHold / displayRotation for the screen's icons, the preview and the remote
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): No telescope (the iPhone's): NoTelescopeWatch stepped with the
//               suggestion rules from the ring finder's fresh typed reason ([NO_TELESCOPE_WATCH] when counting starts or
//               stops), the finder's reasons tallied every 30 s ([RING_REASONS]); the No scope action through setCameraMode

package com.searchingfool.justscope

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.hardware.camera2.params.MeteringRectangle
import android.hardware.camera2.params.OutputConfiguration
import android.hardware.camera2.params.SessionConfiguration
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Size
import android.view.Surface
import com.searchingfool.justscope.Hold as PressHold   // this file has its own private Hold (focus held for a shot)
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import java.util.concurrent.Executor
import kotlin.math.abs
import kotlin.math.roundToInt

/** Mounting mode kept between launches (the iPhone's MountingDefaults keys), and "Side buttons take a photo". */
private const val MOUNTING_ON_KEY = "mountingMode.on"
private const val MOUNTING_BY_KEY = "mountingMode.by"
private const val SIDE_BUTTONS_KEY = "sideButtonsShutter"
/** A No scope lens change not reached in this time is logged as slow (E23). */
private const val LENS_CHANGE_TIMEOUT_MS = 3000L
/** The lens-lock refusal is logged and said at most this often (a pinch asks 30 times a second). */
private const val LENS_LOCK_LOG_MS = 2000L

data class CameraCaps(
    val cameraId: String,
    /**
     * The frames' UPRIGHT orientation on this screen (PhoneHold.uprightOrientation): the camera's SENSOR_ORIENTATION less
     * the display's rotation (build 13, D5: a landscape-native tablet shown in portrait). Equal to the sensor's own on a
     * phone. Every live-picture mapping uses it; photos add the phone's hold (PhoneHold.outputOrientation).
     */
    val sensorOrientation: Int,
    val activeWidth: Int,
    val activeHeight: Int,
    /** How zoom is done: the camera's zoom ratio, a sensor crop, or (neither available) in the app. */
    val zoomKind: ZoomKind,
    val zoomMax: Float,
    val manualFocus: Boolean,
    val minFocusDiopters: Float,
    val manualExposure: Boolean,
    val isoMin: Int,
    val isoMax: Int,
    val exposureMinNs: Long,
    val exposureMaxNs: Long,
    val evMin: Int,
    val evMax: Int,
    val evStep: Float,
    val aeLock: Boolean,
    val awbLock: Boolean,
    val previewSize: Size,
    val jpegSize: Size,
    val analysisSize: Size,
    /** Lens focal length in photo pixels at 1x, for the shake estimate. */
    val focalPx: Float,
    /** White balance can be set by hand (Camera2 MANUAL_POST_PROCESSING). */
    val manualWb: Boolean = false,
    /** CONTROL_AWB_AVAILABLE_MODES: the white-balance presets the camera has its own mode for (WbPreset, plan J7). */
    val awbModes: Set<Int> = emptySet(),
    /** RAW (DNG) can be saved alongside: RAW capability and full four-stream support (hardware level 3). */
    val raw: Boolean = false,
    val rawSize: Size? = null,
    /** J15: the sensor's maximum-resolution mode (ULTRA_HIGH_RESOLUTION_SENSOR, Android 12): its largest JPEG and RAW
     *  sizes from SCALER_STREAM_CONFIGURATION_MAP_MAXIMUM_RESOLUTION (the JPEG 4:3 where offered); null on phones without it. */
    val maxResJpeg: Size? = null,
    val maxResRaw: Size? = null,
    /** Build 13: the Full size offered for Single photos (FullResolutionRule.offered), or null (no Full choice shown). */
    val fullPhoto: Size? = null,
    /** SENSOR_INFO_ACTIVE_ARRAY_SIZE_MAXIMUM_RESOLUTION: a Full request's focus and metering regions are in its coordinates. */
    val maxResActiveWidth: Int = 0,
    val maxResActiveHeight: Int = 0,
    /** Full offered only by the debug launch switch diagFakeFullResolution (layout checks on an emulator): logged as fake. */
    val fullFake: Boolean = false,
    /** Zero shutter lag can be asked for on a still request (CONTROL_ENABLE_ZSL among the capture request keys). */
    val zsl: Boolean = false,
    /** SENSOR_INFO_TIMESTAMP_SOURCE (1 = REALTIME, same clock as elapsedRealtimeNanos; 0 = UNKNOWN; null = not reported). */
    val timestampSource: Int? = null,
    /** The auto-exposure frame-rate ranges the camera offers (Field power saver's 15 fps cap, PowerSaverPolicy.kt). */
    val fpsRanges: List<Pair<Int, Int>> = emptyList(),
    /** Larger live-frame size used during Lucky runs (CameraMath.luckyStreamSize); null: Lucky uses [analysisSize]. */
    val luckySize: Size? = null,
    /** CONTROL_MAX_REGIONS_AE: how many AE metering regions the camera takes (0 = none; Spot is then metered by the app). */
    val aeRegions: Int = 0,
    /** E23 No scope: the logical camera's whole zoom ratio range ([zoomMin] below 1 = its ultra wide) and its lens
     *  buttons (LensChoice; empty when the phone shows apps one back lens). [zoomMax] stays the main-lens limit (Scope). */
    val zoomMin: Float = 1f,
    val zoomMaxAll: Float = zoomMax,
    val lenses: List<LensButton> = emptyList(),
    /** NOISE_REDUCTION_MODE_HIGH_QUALITY / EDGE_MODE_HIGH_QUALITY offered (asked for on a No scope quality photo, PhotoQuality). */
    val nrHighQuality: Boolean = false,
    val edgeHighQuality: Boolean = false,
    /** CONTROL_AE_AVAILABLE_PRIORITY_MODES (Android 16+; empty before or when not reported): ISO Auto's path (J14). */
    val aePriorityModes: List<Int> = emptyList(),
    /** LENS_INFO_FOCUS_DISTANCE_CALIBRATION (0 UNCALIBRATED, 1 APPROXIMATE, 2 CALIBRATED; null not reported): J17's range. */
    val focusCalibration: Int? = null,
    /** The camera's own SENSOR_ORIENTATION (build 13, D5), for the log and re-working [sensorOrientation] on a rotation. */
    val rawSensorOrientation: Int = sensorOrientation,
) {
    /** The zoom range [mode] allows on this camera (ScopeModeRules.zoomBounds). */
    fun bounds(mode: CameraMode): ZoomBounds = ScopeModeRules.zoomBounds(mode, zoomKind, zoomMax, zoomMin, zoomMaxAll)

    /** The lens buttons shown in [mode]: No scope only, and only on a phone with more than one lens. */
    // (lenses is only filled on a zoom-ratio camera, or by a camera profile on the emulator, whose own zoom may differ.)
    fun lensButtons(mode: CameraMode): List<LensButton> = if (mode == CameraMode.NO_SCOPE) lenses else emptyList()
}

/** "Repeat 3 of 30 · next 0:07 · 82 %": photos taken, limit (0 = none), seconds to the next, battery (−1 unknown). */
data class RepeatStatus(val taken: Int, val total: Int, val nextSeconds: Long, val battery: Int)

data class Readout(val iso: Int? = null, val exposureNs: Long? = null, val focusDiopters: Float? = null, val afState: Int? = null,
                   val kelvin: Int? = null)

/**
 * A slow photo exposing now (slow shutter J3): it ends at [untilMs] (elapsedRealtime); a Long exposure is on frame
 * [frame] of [frames] (0 of 0 for a single still). The camera screen counts it down.
 */
data class Exposing(val untilMs: Long, val frame: Int = 0, val frames: Int = 0) {
    fun secondsLeft(nowMs: Long): Int = maxOf(0L, (untilMs - nowMs + 999) / 1000).toInt()
}

/** ISO Auto's choice (J14): the photo's ISO, the stops it is short (ceiling > 0, lowest ISO < 0), and the path. */
data class IsoAutoReadout(val photoIso: Int, val shortStops: Double, val path: SlowShutterRules.AutoIsoPath)

data class CameraUiState(
    val settings: CameraSettings = CameraSettings(),
    val caps: CameraCaps? = null,
    val ready: Boolean = false,
    val afLocked: Boolean = false,
    val aeLocked: Boolean = false,
    /** The locks came from a hold on the picture (PressHold.kt): the yellow "AE/AF LOCK" label shows while they last. */
    val holdLock: Boolean = false,
    val tapPoint: Pair<Float, Float>? = null,
    val countdown: Int? = null,
    val capturing: Boolean = false,
    val message: String? = null,
    val error: String? = null,
    val readout: Readout = Readout(),
    val photosSaved: Int = 0,
    val frameStats: FrameStats? = null,
    val peakMask: GridMask? = null,
    /** The visible area peakMask covers (upright picture, 0..1): x0, y0, x1, y1. */
    val peakArea: FloatArray? = null,
    val shake: Shake = Shake.STILL,
    val waitingSteady: Boolean = false,
    /** Photos taken but still being adjusted and saved (shown on the shutter). */
    val pendingSaves: Int = 0,
    val lastPhoto: android.net.Uri? = null,
    /** Quick preview (QuickPreview.kt): the newest Single photo's thumbnail from the camera's JPEG, before it is saved.
     *  [quickPreviewSeq] numbers the previews; [lastPhotoSeq] is the preview number of the photo saved as [lastPhoto]. */
    val quickPreview: android.graphics.Bitmap? = null,
    val quickPreviewSeq: Int = 0,
    val lastPhotoSeq: Int = 0,
    /** Burst/Stack progress on the shutter ("3/10", "Combining…"). */
    val progress: String? = null,
    /** Set while a video records (elapsedRealtime at start), for REC and the running time. */
    val recordingSince: Long? = null,
    val lastVideo: android.net.Uri? = null,
    /** Video pre-roll is armed (J11): the "Pre-roll armed" badge. */
    val preRollArmed: Boolean = false,
    /** Set when a camera profile is in use (emulator testing), shown on screen. */
    val profileName: String? = null,
    /** Set while a Repeat series runs, for the blue status line. */
    val repeatStatus: RepeatStatus? = null,
    /** Motion trigger while armed: ARMED (watching) or PAUSED (phone or picture moving); null when not armed. */
    val triggerState: TriggerState? = null,
    /** A Lucky run or a long stack is taking frames: the shutter shows Stop and ends it with the frames so far. */
    val astroRunning: Boolean = false,
    /** The kept master dark's description (app storage), or null when none is kept. */
    val darkInfo: DarkFrames.Info? = null,
    /** The loupe's focus number (5 a second while the loupe is open), or null. */
    val focusReading: FocusReading? = null,
    /** The scope focus helper is running (lens held, loupe on), its latest reading, and its Sound and Haptic switches. */
    val scopeFocusOn: Boolean = false,
    val helperReading: FocusHelperReading? = null,
    val focusSound: Boolean = false,
    val focusHaptic: Boolean = false,
    /** Live-picture notes (very dark with its cause, long shutter, slow live picture, manual exposure far off). */
    val notes: PictureNoteState = PictureNoteState(),
    /** A press is waiting for "… start anyway?" (a red phone warning is up). */
    val preflight: Preflight? = null,
    /** The eyepiece's image circle as seen in the live picture (EyepieceRing.kt), or null when no ring is seen. */
    val eyepieceRing: EyepieceRing.Info? = null,
    /** Mounting mode (Mounting.kt): shutter off, zoom 1x, focus at infinity, touches ignored. */
    val mounting: Boolean = false,
    /** The drift arrow's reading (DriftArrow.kt), or null while no steady drift is measured. */
    val driftArrow: DriftArrowReading? = null,
    /**
     * Photos' aspect ratio as the live picture shows it (AspectRatio.kt): the part a photo keeps, in the upright picture
     * (the area outside is dimmed); null at 4:3 and in Video mode.
     */
    val aspectMask: AspectCrop? = null,
    /** A slow photo or Long exposure exposing now (J3), for the countdown; null otherwise. */
    val exposing: Exposing? = null,
    /** ISO Auto's current choice in manual exposure (J14); null while ISO Auto is off. */
    val isoAuto: IsoAutoReadout? = null,
    /** J18: the result built so far of a Long exposure, Stack or star-trail run (LiveComposite.kt); null otherwise. */
    val liveComposite: LiveCompositeUi? = null,
    /** How Macro is done on this phone (J16; known once the camera has opened). */
    val macroPlan: MacroPlan = MacroPlan.MAIN_CLOSEST,
    /** The autofocus range can be offered on this camera (J17: manual focus and calibrated focus distances). */
    val focusRangeSupported: Boolean = false,
    /** The range's fallback holds manual focus at this distance (diopters); null while autofocus runs. */
    val focusRangeHold: Float? = null,
)

/** "Phone too hot – start anyway?": the warning that asks, and where the press came from. */
data class Preflight(val warning: WarnKind, val source: String) {
    companion object {
        /** In English for the log (the screen shows the phone's language). */
        fun english(w: WarnKind) = when (w) {
            WarnKind.HEAT -> "Phone too hot – start anyway?"
            WarnKind.BATTERY -> "Battery very low – start anyway?"
            WarnKind.STORAGE -> "Almost no storage left – start anyway?"
        }
    }
}

class CameraController(private val context: Context) {
    private val manager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    // Lock AE is kept between launches (as on the iPhone): the saved lock is in force from the start.
    private val _state = MutableStateFlow(SettingsStore.load(context).let { CameraUiState(settings = it, aeLocked = it.aeLocked) })
    val state: StateFlow<CameraUiState> = _state

    // Mounting mode (Mounting.kt, Design/Mounting-Mode.md). Declared first: updateSettings reads it from the start.
    private val mounting = MountingMachine()
    /** Read on any thread by the capture guards. */
    @Volatile private var mountingFlag = false
    private val mountingPrefs = context.getSharedPreferences("mounting", Context.MODE_PRIVATE)
    private var mountingMessageMs = 0L
    private val mainHandler = Handler(android.os.Looper.getMainLooper())
    private val _sideButtons = MutableStateFlow(mountingPrefs.getBoolean(SIDE_BUTTONS_KEY, true))
    /** "Side buttons take a photo" (Shoot → More…; this phone's setting, on by default as before). */
    val sideButtons: StateFlow<Boolean> = _sideButtons
    private val _volumeHold = MutableStateFlow(mountingPrefs.getBoolean(VolumeHold.PREF_KEY, true))
    /** "Hold volume up to lock focus and exposure" (J6, VolumeHold.kt; on by default). */
    val volumeHold: StateFlow<Boolean> = _volumeHold

    // Macro and the autofocus range (J16/J17; the code is in its own section below). Declared first: updateSettings and
    // mounting at launch reach them from the start.
    /** How Macro is done on this phone (from the characteristics, at the first camera open). */
    @Volatile private var macroPlan: MacroRules.AndroidPlan? = null
    /** Where computeMacroPlan looked, for the capability line ("camera 0 (2 lenses: 3 ultra wide logical camera zoom, …)"). */
    @Volatile private var macroSeen: String = "camera not opened"
    /** The camera id opened for Macro (a standalone close-focus camera), or null for the usual camera. */
    @Volatile private var macroOpenId: String? = null
    /** Macro running now (null = off). */
    private class MacroRun(val plan: MacroRules.AndroidPlan, val startMs: Long)
    @Volatile private var macroRun: MacroRun? = null
    /** Macro turned peaking on (it turns it off again when Macro ends). */
    @Volatile private var macroTurnedPeakingOn = false
    /** Who asked for the Macro change being made (the off line names them). */
    @Volatile private var macroAskedBy: String? = null
    private var macroZoomLoggedMs = -LENS_LOCK_LOG_MS
    @Volatile private var lastResultZoom: Float? = null
    @Volatile private var lastActivePhysical: String? = null
    /** The range's clamp (the edge, until rangeClampUntilMs) and its manual hold (camera thread writes, requests read). */
    @Volatile private var rangeClampDiopters: Float? = null
    @Volatile private var rangeClampUntilMs = 0L
    @Volatile private var rangeHoldDiopters: Float? = null
    private val rangeClampTimes = java.util.ArrayDeque<Long>()
    @Volatile private var rangeInEffect: FocusRange = FocusRange.FULL
    /** The camera whose "range not offered" line was written (once per camera). */
    @Volatile private var rangeUnsupportedLoggedFor: String? = null

    private var thread: HandlerThread? = null
    private var handler: Handler? = null
    private var executor: Executor? = null
    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var jpegReader: ImageReader? = null
    private var previewSurface: Surface? = null
    private var surfaceTexture: SurfaceTexture? = null
    private var resumed = false
    // Tapped spot for focus and for exposure (kept apart: the Tap setting can set only one of them).
    @Volatile private var afRegion: Array<MeteringRectangle>? = null
    @Volatile private var aeRegion: Array<MeteringRectangle>? = null
    private var lastReadoutMs = 0L

    // Live-picture analysis (histogram, blown highlights, peaking, picture movement), on its own thread.
    private var analysisReader: ImageReader? = null
    private var analysisThread: HandlerThread? = null
    private var analysisHandler: Handler? = null
    private var lastStatsMs = 0L
    private var lastPeakingMs = 0L
    /** Each camera session's analysis buffer and token (AnalysisRates.kt): never shared across a pause and reopen. */
    private val analysisSessions = AnalysisSessions()
    private var lumaAllocsLogged = 0
    /** Analysis rates for the phone's heat (AnalysisRates.kt), read every 10 s on the analysis thread. */
    private var analysisRates = AnalysisRates.COOL
    private val heatState = AnalysisRates.HeatState()
    // ---- Battery package (BatteryPolicy.kt; operator 2026-12-27) ----
    /** The heat rule's state, readable from any thread (stream cap, cool-down). */
    @Volatile private var phoneWarm = false
    /** When the last Lucky or long-stack run ended (elapsedRealtime), for the cool-down. */
    @Volatile private var lastRunEndMs: Long? = null
    /** Whether the picture has been still for 10 s (analysis thread writes; the repeating request reads). */
    private val stillScene = StillScene()
    @Volatile private var pictureStill = false
    /** A settings change asks the analysis thread to restart the still clock. */
    @Volatile private var stillResetAsked = false
    /** Whether the preview surface is in the repeating request now (logged on change). */
    @Volatile private var previewInRequest = true
    /** The browser was watching at the last screen-dark change (it leaving wakes a Screen off it watched through). */
    @Volatile private var lastRemoteWatching = false
    /** The browser remote was connected at the last check (only a real disconnect wakes a Screen off, not a hidden tab). */
    @Volatile private var lastRemoteConnected = false
    /** A Lucky or long-stack run is waiting out the cool-down (review 2026-12-27: re-checked at the run's actual start). */
    @Volatile private var coolDownPending = false
    private var lastHeatCheckMs = -AnalysisRates.HEAT_CHECK_MS
    private val powerManager by lazy { context.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager }
    private var prevGrid: IntArray? = null
    private var prevGridMs = 0L
    @Volatile private var imageShiftPxPerS: Float? = null
    private val motion = MotionMonitor(context)
    /** Field power saver (FieldPowerSaver.kt): its battery switch follows the unplugged battery level. */
    val powerSaver = FieldPowerSaver(context)
    val warnings = DeviceWarnings(context).apply {
        onUnpluggedBattery = { powerSaver.onUnpluggedBattery(it) }
        // Android's Battery saver switches the field power saver on too (battery package, research recommendation 7).
        onSystemPowerSave = { powerSaver.onSystemPowerSave(it) }
    }
    /** "Record location and direction": position fixes and the camera's aim, while the switch is on. */
    val geo = GeoSource(context)
    /** "Remote from a computer": a browser on the same Wi-Fi controls the camera (RemoteControl.kt). */
    val remote = RemoteControl(context, this)
    /** Where and which way at the last press (each photo of that shot carries it). */
    @Volatile private var shotGeo: CaptureGeo? = null
    /** Flip picture at the last press, carried with each photo of that shot (review E13 2026-12-27: it was read at save time). */
    @Volatile private var shotFlip: FlipMode = FlipMode.OFF
    /** E23: the mode and lens at the last press, carried with each photo of that shot (review 2026-12-29: read at save time). */
    @Volatile private var shotScope: ShotScope = ShotScope(CameraMode.SCOPE, LensKind.WIDE)
    /** Photos' aspect ratio at the last press (null: the whole picture), carried with each photo of that shot. */
    @Volatile private var shotCrop: AspectCrop? = null

    /** The mode and lens now (pressed into a shot at takePhoto). */
    private fun scopeNow(): ShotScope {
        val st = _state.value
        // Macro on its close-focus lens (J16): the photo's record names the ultra wide, whatever the zoom says.
        if (macroRun?.plan?.plan == MacroPlan.ULTRA_WIDE) return ShotScope(st.settings.cameraMode, LensKind.ULTRA_WIDE)
        return ShotScope(st.settings.cameraMode, LensChoice.lensAt(st.settings.zoom, st.caps?.lensButtons(st.settings.cameraMode) ?: emptyList()))
    }

    // Adjusting and saving run one after another on their own thread, so the camera is free for the next shot.
    private val saver = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-save") }
    @Volatile private var lastCcm: android.hardware.camera2.params.ColorSpaceTransform? = null
    /** The white balance last logged (wb.preset), so slider moves and rebuilt requests do not repeat it (J7). */
    @Volatile private var lastWbLogKey = ""
    private var rawReader: ImageReader? = null
    /** Build 13 Full resolution: the maximum-resolution JPEG reader, in the session only while Full could be used. */
    private var fullReader: ImageReader? = null
    /** The session now carries the maximum-resolution stream (decided when it was configured). */
    @Volatile private var fullInSession = false
    /** The session now carries the RAW stream (a session with the Full stream may go without it). */
    @Volatile private var rawInSession = false
    /** Cameras that refused the maximum-resolution stream in a session (not asked again until the app restarts). */
    private val fullRefused = java.util.Collections.synchronizedSet(HashSet<String>())
    /** Full resolution choice per Scope mode (the iPhone's photoResolution.<mode> keys): this phone's setting. */
    private val photoPrefs = context.getSharedPreferences("photoResolution", Context.MODE_PRIVATE)
    private fun loadPhotoResolution(mode: CameraMode) = PhotoResolution.of(photoPrefs.getString(PhotoResolution.settingsKey(mode), null))
    private val _photoResolution = MutableStateFlow(loadPhotoResolution(_state.value.settings.cameraMode))
    /** Standard or Full for the Scope mode in use (Shoot → More…, Single only, on cameras with a maximum-resolution mode). */
    val photoResolution: StateFlow<PhotoResolution> = _photoResolution
    /** This camera's real limits (requests never exceed them, even when a profile shows more). */
    @Volatile private var hwCaps: CameraCaps? = null
    private val video = VideoRecorder(context)
    @Volatile private var recording = false
    /** Video settings, offered choices and the sound level (VideoControls.kt; J10). */
    val videoControls = VideoControls(context).apply { load(_state.value.settings.videoStabilization) }
    /** The format the current recording uses (null when not recording). */
    @Volatile private var videoChoice: VideoFormatChoice? = null
    /** Thermal state (0..3) at the start of the recording, the highest during it, and the advice already given. */
    private var videoThermalStart = 0
    private var videoThermalNow = 0
    private var videoHeatWarned: VideoFormatRules.HeatAdvice? = null
    private var shutterClampSaid = false
    private val levelSamples = mutableListOf<Double>()
    // ---- video pre-roll (PreRoll.kt, PreRollRecorder.kt, J11) ----
    /** The armed pre-roll encoder (camera thread); its surface is in the session while armed. */
    @Volatile private var preRoll: PreRollRecorder? = null
    /** A press while armed is being recorded (recording is true too). */
    @Volatile private var preRollClip = false
    /** Why pre-roll was disarmed automatically; it stays off until a length is chosen again. */
    @Volatile private var preRollDisarmed: PreRollRules.DisarmReason? = null
    private var preRollArmedAtMs = 0L
    private var preRollBatteryAtArm = -1
    private var preRollPlan: Pair<PreRollRules.SavePlan, Double>? = null
    private var preRollTicks = 0
    private val preCaptureBestTally = PreCaptureBest.Tally()
    private var reportWritten = false

    /** The visible area of the upright picture (0..1), set by the screen (zoom in the app, loupe). */
    @Volatile var visibleArea: FloatArray = floatArrayOf(0f, 0f, 1f, 1f)

    // ---- lifecycle -------------------------------------------------------------------------------

    fun onSurfaceAvailable(st: SurfaceTexture) {
        surfaceTexture = st
        maybeOpen()
    }

    fun onSurfaceDestroyed() {
        closeCamera("surface destroyed")
        surfaceTexture = null
    }

    fun onResume() {
        resumed = true
        geo.refreshPermission()   // the user may have changed it in the phone's settings meanwhile
        maybeOpen()
    }

    fun onPause() {
        resumed = false
        closeCamera("app paused")
    }

    private fun maybeOpen() {
        if (!resumed || surfaceTexture == null || device != null) return
        if (context.checkSelfPermission(android.Manifest.permission.CAMERA) != android.content.pm.PackageManager.PERMISSION_GRANTED) return
        openCamera()
    }

    @SuppressLint("MissingPermission")
    private fun openCamera() {
        val openStartMs = SystemClock.elapsedRealtime()
        val t = HandlerThread("justScope-camera").also { it.start() }
        thread = t
        val h = Handler(t.looper)
        handler = h
        executor = Executor { h.post(it) }
        // Macro J16: the plan from the characteristics (once), and the close-focus camera's own id when Macro needs it.
        if (macroPlan == null) macroPlan = computeMacroPlan()
        macroOpenId = macroPlan?.takeIf { macroWanted() && it.plan == MacroPlan.ULTRA_WIDE && it.access == MacroRules.Access.STANDALONE }?.cameraId
        h.postDelayed(object : Runnable {
            override fun run() {
                if (handler !== h) return
                updatePreRoll("check")
                h.postDelayed(this, 5_000)
            }
        }, 5_000)
        val caps = try {
            readCaps(macroOpenId)
        } catch (e: Exception) {
            if (macroOpenId != null) { macroCameraFailed("characteristics: ${e.javaClass.simpleName}"); return }
            fail("CAMERA_NOT_FOUND", str(R.string.err_no_camera), e)
            return
        }
        // A camera profile (debug builds, emulator testing) changes what the screen offers; what is sent to the
        // camera stays within this camera's own limits (hwCaps).
        hwCaps = caps
        val profile = CameraProfile.load(context)
        val shown = profile?.applyTo(caps) ?: caps
        val clamped = clampSettings(_state.value.settings, shown)
        _state.update { it.copy(caps = shown, settings = clamped, error = null, profileName = profile?.let { p -> "${p.name} – ${p.source}" }) }
        refreshAspectMask()
        DiagnosticsLog.info("camera.open", capsDetails(caps))
        logDisplayAtOpen(caps)
        runCatching { videoControls.readCamera(manager.getCameraCharacteristics(caps.cameraId)) }
            .onFailure { DiagnosticsLog.warn("video.camera_unreadable", mapOf("exception" to it.javaClass.simpleName, "message" to it.message)) }
        videoControls.refreshOffered(_state.value.settings.cameraMode.key)
        if (profile != null) DiagnosticsLog.info("camera.profile_applied", capsDetails(shown) + mapOf("profile" to profile.name))
        // E23: the camera as each mode uses it, the scenes per mode (they need this phone's lenses; offered once), then
        // the mode's self-check.
        DiagnosticsLog.info("scope_mode.camera", mapOf("code" to "SCOPE_MODE_CAMERA", "line" to ScopeModeLog.camera(clamped.cameraMode,
            "logical camera ${caps.cameraId}", shown.lenses.map { it.kind }.ifEmpty { listOf(LensKind.WIDE) },
            shown.lensButtons(clamped.cameraMode), caps.raw, SystemClock.elapsedRealtime() - openStartMs)))
        mainHandler.post { offerModeScenesOnce(shown); selfCheck("camera open") }
        if (!reportWritten) { reportWritten = true; saver.execute { CameraReport.write(context) } }
        try {
            manager.openCamera(caps.cameraId, executor!!, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    device = camera
                    startSession(camera, caps)
                }

                override fun onDisconnected(camera: CameraDevice) {
                    DiagnosticsLog.warn("camera.disconnected")
                    camera.close()
                    device = null
                    _state.update { it.copy(ready = false, message = str(R.string.camera_paused_other_app)) }
                }

                override fun onError(camera: CameraDevice, error: Int) {
                    camera.close()
                    device = null
                    // Macro's own camera would not open: Macro falls back to the main lens's closest focus (logged).
                    if (macroOpenId != null && caps.cameraId == macroOpenId) { macroCameraFailed("error $error"); return }
                    fail("CAMERA_ERROR_$error", str(R.string.err_camera_stopped, error))
                }
            })
        } catch (e: Exception) {
            if (macroOpenId != null && caps.cameraId == macroOpenId) { macroCameraFailed(e.javaClass.simpleName); return }
            fail("CAMERA_OPEN_FAILED", str(R.string.err_open), e)
        }
    }

    private fun startSession(camera: CameraDevice, caps: CameraCaps) {
        val st = surfaceTexture ?: return
        st.setDefaultBufferSize(caps.previewSize.width, caps.previewSize.height)
        val preview = Surface(st)
        previewSurface = preview
        val reader = ImageReader.newInstance(caps.jpegSize.width, caps.jpegSize.height, ImageFormat.JPEG, 2)
        reader.setOnImageAvailableListener({ r -> onJpeg(r) }, handler)
        jpegReader = reader
        val at = HandlerThread("justScope-analysis").also { it.start() }
        analysisThread = at
        analysisHandler = Handler(at.looper)
        val analysis = ImageReader.newInstance(caps.analysisSize.width, caps.analysisSize.height, ImageFormat.YUV_420_888, 3)
        val analysisSession = analysisSessions.begin()
        analysis.setOnImageAvailableListener({ r -> onAnalysisFrame(r, caps, analysisSession) }, analysisHandler)
        analysisReader = analysis
        if (caps.raw && caps.rawSize != null) {
            // Burst RAW (build 13): room for several frames in flight while their DNGs are written (BurstRawRule, ~200 MB
            // at most; an ImageReader allocates its images only as the camera fills them, so a Single uses one).
            val slots = BurstRawRule.readerImages(caps.rawSize.width, caps.rawSize.height)
            DiagnosticsLog.info("raw.reader", mapOf("size" to caps.rawSize.toString(), "maxImages" to slots,
                "line" to "raw reader [RAW_PLAN]: ${caps.rawSize} RAW_SENSOR, $slots images (budget ${LargeFileGuard.megabytes(BurstRawRule.READER_BUDGET_BYTES)})"))
            rawReader = ImageReader.newInstance(caps.rawSize.width, caps.rawSize.height, ImageFormat.RAW_SENSOR, slots).also {
                it.setOnImageAvailableListener({ r -> onRaw(r) }, handler)
            }
        }
        motion.start()
        warnings.start()
        geo.setCameraRunning(true)
        mainHandler.post { updateLevel("camera started") }
        // Scope focus at infinity once the session runs: the first open is the camera start; later ones a resume (after
        // the app was paused) or a session restart (ScopeFocusRule).
        val event = when {
            !scopeFocusStarted -> ScopeFocusRule.Event.START
            lastCloseReason == "app paused" -> ScopeFocusRule.Event.RESUME
            else -> ScopeFocusRule.Event.RESTART
        }
        scopeFocusStarted = true
        configureSession(camera, caps, null) { mainHandler.post { applyScopeFocus(event); macroCameraReady() } }
    }

    /**
     * (Re)builds the capture session: preview + analysis, plus either the photo outputs (JPEG, and RAW where the
     * camera supports that combination) or, while recording, the video surface. [onReady] runs once configured.
     */
    private fun configureSession(camera: CameraDevice, caps: CameraCaps, asked: Surface?, photoRaw: Boolean = true,
                                 onReady: (() -> Unit)? = null) {
        // While pre-roll is armed its encoder is the video surface of every session (J11).
        val videoSurface = asked ?: preRoll?.surface
        val preview = previewSurface ?: return
        val analysis = analysisReader ?: return
        // Build 13 Full resolution: the maximum-resolution JPEG stream only while Full could be used (Single, chosen, offered).
        val wantFull = videoSurface == null && android.os.Build.VERSION.SDK_INT >= FullResolutionRule.MIN_SDK &&
            caps.cameraId !in fullRefused && FullResolutionRule.wantsStream(caps.fullPhoto != null, _photoResolution.value,
                _state.value.settings.shootMode, recording)
        if (wantFull && fullReader == null) caps.fullPhoto?.let { f ->
            fullReader = ImageReader.newInstance(f.width, f.height, ImageFormat.JPEG, 1).also {
                it.setOnImageAvailableListener({ r -> onJpeg(r) }, handler)
            }
        }
        fun build(withRaw: Boolean, withFull: Boolean): SessionConfiguration {
            val outs = mutableListOf(OutputConfiguration(preview), OutputConfiguration(analysis.surface))
            if (videoSurface != null) outs += OutputConfiguration(videoSurface)
            else {
                jpegReader?.let { outs += OutputConfiguration(it.surface) }
                if (withRaw) rawReader?.let { outs += OutputConfiguration(it.surface) }
                if (withFull && android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) fullReader?.let {
                    outs += OutputConfiguration(it.surface).apply {
                        addSensorPixelModeUsed(android.hardware.camera2.CameraMetadata.SENSOR_PIXEL_MODE_MAXIMUM_RESOLUTION)
                    }
                }
            }
            return SessionConfiguration(SessionConfiguration.SESSION_REGULAR, outs, executor!!,
                object : CameraCaptureSession.StateCallback() {
                    override fun onConfigured(s: CameraCaptureSession) {
                        session = s
                        readyAtMs = SystemClock.elapsedRealtime()
                        fullInSession = withFull
                        rawInSession = withRaw && rawReader != null && videoSurface == null
                        // The old session (which may have held it) is closed by this one: the unused Full reader can go.
                        if (!withFull) { fullReader?.close(); fullReader = null }
                        _state.update { it.copy(ready = true, message = if (videoSurface == null) it.message else null) }
                        DiagnosticsLog.info("camera.ready", mapOf("preview" to caps.previewSize.toString(), "jpeg" to caps.jpegSize.toString(),
                            "raw" to (rawReader != null && videoSurface == null && withRaw), "video" to (videoSurface != null),
                            "full" to if (withFull) caps.fullPhoto.toString() else "no"))
                        // J15: what the camera offers for RAW and high resolution, in the iPhone's words.
                        val sizes = listOfNotNull(PixelSize(caps.jpegSize.width, caps.jpegSize.height),
                            caps.fullPhoto?.let { PixelSize(it.width, it.height) })
                        DiagnosticsLog.info("photo.resolution", mapOf("maxResJpeg" to caps.maxResJpeg?.toString(), "maxResRaw" to caps.maxResRaw?.toString(),
                            "line" to ResolutionRule.line(_state.value.settings.cameraMode.key, _photoResolution.value, sizes, "at open") +
                                " fullStream=${if (withFull) "in session" else "no"}" + (if (caps.fullFake) " (Full shown by diagFakeFullResolution)" else ""),
                            "rawLine" to "raw formats [RAW_PLAN] at open: Bayer ${caps.rawSize ?: "none"}, ProRAW none (Android), camera ${caps.cameraId}"))
                        updateRepeating()
                        onReady?.invoke()
                    }

                    override fun onConfigureFailed(s: CameraCaptureSession) {
                        fail("SESSION_CONFIG_FAILED", str(R.string.err_start))
                    }
                })
        }
        fun supported(c: SessionConfiguration) = runCatching { camera.isSessionConfigurationSupported(c) }.getOrDefault(false)
        try {
            var withFull = wantFull && fullReader != null
            var rawWithFull = photoRaw
            var config = build(withRaw = photoRaw, withFull = withFull)
            // Full: with RAW if the camera takes all five streams, else without RAW, else no maximum-resolution stream
            // (that camera is not asked again; Full photos are then taken at Standard, logged at the press).
            if (withFull && !supported(config)) {
                if (photoRaw && rawReader != null) {
                    rawWithFull = false
                    config = build(withRaw = false, withFull = true)
                }
                if (!supported(config)) {
                    fullRefused += caps.cameraId
                    DiagnosticsLog.warn("photo.resolution_refused", mapOf("code" to "PHOTO_RESOLUTION", "camera" to caps.cameraId,
                        "line" to "photo resolution [PHOTO_RESOLUTION] full ${caps.fullPhoto} refused by camera ${caps.cameraId}: " +
                            "the session does not take a maximum-resolution JPEG beside the live streams; Full photos are taken at Standard"))
                    withFull = false; rawWithFull = photoRaw
                    config = build(withRaw = photoRaw, withFull = false)
                } else if (!rawWithFull) DiagnosticsLog.info("photo.resolution_stream", mapOf("code" to "PHOTO_RESOLUTION",
                    "line" to "photo resolution [PHOTO_RESOLUTION] full ${caps.fullPhoto} in session without the RAW stream (the camera takes one of them)"))
            }
            if (withFull) return camera.createCaptureSession(config)
            // RAW only where the camera confirms this combination of streams works; otherwise photos go without it.
            if (photoRaw && videoSurface == null && rawReader != null && !supported(config)) {
                DiagnosticsLog.warn("raw.combination_unsupported", mapOf("raw" to caps.rawSize.toString(), "analysis" to caps.analysisSize.toString()))
                rawReader?.close(); rawReader = null
                _state.update { it.copy(caps = it.caps?.copy(raw = false)) }
                config = build(withRaw = false, withFull = false)
            }
            camera.createCaptureSession(config)
        } catch (e: Exception) {
            fail("SESSION_CREATE_FAILED", str(R.string.err_start), e)
        }
    }

    // ---- video -----------------------------------------------------------------------------------

    private fun startVideo() {
        val camera = device ?: return
        val caps = _state.value.caps ?: return
        warnings.checkStorage()
        if (preRoll != null && !preRollClip) { pressPreRoll(caps); return }
        try {
            val st = _state.value.settings
            val vs = videoControls.settings.value
            val mode = st.cameraMode.key
            // The video settings' format (VideoSettings.kt): the 16:9 recorder size, the exact rate, the stabilisation.
            val choice = VideoFormatRules.choose(vs, mode, videoControls.candidates)
            val (w, h) = if (choice != null) choice.resolution.width to choice.resolution.height else {
                // No usable recorder size by the rules (an unusual camera): the size chosen before video settings.
                val map = manager.getCameraCharacteristics(caps.cameraId).get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)!!
                (VideoSize.choose(VideoSize.recordable(map)) ?: throw java.io.IOException("no video size")).also {
                    DiagnosticsLog.warn("video.format", mapOf("code" to "VIDEO_FORMAT", "line" to "video format [VIDEO_FORMAT]: no 16:9 recorder size: ${it.first}x${it.second} at 30 fps")) }
            }
            val fps = choice?.fps ?: 30
            val hevc = videoControls.hevc
            // Sound only with the microphone permission (asked when the person turns sound on); else without, said once.
            val sound = vs.sound && videoControls.hasMicPermission()
            if (vs.sound && !sound) {
                DiagnosticsLog.warn("video.audio", mapOf("code" to "VIDEO_AUDIO", "line" to "video audio [VIDEO_AUDIO]: no microphone permission: recording without sound"))
                _state.update { it.copy(message = str(R.string.video_no_mic_permission)) }
            }
            val mic = if (sound) videoControls.device(vs.microphone) else null
            val bitrate = VideoFormatRules.bitrate(w, h, fps, hevc)
            videoChoice = choice
            shutterClampSaid = false
            DiagnosticsLog.info("video.settings", mapOf("code" to "VIDEO_SETTINGS", "line" to VideoFormatRules.settingsLine(vs, mode, "record start")))
            choice?.let { DiagnosticsLog.info("video.format", mapOf("code" to "VIDEO_FORMAT", "line" to VideoFormatRules.logLine(it, videoControls.codecName, hevc, sound),
                "recorder" to "${w}x$h", "bitrate" to bitrate, "aeRange" to VideoCandidates.aeRange(videoControls.aeRanges, fps).toString())) }
            if (sound) DiagnosticsLog.info("video.audio", mapOf("code" to "VIDEO_AUDIO", "line" to String.format(java.util.Locale.US,
                "video audio [VIDEO_AUDIO]: microphone %s, 48000 Hz 1 ch, AAC %d kb/s", mic?.productName ?: "built-in", VideoFormatRules.AUDIO_BITRATE / 1000)))
            logExposureHeld(st, fps)
            val g = snapshotGeo("video")
            shotScope = scopeNow()   // E23: the video's record carries the mode and lens at its start
            // Build 13 phone hold: the clip's orientation hint from the hold at the start (No scope horizon level).
            val videoHold = holdAtPress("video", caps)
            val surface = video.prepare(Size(w, h), orientationFor(caps, videoHold), g?.position, st.adjustments,
                { _state.value.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f }, g,
                VideoRecorder.Format(fps, bitrate, hevc, sound, mic))
            _state.update { it.copy(capturing = true) }
            configureSession(camera, caps, surface) {
                try {
                    video.start()
                    recording = true
                    updateRepeating()   // now with the video surface as a target
                    _state.update { it.copy(capturing = false, recordingSince = SystemClock.elapsedRealtime()) }
                    DiagnosticsLog.info("video.start", mapOf("size" to "${w}x$h", "fps" to fps, "codec" to videoControls.codecName,
                        "bitrate" to bitrate, "stabilization" to (choice?.stabilization?.raw ?: "Off"), "sound" to sound))
                    startVideoMonitor()
                } catch (e: Exception) {
                    video.cancel()
                    videoChoice = null
                    _state.update { it.copy(capturing = false, recordingSince = null) }
                    fail("VIDEO_START_FAILED", str(R.string.err_video, AppLanguage.cause(context, e)), e, fatal = false)
                    configureSession(camera, caps, null)
                }
            }
        } catch (e: Exception) {
            video.cancel()
            videoChoice = null
            _state.update { it.copy(capturing = false, recordingSince = null) }
            fail("VIDEO_START_FAILED", str(R.string.err_video, AppLanguage.cause(context, e)), e, fatal = false)
        }
    }

    /** "video exposure held [VIDEO_EXPOSURE]: manual 1/60 s ISO 200, white balance locked 4800 K, focus locked 0.92". */
    private fun logExposureHeld(s: CameraSettings, fps: Int) {
        val ui = _state.value
        val parts = mutableListOf<String>()
        if (s.exposureMode == ExposureMode.MANUAL) {
            val ns = minOf(s.exposureNs, 1_000_000_000L / fps)
            parts += String.format(java.util.Locale.US, "manual 1/%d s ISO %d", Math.round(1e9 / ns), s.iso)
        } else if (ui.aeLocked) parts += "exposure locked"
        if (s.wbManual) parts += "white balance manual ${s.wbKelvin} K"
        else if (s.wbLocked) parts += "white balance locked${ui.readout.kelvin?.let { " $it K" } ?: ""}"
        if (s.focusMode == FocusMode.MANUAL) parts += String.format(java.util.Locale.US, "focus manual %.2f", s.focusDiopters)
        else if (ui.afLocked) parts += "focus locked${ui.readout.focusDiopters?.let { String.format(java.util.Locale.US, " %.2f", it) } ?: ""}"
        if (parts.isNotEmpty()) DiagnosticsLog.info("video.exposure", mapOf("code" to "VIDEO_EXPOSURE", "line" to "video exposure held [VIDEO_EXPOSURE]: ${parts.joinToString(", ")}"))
    }

    /**
     * While recording: the sound level 5 a second (getMaxAmplitude since the last poll → dBFS, 2 dB steps for the
     * screen and remotes; a log line each second with its average and peak) and the thermal status once a second
     * (heatAdvice: warned before the phone throttles). Cost: one recorder call every 200 ms, no per-frame work.
     */
    private fun startVideoMonitor() {
        videoThermalStart = VideoFormatRules.thermalStateOf(runCatching { powerManager.currentThermalStatus }.getOrDefault(0))
        videoThermalNow = videoThermalStart
        videoHeatWarned = null
        levelSamples.clear()
        var ticks = 0
        val tick = object : Runnable {
            override fun run() {
                if (!recording) { videoControls.setLevel(null); return }
                ticks++
                if (video.recordingSound) {
                    val db = AudioLevelRule.dbfs(video.maxAmplitude())
                    levelSamples += db
                    videoControls.setLevel(AudioLevelRule.quantised(db))
                }
                if (ticks % 5 == 0) {
                    if (levelSamples.isNotEmpty()) {
                        val avg = levelSamples.average(); val peak = levelSamples.max()
                        DiagnosticsLog.info("video.audio_level", mapOf("line" to String.format(java.util.Locale.US, "level avg %.0f dBFS peak %.0f dBFS", avg, peak)))
                        levelSamples.clear()
                    }
                    checkVideoHeat()
                }
                mainHandler.postDelayed(this, 200)
            }
        }
        mainHandler.postDelayed(tick, 200)
    }

    private fun checkVideoHeat() {
        val now = VideoFormatRules.thermalStateOf(runCatching { powerManager.currentThermalStatus }.getOrDefault(0))
        if (now != videoThermalNow) {
            DiagnosticsLog.info("video.thermal", mapOf("from" to VideoFormatRules.thermalName(videoThermalNow), "to" to VideoFormatRules.thermalName(now)))
            videoThermalNow = now
        }
        val c = videoChoice ?: return
        val advice = VideoFormatRules.heatAdvice(now, c.resolution, c.fps, c.stabilization) ?: return
        if (videoHeatWarned != null && videoHeatWarned!!.ordinal >= advice.ordinal) return
        videoHeatWarned = advice
        val vs = videoControls.settings.value.copy(resolution = c.resolution, fps = c.fps, stabilization = c.stabilization)
        DiagnosticsLog.warn("video.heat", mapOf("code" to "VIDEO_HEAT", "line" to VideoFormatRules.heatLine(now, vs, advice)))
        val l = VideoFormatRules.lighter(vs)
        _state.update { it.copy(message = when (advice) {
            VideoFormatRules.HeatAdvice.WARM_HEAVY -> str(R.string.video_heat_warm, c.resolution.raw, c.fps, l.resolution.raw, l.fps)
            VideoFormatRules.HeatAdvice.HOT -> str(R.string.video_heat_hot)
            VideoFormatRules.HeatAdvice.CRITICAL -> str(R.string.video_heat_critical)
        }) }
    }

    // ---- video settings and the Photo / Video switch (J10) ----------------------------------------------------------

    /** New video settings (screen, remote); refused while recording. Returns false when refused. */
    fun setVideoSettings(new: VideoSettings, source: String): Boolean {
        if (recording) {
            DiagnosticsLog.info("video.settings_refused", mapOf("code" to "VIDEO_SETTINGS", "line" to "video settings [VIDEO_SETTINGS]: change refused while recording, from $source"))
            _state.update { it.copy(message = str(R.string.video_settings_recording)) }
            return false
        }
        val old = videoControls.settings.value
        if (new == old) return true
        videoControls.store(new)
        val mode = _state.value.settings.cameraMode.key
        videoControls.refreshOffered(mode)
        DiagnosticsLog.info("video.settings", mapOf("code" to "VIDEO_SETTINGS", "line" to VideoFormatRules.settingsLine(new, mode, source),
            "used" to videoControls.offered.value?.used?.logText(mode)))
        // Video mode's preview runs at the chosen rate (exact), so the picture matches the recording.
        handler?.post { updateRepeating() }
        return true
    }

    /** The microphone permission was refused when sound was turned on: sound stays off, said and logged. */
    fun micPermissionDenied() {
        DiagnosticsLog.info("video.audio", mapOf("code" to "VIDEO_AUDIO", "line" to "video audio [VIDEO_AUDIO]: microphone permission refused: sound stays off"))
        _state.update { it.copy(message = str(R.string.video_mic_denied)) }
    }

    /** The Photo / Video switch: Video picks Video mode, Photo the photo mode used last. Refused while busy. */
    fun setPhotoVideo(video: Boolean, source: String): Boolean {
        val st = _state.value
        if (recording || repeatRun != null) {
            DiagnosticsLog.info("video.switch_refused", mapOf("to" to if (video) "video" else "photo", "source" to source,
                "why" to if (recording) "recording" else "Repeat running"))
            _state.update { it.copy(message = str(if (recording) R.string.video_settings_recording else R.string.mode_refused_repeating)) }
            return false
        }
        val from = st.settings.shootMode
        val to = if (video) ShootMode.VIDEO else videoControls.lastPhotoMode
        if (from != ShootMode.VIDEO) videoControls.lastPhotoMode = from
        DiagnosticsLog.info("video.switch", mapOf("from" to from.name, "to" to to.name, "source" to source))
        if (to != from) updateSettings { it.copy(shootMode = to) }
        return true
    }

    /**
     * While recording, a switch back to automatic is refused when exposure, white balance or focus was set by hand
     * (VideoRecordingHold). [kind]: the iPhone's command name. Returns true when refused (message and log given).
     */
    private fun refusedWhileRecording(kind: String, source: String): Boolean {
        if (!recording) return false
        val ui = _state.value
        val s = ui.settings
        val held = VideoRecordingHold.refusal(kind, s.exposureMode == ExposureMode.MANUAL, ui.aeLocked,
            !s.wbManual && !s.wbLocked, s.focusMode == FocusMode.MANUAL || ui.afLocked) ?: return false
        DiagnosticsLog.info("video.exposure_refused", mapOf("code" to "VIDEO_EXPOSURE", "line" to VideoRecordingHold.logLine(held, kind, source)))
        _state.update { it.copy(message = str(when (held) {
            VideoRecordingHold.Held.EXPOSURE -> R.string.video_held_exposure
            VideoRecordingHold.Held.WHITE_BALANCE -> R.string.video_held_wb
            VideoRecordingHold.Held.FOCUS -> R.string.video_held_focus
        })) }
        return true
    }

    /** Stops and saves the video; [reconfigure] = false when the camera is closing anyway. */
    private fun stopVideo(reconfigure: Boolean = true) {
        if (!recording) return
        recording = false
        val since = _state.value.recordingSince
        if (preRollClip) { stopPreRollClip(since); return }
        try { session?.stopRepeating() } catch (_: Exception) {}
        try {
            val uri = video.stop { recordSetup(it, ShootMode.VIDEO, video.geo, published = false) }
            checkJustTaken(uri)
            val seconds = since?.let { (SystemClock.elapsedRealtime() - it) / 1000.0 }
            DiagnosticsLog.info("video.saved", mapOf("uri" to uri.toString(), "seconds" to seconds))
            // "recording finished: ... frames N, dropped D (x %), thermal fair -> serious, file 1920x1080 30.0 fps HEVC, audio yes"
            val f = video.lastFacts
            val fps = videoChoice?.fps ?: 30
            val dropped = (f?.framesShort ?: 0L).toInt()
            val pct = VideoFormatRules.droppedPercent(dropped, (f?.ms ?: 0L) / 1000.0, fps)
            DiagnosticsLog.info("video.finished", mapOf("line" to String.format(java.util.Locale.US,
                "recording finished: %.1f s, frames %s, dropped %d (%.1f %%), thermal %s -> %s, file %sx%s %s fps %s, audio %s",
                seconds ?: 0.0, f?.frames?.toString() ?: "?", dropped, pct, VideoFormatRules.thermalName(videoThermalStart),
                VideoFormatRules.thermalName(videoThermalNow), f?.width ?: "?", f?.height ?: "?", f?.fps?.let { String.format(java.util.Locale.US, "%.1f", it) } ?: "?",
                videoControls.codecName, if (f?.audio == true) "yes" else "no")))
            val note = if (VideoFormatRules.droppedWorthWarning(dropped)) " " + str(R.string.video_dropped, dropped) else ""
            _state.update { it.copy(recordingSince = null, message = str(R.string.video_saved) + note, lastVideo = uri) }
        } catch (e: Exception) {
            _state.update { it.copy(recordingSince = null) }
            fail("VIDEO_NOT_SAVED", str(R.string.err_video, AppLanguage.cause(context, e)), e, fatal = false)
        }
        videoChoice = null
        videoControls.setLevel(null)
        val camera = device; val caps = _state.value.caps
        if (reconfigure && camera != null && caps != null) configureSession(camera, caps, null)
    }

    // ---- video pre-roll (PreRoll.kt, PreRollRecorder.kt, J11) ----------------------------------------

    /** The pre-roll encoder could not start: off until a length is chosen again. */
    @Volatile private var preRollBroken = false
    private var preRollGeo: CaptureGeo? = null
    @Volatile private var preRollWaiting: String? = null

    /** Camera thread: arms or disarms pre-roll for the mode, the camera, heat and battery (every 5 s, settings changes). */
    private fun updatePreRoll(reason: String) {
        val st = _state.value
        val s = st.settings
        val rec = preRoll
        if (s.preRollS <= 0 && rec == null) { preRollBroken = false; return }
        val video = s.shootMode == ShootMode.VIDEO
        val battery = warnings.batteryPercent.takeIf { it >= 0 }
        val heat = PreRollRules.heat(thermalStatus())
        val hazard = if (video || rec != null) PreRollRules.disarmReason(battery, warnings.charging, heat) else null
        if (hazard != null) {
            if (rec != null && !preRollClip) disarmPreRoll("${hazard.name.lowercase()} ($reason)")
            if (preRollDisarmed == null) {
                preRollDisarmed = hazard
                val hot = hazard == PreRollRules.DisarmReason.HEAT
                DiagnosticsLog.warn("preroll.disarmed_auto", mapOf("why" to hazard.name, "battery" to battery, "heat" to heat.label,
                    "charging" to warnings.charging,
                    "line" to "pre-roll: not armed – ${if (hot) "phone hot" else "battery low"}; stays off until a length is chosen again"))
                _state.update { it.copy(message = str(if (hot) R.string.preroll_off_hot else R.string.preroll_off_battery)) }
            }
            return
        }
        if (rec != null && !preRollClip && rec.keepSeconds != s.preRollS) disarmPreRoll("length changed")
        val want = s.preRollS > 0 && preRollDisarmed == null && !preRollBroken && video && st.ready && device != null &&
            !mountingFlag && !st.scopeFocusOn
        // Why a chosen length is not armed, logged once per change (as the iPhone).
        val waiting = if (want || s.preRollS == 0) null else when {
            !video -> "not in Video mode"; !st.ready || device == null -> "camera not running"; mountingFlag -> "mounting mode on"
            st.scopeFocusOn -> "scope focus assistant running"; preRollBroken -> "the encoder could not start"
            preRollDisarmed != null -> "disarmed until a length is chosen again"; else -> null
        }
        if (waiting != preRollWaiting) {
            preRollWaiting = waiting
            if (waiting != null) DiagnosticsLog.info("preroll.waiting", mapOf("seconds" to s.preRollS, "why" to waiting,
                "line" to "pre-roll: ${s.preRollS} s chosen, not armed ($waiting)"))
        }
        val armed = preRoll != null
        if (want && !armed && !recording) armPreRoll(reason)
        else if (!want && armed && !preRollClip) disarmPreRoll(reason)
        if (preRoll != null && !preRollClip && reason == "check" && ++preRollTicks % 12 == 0) logPreRollMeasure()
    }

    private fun armPreRoll(reason: String) {
        val camera = device ?: return
        val caps = _state.value.caps ?: return
        val s = _state.value.settings
        val t0 = SystemClock.elapsedRealtime()
        try {
            // The video settings' 16:9 size and rate (VideoFormatRules, as startVideo), H.264's bitrate (the pre-roll encoder
            // is AVC); without a usable choice the size chosen before video settings at 30 fps (build 13 merge).
            val choice = VideoFormatRules.choose(videoControls.settings.value, s.cameraMode.key, videoControls.candidates)
            val (w, h) = if (choice != null) choice.resolution.width to choice.resolution.height else {
                val map = manager.getCameraCharacteristics(caps.cameraId).get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)!!
                VideoSize.choose(VideoSize.recordable(map)) ?: throw java.io.IOException("no video size")
            }
            val fps = choice?.fps ?: 30
            val bitRate = if (choice != null) VideoFormatRules.bitrate(w, h, fps, hevc = false) else PreRollRules.BIT_RATE
            val rec = PreRollRecorder(context, s.preRollS)
            rec.start(Size(w, h), s.adjustments, { _state.value.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f },
                fps = fps, bitRate = bitRate)
            preRoll = rec
            preRollArmedAtMs = SystemClock.elapsedRealtime()
            preRollBatteryAtArm = warnings.batteryPercent
            preRollTicks = 0
            _state.update { it.copy(preRollArmed = true) }
            DiagnosticsLog.info("preroll.armed", mapOf("seconds" to s.preRollS, "size" to "${w}x$h", "fps" to fps, "bitrate" to bitRate,
                "videoSettings" to (choice != null), "adjusting" to rec.adjusting,
                "setupMs" to SystemClock.elapsedRealtime() - t0, "battery" to warnings.batteryPercent,
                "heat" to PreRollRules.heat(thermalStatus()).label, "reason" to reason,
                "line" to "pre-roll armed: keeping the last ${s.preRollS} s of video ($reason)"))
            configureSession(camera, caps, null)   // the encoder joins the session as its video surface
        } catch (e: Exception) {
            preRoll?.release(); preRoll = null
            preRollBroken = true
            _state.update { it.copy(preRollArmed = false) }
            fail("PREROLL_START_FAILED", str(R.string.err_video, AppLanguage.cause(context, e)), e, fatal = false)
        }
    }

    /** Stops an armed pre-roll that has not been pressed (what it held is discarded). [reconfigure] false: the camera closes. */
    private fun disarmPreRoll(reason: String, reconfigure: Boolean = true) {
        val rec = preRoll ?: return
        if (preRollClip) return
        preRoll = null
        try { session?.stopRepeating() } catch (_: Exception) {}
        rec.release()
        _state.update { it.copy(preRollArmed = false) }
        DiagnosticsLog.info("preroll.disarmed", mapOf("reason" to reason, "armedS" to (SystemClock.elapsedRealtime() - preRollArmedAtMs) / 1000,
            "line" to "pre-roll disarmed: $reason (armed ${(SystemClock.elapsedRealtime() - preRollArmedAtMs) / 1000} s)"))
        val camera = device; val caps = _state.value.caps
        if (reconfigure && camera != null && caps != null) configureSession(camera, caps, null)
    }

    /** The press while armed: the kept seconds and everything until the stop become one clip. */
    private fun pressPreRoll(caps: CameraCaps) {
        val rec = preRoll ?: return
        val g = snapshotGeo("video")
        shotScope = scopeNow()
        try {
            val held = rec.held()
            // Build 13 phone hold: the pre-roll clip's orientation from the hold at the press (MediaMuxer hint).
            val rollHold = holdAtPress("video pre-roll", caps)
            val (plan, actual) = rec.press(PhotoNaming.next(context, ShootMode.VIDEO), orientationFor(caps, rollHold), g?.position)
            preRollPlan = plan to actual
            preRollGeo = g
            preRollClip = true
            recording = true
            _state.update { it.copy(recordingSince = SystemClock.elapsedRealtime()) }
            DiagnosticsLog.info("preroll.press", mapOf("asked" to rec.keepSeconds, "planS" to plan.preRollSeconds, "keptS" to actual,
                "ringS" to held.first, "ringBytes" to held.second, "groups" to held.third,
                "line" to "pre-roll press: %.2f s from before the press kept (asked %d s; the clip starts at a key frame %.2f s before the press; ring held %d groups, %.1f s, %.1f MB)"
                    .format(java.util.Locale.ROOT, plan.preRollSeconds, rec.keepSeconds, actual, held.third, held.first, held.second / 1048576.0)))
        } catch (e: Exception) {
            fail("VIDEO_START_FAILED", str(R.string.err_video, AppLanguage.cause(context, e)), e, fatal = false)
        }
    }

    /** The stop of a pre-roll clip: closed, setup record written, published; the encoder carries on, armed again. */
    private fun stopPreRollClip(since: Long?) {
        preRollClip = false
        val rec = preRoll
        if (rec == null) { _state.update { it.copy(recordingSince = null) }; return }
        val (plan, actual) = preRollPlan ?: (PreRollRules.SavePlan(0, 0.0, 0.0, 0.0) to 0.0)
        try {
            val clip = rec.stop { recordSetup(it, ShootMode.VIDEO, preRollGeo, extra = mapOf("preRollSeconds" to Math.round(actual * 100) / 100.0),
                published = false) }
            checkJustTaken(clip.uri)
            val after = maxOf(0.0, clip.seconds - actual)
            DiagnosticsLog.info("preroll.clip", mapOf("uri" to clip.uri.toString(), "seconds" to clip.seconds, "beforeS" to actual,
                "afterS" to after, "frames" to clip.frames, "fileMs" to clip.fileMs, "fileFrames" to clip.fileFrames,
                "pressedForS" to since?.let { (SystemClock.elapsedRealtime() - it) / 1000.0 },
                "line" to "pre-roll clip: %.2f s saved = %.2f s before the press + %.2f s after (file %s ms, %s frames; asked %d s, plan %.2f s)"
                    .format(java.util.Locale.ROOT, clip.seconds, actual, after, clip.fileMs, clip.fileFrames, rec.keepSeconds, plan.preRollSeconds)))
            DiagnosticsLog.info("preroll.rearmed", mapOf("line" to "pre-roll armed again after the clip (same encoder)"))
            _state.update { it.copy(recordingSince = null, lastVideo = clip.uri,
                message = str(R.string.preroll_saved, "%d:%02d".format(clip.seconds.toInt() / 60, clip.seconds.toInt() % 60), Math.round(actual).toInt())) }
        } catch (e: Exception) {
            _state.update { it.copy(recordingSince = null) }
            fail("VIDEO_NOT_SAVED", str(R.string.err_video, AppLanguage.cause(context, e)), e, fatal = false)
        }
    }

    /** Once a minute while armed: the heat and battery measurement (Design/Pre-Capture.md, section 4). */
    private fun logPreRollMeasure() {
        val rec = preRoll ?: return
        val elapsedS = (SystemClock.elapsedRealtime() - preRollArmedAtMs) / 1000.0
        val minutes = elapsedS / 60
        val b = warnings.batteryPercent
        val change = if (b >= 0 && preRollBatteryAtArm >= 0) b - preRollBatteryAtArm else null
        val (secs, bytes, groups) = rec.held()
        val fps = if (elapsedS > 0) rec.framesOut / elapsedS else 0.0
        val status = thermalStatus()
        DiagnosticsLog.info("preroll.measure", mapOf("minutes" to minutes, "battery" to b, "batteryChange" to change,
            "charging" to warnings.charging, "thermalStatus" to status, "heat" to PreRollRules.heat(status).label,
            "ringS" to secs, "ringBytes" to bytes, "groups" to groups, "framesOut" to rec.framesOut, "fpsOut" to fps,
            "line" to "pre-roll measure: armed %.1f min, battery %d%% (%s%s), thermal %s, ring %d groups %.1f s %.1f MB (%.1f Mbit/s), %d frames encoded (%.1f a second)"
                .format(java.util.Locale.ROOT, minutes, b, change?.let { "%+d%% since arming, %.2f %%/min".format(java.util.Locale.ROOT, it, it / maxOf(minutes, 0.01)) } ?: "change unknown",
                    if (warnings.charging) ", charging" else "", PreRollRules.heat(status).label, groups, secs, bytes / 1048576.0,
                    if (secs > 0) bytes * 8 / secs / 1e6 else 0.0, rec.framesOut, fps)))
    }

    /**
     * Sharpest from before the press (J11): the live frames from the last second before [pressMs] are scored with the
     * burst's measure (Laplacian variance, on a quarter-size grey copy), the best is compared with the first frame after the
     * press (same live size), the tally is logged, and the best is saved marked "from before the press".
     */
    private fun savePreCaptureSharpest(caps: CameraCaps, pressMs: Long, alsoSavedAll: Boolean) {
        val before = preRing.peek().filter { it.atMs in (pressMs - (PreCaptureBest.WINDOW_S * 1000).toLong())..pressMs }
        if (before.isEmpty()) {
            DiagnosticsLog.info("precapture.sharpest", mapOf("line" to "sharpest from before the press: no frames kept yet (the ring fills in 1 s)"))
            return
        }
        val ui = _state.value
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = shotPicture ?: ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val crop = shotCrop?.forLiveFrames
        // Build 13 phone hold: saved at the press's hold, as the shot's other photos.
        val orient = orientationFor(caps)
        _state.update { it.copy(pendingSaves = it.pendingSaves + 1) }
        saver.execute {
            try {
                Thread.sleep(150)   // the ring keeps 10 a second: the first frame after the press, to compare with
                val after = preRing.peek().firstOrNull { it.atMs > pressMs }
                val t0 = SystemClock.elapsedRealtime()
                fun score(f: LiveFrame): Double {
                    val w = f.w / 4; val h = f.h / 4
                    val grey = IntArray(w * h) { i -> f.nv21[(i / w) * 4 * f.w + (i % w) * 4].toInt() and 0xFF }
                    return Sharpness.laplacianVariance(grey, w, h)
                }
                val scores = before.map(::score)
                val best = PreCaptureBest.sharpest(scores) ?: 0
                val atPress = after?.let(::score)
                val tally = synchronized(preCaptureBestTally) { preCaptureBestTally.add(scores[best], atPress); preCaptureBestTally.line }
                val ago = (pressMs - before[best].atMs) / 1000.0
                DiagnosticsLog.info("precapture.sharpest", mapOf("frame" to best + 1, "of" to before.size, "secondsBefore" to ago,
                    "sharpness" to scores[best], "atPress" to atPress, "scoreMs" to SystemClock.elapsedRealtime() - t0,
                    "line" to "sharpest from before the press: frame %d of %d, %.2f s before, sharpness %.1f vs %s at the press (%s); %s"
                        .format(java.util.Locale.ROOT, best + 1, before.size, ago, scores[best], atPress?.let { "%.1f".format(java.util.Locale.ROOT, it) } ?: "no frame",
                            atPress?.let { if (scores[best] > it) "before is sharper" else "the press is as sharp or sharper" } ?: "not compared", tally)))
                if (alsoSavedAll) {
                    DiagnosticsLog.info("precapture.sharpest_not_saved", mapOf("line" to "sharpest from before the press: not saved again (pre-capture saved every frame from before the press)"))
                    _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                    return@execute
                }
                val f = before[best]
                val jpeg = PhotoSaver.process(context.cacheDir, Yuv.toJpeg(f, orient, context.cacheDir), swZoom, adjust, dark, crop)
                val uri = PhotoSaver.saveJpeg(context, jpeg, PhotoNaming.next(context, ShootMode.SINGLE) + ".jpg", flip)
                recordSetup(uri, ShootMode.SINGLE, g, record = str(R.string.sharpest_before_press),
                    extra = mapOf("precapture" to "PreCaptureSharpest", "fromBeforePress" to true,
                        "secondsBeforePress" to Math.round(ago * 100) / 100.0), scope = sc)
                _state.update { it.copy(message = str(R.string.sharpest_saved), pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                fail("PRECAPTURE_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    // ---- RAW -------------------------------------------------------------------------------------

    private var pendingRawImage: android.media.Image? = null
    private var pendingRawResult: TotalCaptureResult? = null
    private var pendingRawName: String? = null
    /** The name the photo taken with a RAW gets (the RAW's own), used once by the photo's save. */
    @Volatile private var pairedPhotoName: String? = null

    // Burst RAW (build 13, BurstRawRule): each frame's RAW image and capture result are paired by the sensor timestamp
    // on the camera thread, written as a DNG to the cache on the RAW writer thread (the image released at once after),
    // and the kept photos' DNGs are moved into the gallery by the burst's save (finishBurstRaw).
    private class BurstRawSet(val expected: Int, val dir: java.io.File, val chars: CameraCharacteristics, val orientation: Int,
                              val geo: GeoPosition?, val flip: FlipMode) {
        val images = HashMap<Long, android.media.Image>()
        val results = HashMap<Long, TotalCaptureResult>()
        /** Timestamps whose DNG write was started, in the order the RAWs arrived. */
        val order = ArrayList<Long>()
        val files = java.util.concurrent.ConcurrentHashMap<Long, java.io.File>()
        val done = java.util.concurrent.CountDownLatch(expected)
        val lost = java.util.concurrent.atomic.AtomicInteger(0)
        val failed = java.util.concurrent.atomic.AtomicInteger(0)
        @Volatile var abandoned = false
        /** All its photos arrived and the save has it (finishBurstRaw ends it). */
        @Volatile var handedOff = false
    }
    @Volatile private var burstRaw: BurstRawSet? = null
    /** The previous burst's set while its save runs (a RAW of its last frame may arrive after the next press). */
    @Volatile private var prevBurstRaw: BurstRawSet? = null
    private val rawWriter = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-raw") }

    /** Camera thread: a burst frame's RAW image or capture result arrived; writes the DNG once both are in. */
    private fun pairBurstRaw(set: BurstRawSet, ts: Long) {
        if (set.abandoned) { set.images.remove(ts)?.close(); set.results.remove(ts); return }
        val img = set.images[ts] ?: return
        val res = set.results[ts] ?: return
        set.images.remove(ts); set.results.remove(ts)
        set.order += ts
        rawWriter.execute {
            val t0 = SystemClock.elapsedRealtime()
            try {
                if (set.abandoned) return@execute
                val f = java.io.File(set.dir, "burst_$ts.dng")
                val bytes = RawSaver.saveToFile(set.chars, res, img, set.orientation, f, set.geo, set.flip)
                set.files[ts] = f
                DiagnosticsLog.info("raw.burst_frame", mapOf("ts" to ts, "bytes" to bytes, "size" to "${img.width}x${img.height}",
                    "writeMs" to SystemClock.elapsedRealtime() - t0, "written" to set.files.size, "of" to set.expected))
            } catch (e: Throwable) {
                set.failed.incrementAndGet()
                DiagnosticsLog.warn("raw.burst_frame_failed", mapOf("code" to "RAW_BURST_FRAME", "ts" to ts,
                    "exception" to e.javaClass.simpleName, "message" to e.message))
            } finally {
                img.close()
                set.done.countDown()
            }
        }
    }

    /** Ends a burst's RAW handling without keeping anything (a failed capture, the camera closed): every temp DNG removed. */
    private fun abandonBurstRaw(set: BurstRawSet, why: String) {
        set.abandoned = true
        // The maps belong to the camera thread (a call from the save thread hands the clean-up to it).
        val cleanUp = {
            if (burstRaw === set) burstRaw = null
            if (prevBurstRaw === set) prevBurstRaw = null
            set.images.values.forEach { runCatching { it.close() } }; set.images.clear(); set.results.clear()
        }
        val h = handler
        if (h == null || h.looper.isCurrentThread) cleanUp() else h.post(cleanUp)
        rawWriter.execute { set.files.values.forEach { it.delete() }; set.files.clear() }
        DiagnosticsLog.warn("raw.burst_abandoned", mapOf("code" to "RAW_BURST", "why" to why))
    }

    /**
     * Save thread, after the burst's photos are saved: waits (up to 15 s) for the DNG writes, moves each kept photo's DNG
     * into the gallery under the photo's name ([PHOTO_SAVED] line each), removes the rest. Returns how many got a RAW.
     */
    private fun finishBurstRaw(set: BurstRawSet, frames: List<CapturedFrame>, kept: List<ShotProcessing.KeptPhoto>): Int {
        val waited = set.done.await(15, java.util.concurrent.TimeUnit.SECONDS)
        handler?.post { if (burstRaw === set) burstRaw = null; if (prevBurstRaw === set) prevBurstRaw = null }
        val written = set.order.filter { set.files.containsKey(it) }
        val pairs = BurstRawRule.pair(frames.map { it.sensorNs }, written)
        var withRaw = 0
        for (k in kept) {
            val ts = pairs[k.frame]?.let { written[it] } ?: continue
            val f = set.files.remove(ts) ?: continue
            try {
                val bytes = f.length()
                val uri = RawSaver.publish(context, f, k.baseName)
                withRaw++
                DiagnosticsLog.info("raw.saved", mapOf("uri" to uri.toString(), "bytes" to bytes, "burstFrame" to k.frame,
                    "line" to SavedPhotoLine.text(PhotoNaming.logName(context, "${k.baseName}.dng"), null,
                        SavedPhotoLine.Part("DNG", null, bytes), RawKind.BAYER, "burst frame ${k.frame + 1} of ${frames.size}")))
            } catch (e: Throwable) {
                f.delete()
                DiagnosticsLog.error("raw.burst_publish_failed", mapOf("code" to "RAW_NOT_SAVED", "frame" to k.frame,
                    "exception" to e.javaClass.simpleName, "message" to e.message, "note" to "the burst photo is saved; only its RAW is missing"))
            }
        }
        val removed = set.files.size
        set.files.values.forEach { it.delete() }; set.files.clear()
        val name = kept.firstOrNull()?.baseName?.let { PhotoNaming.logName(context, it) } ?: "-"
        DiagnosticsLog.info("raw.burst_saved", mapOf("code" to "RAW_BURST", "waitedAll" to waited, "lost" to set.lost.get(),
            "failed" to set.failed.get(), "line" to BurstRawRule.savedLine(name, kept.size, withRaw, kept.size - withRaw, removed)))
        return withRaw
    }

    private fun onRaw(r: ImageReader) {
        val img = r.acquireNextImage() ?: return
        val ts = img.timestamp
        (prevBurstRaw?.takeIf { it.results.containsKey(ts) } ?: burstRaw)?.let { set ->
            if (set.abandoned) { img.close(); return }
            set.images[img.timestamp] = img
            pairBurstRaw(set, img.timestamp)
            return
        }
        pendingRawImage?.close()
        pendingRawImage = img
        maybeSaveRaw()
    }

    /** Saves the RAW once both its image and the capture result of the same exposure are in. */
    private fun maybeSaveRaw() {
        val img = pendingRawImage ?: return
        val res = pendingRawResult ?: return
        val name = pendingRawName ?: PhotoNaming.next(context, ShootMode.SINGLE)
        val caps = _state.value.caps ?: return
        pendingRawImage = null; pendingRawResult = null; pendingRawName = null
        val rawGeo = shotGeo
        val rawFlip = shotFlip
        // Build 13 phone hold: the DNG's orientation tag is the shot's hold, as its JPEG.
        val rawOrient = orientationFor(caps)
        val chars = manager.getCameraCharacteristics(caps.cameraId)
        saver.execute {
            try {
                val uri = RawSaver.save(context, chars, res, img, rawOrient, name, rawGeo?.position, rawFlip)
                // J15: [PHOTO_SAVED] for the DNG (its photo is a separate gallery item with the same name, logged by photo.saved).
                val bytes = runCatching { context.contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } }.getOrNull() ?: -1L
                DiagnosticsLog.info("raw.saved", mapOf("uri" to uri.toString(), "size" to "${img.width}x${img.height}", "bytes" to bytes,
                    "line" to SavedPhotoLine.text(PhotoNaming.logName(context, "$name.dng"), null,
                        SavedPhotoLine.Part("DNG", PixelSize(img.width, img.height), bytes), RawKind.BAYER,
                        if (rawWholeSensorZoomed) "whole sensor, taken in the zoomed photo's capture" else null)))
                _state.update { it.copy(message = str(R.string.raw_saved)) }
            } catch (e: Throwable) {
                fail("RAW_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            } finally {
                img.close()
            }
        }
    }

    private fun closeCamera(reason: String) {
        if (device == null && thread == null) return
        DiagnosticsLog.info("camera.close", mapOf("reason" to reason))
        lastCloseReason = reason
        // A tap focus lock is kept over the pause as a fixed distance (PauseFocusLock.kt); a second close keeps the first.
        if (pauseLockedFocus == null) {
            val ui = _state.value
            pauseLockedFocus = PauseFocusLock.remember(ui.afLocked, afRegion != null, ui.settings.focusMode == FocusMode.MANUAL,
                ui.scopeFocusOn, hwCaps?.manualFocus == true, ui.readout.focusDiopters)
            pauseLockedFocus?.let { DiagnosticsLog.info("focus.pause_lock_kept", mapOf("diopters" to it, "line" to PauseFocusLock.keptLine(it))) }
        }
        pauseLockCheckDue = pauseLockedFocus != null
        // A suggestion chip goes with the camera (E29), logged as excluded.
        mainHandler.post { endSuggestionChip("camera closed") }
        // An interrupted video is stopped and saved, and a Repeat series ends (and still makes its timelapse).
        if (recording) stopVideo(reconfigure = false)
        disarmPreRoll("camera closed", reconfigure = false)
        if (repeatRun != null) stopRepeat(RepeatStop.INTERRUPTED)
        // A Lucky run ends with the frames it has (they are copies, the camera is not needed to combine them).
        if (lucky != null) finishLucky("camera interrupted")
        if (_state.value.scopeFocusOn) stopScopeFocus("camera closed")
        longRun?.let { finishLongStack(it, "camera interrupted", str(R.string.repeat_reason_interrupted)) }
        if (darkCollect != null) { darkCollect = null; releaseCameraSettings(); _state.update { it.copy(capturing = false, progress = null) } }
        // A focus bracket cut short (E14): its photos so far are dropped and the lens override goes (logged).
        focusRun?.let { r ->
            DiagnosticsLog.warn("focus_bracket.interrupted", mapOf("code" to "FOCUS_BRACKET",
                "line" to "focus bracket ${r.id}: interrupted by the camera closing after ${r.photos.size} of ${r.positions.size} photos, none saved [FOCUS_BRACKET]"))
            focusRun = null; focusBracketDiopters = null
            _state.update { it.copy(capturing = false, progress = null) }
        }
        try { session?.close() } catch (_: Exception) {}
        rawReader?.close(); rawReader = null
        pendingRawImage?.close(); pendingRawImage = null; pendingRawResult = null
        burstRaw?.let { abandonBurstRaw(it, "camera closed") }
        fullReader?.close(); fullReader = null; fullInSession = false; rawInSession = false
        try { device?.close() } catch (_: Exception) {}
        jpegReader?.close()
        motion.stop()
        warnings.stop()
        geo.setCameraRunning(false)
        analysisSessions.end()   // an analysis frame still finishing on the old thread stops touching shared state
        analysisReader?.close(); analysisReader = null
        analysisThread?.quitSafely(); analysisThread = null; analysisHandler = null
        prevGrid = null; imageShiftPxPerS = null
        resetDrift()
        previewSurface?.release()
        session = null; device = null; jpegReader = null; previewSurface = null
        lensChange = null
        clearRange("camera closed")   // J17: a clamp or manual hold belongs to this camera
        updateLevel("camera closed")
        thread?.quitSafely(); thread = null; handler = null; executor = null
        // Presses still waiting for the camera are not taken by the next camera session (build 13 press queue).
        pressQueue.clear().takeIf { it > 0 }?.let { n ->
            DiagnosticsLog.warn("shutter.dropped", mapOf("count" to n, "line" to "camera closed: $n waiting press(es) not taken"))
        }
        drainRetryScheduled = false
        _state.update { it.copy(ready = false, countdown = null, capturing = false) }
    }

    // ---- capabilities ----------------------------------------------------------------------------

    /** The back camera ids apps can open. */
    private fun backCameraIds(): List<String> = manager.cameraIdList.filter {
        manager.getCameraCharacteristics(it).get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_BACK
    }

    /** The camera both modes use: the logical multi-camera (the one the Pixel camera app uses); else the first back camera. */
    private fun mainBackId(backIds: List<String>): String = backIds.firstOrNull {
        manager.getCameraCharacteristics(it).get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
            ?.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA) == true
    } ?: backIds.first()

    /** The usual camera's capabilities, or [openId]'s (Macro's own close-focus camera, J16). */
    private fun readCaps(openId: String? = null): CameraCaps {
        val backIds = backCameraIds()
        require(backIds.isNotEmpty()) { "no back camera" }
        val id = openId ?: mainBackId(backIds)
        val c = manager.getCameraCharacteristics(id)
        val capsList = c.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)?.toList() ?: emptyList()
        val manualSensor = capsList.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR)
        val active = c.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE) ?: Rect(0, 0, 4000, 3000)
        val zoomRange = c.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)
        val maxDigital = c.get(CameraCharacteristics.SCALER_AVAILABLE_MAX_DIGITAL_ZOOM) ?: 1f
        val zoomKind = CameraMath.zoomKind(zoomRange?.upper, maxDigital)
        // Scope: the main-lens limit. No scope (E23): the whole ratio range, with lens buttons from the physical lenses.
        val lensInfo = if (zoomKind == ZoomKind.RATIO) lensInfo(c, zoomRange!!.lower, zoomRange.upper) else null
        val zoomMax = when (zoomKind) {
            ZoomKind.RATIO -> lensInfo!!.first
            ZoomKind.CROP -> maxDigital
            ZoomKind.SOFTWARE -> CameraMath.SOFTWARE_ZOOM_MAX
        }
        val minFocus = c.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f
        val iso = c.get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)
        val exp = c.get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)
        val ev = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE)
        val evStep = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP)?.toFloat() ?: 0f
        val map = c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)!!
        val jpegSizes = map.getOutputSizes(ImageFormat.JPEG).toList()
        val previewSizes = map.getOutputSizes(SurfaceTexture::class.java).toList()
        val jpeg = pickFourByThree(jpegSizes, Int.MAX_VALUE)
        val preview = pickFourByThree(previewSizes, 1440 * 1080)
        val analysis = pickFourByThree(map.getOutputSizes(ImageFormat.YUV_420_888).toList(), 1280 * 960)
        val lucky = CameraMath.luckyStreamSize(
            map.getOutputSizes(ImageFormat.YUV_420_888).map {
                CameraMath.StreamSize(it.width, it.height, runCatching { map.getOutputMinFrameDuration(ImageFormat.YUV_420_888, it) }.getOrDefault(0L))
            }, analysis.width to analysis.height)?.let { Size(it.width, it.height) }
        val focalMm = c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.firstOrNull() ?: 0f
        val sensorMm = c.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
        // Without lens data, assume a typical phone main camera (~26 mm equivalent: focal = 0.8 x photo width).
        val focalPx = if (focalMm > 0f && sensorMm != null && sensorMm.width > 0f) focalMm / sensorMm.width * jpeg.width
            else jpeg.width * 0.8f
        // Build 13 Full resolution: the maximum-resolution JPEG (4:3 where offered) and the Full size by the shared rule.
        val maxMap = maxResMap(c, capsList)
        val maxJpeg = maxMap?.getOutputSizes(ImageFormat.JPEG)?.toList()?.takeIf { it.isNotEmpty() }?.let { pickFourByThree(it, Int.MAX_VALUE) }
        val maxActive = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S && maxMap != null)
            c.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE_MAXIMUM_RESOLUTION) else null
        val ultra = maxMap != null
        var full = FullResolutionRule.offered(android.os.Build.VERSION.SDK_INT, ultra, PixelSize(jpeg.width, jpeg.height),
            maxJpeg?.let { PixelSize(it.width, it.height) })?.let { Size(it.width, it.height) }
        val fake = full == null && BuildConfig.DEBUG && LaunchFlags.fakeFullResolution
        if (fake) full = Size(8160, 6120)
        return CameraCaps(
            fullPhoto = full,
            fullFake = fake,
            maxResActiveWidth = maxActive?.width() ?: 0,
            maxResActiveHeight = maxActive?.height() ?: 0,
            fpsRanges = c.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)?.map { it.lower to it.upper } ?: emptyList(),
            analysisSize = analysis,
            focalPx = focalPx,
            raw = capsList.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_RAW) &&
                c.get(CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL) == CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_3 &&
                !map.getOutputSizes(ImageFormat.RAW_SENSOR).isNullOrEmpty(),
            rawSize = map.getOutputSizes(ImageFormat.RAW_SENSOR)?.maxByOrNull { it.width * it.height },
            maxResJpeg = maxJpeg,
            maxResRaw = maxMap?.getOutputSizes(ImageFormat.RAW_SENSOR)?.maxByOrNull { it.width * it.height },
            manualWb = capsList.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_POST_PROCESSING) &&
                c.get(CameraCharacteristics.CONTROL_AWB_AVAILABLE_MODES)?.contains(CameraCharacteristics.CONTROL_AWB_MODE_OFF) == true,
            awbModes = c.get(CameraCharacteristics.CONTROL_AWB_AVAILABLE_MODES)?.toSet() ?: emptySet(),
            cameraId = id,
            // D5 (build 13): upright on this screen = the sensor's orientation less the display's rotation.
            sensorOrientation = PhoneHold.uprightOrientation(c.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90, displayRotationDeg),
            rawSensorOrientation = c.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90,
            activeWidth = active.width(),
            activeHeight = active.height(),
            zoomKind = zoomKind,
            zoomMax = zoomMax,
            manualFocus = manualSensor && minFocus > 0f,
            minFocusDiopters = minFocus,
            manualExposure = manualSensor && iso != null && exp != null,
            isoMin = iso?.lower ?: 100, isoMax = iso?.upper ?: 100,
            exposureMinNs = exp?.lower ?: 1_000_000L,
            // Cap long exposures at 1 s: longer stalls the preview and is not useful handheld on a scope.
            exposureMaxNs = minOf(exp?.upper ?: 100_000_000L, 1_000_000_000L),
            evMin = ev?.lower ?: 0, evMax = ev?.upper ?: 0, evStep = evStep,
            aeLock = c.get(CameraCharacteristics.CONTROL_AE_LOCK_AVAILABLE) == true,
            awbLock = c.get(CameraCharacteristics.CONTROL_AWB_LOCK_AVAILABLE) == true,
            previewSize = preview,
            jpegSize = jpeg,
            zsl = c.availableCaptureRequestKeys.contains(CaptureRequest.CONTROL_ENABLE_ZSL),
            timestampSource = c.get(CameraCharacteristics.SENSOR_INFO_TIMESTAMP_SOURCE),
            luckySize = lucky,
            aeRegions = c.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AE) ?: 0,
            // Below 1× only with an ultra wide button (E23 review): otherwise there is no lens below 1× to reach.
            zoomMin = if (zoomKind == ZoomKind.RATIO && lensInfo?.second?.any { it.kind == LensKind.ULTRA_WIDE } == true) zoomRange!!.lower else 1f,
            zoomMaxAll = if (zoomKind == ZoomKind.RATIO) zoomRange!!.upper else zoomMax,
            lenses = lensInfo?.second ?: emptyList(),
            nrHighQuality = c.get(CameraCharacteristics.NOISE_REDUCTION_AVAILABLE_NOISE_REDUCTION_MODES)
                ?.contains(CameraCharacteristics.NOISE_REDUCTION_MODE_HIGH_QUALITY) == true,
            edgeHighQuality = c.get(CameraCharacteristics.EDGE_AVAILABLE_EDGE_MODES)?.contains(CameraCharacteristics.EDGE_MODE_HIGH_QUALITY) == true,
            aePriorityModes = if (android.os.Build.VERSION.SDK_INT >= SlowShutterRules.PRIORITY_MODE_API)
                c.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_PRIORITY_MODES)?.toList() ?: emptyList() else emptyList(),
            focusCalibration = c.get(CameraCharacteristics.LENS_INFO_FOCUS_DISTANCE_CALIBRATION),
        )
    }

    /**
     * The main-lens limit (Scope) and the No scope lens buttons (LensChoice) of the logical camera, from its physical
     * lenses' focal lengths and its zoom ratio range. A phone that shows apps one lens: the whole range, no buttons
     * (logged: the graceful fallback, design section 6).
     */
    private fun lensInfo(c: CameraCharacteristics, ratioMin: Float, ratioMax: Float): Pair<Float, List<LensButton>> {
        val limit = mainLensLimit(c, ratioMax)
        val eqs = lastLensEqs
        val buttons = if (eqs.size >= 2) LensChoice.buttons(eqs, CameraMath.mainLensIndex(eqs), ratioMin, ratioMax) else emptyList()
        DiagnosticsLog.info("lens.choice", mapOf("ratioRange" to "$ratioMin-$ratioMax", "physicalLenses" to eqs.size,
            "buttons" to buttons.joinToString { "${it.kind.key} ${it.label}" }.ifEmpty { "none (one lens shown to apps: lens buttons hidden)" }))
        return limit to buttons
    }

    /** The physical lenses' 35 mm-equivalent focal lengths found by the last mainLensLimit (empty: one lens). */
    private var lastLensEqs: List<Float> = emptyList()

    /** Zoom limit that keeps the logical camera on its main lens (see CameraMath.mainLensZoomLimit). */
    private fun mainLensLimit(c: CameraCharacteristics, maxZoom: Float): Float {
        lastLensEqs = emptyList()
        val physical = try { c.physicalCameraIds.toList() } catch (_: Exception) { emptyList() }
        if (physical.size < 2) return maxZoom
        val eqs = physical.mapNotNull { pid ->
            runCatching {
                val pc = manager.getCameraCharacteristics(pid)
                val f = pc.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.firstOrNull() ?: return@runCatching null
                val s = pc.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE) ?: return@runCatching null
                CameraMath.equivalentFocal(f, s.width, s.height)
            }.getOrNull()
        }
        val main = CameraMath.mainLensIndex(eqs)
        if (main < 0) return maxZoom
        lastLensEqs = eqs
        val limit = CameraMath.mainLensZoomLimit(eqs[main], eqs.filterIndexed { i, _ -> i != main }, maxZoom)
        DiagnosticsLog.info("camera.lenses", mapOf("equivalentFocalMm" to eqs.joinToString(), "mainIndex" to main, "zoomLimit" to limit))
        return limit
    }

    /** J15: the maximum-resolution stream map, only on a camera declaring ULTRA_HIGH_RESOLUTION_SENSOR (Android 12+). */
    private fun maxResMap(c: CameraCharacteristics, capsList: List<Int>): android.hardware.camera2.params.StreamConfigurationMap? {
        if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.S) return null
        if (!capsList.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_ULTRA_HIGH_RESOLUTION_SENSOR)) return null
        return runCatching { c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP_MAXIMUM_RESOLUTION) }.getOrNull()
    }

    private fun pickFourByThree(sizes: List<Size>, maxPixels: Int): Size {
        val fourThree = sizes.filter { abs(it.width * 3 - it.height * 4) <= it.height / 50 && it.width * it.height <= maxPixels }
        return (fourThree.ifEmpty { sizes.filter { it.width * it.height <= maxPixels }.ifEmpty { sizes } })
            .maxBy { it.width * it.height }
    }

    private fun clampSettings(s: CameraSettings, c: CameraCaps) = s.copy(
        // Scope: 1x up to the main-lens limit; No scope: the logical camera's whole range (E23, ScopeModeRules.zoomBounds).
        zoom = c.bounds(s.cameraMode).clamp(s.zoom),
        focusMode = if (c.manualFocus) s.focusMode else FocusMode.AUTO,
        focusDiopters = s.focusDiopters.coerceIn(0f, maxOf(0f, c.minFocusDiopters)),
        exposureMode = if (c.manualExposure) s.exposureMode else ExposureMode.AUTO,
        evIndex = s.evIndex.coerceIn(c.evMin, c.evMax),
        iso = s.iso.coerceIn(c.isoMin, c.isoMax),
        // Slow shutter J3: photo modes may ask up to 30 s (a Long exposure beyond the camera's longest); Video keeps the
        // camera's own range. The requests never send more than the camera's longest (liveExposure, the still plans).
        exposureNs = s.exposureNs.coerceIn(c.exposureMinNs,
            if (c.manualExposure && s.shootMode != ShootMode.VIDEO) maxOf(c.exposureMaxNs, FullScreenGestureRules.ns(SlowShutterRules.LONGEST_OFFERED))
            else c.exposureMaxNs),
        wbLocked = s.wbLocked && c.awbLock,
        // Without manual white balance a preset the camera has its own mode for stays (WbPreset, J7).
        wbManual = s.wbManual && (c.manualWb || WbPreset.path(s, c.awbModes, false).first == WbPreset.Path.PRESET_MODE),
    )

    /** Choose a white-balance preset (Colour tab "Light" menu, browser remote wbPreset; plan J7). */
    fun setWbPreset(p: WbPreset, source: String) {
        DiagnosticsLog.info("wb.preset_chosen", mapOf("preset" to p.key, "kelvin" to p.kelvin, "source" to source))
        updateSettings { WbPreset.apply(it, p) }
    }

    private fun capsDetails(c: CameraCaps): Map<String, Any?> = mapOf(
        "id" to c.cameraId, "orientation" to c.sensorOrientation, "sensorOrientation" to c.rawSensorOrientation,
        "displayRotation" to displayRotationDeg, "zoomMax" to c.zoomMax,
        "zoomKind" to c.zoomKind.name, "manualFocus" to c.manualFocus, "manualExposure" to c.manualExposure,
        "iso" to "${c.isoMin}-${c.isoMax}", "exposureNs" to "${c.exposureMinNs}-${c.exposureMaxNs}",
        "ev" to "${c.evMin}..${c.evMax} x ${c.evStep}", "aeLock" to c.aeLock, "awbLock" to c.awbLock,
        "zoomRatioRange" to "${c.zoomMin}-${c.zoomMaxAll}", "lenses" to c.lenses.joinToString { it.label },
        "aePriorityModes" to c.aePriorityModes.joinToString().ifEmpty { "none" },
        "isoAutoPath" to SlowShutterRules.autoIsoPath(c.aePriorityModes.toIntArray(), android.os.Build.VERSION.SDK_INT).text,
        "minFocusDiopters" to c.minFocusDiopters, "focusCalibration" to FocusRangeLog.calibrationWord(c.focusCalibration),
    )

    // ---- user actions ----------------------------------------------------------------------------

    fun updateSettings(change: (CameraSettings) -> CameraSettings) {
        val caps = _state.value.caps
        val before = _state.value.settings
        var next = holdManualWhileRecording(before, change(before))
        // Each mode keeps its own camera settings (ScopeModeSettings, operator 2026-12-30: Scope's Action carried into No
        // scope): a switch brings the new mode's own last ones (No scope without any: the Photo default). A configuration
        // being loaded (or the framing that loaded it) has set everything itself and wins.
        val modeSwitch = next.cameraMode != before.cameraMode
        val fromConfiguration = modeSource == "preset" || modeSource == "framing"
        val entrySource = if (!modeSwitch) null
            else if (fromConfiguration) ScopeModeSettings.Source.CONFIGURATION
            else ScopeModeSettings.onEntry(next.cameraMode, next, ScopeModeStore.kept(context, next.cameraMode)).let { (s, src) -> next = s; src }
        if (caps != null) next = clampSettings(next, caps)
        // Macro (J16) is No scope's only: Scope's own settings keep it off (No scope's kept settings keep the person's choice).
        if (next.cameraMode == CameraMode.SCOPE && next.macro) next = next.copy(macro = false)
        // Photos' aspect ratio: Eyepiece square is Scope's only; arriving in No scope (a configuration saved in Scope, a
        // remote) it is used as 1:1, logged.
        val aspectAskedBy = aspectSource ?: if (modeSource == "preset") "configuration" else modeSource ?: if (modeSwitch) "mode switch" else "settings"
        val usableRatio = AspectRatio.usable(next.aspectRatio, next.cameraMode.key)
        if (usableRatio != next.aspectRatio) {
            DiagnosticsLog.info("aspect_ratio.change", mapOf("code" to "ASPECT_RATIO", "asked" to next.aspectRatio.recordName,
                "used" to usableRatio.recordName, "mode" to next.cameraMode.key, "source" to aspectAskedBy,
                "line" to AspectRatioLog.substituted(next.aspectRatio, usableRatio, next.cameraMode.key, aspectAskedBy)))
            next = next.copy(aspectRatio = usableRatio)
        }
        // E23: in No scope the lens (zoom) is locked while a run is going on, so it never jumps lens mid-run. Mounting
        // sets 1x itself after stopping the run.
        if (next.zoom != before.zoom && next.cameraMode == before.cameraMode && !mountingFlag &&
            ScopeModeRules.lensLocked(before.cameraMode, runningForLens())) {
            // At most once every LENS_LOCK_LOG_MS (review 2026-12-29: a pinch asks 30 times a second), with the count.
            val now = SystemClock.elapsedRealtime()
            lensLockRefusals++
            if (now - lensLockLoggedMs >= LENS_LOCK_LOG_MS) {
                lensLockLoggedMs = now
                DiagnosticsLog.warn("scope_mode.lens_lock", mapOf("code" to "SCOPE_MODE_LENS_LOCK", "mode" to before.cameraMode.key,
                    "zoom" to before.zoom, "asked" to next.zoom, "refusedSinceLast" to lensLockRefusals, "line" to ScopeModeLog.lensLock(true, "run",
                        LensChoice.lensAt(before.zoom, caps?.lensButtons(before.cameraMode) ?: emptyList()), before.cameraMode) +
                        String.format(java.util.Locale.US, " asked=%.2f refused (%d since the last line)", next.zoom, lensLockRefusals)))
                lensLockRefusals = 0
                _state.update { it.copy(message = str(R.string.lens_locked)) }
            }
            next = next.copy(zoom = before.zoom)
        }
        // Macro holds its lens (J16): a zoom that would change lens is refused (a crop on Macro's own camera is fine).
        val mr = macroRun
        if (mr != null && next.zoom != before.zoom && next.cameraMode == before.cameraMode && !mountingFlag &&
            !MacroRules.zoomAllowed(mr.plan, LensChoice.lensAt(next.zoom, caps?.lensButtons(next.cameraMode) ?: emptyList()))) {
            val now = SystemClock.elapsedRealtime()
            if (now - macroZoomLoggedMs >= LENS_LOCK_LOG_MS) {
                macroZoomLoggedMs = now
                DiagnosticsLog.warn("macro.zoom_refused", mapOf("code" to "MACRO", "plan" to mr.plan.plan.raw, "zoom" to before.zoom,
                    "asked" to next.zoom, "line" to String.format(java.util.Locale.US,
                        "[MACRO] zoom %.2f -> %.2f refused: Macro holds the lens (%s, %s)", before.zoom, next.zoom, mr.plan.plan.raw, mr.plan.access.word)))
                _state.update { it.copy(message = str(R.string.macro_zoom_locked)) }
            }
            next = next.copy(zoom = before.zoom)
        }
        if (next == before) return
        // Choosing manual focus or exposure replaces a tap lock of that kind.
        val dropAf = next.focusMode == FocusMode.MANUAL && before.focusMode != FocusMode.MANUAL
        val dropAe = next.exposureMode == ExposureMode.MANUAL && before.exposureMode != ExposureMode.MANUAL
        if (dropAe && next.aeLocked) next = next.copy(aeLocked = false)
        if (dropAf) forgetPauseLock("manual focus")
        _state.update {
            it.copy(settings = next,
                afLocked = if (dropAf) false else it.afLocked,
                // A switch brings the new mode's own exposure lock (the Photo default: not locked).
                aeLocked = if (dropAe) false else if (modeSwitch) next.aeLocked else it.aeLocked)
        }
        // While mounting, the person's zoom, focus and exposure are what is saved, never the mounted ones, so they come
        // back even if the app is closed while mounting (as the iPhone).
        SettingsStore.save(context, mounting.saved?.takeIf { mounting.isOn }?.applyTo(next) ?: next)
        // Repeat and the motion trigger exclude each other: arming ends a running series.
        if (next.armed && !before.armed && repeatRun != null) {
            handler?.post {
                stopRepeat(RepeatStop.USER)
                _state.update { it.copy(message = str(R.string.repeat_stopped_trigger)) }
            }
        }
        val changed = next.toMap().filter { (k, v) -> before.toMap()[k] != v }
        DiagnosticsLog.info("settings.change", changed)
        // ISO Auto (J14): switched or its ceiling changed: a new start (the priority mode gets another chance); off
        // forgets its choice. Logged with the path the camera offers.
        if (next.isoAuto != before.isoAuto || next.isoCeiling != before.isoCeiling ||
            (next.exposureMode != before.exposureMode && next.isoAuto)) {
            autoIsoFallback = false
            if (!next.isoAuto || next.exposureMode != ExposureMode.MANUAL) {
                autoIsoPhoto = null
                _state.update { it.copy(isoAuto = null) }
            }
            val c = hwCaps ?: caps
            DiagnosticsLog.info("auto_iso.settings", mapOf("code" to "AUTO_ISO", "line" to String.format(java.util.Locale.US,
                "[AUTO_ISO] ISO Auto %s, ceiling %s, exposure %s; path %s (priority modes offered: %s, Android API %d)",
                if (next.isoAuto) "on" else "off", SlowShutterRules.ceilingText(SlowShutterRules.ceilingOf(next.isoCeiling)),
                next.exposureMode.name.lowercase(java.util.Locale.US),
                c?.let { isoAutoPath(next, it)?.text } ?: "none (not in use)",
                c?.aePriorityModes?.joinToString()?.ifEmpty { "none" } ?: "unknown", android.os.Build.VERSION.SDK_INT)))
        }
        if (next.aspectRatio != before.aspectRatio) {
            DiagnosticsLog.info("aspect_ratio.change", mapOf("code" to "ASPECT_RATIO", "from" to before.aspectRatio.recordName,
                "to" to next.aspectRatio.recordName, "mode" to next.cameraMode.key, "source" to aspectAskedBy,
                "line" to AspectRatioLog.changed(before.aspectRatio, next.aspectRatio, aspectAskedBy,
                    if (next.shootMode == ShootMode.VIDEO) "Video mode: applies to photos only" else "")))
        }
        // Metering choice and bracketing (build 13): one always-on line each when they change, with what applies.
        if (next.metering != before.metering) {
            val c = caps
            val note = when {
                next.exposureMode == ExposureMode.MANUAL -> "manual exposure: applies when exposure is auto"
                next.metering == MeteringMode.SPOT && c != null && c.aeRegions < 1 -> "no AE region on this camera: the app meters the spot"
                next.metering == MeteringMode.SPOT -> "camera meters the tap point (AE region, weight 1000)"
                else -> ""
            }
            DiagnosticsLog.info("metering.change", mapOf("code" to "METERING", "from" to before.metering.raw, "to" to next.metering.raw,
                "line" to MeteringLog.changed(before.metering, next.metering, next.cameraMode.key, aspectAskedBy, note)))
        }
        if (next.bracket != before.bracket) {
            DiagnosticsLog.info("bracket.change", mapOf("code" to "BRACKET", "line" to
                "bracket: ${before.bracket.summary} → ${next.bracket.summary} (asked by $aspectAskedBy)" +
                    (if ((next.bracket.isOn || next.bracket.isFocusOn) && next.shootMode != ShootMode.SINGLE) "; applies in Single" else "") + " [BRACKET]"))
        }
        // The live mask follows the ratio, the mode (Video hides it) and the zoom (Eyepiece square's circle).
        if (next.aspectRatio != before.aspectRatio || next.shootMode != before.shootMode || next.zoom != before.zoom ||
            next.cameraMode != before.cameraMode) refreshAspectMask()
        // The video stabilisation's default follows the Scope mode (Off in Scope, Standard in No scope).
        if (next.cameraMode != before.cameraMode || next.shootMode != before.shootMode) videoControls.refreshOffered(next.cameraMode.key)
        // Full resolution (build 13): each Scope mode keeps its own choice; the session carries the maximum-resolution
        // stream only in Single with Full chosen.
        if (next.cameraMode != before.cameraMode) {
            _photoResolution.value = loadPhotoResolution(next.cameraMode)
            logPhotoResolution("after a mode change")
        }
        if (next.cameraMode != before.cameraMode || next.shootMode != before.shootMode) refreshFullStream("shooting or Scope mode")
        // Scope focus moved off infinity (slider, −/+, Auto, a remote): one line, by the user or by the rule's profile.
        if (next.cameraMode == CameraMode.SCOPE && before.cameraMode == CameraMode.SCOPE && !mountingFlag &&
            scopeAtInfinity(before) && !scopeAtInfinity(next)) {
            val line = if (next.focusMode == FocusMode.MANUAL) ScopeFocusRule.manualLine(nowLens(next), scopeFocusProfile)
                else ScopeFocusRule.autoLine(scopeFocusProfile)
            DiagnosticsLog.info("scope_focus.manual", mapOf("code" to "SCOPE_FOCUS_MANUAL", "by" to (if (scopeFocusProfile == null) "user" else "profile"),
                "line" to line))
        }
        if (entrySource != null) modeSettingsSwitched(before, next, entrySource, fromConfiguration)
        if (next.cameraMode != before.cameraMode) modeChanged(before, next, modeSource ?: "settings")
        // The level's sensor runs only while its line can be seen (the loupe covers it; Screen off darkens it).
        else if (next.loupe != before.loupe || next.screenOff != before.screenOff) mainHandler.post { updateLevel("loupe or screen") }
        if (caps != null) lensChangeStarted(before, next, caps)
        // Macro and the autofocus range (J16/J17): Macro follows the setting, the mode and mounting; a range clamp or
        // manual hold ends with any change of range, Macro, focus mode or mode.
        if (next.macro != before.macro || next.cameraMode != before.cameraMode) syncMacro("settings")
        if (next.focusRange != before.focusRange || next.macro != before.macro || next.focusMode != before.focusMode ||
            next.cameraMode != before.cameraMode) {
            clearRange("settings changed")
            if (next.cameraMode == CameraMode.NO_SCOPE && (next.focusRange != before.focusRange || next.macro != before.macro ||
                    next.cameraMode != before.cameraMode)) logRangeApplied(next, if (next.cameraMode != before.cameraMode) "mode switch" else "changed")
        }
        // Battery package: a change of settings counts as activity, so the camera leaves the still-picture 10 fps at once.
        stillResetAsked = true; pictureStill = false
        handler?.post { updateRepeating() }
        if (next.shootMode != before.shootMode || next.preRollS != before.preRollS) {
            if (next.preRollS != before.preRollS) preRollDisarmed = null
            handler?.post { updatePreRoll("settings") }
        }
    }

    /**
     * Tap at (nx, ny) on the camera's picture (upright, 0..1; the screen has already undone in-app zoom and the
     * loupe): focus and/or meter there as the Tap setting says, then lock. Focus set by hand is never moved.
     */
    fun tapToFocus(nx: Float, ny: Float, forceMode: TapMode? = null, fromHold: Boolean = false, source: String = "screen") {
        if (!fromHold && forceMode == null && refusedWhileRecording("focusAt", source)) return
        val caps = _state.value.caps ?: return
        val s = session ?: return
        val st0 = _state.value.settings
        // Scope at infinity: a tap sets exposure only, never refocuses (ScopeFocusRule.tapSetsFocus); a hold keeps its own rule.
        val scopeTap = forceMode == null && !fromHold && !ScopeFocusRule.tapSetsFocus(st0.cameraMode, scopeAtInfinity(st0))
        if (scopeTap) {
            DiagnosticsLog.info("scope_focus.tap", mapOf("code" to "SCOPE_FOCUS_TAP", "line" to ScopeFocusRule.TAP_LINE))
            // Said on screen, as the iPhone does (build 13 regression: a tap in Scope at infinity showed nothing).
            val text = str(if (st0.exposureMode == ExposureMode.AUTO) R.string.scope_tap_exposure else R.string.scope_tap_manual_exposure)
            _state.update { it.copy(message = text) }
        }
        val mode = if (scopeTap) TapMode.EXPOSURE else forceMode ?: st0.tapMode
        val wantsFocus = mode != TapMode.EXPOSURE && st0.focusMode == FocusMode.AUTO
        val wantsExposure = mode != TapMode.FOCUS && st0.exposureMode == ExposureMode.AUTO
        if (mode != TapMode.EXPOSURE && st0.focusMode == FocusMode.MANUAL) {
            _state.update { it.copy(message = str(R.string.manual_focus_kept)) }
        }
        if (!wantsFocus && !wantsExposure) return
        val (sx, sy) = CameraMath.viewToSensor(nx, ny, caps.sensorOrientation)
        val r = sensorRect(sx, sy, caps)
        val region = arrayOf(MeteringRectangle(r, MeteringRectangle.METERING_WEIGHT_MAX - 1))
        if (wantsFocus) { afRegion = region; forgetPauseLock("tap") }
        if (wantsExposure) aeRegion = region
        // A plain tap after a hold re-focuses as today's tap does, and the hold's "AE/AF LOCK" label goes.
        _state.update { it.copy(tapPoint = nx to ny, holdLock = fromHold,
            afLocked = if (wantsFocus) false else it.afLocked, aeLocked = if (wantsExposure) false else it.aeLocked) }
        DiagnosticsLog.info("tap.focus", mapOf("x" to nx, "y" to ny, "mode" to mode.name, "focus" to wantsFocus,
            "exposure" to wantsExposure, "sensorRect" to r.flattenToString()))
        val h = handler ?: return
        h.post {
            try {
                updateRepeating()
                val b = baseRequest(CameraDevice.TEMPLATE_PREVIEW) ?: return@post
                b.addTarget(previewSurface!!)
                if (wantsFocus) b.set(CaptureRequest.CONTROL_AF_TRIGGER, CaptureRequest.CONTROL_AF_TRIGGER_START)
                if (wantsExposure) b.set(CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER, CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER_START)
                s.capture(b.build(), null, h)
            } catch (e: Exception) {
                fail("TAP_FOCUS_FAILED", str(R.string.err_focus), e, fatal = false)
                return@post
            }
            // Give focus and exposure time to settle on the spot, then lock them (as on the iPhone).
            h.postDelayed({
                _state.update {
                    it.copy(afLocked = it.afLocked || wantsFocus,
                        aeLocked = it.aeLocked || (wantsExposure && caps.aeLock))
                }
                DiagnosticsLog.info("tap.locked", mapOf("af" to _state.value.afLocked, "ae" to _state.value.aeLocked,
                    "afState" to _state.value.readout.afState))
                updateRepeating()
            }, 1000)
        }
    }

    /** Focus once on the centre, then lock (the Focus tab's "AF centre"). Switches manual focus back to auto. */
    fun afCentre() {
        if (refusedWhileRecording("focusAndLockCentre", "screen")) return
        if (_state.value.settings.focusMode == FocusMode.MANUAL) updateSettings { it.copy(focusMode = FocusMode.AUTO) }
        handler?.post { tapToFocus(0.5f, 0.5f, TapMode.FOCUS) }
    }

    /** Fine focus step (−/+) or the far end (∞); switches to manual focus starting from where focus is now. */
    fun nudgeFocus(stepDiopters: Float?, infinity: Boolean = false) {
        val caps = _state.value.caps ?: return
        if (!caps.manualFocus) return
        val current = if (_state.value.settings.focusMode == FocusMode.MANUAL) _state.value.settings.focusDiopters
            else (_state.value.readout.focusDiopters ?: 0f)
        val next = if (infinity) 0f else (current + (stepDiopters ?: 0f)).coerceIn(0f, caps.minFocusDiopters)
        DiagnosticsLog.info("focus.nudge", mapOf("from" to current, "to" to next, "infinity" to infinity))
        _state.update { it.copy(afLocked = false) }
        afRegion = null; forgetPauseLock("manual focus")
        updateSettings { it.copy(focusMode = FocusMode.MANUAL, focusDiopters = next) }
    }

    /** Lock or unlock the current auto exposure (the Exposure tab's Lock AE). */
    fun setAeLock(locked: Boolean, source: String = "screen") {
        if (_state.value.caps?.aeLock != true) return
        if (!locked && refusedWhileRecording("toggleExposureLock", source)) return
        _state.update { it.copy(aeLocked = locked) }
        if (!locked) aeRegion = null
        updateSettings { it.copy(aeLocked = locked) }   // kept between launches
        DiagnosticsLog.info("exposure.lock", mapOf("locked" to locked))
        handler?.post { updateRepeating() }
    }

    /** The Focus tab's "Auto": continuous auto focus and auto exposure, every lock cleared. */
    fun allAuto(source: String = "screen") {
        if (refusedWhileRecording("unlock", source)) return
        updateSettings { it.copy(focusMode = FocusMode.AUTO, exposureMode = ExposureMode.AUTO) }
        unlockTap()
    }

    /** The person's switch of exposure / white balance / focus to automatic while recording, refused (updateSettings). */
    private fun holdManualWhileRecording(before: CameraSettings, next: CameraSettings): CameraSettings {
        if (!recording) return next
        var out = next
        if (before.exposureMode == ExposureMode.MANUAL && next.exposureMode == ExposureMode.AUTO &&
            refusedWhileRecording("autoExposure", "settings")) out = out.copy(exposureMode = ExposureMode.MANUAL)
        if ((before.wbManual && !next.wbManual || before.wbLocked && !next.wbLocked && !next.wbManual) &&
            refusedWhileRecording("autoWhiteBalance", "settings")) out = out.copy(wbManual = before.wbManual, wbLocked = before.wbLocked)
        if (before.focusMode == FocusMode.MANUAL && next.focusMode == FocusMode.AUTO &&
            refusedWhileRecording("autoFocusOnly", "settings")) out = out.copy(focusMode = FocusMode.MANUAL)
        return out
    }

    /** Back to continuous auto focus and auto exposure (clears a tap lock). */
    fun unlockTap(source: String? = null) {
        // The person's own unlock (screen, remote) is refused while recording with locks held; the app's own is not.
        if (source != null && refusedWhileRecording("unlock", source)) return
        afRegion = null; aeRegion = null; forgetPauseLock("unlock")
        _state.update { it.copy(tapPoint = null, afLocked = false, aeLocked = false, holdLock = false) }
        if (_state.value.settings.aeLocked) updateSettings { it.copy(aeLocked = false) }
        DiagnosticsLog.info("tap.unlock")
        val h = handler ?: return
        h.post {
            try {
                val b = baseRequest(CameraDevice.TEMPLATE_PREVIEW) ?: return@post
                b.addTarget(previewSurface!!)
                b.set(CaptureRequest.CONTROL_AF_TRIGGER, CaptureRequest.CONTROL_AF_TRIGGER_CANCEL)
                session?.capture(b.build(), null, h)
            } catch (e: Exception) {
                DiagnosticsLog.warn("tap.unlock.cancel_failed", mapOf("message" to e.message))
            }
            updateRepeating()
        }
    }

    // ---- press and hold (Design/Press-And-Hold.md, PressHold.kt) -------------------------------------------------
    // Each hold does what a button already does, says so in a message and logs hold.<name> with its source
    // ("screen" or "remote: …"); counts and values only.

    /**
     * Hold on the live picture: focus and meter at (nx, ny) and lock both (whatever the Tap setting says), with the
     * yellow "AE/AF LOCK" label. Manual focus or exposure is kept, and the message says which one stays manual.
     */
    fun holdLockAt(nx: Float, ny: Float, source: String) {
        if (refusedWhileRecording("lockAEAFAt", source)) return
        val st = _state.value
        val caps = st.caps ?: return
        val plan = HoldLock.plan(st.settings.focusMode == FocusMode.MANUAL, st.settings.exposureMode == ExposureMode.MANUAL, caps.aeLock)
        DiagnosticsLog.info(PressHold.PICTURE.event, mapOf("x" to nx, "y" to ny, "focus" to plan.focus, "exposure" to plan.exposure,
            "kept" to plan.kept.name.lowercase(), "source" to source))
        plan.tapMode?.let { tapToFocus(nx, ny, forceMode = it, fromHold = true) }
        _state.update { it.copy(message = str(when (plan.kept) {
            HoldLock.Kept.NONE -> R.string.hold_locked_both
            HoldLock.Kept.MANUAL_FOCUS -> R.string.hold_locked_ae_only
            HoldLock.Kept.MANUAL_EXPOSURE -> R.string.hold_locked_af_only
            HoldLock.Kept.NO_AE_LOCK -> R.string.hold_locked_af_no_ae
            HoldLock.Kept.NOTHING_TO_LOCK -> R.string.hold_lock_nothing
        })) }
    }

    /** The values the Colour tab and the adjustment sliders go back to: the configuration in use, else the defaults. */
    private fun resetBase(s: CameraSettings): CameraSettings {
        val m = _setups.value
        val config = m.configInUse?.let { m.configs[it] } ?: return CameraSettings()
        return SetupsModel.apply(config, s)
    }

    /** Hold on a tab (Focus, Exposure, Colour): that tab back to automatic, with a message. */
    fun resetTab(tab: ResetTab, source: String) {
        val before = _state.value.settings
        if (tab == ResetTab.FOCUS && _state.value.scopeFocusOn) stopScopeFocus("hold on Focus tab")
        updateSettings { HoldResets.tab(tab, it, resetBase(it)) }
        when (tab) {
            ResetTab.FOCUS -> clearAfLock()
            ResetTab.EXPOSURE -> { aeRegion = null; _state.update { it.copy(aeLocked = false) }; handler?.post { updateRepeating() } }
            ResetTab.COLOUR -> {}
        }
        DiagnosticsLog.info(PressHold.TAB.event, mapOf("tab" to tab.name.lowercase(), "source" to source,
            "changed" to HoldResets.changedKeys(before, _state.value.settings).joinToString(",")))
        _state.update { it.copy(message = str(when (tab) {
            ResetTab.FOCUS -> R.string.hold_reset_focus
            ResetTab.EXPOSURE -> R.string.hold_reset_exposure
            ResetTab.COLOUR -> R.string.hold_reset_colour
        })) }
    }

    /** Hold on a slider's name or knob (or EV): that one back to its default, with a message. */
    fun resetControl(control: ResetControl, source: String) {
        val before = _state.value.settings
        val base = resetBase(before)
        updateSettings { HoldResets.control(control, it, base) }
        if (control == ResetControl.FOCUS) clearAfLock()
        DiagnosticsLog.info(PressHold.SLIDER.event, mapOf("slider" to control.tag, "source" to source,
            "changed" to HoldResets.changedKeys(before, _state.value.settings).joinToString(","),
            "evIndex" to _state.value.settings.evIndex))
        val adjust = HoldResets.adjustmentDefault(control, base)
        _state.update { it.copy(message = when (control) {
            ResetControl.EV -> str(R.string.hold_ev_zero)
            ResetControl.ISO, ResetControl.SHUTTER -> str(R.string.hold_exposure_auto)
            ResetControl.FOCUS -> str(R.string.hold_focus_auto)
            ResetControl.TEMP, ResetControl.TINT -> str(R.string.hold_wb_auto)
            else -> str(R.string.hold_adjust_back, str(when (control) {
                ResetControl.DETAIL -> R.string.detail
                ResetControl.EDGE -> R.string.edge_protection
                ResetControl.CONTRAST -> R.string.contrast
                ResetControl.SHADOWS -> R.string.shadows
                else -> R.string.highlights
            }), if (adjust == 0 && control == ResetControl.EDGE) str(R.string.off) else "$adjust")
        }) }
    }

    /** Auto focus without a tap lock (as the Unlock button, for focus only). */
    private fun clearAfLock() {
        afRegion = null; forgetPauseLock("focus back to automatic")
        _state.update { it.copy(afLocked = false, holdLock = it.holdLock && it.aeLocked) }
        val h = handler ?: return
        h.post {
            try {
                val b = baseRequest(CameraDevice.TEMPLATE_PREVIEW) ?: return@post
                b.addTarget(previewSurface!!)
                b.set(CaptureRequest.CONTROL_AF_TRIGGER, CaptureRequest.CONTROL_AF_TRIGGER_CANCEL)
                session?.capture(b.build(), null, h)
            } catch (e: Exception) {
                DiagnosticsLog.warn("hold.af_cancel_failed", mapOf("code" to "HOLD_AF_CANCEL_FAILED", "message" to e.message))
            }
            updateRepeating()
        }
    }

    /** Hold on ⋯ (and ⋯ → Night): Night ↔ the last non-Night theme, with a message naming the new state. */
    fun toggleNightMode(source: String) {
        val on = ThemeNight.toggled(_state.value.settings.nightMode)
        updateSettings { it.copy(nightMode = on) }
        DiagnosticsLog.info(PressHold.MORE.event, mapOf("nightMode" to on, "source" to source))
        val now = themeInUse()
        DiagnosticsLog.info("theme.chosen", mapOf("theme" to _themes.value.logName(now), "source" to "$source (night toggle)"))
        _state.update { it.copy(message = if (on) str(R.string.hold_night_on) else str(R.string.hold_night_off_theme, themeName(now))) }
    }

    // ---- themes (Design/Themes.md, Themes.kt) ------------------------------------------------------

    private val _themes = MutableStateFlow(ThemeStore.load(context))
    /** The user's own themes (the ready-made ones are ThemeCatalog's). */
    val themes: StateFlow<ThemeLibrary> = _themes

    /** The theme in use: Night when night mode is on, otherwise the chosen one. */
    fun themeInUse(): ThemeDefinition = _themes.value.inUse(_state.value.settings.nightMode, _state.value.settings.themeId)

    /** A ready-made theme's name in the app's language; the user's own as they named it. */
    fun themeName(t: ThemeDefinition): String = when (t.id) {
        ThemeCatalog.STANDARD -> str(R.string.theme_standard)
        ThemeCatalog.HIGH_CONTRAST -> str(R.string.theme_high_contrast)
        ThemeCatalog.DAYLIGHT -> str(R.string.theme_daylight)
        ThemeCatalog.NIGHT -> str(R.string.theme_night)
        else -> t.name
    }

    /** Appearance → a theme (or the browser remote's choice): immediate; Night is night mode on. */
    fun chooseTheme(id: String, source: String): Boolean {
        val lib = _themes.value
        val t = lib.theme(id)
        if (t == null) {
            DiagnosticsLog.warn("theme.choose_failed", mapOf("code" to "THEME_NOT_FOUND", "source" to source))
            return false
        }
        val (night, themeId) = ThemeNight.choose(id, lib, _state.value.settings.themeId)
        updateSettings { it.copy(nightMode = night, themeId = themeId) }
        DiagnosticsLog.info("theme.chosen", mapOf("theme" to lib.logName(t), "source" to source, "nightMode" to night))
        return true
    }

    /** Saves a new or changed theme of the user's own; the problem (unreadable pair, sixth theme, …) when refused. */
    fun saveTheme(t: ThemeDefinition, source: String): ThemeLibrary.Problem? {
        val (next, problem) = _themes.value.save(t)
        if (problem != null) {
            val details = mutableMapOf<String, Any?>("code" to "THEME_REFUSED", "source" to source,
                "why" to problem::class.simpleName)
            if (problem is ThemeLibrary.Problem.Unreadable) {
                details["pairs"] = problem.failures.joinToString("; ") { ThemeGuard.englishRefusal(it) }
            }
            DiagnosticsLog.warn("theme.refused", details)
            return problem
        }
        _themes.value = next
        ThemeStore.save(context, next)
        DiagnosticsLog.info("theme.saved", mapOf("theme" to next.logName(t), "textSize" to t.textSize,
            "roles" to ThemeRole.entries.joinToString(" ") { "${it.key}=${t.roles[it].hex}" }, "count" to next.custom.size))
        return null
    }

    /** Deletes one of the user's own (never a ready-made one or the one in use). */
    fun deleteTheme(id: String, source: String): ThemeLibrary.Problem? {
        val before = _themes.value
        val (next, problem) = before.delete(id, _state.value.settings.nightMode, _state.value.settings.themeId)
        if (problem != null) {
            DiagnosticsLog.warn("theme.delete_refused", mapOf("code" to "THEME_DELETE_REFUSED", "why" to problem::class.simpleName, "source" to source))
            return problem
        }
        _themes.value = next
        ThemeStore.save(context, next)
        DiagnosticsLog.info("theme.deleted", mapOf("theme" to "custom ${(before.customIndex(id) ?: 0) + 1}", "count" to next.custom.size, "source" to source))
        return null
    }

    /** Hold on 1×: Fit to eyepiece (its own message when no ring is seen). */
    fun holdFitToEyepiece(source: String) {
        // No scope (E23): holding 1× just returns to 1×.
        if (!ScopeModeRules.showsFitToEyepiece(cameraMode)) {
            DiagnosticsLog.info(PressHold.ZOOM_1X.event, mapOf("mode" to cameraMode.logName, "source" to source, "action" to "back to 1x"))
            updateSettings { it.copy(zoom = 1f) }
            return
        }
        DiagnosticsLog.info(PressHold.ZOOM_1X.event, mapOf("ring" to (_state.value.eyepieceRing != null), "source" to source))
        fitToEyepiece("hold ($source)")
    }

    /** Hold on a quick-choice item: pin or unpin it (five at most; pinConfig says when five are pinned already). */
    fun togglePin(name: String, source: String) {
        val m = _setups.value
        val pin = name !in m.pinned
        DiagnosticsLog.info(PressHold.QUICK_ITEM.event, mapOf("index" to m.configs.keys.indexOf(name), "pin" to pin,
            "pinned" to m.pinned.size, "source" to source))
        pinConfig(name, pin)
        if ((name in _setups.value.pinned) == pin) _state.update { it.copy(message = str(if (pin) R.string.hold_pinned else R.string.hold_unpinned)) }
    }

    /**
     * The shutter's hold (Design/Press-And-Hold.md): the preset list was [result] "shown", "chosen" (row [row], then
     * loaded by loadConfig) or "closed" without a choice, on the phone's screen or the browser remote ([source]).
     * Each row as its library index and why it is offered (user-typed names are never logged; ready-made ones by id).
     */
    fun logPresets(result: String, row: Int?, source: String) {
        val m = _setups.value
        // The current mode's presets only (E23).
        val list = m.presetList(cameraMode)
        val rows = list.joinToString(",") { p -> m.readyMade[p.name]?.let { "${p.source.logName}($it)" }
            ?: "${m.configs.keys.indexOf(p.name)}:${p.source.logName}" }
        // J4: the current mount, whose presets come first.
        val mount = m.currentMount(cameraMode)
        DiagnosticsLog.info(PressHold.PRESETS.event, mapOf("result" to result, "row" to row, "count" to list.size,
            "list" to rows, "source" to source, "mode" to cameraMode.logName, "mount" to mount.key,
            "mounts" to list.joinToString(",") { m.mountOf(it.name).key },
            "line" to MountLog.list(mount, list.count { m.mountOf(it.name) == mount }, list.size)))
    }

    /** The last-photo hold menu's actions (LastPhotoActions.kt), shared by the thumbnail and the browser remote. */
    val lastPhotoActions by lazy { LastPhotoActions(context) }

    /** The last photo was deleted (from the thumbnail's hold menu): the thumbnail goes. */
    fun forgetLastPhoto(uri: android.net.Uri) {
        // Its quick preview goes with it (QuickPreview.kt), unless a newer photo's preview is already showing.
        _state.update { if (it.lastPhoto == uri) it.copy(lastPhoto = null,
            quickPreview = if (it.quickPreviewSeq <= it.lastPhotoSeq) null else it.quickPreview) else it }
    }

    /** A message from the hold menus (Flagged, Deleted, …). */
    fun say(message: String) = _state.update { it.copy(message = message) }
    fun sayRes(id: Int) = say(str(id))

    /** Shutter: starts the timer, or takes the photo at once when the timer is off. Ignored while busy. */
    fun shutter(source: String, confirmed: Boolean = false) {
        val pressNs = SystemClock.elapsedRealtimeNanos()   // shutter delay is measured from here (shot.timing)
        val st = _state.value
        // Mounting mode: every press is blocked and logged with where it came from (a clamp on the volume keys too).
        if (mountingBlocks(MountingPath.ofShutterSource(source), CaptureSource.of(source))) return
        // Smart suggestions (E29): a press from a remote, a clicker or the motion trigger means the phone is not held.
        if (CaptureSource.of(source) in setOf(CaptureSource.REMOTE, CaptureSource.CLICKER, CaptureSource.MOTION_TRIGGER)) {
            lastNotHeldPressMs = SystemClock.elapsedRealtime()
        }
        // In Video mode a press while recording stops and saves at once (no timer).
        if (recording) {
            DiagnosticsLog.info("shutter", mapOf("source" to source, "action" to "stop video"))
            handler?.post { stopVideo() }
            return
        }
        // A press while a Repeat series runs stops it (the shutter shows a Stop square).
        if (repeatRun != null) {
            DiagnosticsLog.info("shutter", mapOf("source" to source, "action" to "stop repeat"))
            handler?.post { stopRepeat(RepeatStop.USER) }
            return
        }
        // The scope focus helper holds the lens for the scope's knob: finish it first (as the iPhone).
        if (st.scopeFocusOn) {
            DiagnosticsLog.info("shutter.refused", mapOf("source" to source, "why" to "scope focus running"))
            _state.update { it.copy(message = str(R.string.finish_scope_focus)) }
            return
        }
        // A press during a Lucky run ends it early; the frames so far are combined.
        if (lucky != null) {
            DiagnosticsLog.info("shutter", mapOf("source" to source, "action" to "stop lucky"))
            handler?.post { finishLucky("stopped") }
            return
        }
        // A press during a long stack stops it (no question first), keeping what was combined.
        longRun?.let {
            DiagnosticsLog.info("shutter", mapOf("source" to source, "action" to "stop long stack"))
            it.stopAsked = true
            return
        }
        // A plain Single press (timer off, no Repeat, no bracket) while the previous Single is still being taken waits in the
        // press queue with its own picture adjustments (PressQueue.kt, the iPhone takes such a press too); Burst, Stack,
        // runs, a counting timer or a Steady wait still refuse it.
        val plainSingle = st.settings.shootMode == ShootMode.SINGLE && st.settings.timerSeconds == 0 &&
            !st.settings.repeatOn && !st.settings.bracket.isOn && !st.settings.bracket.isFocusOn
        val queueBehind = plainSingle && st.capturing && st.countdown == null && !st.waitingSteady &&
            st.progress == null && st.exposing == null
        if (!st.ready || ((st.capturing || st.countdown != null || st.waitingSteady || st.progress != null) && !queueBehind)) {
            DiagnosticsLog.info("shutter.ignored", mapOf("source" to source, "ready" to st.ready,
                "busy" to (st.capturing || st.countdown != null || st.waitingSteady)))
            return
        }
        // A video, a stack, a Lucky run or a Repeat series while a red heat, battery or storage warning is up asks
        // first (iPhone DeviceWarnings.preflightQuestion): the phone may stop recording or fail to save.
        if (!confirmed) {
            val blocking = preflightWarning(st.settings)
            if (blocking != null) {
                DiagnosticsLog.info("preflight.asked", mapOf("source" to source, "warning" to blocking.name,
                    "question" to Preflight.english(blocking)))
                _state.update { it.copy(preflight = Preflight(blocking, source)) }
                return
            }
        } else {
            DiagnosticsLog.info("preflight.start_anyway", mapOf("source" to source))
        }
        DiagnosticsLog.info("shutter", mapOf("source" to source, "timer" to st.settings.timerSeconds,
            "repeat" to (st.settings.repeatOn && st.settings.shootMode != ShootMode.VIDEO)))
        // Battery package ("When I move" location): the fresh-fix request is made where the position is snapshotted
        // (takePhoto and the other capture paths, GeoSource.snapshotForShot), so Repeat and the motion trigger get it too.
        val h = handler ?: return
        var secs = st.settings.timerSeconds
        // Battery package: a warm phone rests before the next Lucky or long-stack run (CoolDown, 30 s after the last
        // run ended); the wait shows as the shutter countdown.
        val runMode = st.settings.shootMode == ShootMode.LUCKY ||
            (st.settings.shootMode == ShootMode.STACK && st.settings.stackFrames > Stacker.FRAMES)
        if (runMode) {
            val waitMs = CoolDown.waitMs(phoneWarm, lastRunEndMs, SystemClock.elapsedRealtime())
            // The Steady timer (negative) waits for stillness itself and is left alone.
            if (waitMs > 0 && secs >= 0) {
                val coolS = ((waitMs + 999) / 1000).toInt()
                DiagnosticsLog.info("battery.cool_down", mapOf("source" to source, "waitS" to coolS, "timerS" to secs,
                    "line" to "phone warm: waiting $coolS s before the run (last run ended ${(SystemClock.elapsedRealtime() - (lastRunEndMs ?: 0L)) / 1000} s ago)"))
                _state.update { it.copy(message = str(R.string.cool_down_wait, coolS)) }
                secs = maxOf(secs, coolS)
            }
        }
        val immediate = secs == 0 && !(st.settings.repeatOn && st.settings.shootMode != ShootMode.VIDEO)
        // Timer off (photo modes): the press joins the queue with the picture adjustments read now, so a picture change
        // that arrives before the camera thread takes it (browser remote, fast taps) does not reach this photo (iPhone
        // pictureAtPress, build 13 R12). Timer, Steady and Repeat read them when the photo is taken (pendingPress).
        if (immediate && st.settings.shootMode != ShootMode.VIDEO) {
            val raw = st.settings.raw && rawInSession && RawRule.allowed(st.settings.zoom)
            val offer = pressQueue.offer(source, pressNs, st.settings.adjustments, raw, st.pendingSaves, savingRaw.get())
            if (offer.press == null) {
                DiagnosticsLog.info("shutter.ignored", mapOf("source" to source, "ready" to true, "busy" to true,
                    "why" to offer.refused, "line" to "shutter ignored: ${offer.refused}"))
                return
            }
            if (offer.waiting > 1 || st.capturing) DiagnosticsLog.info("shutter.queued", mapOf("source" to source,
                "waiting" to offer.waiting, "load" to offer.load, "picture" to PressQueue.pictureText(offer.press.picture),
                "line" to "press queued behind the shot in progress: ${offer.waiting} waiting (load ${offer.load} of ${pressQueue.maxLoad}" +
                    "${if (raw) ", RAW counts ${PressQueue.RAW_WEIGHT}" else ""}), picture ${PressQueue.pictureText(offer.press.picture)}"))
            h.post { drainPresses(h) }
            return
        }
        pendingPress = PressMark(source, pressNs, immediate = immediate)
        if (secs <= 0) { h.post { fire(h) }; return }   // off or Steady (Steady waits inside shootOnce)
        _state.update { it.copy(countdown = secs) }
        fun tick(left: Int) {
            if (handler !== h) return
            if (left <= 0) { _state.update { it.copy(countdown = null) }; fire(h); return }
            _state.update { it.copy(countdown = left) }
            h.postDelayed({ tick(left - 1) }, 1000)
        }
        h.postDelayed({ tick(secs - 1) }, 1000)
    }

    /** The red warning that makes a press ask "… start anyway?" first, or null (iPhone preflightKind). */
    private fun preflightWarning(s: CameraSettings): WarnKind? {
        val starts = s.shootMode == ShootMode.VIDEO || s.shootMode == ShootMode.STACK || s.shootMode == ShootMode.LUCKY ||
            (s.repeatOn && s.shootMode != ShootMode.VIDEO)
        if (!starts) return null
        return warnings.warnings.value.firstOrNull { it.level == WarnLevel.RED }?.kind
    }

    /** Bright view 0..4 stops (screen only), logged with who changed it (menu, chip, remote). */
    fun setBrightView(stops: Int, source: String) {
        val n = stops.coerceIn(0, CameraSettings.BRIGHT_MAX)
        DiagnosticsLog.info("bright_view", mapOf("stops" to n, "source" to source, "label" to if (n > 0) "Bright +$n" else "off"))
        updateSettings { it.copy(brightView = n) }
    }

    /** The "… start anyway?" question was answered: start anyway, or cancel. */
    fun answerPreflight(start: Boolean) {
        val p = _state.value.preflight ?: return
        _state.update { it.copy(preflight = null) }
        if (start) shutter(p.source, confirmed = true)
        else DiagnosticsLog.info("preflight.cancelled", mapOf("source" to p.source))
    }

    /**
     * On the camera thread: takes the oldest queued press when the camera is free (each press posts one call). While a
     * shot, a timer, a Steady wait or a run is in progress it looks again in 30 ms (only while presses wait; one retry
     * scheduled at a time); a press that waited [PressQueue.STALE_MS] is dropped and logged.
     */
    private fun drainPresses(h: Handler) {
        if (handler !== h) return
        val head = pressQueue.peek() ?: return
        val waitedMs = (SystemClock.elapsedRealtimeNanos() - head.ns) / 1_000_000L
        if (waitedMs > PressQueue.STALE_MS) {
            pressQueue.poll()
            DiagnosticsLog.warn("shutter.dropped", mapOf("source" to head.source, "waitedMs" to waitedMs,
                "line" to "press dropped: the camera was not free for $waitedMs ms (${pressQueue.size} still waiting)"))
            drainPresses(h)
            return
        }
        val ui = _state.value
        val busy = !ui.ready || ui.capturing || ui.countdown != null || ui.waitingSteady || ui.progress != null ||
            ui.exposing != null || recording || repeatRun != null || lucky != null || longRun != null ||
            // A timer or Steady press posted in the last second and not yet taken keeps its slot (an older mark is one a
            // blocked path left behind: it no longer holds the queue).
            pendingPress?.let { SystemClock.elapsedRealtimeNanos() - it.ns < 1_000_000_000L } == true
        if (busy) { scheduleDrain(h); return }
        val press = pressQueue.poll() ?: return
        pendingPress = PressMark(press.source, press.ns, immediate = true, picture = press.picture)
        fire(h)
        // The presses still waiting were posted while busy and found a retry already scheduled (or none): look again.
        // Emulator 2026-12-31: 8 remote presses back to back took 2 photos and left 6 waiting without this.
        if (pressQueue.size > 0) scheduleDrain(h)
    }

    /** One look at the press queue in 30 ms (at most one scheduled at a time). */
    private fun scheduleDrain(h: Handler) {
        if (drainRetryScheduled) return
        drainRetryScheduled = true
        h.postDelayed({ drainRetryScheduled = false; drainPresses(h) }, 30)
    }

    /** After the timer: a Repeat series, or one shot. */
    private fun fire(h: Handler) {
        val st = _state.value.settings
        // A timer or Steady press from before mounting comes due while mounting: blocked.
        val pressSource = pendingPress?.source ?: "timer"
        if (mountingBlocks(if (st.timerSeconds == CameraSettings.STEADY) MountingPath.Steady else MountingPath.Timer,
                CaptureSource.of(pressSource))) { pendingPress = null; return }
        if (st.repeatOn && st.shootMode != ShootMode.VIDEO) startRepeat(h) else shootOnce(h)
    }

    /** One shot in the current mode; with Steady, after the scope has been still. */
    private fun shootOnce(h: Handler) {
        if (mountingBlocks(MountingPath.Capture(_state.value.settings.shootMode.name, if (repeatRun != null) "Repeat shot" else "shot"),
                if (repeatRun != null) CaptureSource.REPEAT else CaptureSource.of(pendingPress?.source ?: "other"))) {
            pendingPress = null   // the blocked press is not left for a later shot (or the press queue) to find
            return
        }
        shotAtMs = System.currentTimeMillis()
        if (_state.value.settings.timerSeconds == CameraSettings.STEADY) waitForSteady(h) else takePhoto()
    }

    // ---- Repeat ----------------------------------------------------------------------------------

    private class RepeatRunState(val plan: RepeatPlan, val startMs: Long) {
        var taken = 0
        val uris: MutableList<android.net.Uri> = java.util.Collections.synchronizedList(ArrayList())
        /** The timelapse's frames: each photo, or its whole-picture copy when the photo was cropped (feat/aspectratio). */
        val frames: MutableList<android.net.Uri> = java.util.Collections.synchronizedList(ArrayList())
        /** Photos' aspect ratio of the whole series, taken at its first press (so star trails see photos of one size). */
        @Volatile var crop: AspectCrop? = null
        @Volatile var cropTaken = false
        /** The phone's hold for the whole series (build 13), taken at its first press: every photo one shape and way up. */
        @Volatile var hold: ShotHold? = null
        val copies = java.util.concurrent.atomic.AtomicInteger(0)
        /** J18: star trails building up on the screen (null without trails); fed by [onPhoto] as each photo is saved. */
        @Volatile var live: LiveCompositeSession? = null
        @Volatile var onPhoto: ((android.net.Uri) -> Unit)? = null
        /** liveExec only: the trail so far at preview size (Android makes the full trail at the end from [uris]). */
        var trailPreview: RunningMax? = null

        /** A saved photo of the series ([flip]: its Flip picture, given to the whole-picture copy too). */
        fun add(uri: android.net.Uri, flip: FlipMode) {
            uris.add(uri)
            onPhoto?.invoke(uri)
            val whole = PhotoSaver.cropOf(uri)?.native?.takeIf { it.isFile }
            if (whole != null && flip != FlipMode.OFF) try {
                val e = androidx.exifinterface.media.ExifInterface(whole.absolutePath)
                e.setAttribute(androidx.exifinterface.media.ExifInterface.TAG_ORIENTATION, flip.composeExif(1).toString())
                e.saveAttributes()
            } catch (ex: Exception) {
                DiagnosticsLog.warn("aspect_ratio.timelapse_flip_failed", mapOf("exception" to ex.javaClass.simpleName, "message" to ex.message))
            }
            frames.add(whole?.let { android.net.Uri.fromFile(it) } ?: uri)
        }
    }
    @Volatile private var repeatRun: RepeatRunState? = null

    private fun startRepeat(h: Handler) {
        val plan = _state.value.settings.repeatPlan
        warnings.checkStorage()
        // Starting a series switches the motion trigger off.
        if (_state.value.settings.armed) updateSettings { it.copy(armed = false) }
        val run = RepeatRunState(plan, SystemClock.elapsedRealtime())
        repeatRun = run
        DiagnosticsLog.info("repeat.start", mapOf("plan" to plan.toString()))
        // J18: star trails build up on the screen (lighten), one photo at a time as each is saved.
        if (plan.trails) {
            val lv = startLive(LiveCompositeRules.Kind.STAR_TRAILS, run.startMs)
            run.live = lv
            run.onPhoto = { uri -> liveExec.execute { trailPreviewPhoto(run, lv, uri) } }
        }
        fun tick() {
            if (repeatRun !== run || handler !== h) return
            val ui = _state.value
            val now = SystemClock.elapsedRealtime()
            val busy = ui.capturing || ui.progress != null || ui.waitingSteady
            when (val step = RepeatRules.decide(plan, run.startMs, now, run.taken, warnings.batteryPercent, busy)) {
                is RepeatStep.Stop -> { stopRepeat(step.reason); return }
                RepeatStep.ShootNow -> {
                    run.taken++
                    DiagnosticsLog.info("repeat.shot", mapOf("n" to run.taken))
                    shootOnce(h)
                }
                is RepeatStep.Wait -> {}
            }
            _state.update { it.copy(repeatStatus = RepeatStatus(run.taken, plan.stopAfterShots,
                RepeatRules.secondsToNext(plan, run.startMs, now, run.taken), warnings.batteryPercent)) }
            h.postDelayed({ tick() }, 250)
        }
        tick()
    }

    /** liveExec: one saved series photo decoded at preview size (upright) and lightened into the preview trail. */
    private fun trailPreviewPhoto(run: RepeatRunState, session: LiveCompositeSession, uri: android.net.Uri) {
        try {
            val open = { context.contentResolver.openInputStream(uri) }
            val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            open()?.use { android.graphics.BitmapFactory.decodeStream(it, null, bounds) }
            if (bounds.outWidth <= 0) return
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= LiveCompositeRules.PREVIEW_LONG_SIDE) sample *= 2
            val raw = open()?.use { android.graphics.BitmapFactory.decodeStream(it, null, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample }) } ?: return
            val bmp = ReviewLoader.upright(raw, ReviewLoader.readOrientation(open))
            val px = IntArray(bmp.width * bmp.height)
            bmp.getPixels(px, 0, bmp.width, 0, 0, bmp.width, bmp.height)
            val (pw, ph) = LiveCompositeRules.previewSize(bmp.width, bmp.height)
            val small = LiveCompositeRules.sample(px, bmp.width, bmp.height, pw, ph)
            bmp.recycle()
            val trail = run.trailPreview ?: RunningMax(pw, ph).also { run.trailPreview = it }
            if (trail.w != pw || trail.h != ph) {
                DiagnosticsLog.warn("live_composite.frame_skipped", mapOf("kind" to session.kind.key, "why" to "size differs from the first (phone turned?)"))
                return
            }
            trail.add(small)
            session.combined(trail.count) { Triple(trail.preview(pw, ph), pw, ph) }
        } catch (e: Throwable) {
            if (e is Error && e !is OutOfMemoryError) throw e
            DiagnosticsLog.warn("live_composite.frame_failed", mapOf("code" to "LIVE_COMPOSITE_FRAME_FAILED", "kind" to session.kind.key,
                "exception" to e.javaClass.simpleName))
        }
    }

    private fun stopRepeat(reason: RepeatStop) {
        val run = repeatRun ?: return
        repeatRun = null
        run.live?.let { lv ->
            endLiveScreen(lv)
            // After the series' last saves (save thread) and their previews (liveExec): the end line and the self-check.
            saver.execute { liveExec.execute { lv.end() } }
        }
        _state.update { it.copy(repeatStatus = null, message = str(R.string.repeat_ended, str(when (reason) {
            RepeatStop.SHOTS -> R.string.repeat_reason_shots
            RepeatStop.TIME -> R.string.repeat_reason_time
            RepeatStop.BATTERY -> R.string.repeat_reason_battery
            RepeatStop.USER -> R.string.repeat_reason_user
            RepeatStop.INTERRUPTED -> R.string.repeat_reason_interrupted
        }))) }
        DiagnosticsLog.info("repeat.stop", mapOf("reason" to reason.name, "taken" to run.taken))
        if (!run.plan.timelapse && !run.plan.trails) return
        val trailGeo = if (run.plan.trails) snapshotGeo("star trails") else null
        // Queued behind the series' own saves on the save thread, so every photo is in the list by then.
        saver.execute {
            // Star trails: the series lightened into one more photo; with a timelapse, its frames are the trail so far.
            // Its photos are already cropped to the series' aspect ratio (one crop for the series), so the trail is too.
            val trailFrames = if (run.plan.trails) makeStarTrails(run.uris.toList(), run.plan.timelapse, run.taken, trailGeo, run.crop) else null
            if (!run.plan.timelapse) return@execute
            // The timelapse keeps the whole picture: photos cropped to the aspect ratio give their whole-picture copies.
            val photos = trailFrames ?: run.frames.toList()
            val wholeCopies = run.frames.count { it.scheme == "file" }
            if (wholeCopies > 0) DiagnosticsLog.info("aspect_ratio.timelapse", mapOf("code" to "ASPECT_CROP", "frames" to photos.size,
                "wholeCopies" to wholeCopies, "ratio" to run.crop?.ratio?.recordName,
                "line" to "aspect ratio: timelapse from the whole picture, $wholeCopies of ${photos.size} frames from copies of cropped photos [ASPECT_CROP]"))
            if (photos.size < 2) {
                DiagnosticsLog.warn("timelapse.skipped", mapOf("photos" to photos.size))
                return@execute
            }
            _state.update { it.copy(message = qty(R.plurals.timelapse_making, photos.size)) }
            try {
                val t0 = SystemClock.elapsedRealtime()
                val name = PhotoNaming.next(context, ShootMode.VIDEO) + ".mp4"   // as the iPhone names its timelapse
                val tg = snapshotGeo("timelapse")
                val uri = TimelapseWriter.write(context, photos, run.plan.timelapseFps, name, tg?.position) {
                    recordSetup(it, _state.value.settings.shootMode, tg,
                        "justScope Timelapse of ${photos.size} photos at ${run.plan.timelapseFps} fps",
                        mapOf("timelapseFrames" to photos.size, "timelapseFps" to run.plan.timelapseFps,
                            "repeatEverySeconds" to run.plan.everySeconds, "repeatTaken" to run.taken), published = false)
                }
                checkJustTaken(uri)
                DiagnosticsLog.info("timelapse.saved", mapOf("uri" to uri.toString(), "photos" to photos.size,
                    "fps" to run.plan.timelapseFps, "ms" to SystemClock.elapsedRealtime() - t0, "trail" to (trailFrames != null)))
                _state.update { it.copy(message = str(R.string.timelapse_saved), lastVideo = uri) }
            } catch (e: Throwable) {
                fail("TIMELAPSE_NOT_SAVED", str(R.string.err_video, AppLanguage.cause(context, e)), e, fatal = false)
            } finally {
                trailFrames?.forEach { it.path?.let { p -> java.io.File(p).delete() } }
                // The whole-picture copies (temporary files in the app's cache, made for this timelapse only).
                run.frames.filter { it.scheme == "file" }.forEach { it.path?.let { p -> java.io.File(p).delete() } }
            }
        }
    }

    /**
     * Save thread: lightens the series' photos into the star trail and saves it as one more photo (with the setup
     * record and location). With [snapshots], also writes the trail so far after each photo (at most 1920 px, upright)
     * as the timelapse's frames and returns them (temporary files); else returns null.
     */
    private fun makeStarTrails(photos: List<android.net.Uri>, snapshots: Boolean, shots: Int, g: CaptureGeo?,
                               crop: AspectCrop? = null): List<android.net.Uri>? {
        val t0 = SystemClock.elapsedRealtime()
        val trail = TrailBuilder()
        val frames = ArrayList<android.net.Uri>()
        var first: ByteArray? = null
        DiagnosticsLog.info("trails.start", mapOf("photos" to photos.size, "timelapse" to snapshots))
        try {
            for ((i, uri) in photos.withIndex()) {
                val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                val bmp = bytes?.let { android.graphics.BitmapFactory.decodeByteArray(it, 0, it.size) }
                if (bytes == null || bmp == null) { DiagnosticsLog.warn("trails.photo_skipped", mapOf("photo" to i + 1, "why" to "could not be read")); continue }
                val px = IntArray(bmp.width * bmp.height)
                bmp.getPixels(px, 0, bmp.width, 0, 0, bmp.width, bmp.height)
                val ok = trail.add(px, bmp.width, bmp.height)
                bmp.recycle()
                if (!ok) { DiagnosticsLog.warn("trails.photo_skipped", mapOf("photo" to i + 1, "why" to "size differs from the first (phone turned?)")); continue }
                if (first == null) first = bytes
                if (trail.added % 10 == 1) DiagnosticsLog.info("trails.added", mapOf("photos" to trail.added))
                if (snapshots) {
                    // The trail so far, upright (the first photo's EXIF orientation applied), at most 1920 px.
                    val s = minOf(1f, 1920f / maxOf(trail.w, trail.h))
                    val full = android.graphics.Bitmap.createBitmap(trail.trail()!!, trail.w, trail.h, android.graphics.Bitmap.Config.ARGB_8888)
                    val small = if (s < 1f) android.graphics.Bitmap.createScaledBitmap(full, (trail.w * s).toInt(), (trail.h * s).toInt(), true)
                        .also { full.recycle() } else full
                    val jpeg = PhotoSaver.processBitmap(context.cacheDir, small, first!!, 1f, Adjustments(0, 0, 0, 0, 0), 0f)
                    val f = java.io.File(context.cacheDir, "trail-frame-${frames.size}.jpg").apply { writeBytes(jpeg) }
                    frames += android.net.Uri.fromFile(f)
                }
            }
            val argb = trail.trail()
            val firstBytes = first
            if (argb == null || firstBytes == null) {
                DiagnosticsLog.warn("trails.nothing", mapOf("photos" to photos.size))
                return null
            }
            val (mean, ok) = trail.check(argb)
            val details = mapOf("result" to if (ok) "PASS" else "FAIL", "trail" to "%.4f".format(java.util.Locale.US, mean),
                "brightestPhoto" to "%.4f".format(java.util.Locale.US, trail.brightestPhoto), "photos" to trail.added)
            if (ok) DiagnosticsLog.info("trails.self_check", details) else DiagnosticsLog.warn("trails.self_check", details)
            val bmp = android.graphics.Bitmap.createBitmap(argb, trail.w, trail.h, android.graphics.Bitmap.Config.ARGB_8888)
            val jpeg = PhotoSaver.processBitmap(context.cacheDir, bmp, firstBytes, 1f, Adjustments(0, 0, 0, 0, 0), 0f)
            val uri = PhotoSaver.saveJpeg(context, jpeg, PhotoNaming.next(context, _state.value.settings.shootMode) + ".jpg", shotFlip)
            recordSetup(uri, _state.value.settings.shootMode, g, "justScope Star trails of ${trail.added} photos",
                mapOf("framesTaken" to shots, "framesUsed" to trail.added, "starTrails" to true) +
                    // Made of photos cropped to the series' aspect ratio (each photo's own record has its crop rectangle).
                    (crop?.takeIf { !it.isWhole }?.let { mapOf("aspectRatio" to it.ratio.recordName, "cropSource" to it.source) } ?: emptyMap()))
            DiagnosticsLog.info("trails.saved", mapOf("uri" to uri.toString(), "photos" to trail.added, "bytes" to jpeg.size,
                "ms" to SystemClock.elapsedRealtime() - t0))
            _state.update { it.copy(message = qty(R.plurals.trails_saved, trail.added), lastPhoto = uri, photosSaved = it.photosSaved + 1) }
            return if (snapshots && frames.size >= 2) frames else null
        } catch (e: Throwable) {
            frames.forEach { it.path?.let { p -> java.io.File(p).delete() } }
            fail("TRAILS_NOT_SAVED", str(R.string.trails_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            return null
        }
    }

    /**
     * Steady: shoot once the scope has been still (shake dot green) for half a second, judged from the motion
     * sensor and the picture. Shoots anyway after 15 s and says why.
     */
    private fun waitForSteady(h: Handler) {
        val start = SystemClock.elapsedRealtime()
        var stillSince = -1L
        var pictureWasMoving = false
        _state.update { it.copy(waitingSteady = true) }
        DiagnosticsLog.info("steady.wait")
        fun check() {
            if (handler !== h || !_state.value.waitingSteady) return
            val now = SystemClock.elapsedRealtime()
            val ui = _state.value
            if (ui.shake == Shake.STILL) {
                if (stillSince < 0) stillSince = now
            } else {
                stillSince = -1
                if ((imageShiftPxPerS ?: 0f) > 0f && motion.rotationSpeed < 0.01f) pictureWasMoving = true
            }
            val steady = stillSince >= 0 && now - stillSince >= 500
            val timedOut = now - start >= 15_000
            if (steady || timedOut) {
                _state.update { it.copy(waitingSteady = false,
                    message = if (timedOut) str(if (pictureWasMoving) R.string.never_steady_picture else R.string.never_steady) else it.message) }
                DiagnosticsLog.info("steady.done", mapOf("waitedMs" to now - start, "timedOut" to timedOut, "pictureMoving" to pictureWasMoving))
                takePhoto()
                return
            }
            h.postDelayed({ check() }, 50)
        }
        check()
    }

    fun cancelTimer() {
        if (repeatRun != null) {
            // During a series the shutter means Stop; the Steady wait ends with it.
            _state.update { it.copy(waitingSteady = false) }
            handler?.post { stopRepeat(RepeatStop.USER) }
            return
        }
        if (_state.value.countdown == null && !_state.value.waitingSteady) return
        handler?.removeCallbacksAndMessages(null)
        _state.update { it.copy(countdown = null, waitingSteady = false) }
        DiagnosticsLog.info("timer.cancel")
        handler?.post { updateRepeating() }
    }

    fun dismissMessage() = _state.update { it.copy(message = null, error = null) }

    // ---- Slow shutter (J3, Design/Slow-Shutter.md) and ISO Auto (J14, Design/Shutter-Priority.md) -----------------

    /** The photo ISO ISO Auto chose (app loop or the priority mode's read-back); null while it has not chosen one. */
    @Volatile private var autoIsoPhoto: Double? = null
    /** The priority mode went above the ceiling: the app loop has taken over until ISO Auto or its ceiling changes. */
    @Volatile private var autoIsoFallback = false
    /** The live view line last logged ([SLOW_SHUTTER]), so a steady exposure writes nothing. */
    @Volatile private var slowLiveLogged: String? = null

    /** The photo's ISO in manual exposure: ISO Auto's choice when it is on, else the user's. */
    private fun photoIso(s: CameraSettings): Double = if (s.isoAuto) autoIsoPhoto ?: s.iso.toDouble() else s.iso.toDouble()

    /** The live view's exposure for the manual photo exposure (≤ 1/15 s, ISO raised within the camera's range). */
    private fun liveExposure(s: CameraSettings, caps: CameraCaps): SlowShutterRules.Live =
        SlowShutterRules.live(s.exposureNs / 1e9, photoIso(s), caps.isoMin.toDouble(), caps.isoMax.toDouble())

    private fun liveNs(live: SlowShutterRules.Live, caps: CameraCaps): Long =
        FullScreenGestureRules.ns(live.duration).coerceIn(caps.exposureMinNs, caps.exposureMaxNs)

    /** ISO Auto's path now, or null when it is not in use (off, auto exposure, no manual sensor). */
    private fun isoAutoPath(s: CameraSettings, caps: CameraCaps): SlowShutterRules.AutoIsoPath? = when {
        !s.isoAuto || s.exposureMode != ExposureMode.MANUAL || !caps.manualExposure -> null
        autoIsoFallback -> SlowShutterRules.AutoIsoPath.APP_LOOP
        else -> SlowShutterRules.autoIsoPath(caps.aePriorityModes.toIntArray(), android.os.Build.VERSION.SDK_INT)
    }

    /** How a press takes the manual photo (live / one still / Long exposure); LiveExposure outside manual exposure. */
    private fun stillPlan(s: CameraSettings, caps: CameraCaps): SlowShutterRules.Still =
        if (s.exposureMode != ExposureMode.MANUAL || !caps.manualExposure) SlowShutterRules.Still.LiveExposure
        else SlowShutterRules.still(s.exposureNs / 1e9, photoIso(s), caps.exposureMaxNs / 1e9, caps.isoMin.toDouble(), caps.isoMax.toDouble())

    /** One frame's exposure (ns, ISO) for a still plan: the single still, or a Long exposure's frame; null: the live view's. */
    private fun stillFrame(plan: SlowShutterRules.Still, caps: CameraCaps): Pair<Long, Int>? = when (plan) {
        is SlowShutterRules.Still.LiveExposure -> null
        is SlowShutterRules.Still.Single -> FullScreenGestureRules.ns(plan.duration).coerceIn(caps.exposureMinNs, caps.exposureMaxNs) to
            plan.iso.roundToInt().coerceIn(caps.isoMin, caps.isoMax)
        is SlowShutterRules.Still.Stack -> FullScreenGestureRules.ns(plan.frameDuration).coerceIn(caps.exposureMinNs, caps.exposureMaxNs) to
            plan.iso.roundToInt().coerceIn(caps.isoMin, caps.isoMax)
    }

    /** A still request with the photo's own shutter: AE off, the shutter and ISO, the frame at least as long. */
    private fun applyStillExposure(b: CaptureRequest.Builder, frame: Pair<Long, Int>) {
        b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
        b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, frame.first)
        b.set(CaptureRequest.SENSOR_SENSITIVITY, frame.second)
        b.set(CaptureRequest.SENSOR_FRAME_DURATION, maxOf(frame.first, 33_333_333L))
    }

    /** Logs the live view's exposure when it changes while the photo's shutter is slower than 1/15 s (or stops being). */
    private fun logSlowLive(s: CameraSettings, live: SlowShutterRules.Live) {
        val line = if (live.split) SlowShutterRules.liveLine(s.exposureNs / 1e9, photoIso(s), live) else null
        if (line == slowLiveLogged) return
        val was = slowLiveLogged
        slowLiveLogged = line
        if (line != null) DiagnosticsLog.info("slow_shutter.live", mapOf("code" to "SLOW_SHUTTER", "line" to line,
            "liveDarkerStops" to live.darkerStops))
        else if (was != null) DiagnosticsLog.info("slow_shutter.live", mapOf("code" to "SLOW_SHUTTER",
            "line" to "[SLOW_SHUTTER] photo shutter ${SlowShutterRules.secondsText(s.exposureNs / 1e9)} s: the live view is the photo's exposure again"))
    }

    /**
     * ISO Auto's tick (J14), every 0.5 s on the analysis thread from the mean luma checkPicture already measures (no
     * added per-frame work): the app loop moves the photo ISO by the metered offset (offsetFromLuma minus the
     * compensation); the priority mode only reads back the camera's ISO and hands over to the app loop above the
     * ceiling. Only changes are logged ([AUTO_ISO]).
     */
    private fun autoIsoTick(meanY: Double, s: CameraSettings, caps: CameraCaps, ui: CameraUiState) {
        val path = isoAutoPath(s, caps)
        if (path == null) {
            if (ui.isoAuto != null) _state.update { it.copy(isoAuto = null) }
            return
        }
        val photoS = s.exposureNs / 1e9
        val ceiling = SlowShutterRules.ceilingOf(s.isoCeiling)
        val live = liveExposure(s, caps)
        val minIso = caps.isoMin.toDouble(); val maxIso = caps.isoMax.toDouble()
        val before = photoIso(s)
        when (path) {
            SlowShutterRules.AutoIsoPath.PRIORITY_MODE -> {
                val got = ui.readout.iso ?: return
                val photo = SlowShutterRules.priorityPhotoISO(got.toDouble(), live.duration, photoS)
                if (SlowShutterRules.overCeiling(photo, ceiling, maxIso)) {
                    autoIsoFallback = true
                    autoIsoPhoto = minOf(photo, minOf(maxIso, ceiling ?: maxIso))
                    DiagnosticsLog.warn("auto_iso.change", mapOf("code" to "AUTO_ISO", "path" to path.text, "line" to String.format(java.util.Locale.US,
                        "[AUTO_ISO] Android priority mode chose live ISO %d (photo %s s ISO %.0f) above the ceiling %s: the app loop takes over",
                        got, SlowShutterRules.secondsText(photoS), photo, SlowShutterRules.ceilingText(ceiling))))
                    _state.update { it.copy(isoAuto = IsoAutoReadout(autoIsoPhoto!!.roundToInt(), 0.0, SlowShutterRules.AutoIsoPath.APP_LOOP)) }
                    handler?.post { updateRepeating() }
                    return
                }
                if (abs(photo - before) >= 1.0 || ui.isoAuto == null) {
                    autoIsoPhoto = photo
                    val a = SlowShutterRules.AutoISO(photo, got.toDouble(), 0.0, 0.0)
                    DiagnosticsLog.info("auto_iso.change", mapOf("code" to "AUTO_ISO", "path" to path.text,
                        "line" to SlowShutterRules.autoISOLine(a, 0.0, live.duration, photoS, ceiling, path.text) + " (metered by the camera)"))
                    _state.update { it.copy(isoAuto = IsoAutoReadout(photo.roundToInt(), 0.0, path)) }
                }
            }
            SlowShutterRules.AutoIsoPath.APP_LOOP -> {
                val bias = s.evIndex * caps.evStep.toDouble()
                val offset = SlowShutterRules.offsetFromLuma(meanY) - bias
                val a = SlowShutterRules.autoISO(offset, live.iso, live.duration, photoS, ceiling, minIso, maxIso)
                if (a == null || abs(a.photoISO - before) < 0.5) {
                    // Inside the dead band the photo is on target (0 stops short); at a limit the stops short are shown.
                    val shown = IsoAutoReadout(before.roundToInt(), a?.shortStops ?: 0.0, path)
                    val cur = ui.isoAuto
                    if (cur == null || cur.path != path || cur.photoIso != shown.photoIso || abs(cur.shortStops - shown.shortStops) > 0.05)
                        _state.update { it.copy(isoAuto = shown) }
                    return
                }
                autoIsoPhoto = a.photoISO
                DiagnosticsLog.info("auto_iso.change", mapOf("code" to "AUTO_ISO", "path" to path.text, "meanLuma" to "%.3f".format(java.util.Locale.US, meanY),
                    "biasEV" to bias, "line" to SlowShutterRules.autoISOLine(a, offset, live.duration, photoS, ceiling, path.text)))
                _state.update { it.copy(isoAuto = IsoAutoReadout(a.photoISO.roundToInt(), a.shortStops, path)) }
                handler?.post { updateRepeating() }
            }
        }
    }

    // ---- requests --------------------------------------------------------------------------------

    private fun baseRequest(template: Int): CaptureRequest.Builder? {
        val d = device ?: return null
        // What this camera really supports decides what is sent (a profile may show more on screen).
        val caps = hwCaps ?: _state.value.caps ?: return null
        val st = _state.value
        val s = st.settings
        val b = d.createCaptureRequest(template)
        b.set(CaptureRequest.CONTROL_MODE, CaptureRequest.CONTROL_MODE_AUTO)
        // Macro J16: its own camera cropped to the main lens's framing, or the logical camera held at its ultra wide.
        val macro = macroRun
        val macroOwnCamera = macro != null && macro.plan.cameraId == caps.cameraId
        val zoom = macroDeviceZoom(macro, caps, s.zoom) ?: s.zoom
        // Zoom on the main lens (Scope) or across the lenses (No scope, E23: the logical camera switches lens itself).
        // SOFTWARE zoom is applied to the picture on screen and to the saved photo instead.
        if (caps.zoomKind == ZoomKind.RATIO) {
            // Within this camera's real ratio range (a profile on the emulator may show a wider one).
            b.set(CaptureRequest.CONTROL_ZOOM_RATIO, zoom.coerceIn(caps.zoomMin, maxOf(caps.zoomMin, caps.zoomMaxAll)))
        } else if (caps.zoomKind == ZoomKind.CROP && zoom > 1f) {
            val w = (caps.activeWidth / zoom).toInt(); val hgt = (caps.activeHeight / zoom).toInt()
            val l = (caps.activeWidth - w) / 2; val t = (caps.activeHeight - hgt) / 2
            b.set(CaptureRequest.SCALER_CROP_REGION, Rect(l, t, l + w, t + hgt))
        }
        // Focus.
        val fixedFocus = macroOwnCamera && macro!!.plan.fixedFocus
        val rangeFocus = rangeHoldDiopters ?: rangeClampDiopters
        when {
            // A maker macro module has no autofocus (its only AF mode is OFF).
            fixedFocus -> b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
            s.focusMode == FocusMode.MANUAL && caps.manualFocus -> {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
                b.set(CaptureRequest.LENS_FOCUS_DISTANCE, s.focusDiopters)
            }
            // Macro without a macro lens: the main lens held at its closest focus (manual focus still wins).
            macro?.plan?.plan == MacroPlan.MAIN_CLOSEST && caps.manualFocus -> {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
                b.set(CaptureRequest.LENS_FOCUS_DISTANCE, caps.minFocusDiopters)
            }
            // A tap lock from before a camera pause: the distance it had, held with auto focus off (PauseFocusLock.kt).
            afRegion != null && pauseLockedFocus != null && caps.manualFocus -> {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
                b.set(CaptureRequest.LENS_FOCUS_DISTANCE, pauseLockedFocus)
            }
            afRegion != null -> {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_AUTO)
                b.set(CaptureRequest.CONTROL_AF_REGIONS, afRegion)
            }
            // The autofocus range's clamp or manual hold (J17, rangeTick): the range's edge, autofocus off for now.
            rangeFocus != null && caps.manualFocus -> {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
                b.set(CaptureRequest.LENS_FOCUS_DISTANCE, rangeFocus)
            }
            else -> b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE)
        }
        // Exposure.
        if (s.exposureMode == ExposureMode.MANUAL && caps.manualExposure) {
            // Slow shutter J3: the live view never slower than 1/15 s, ISO raised to keep the brightness (a still that
            // needs the photo's own shutter sets it on its own request: takePhoto, the long run, dark frames).
            val live = liveExposure(s, caps)
            val liveNs = liveNs(live, caps)
            if (isoAutoPath(s, caps) == SlowShutterRules.AutoIsoPath.PRIORITY_MODE && android.os.Build.VERSION.SDK_INT >= SlowShutterRules.PRIORITY_MODE_API) {
                // ISO Auto on Android 16 (J14): the camera's own shutter priority; it picks ISO, the app reads it back.
                b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
                b.set(CaptureRequest.CONTROL_AE_PRIORITY_MODE, android.hardware.camera2.CameraMetadata.CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY)
                b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, liveNs)
                b.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, s.evIndex.coerceIn(caps.evMin, caps.evMax))
            } else {
                b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
                b.set(CaptureRequest.SENSOR_SENSITIVITY, live.iso.roundToInt().coerceIn(caps.isoMin, caps.isoMax))
                b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, liveNs)
                b.set(CaptureRequest.SENSOR_FRAME_DURATION, maxOf(liveNs, 33_333_333L))
            }
            logSlowLive(s, live)
        } else {
            b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
            // The person's EV plus the metering choice's correction (Metering.kt: the eyepiece ring's for Whole picture,
            // the area's for Centre-weighted, ring + guard for Protect highlights; 0 for Spot and without a ring).
            val meterSteps = if (caps.evStep > 0f) kotlin.math.round(meterBiasEv / caps.evStep).toInt() else 0
            // A bracket on a camera without manual sensor control steps the compensation itself (takeBracket).
            b.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, (s.evIndex + meterSteps + bracketCompSteps).coerceIn(caps.evMin, caps.evMax))
            // Spot: the camera meters the tap/focus point (centre until a tap) with a full-weight AE region.
            (aeRegion ?: spotRegion(s, caps))?.let { b.set(CaptureRequest.CONTROL_AE_REGIONS, it) }
            if (caps.aeLock) b.set(CaptureRequest.CONTROL_AE_LOCK, st.aeLocked)
        }
        // White balance: Manual sets the gains from Temp/Tint and keeps the camera's own colour matrix (the last
        // one auto white balance used), so only the balance changes, not the colour rendering.
        // A preset (WbPreset, plan J7) the camera has its own mode for uses that mode (its tuning for that light).
        val (wbPath, wbPreset) = WbPreset.path(s, caps.awbModes, caps.manualWb)
        var wbGains: FloatArray? = null
        when (wbPath) {
            WbPreset.Path.PRESET_MODE -> b.set(CaptureRequest.CONTROL_AWB_MODE, wbPreset!!.awbMode)
            WbPreset.Path.GAINS -> {
                val g = WhiteBalance.gains(s.wbKelvin.toFloat(), s.wbTint.toFloat())
                wbGains = g
                b.set(CaptureRequest.CONTROL_AWB_MODE, CaptureRequest.CONTROL_AWB_MODE_OFF)
                b.set(CaptureRequest.COLOR_CORRECTION_MODE, CaptureRequest.COLOR_CORRECTION_MODE_TRANSFORM_MATRIX)
                b.set(CaptureRequest.COLOR_CORRECTION_GAINS, android.hardware.camera2.params.RggbChannelVector(g[0], g[1], g[1], g[2]))
                lastCcm?.let { b.set(CaptureRequest.COLOR_CORRECTION_TRANSFORM, it) }
            }
            WbPreset.Path.AUTO -> {
                b.set(CaptureRequest.CONTROL_AWB_MODE, CaptureRequest.CONTROL_AWB_MODE_AUTO)
                if (caps.awbLock) b.set(CaptureRequest.CONTROL_AWB_LOCK, s.wbLocked)
            }
        }
        // Logged when the white balance asked for changes (requests are built on settings changes, not per frame;
        // Temp slider moves log once, on leaving a preset for Custom).
        val wbKey = "${wbPreset?.key ?: "custom"}|${wbPath}|${if (wbPreset == null) "" else s.wbKelvin}|${s.wbLocked}"
        if (wbKey != lastWbLogKey) {
            lastWbLogKey = wbKey
            DiagnosticsLog.info("wb.preset", WbPreset.logFields(s, wbPath, wbPreset, wbGains))
        }
        // Lucky / long stack: focus, exposure and white balance held for the run (as the iPhone's
        // holdCameraSettings): only what was automatic is held; manual settings stay as they are.
        hold?.let { held ->
            if (held.aeAwb && s.exposureMode == ExposureMode.AUTO && caps.aeLock) b.set(CaptureRequest.CONTROL_AE_LOCK, true)
            if (held.aeAwb && !s.wbManual && caps.awbLock) b.set(CaptureRequest.CONTROL_AWB_LOCK, true)
            if (s.focusMode == FocusMode.AUTO && afRegion == null && !fixedFocus) {
                if (held.focusDiopters != null && caps.manualFocus) {
                    b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
                    b.set(CaptureRequest.LENS_FOCUS_DISTANCE, held.focusDiopters)
                } else {
                    // AUTO without a trigger leaves the lens where it is.
                    b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_AUTO)
                }
            }
        }
        // Focus bracket (E14): while it runs, the lens is held at the position being taken (last, over every other focus).
        focusBracketDiopters?.let { d ->
            if (caps.manualFocus) {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
                b.set(CaptureRequest.LENS_FOCUS_DISTANCE, d)
            }
        }
        return b
    }

    /** Settings held for a Lucky run or long stack: the focus distance at the start (null = unknown). */
    private class Hold(val focusDiopters: Float?, val aeAwb: Boolean = true)
    @Volatile private var hold: Hold? = null

    /** [focusOnly]: the scope focus helper holds the lens only (as the iPhone); exposure and colour stay automatic. */
    private fun holdCameraSettings(focusOnly: Boolean = false): Hold {
        val h = Hold(_state.value.readout.focusDiopters, aeAwb = !focusOnly)
        hold = h
        updateRepeating()
        DiagnosticsLog.info("camera.hold", mapOf("focusDiopters" to h.focusDiopters, "exposure" to _state.value.settings.exposureMode.name,
            "wbManual" to _state.value.settings.wbManual))
        return h
    }

    private fun releaseCameraSettings() {
        if (hold == null) return
        hold = null
        updateRepeating()
        DiagnosticsLog.info("camera.hold_released")
    }

    private val readoutCallback = object : CameraCaptureSession.CaptureCallback() {
        override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
            val now = SystemClock.elapsedRealtime()
            // Focus bracket (E14): every frame's lens state and distance while it moves the lens (cheap: two reads).
            if (focusBracketDiopters != null) {
                focusLensState = result.get(CaptureResult.LENS_STATE)
                focusLensDiopters = result.get(CaptureResult.LENS_FOCUS_DISTANCE)
                focusLensAsked = request.get(CaptureRequest.LENS_FOCUS_DISTANCE)
            }
            // Every frame's own zoom, by sensor timestamp, for the eyepiece ring (EyepieceRing.kt FrameZoomLog).
            result.get(CaptureResult.SENSOR_TIMESTAMP)?.let { frameZooms.record(it, appliedZoom(request, result)) }
            // E23: only while a No scope lens change is pending (at most LENS_CHANGE_TIMEOUT_MS).
            lensChange?.let { checkLensChange(it, result, now) }
            if (now - lastReadoutMs < 200) return
            lastReadoutMs = now
            val manualWb = _state.value.settings.wbManual
            if (!manualWb) result.get(CaptureResult.COLOR_CORRECTION_TRANSFORM)?.let { lastCcm = it }
            val gains = result.get(CaptureResult.COLOR_CORRECTION_GAINS)
            val r = Readout(
                iso = result.get(CaptureResult.SENSOR_SENSITIVITY),
                exposureNs = result.get(CaptureResult.SENSOR_EXPOSURE_TIME),
                focusDiopters = result.get(CaptureResult.LENS_FOCUS_DISTANCE),
                afState = result.get(CaptureResult.CONTROL_AF_STATE),
                kelvin = gains?.let { if (it.red > 0f && it.blue > 0f) WhiteBalance.kelvinFromGains(it.red, it.blue) else null },
            )
            if (r != _state.value.readout) _state.update { it.copy(readout = r) }
            // Macro's self-check reads the zoom and lens actually streaming; the range clamp reads focus and AF state (J16/J17).
            lastResultZoom = result.get(CaptureResult.CONTROL_ZOOM_RATIO)
            lastActivePhysical = result.get(CaptureResult.LOGICAL_MULTI_CAMERA_ACTIVE_PHYSICAL_ID)
            rangeTick(r, now)
            // Field power saver: a shot or a live-frame mode started or ended, so the frame-rate cap changes (5 checks a second).
            if (saverCapNow() != saverCapApplied) handler?.post { updateRepeating() }
            // After a reopen, once the lens has had time to move: did the kept focus lock come back?
            val wanted = pauseLockedFocus
            if (pauseLockCheckDue && wanted != null && _state.value.ready && now - readyAtMs >= PauseFocusLock.CHECK_AFTER_MS) {
                pauseLockCheckDue = false
                val ok = PauseFocusLock.reached(wanted, r.focusDiopters, hwCaps?.minFocusDiopters ?: 0f)
                val line = PauseFocusLock.putBackLine(wanted, r.focusDiopters, ok)
                val details = mapOf("wanted" to wanted, "now" to r.focusDiopters, "line" to line)
                if (ok) DiagnosticsLog.info("focus.pause_lock_restored", details)
                else DiagnosticsLog.error("focus.pause_lock_restored", details + mapOf("code" to "FOCUS_LOCK_NOT_RESTORED"))
            }
        }
    }

    /** The tap lock's distance kept over a camera pause (PauseFocusLock.kt); null once focus is chosen again. */
    @Volatile private var pauseLockedFocus: Float? = null
    @Volatile private var pauseLockCheckDue = false
    @Volatile private var readyAtMs = 0L

    // ---- Scope focus at infinity (ScopeFocusRule) ----

    @Volatile private var scopeFocusStarted = false
    @Volatile private var lastCloseReason: String? = null
    /** The profile whose focus the rule is applying now (main), so the manual line says "by profile". */
    private var scopeFocusProfile: String? = null

    private fun nearestDiopters(): Float = hwCaps?.minFocusDiopters ?: 0f
    private fun scopeAtInfinity(s: CameraSettings) = ScopeFocusRule.atInfinity(s, nearestDiopters())
    private fun nowLens(s: CameraSettings): Double = ScopeFocusRule.lensOf(s.focusDiopters, nearestDiopters())
    /** Where the lens really is now (the camera's report), on the lens scale; null when the camera does not say. */
    private fun reportedLens(): Double? = _state.value.readout.focusDiopters?.let { ScopeFocusRule.lensOf(it, nearestDiopters()) }

    /**
     * Main. Applies the rule: in Scope, focus at infinity through the ∞ button's path (nudgeFocus), unless the profile
     * ([profile], else the selected Scope configuration) chose another focus on purpose; not while mounting or while the
     * scope focus assistant holds the lens. Read back after 1 s: a WARN if the lens is not at infinity, and a self-check.
     */
    private fun applyScopeFocus(event: ScopeFocusRule.Event, profile: ScopeFocusRule.Profile? = null, loadName: String? = null) {
        val ui = _state.value
        val s = ui.settings
        val m = _setups.value
        val chosen = profile ?: m.configInUse?.let { n -> m.configs[n]?.takeIf { ScopeFocusRule.modeOf(it) == CameraMode.SCOPE }
            ?.let { ScopeFocusRule.profileOf(n, it, nearestDiopters()) } }
        val decision = ScopeFocusRule.decide(s.cameraMode, mountingFlag, ui.scopeFocusOn, chosen)
        val shown = loadName ?: chosen?.name?.let { shownConfigName(it) }
        val want: String
        when (decision) {
            is ScopeFocusRule.Decision.Leave -> {
                if (s.cameraMode == CameraMode.SCOPE) DiagnosticsLog.info("scope_focus.left", mapOf("event" to event.label, "why" to decision.why))
                return
            }
            ScopeFocusRule.Decision.Infinity -> {
                if (hwCaps?.manualFocus != true) {
                    DiagnosticsLog.warn("scope_focus.unsupported", mapOf("code" to "SCOPE_FOCUS_CHECK", "event" to event.label,
                        "line" to "scope focus: WARN this camera cannot hold a focus distance [SCOPE_FOCUS_CHECK] (${event.label})"))
                    return
                }
                val was = if (s.focusMode == FocusMode.MANUAL) nowLens(s) else null
                DiagnosticsLog.info("scope_focus.infinity", mapOf("code" to "SCOPE_FOCUS_INFINITY", "event" to event.label,
                    "line" to ScopeFocusRule.infinityLine(event, was)))
                if (!scopeAtInfinity(s) || ui.afLocked) nudgeFocus(null, infinity = true)
                want = "infinity"
            }
            is ScopeFocusRule.Decision.Manual -> {
                scopeFocusProfile = shown
                try {
                    updateSettings { it.copy(focusMode = FocusMode.MANUAL,
                        focusDiopters = PinchMapping.dioptersFromLens(decision.lens, nearestDiopters())) }
                } finally { scopeFocusProfile = null }
                DiagnosticsLog.info("scope_focus.profile", mapOf("code" to "SCOPE_FOCUS_MANUAL", "event" to event.label,
                    "line" to ScopeFocusRule.manualLine(decision.lens, shown)))
                want = "manual"
            }
            is ScopeFocusRule.Decision.Auto -> {
                if (s.focusMode != FocusMode.AUTO) {
                    scopeFocusProfile = shown
                    try { updateSettings { it.copy(focusMode = FocusMode.AUTO) } } finally { scopeFocusProfile = null }
                }
                DiagnosticsLog.info("scope_focus.profile", mapOf("code" to "SCOPE_FOCUS_MANUAL", "event" to event.label,
                    "line" to ScopeFocusRule.autoLine(shown)))
                want = "auto"
            }
        }
        mainHandler.postDelayed({ checkScopeFocus(event, want) }, ScopeFocusRule.CHECK_AFTER_MS)
    }

    /** Main, 1 s after the rule: where the lens really is, and the self-check line (SCOPE_FOCUS_SELF_CHECK). */
    private fun checkScopeFocus(event: ScopeFocusRule.Event, want: String) {
        val s = _state.value.settings
        if (s.cameraMode != CameraMode.SCOPE || mountingFlag) return
        val lens = reportedLens()
        val locked = s.focusMode == FocusMode.MANUAL || _state.value.afLocked
        if (want == "infinity") {
            val ok = ScopeFocusRule.reached(lens)
            val details = mapOf("code" to "SCOPE_FOCUS_CHECK", "event" to event.label, "lens" to lens,
                "line" to ScopeFocusRule.checkLine(event, lens, ok))
            if (ok) DiagnosticsLog.info("scope_focus.check", details) else DiagnosticsLog.warn("scope_focus.check", details)
        }
        val tapExposure = !ScopeFocusRule.tapSetsFocus(s.cameraMode, scopeAtInfinity(s))
        val (ok, line) = ScopeFocusRule.selfCheck(s.cameraMode, want, lens, locked, tapExposure)
        val details = mapOf("code" to "SCOPE_FOCUS_SELF_CHECK", "event" to event.label, "result" to if (ok) "PASS" else "FAIL", "line" to line)
        if (ok) DiagnosticsLog.info("scope_focus.self_check", details) else DiagnosticsLog.error("scope_focus.self_check", details)
    }

    /** The status chip's tap: back to focus at infinity (the ∞ button's path), logged. */
    fun scopeFocusBackToInfinity(source: String) {
        DiagnosticsLog.info("scope_focus.reset", mapOf("source" to source))
        nudgeFocus(null, infinity = true)
    }

    /** A new focus choice (tap, unlock, manual focus, mounting) replaces a lock kept over a pause. */
    private fun forgetPauseLock(why: String) {
        val d = pauseLockedFocus ?: return
        pauseLockedFocus = null; pauseLockCheckDue = false
        DiagnosticsLog.info("focus.pause_lock_ended", mapOf("diopters" to d, "why" to why))
    }

    private fun updateRepeating() {
        val s = session ?: return
        val surface = previewSurface ?: return
        try {
            val videoSurface = (if (recording) video.surface else null) ?: preRoll?.surface
            val b = baseRequest(if (videoSurface != null) CameraDevice.TEMPLATE_RECORD else CameraDevice.TEMPLATE_PREVIEW) ?: return
            // Battery package: while the screen is dark the camera stops drawing the preview nobody sees (the analysis
            // frames, the remote stream and capture carry on). A request needs a target, so without an analysis
            // reader the preview stays.
            val analysis = analysisReader?.surface
            val showPreview = PreviewPower.rendered(screenDarkNow(), videoSurface != null) || analysis == null
            if (showPreview) b.addTarget(surface)
            analysis?.let { b.addTarget(it) }
            if (showPreview != previewInRequest) {
                previewInRequest = showPreview
                val saver = powerSaver.state.value
                DiagnosticsLog.info("battery.preview", mapOf("shown" to showPreview,
                    "why" to if (showPreview) "screen lit" else "screen dark (${if (_state.value.settings.screenOff) "Screen off" else "power saver with the remote watching"})",
                    "saverOn" to saver.on, "remoteWatching" to saver.remoteWatching))
            }
            if (videoSurface != null) {
                b.addTarget(videoSurface)
                // The chosen stabilisation (VideoFormatRules.choose already fell back to what this camera offers):
                // Standard = video stabilisation where offered, else optical; Cinematic = preview stabilisation (API 33).
                when (videoChoice?.stabilization ?: VideoStabilization.OFF) {
                    VideoStabilization.OFF -> b.set(CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE, CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE_OFF)
                    VideoStabilization.STANDARD -> if (videoControls.videoStabOn)
                        b.set(CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE, CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE_ON)
                        else b.set(CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE, CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE_ON)
                    VideoStabilization.CINEMATIC -> b.set(CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE, VideoControls.PREVIEW_STABILIZATION)
                }
            }
            applySaverFrameRate(b)
            applyVideoFrameRate(b)
            s.setRepeatingRequest(b.build(), readoutCallback, handler)
        } catch (e: CameraAccessException) {
            fail("PREVIEW_FAILED", str(R.string.err_preview), e, fatal = false)
        } catch (e: IllegalStateException) {
            DiagnosticsLog.warn("preview.session_closed", mapOf("message" to e.message))
        }
    }

    // ---- Drift arrow (DriftArrow.kt, DriftMeasure.kt; Design/Night-and-Astro.md section 8) ---------------------------

    private val drift = PictureDrift()
    private val driftTracker = DriftArrowTracker()
    private val driftLog = DriftArrowLog()
    private var driftCheckMs = 0L
    private var driftZoom = Float.NaN
    private val driftPrefs = context.getSharedPreferences("drift_arrow", Context.MODE_PRIVATE)
    // Each mode has its own switch (E23 Q3): "on" (Scope, on by default) and "on.noScope" (off by default).
    private val _driftArrowOn = MutableStateFlow(driftPrefs.getBoolean(driftKey(_state.value.settings.cameraMode),
        ScopeModeRules.driftArrowDefault(_state.value.settings.cameraMode)))
    /** ⋯ → Screen and power → Drift arrow (this phone's switch for the current mode, saved, like Grid). */
    val driftArrowOn: StateFlow<Boolean> = _driftArrowOn

    private val tipsPrefs = context.getSharedPreferences("tips", Context.MODE_PRIVATE)
    private val _tipsOn = MutableStateFlow(tipsPrefs.getBoolean("on", true))
    /** ⋯ → Screen and power → Tips (plan E16; this phone's switch, on by default and saved). */
    val tipsOn: StateFlow<Boolean> = _tipsOn
    private val _tipsOff = MutableStateFlow(Tips.off(tipsPrefs.getString("off", "") ?: ""))
    /** The tips turned off one by one from their card ("Don't show this tip"). */
    val tipsOff: StateFlow<Set<Tip>> = _tipsOff

    fun setTips(on: Boolean, source: String) {
        _tipsOn.value = on
        tipsPrefs.edit().putBoolean("on", on).apply()
        DiagnosticsLog.info("tips.switch", mapOf("on" to on, "source" to source, "line" to "tips switched ${if (on) "on" else "off"} (camera phone)"))
    }

    fun turnOffTip(tip: Tip) {
        _tipsOff.value = _tipsOff.value + tip
        tipsPrefs.edit().putString("off", Tips.stored(_tipsOff.value)).apply()
        DiagnosticsLog.info("tips.turned_off", mapOf("tip" to tip.key, "off" to Tips.stored(_tipsOff.value)))
    }

    // ---- Smart suggestions (plan E29, SmartSuggestions.kt, Design/Smart-Suggestions.md) ----------------------------
    // The engine runs on the main thread twice a second, posted from the analysis callback that already runs (the same
    // twice-a-second check as the metering step): no new timer, sensor or frame read. It reads only values kept here.

    private val suggestPrefs = context.getSharedPreferences("suggestions", Context.MODE_PRIVATE)
    private val _suggestionsOn = MutableStateFlow(suggestPrefs.getBoolean(SmartSuggestions.ENABLED_KEY, true))
    /** ⋯ → Screen and power → Tips and suggestions → Suggestions (this phone's switch, on by default and saved). */
    val suggestionsOn: StateFlow<Boolean> = _suggestionsOn
    private val _suggestionsOff = MutableStateFlow(SmartSuggestions.off(suggestPrefs.getString(SmartSuggestions.OFF_KEY, "") ?: ""))
    /** The kinds turned off one by one from the chip's card ("Don't suggest this again"). */
    val suggestionsOff: StateFlow<Set<Suggestion>> = _suggestionsOff
    private val _suggestion = MutableStateFlow<ShownSuggestion?>(null)
    /** The suggestion chip on screen (SuggestionChip.kt), or null. */
    val suggestion: StateFlow<ShownSuggestion?> = _suggestion
    /** Main thread only. */
    private val suggestEngine = SuggestionEngine()
    private var lastSuggestMs = 0L
    /** The last shutter press from a remote, a clicker or the motion trigger (elapsedRealtime): the phone is not held. */
    @Volatile private var lastNotHeldPressMs = 0L
    private var suggestForcedLogged = false
    /**
     * No telescope (operator 2027-01-01; SmartSuggestions.kt NoTelescopeWatch): how long Scope mode has looked like no
     * telescope (main thread), and the ring finder's latest typed reason (analysis thread writes, main reads):
     * elapsedRealtime ms and whether it says "no dark surround".
     */
    private val noTelescopeWatch = NoTelescopeWatch()
    @Volatile private var ringFinderNoTelescope: Pair<Long, Boolean>? = null
    /**
     * The finder's last 10 readings as bits (analysis thread writes, main reads): a telescope counts as seen only at 3
     * circles in 10 readings (iPhone 12, 2027-01-01: a desk gave one stray circle in 58 readings).
     */
    @Volatile private var ringFinderHits = 0
    private val ringFinderConfirmed: Boolean
        get() = Integer.bitCount(ringFinderHits and 0x3FF) >= NoTelescopeWatch.RING_HITS_NEEDED

    /** The master switch; switched back on, every turned-off kind comes back (Design decision 5). */
    fun setSuggestions(on: Boolean, source: String) {
        val was = _suggestionsOn.value
        _suggestionsOn.value = on
        val edit = suggestPrefs.edit().putBoolean(SmartSuggestions.ENABLED_KEY, on)
        val restored = on && !was && _suggestionsOff.value.isNotEmpty()
        if (restored) { _suggestionsOff.value = emptySet(); edit.putString(SmartSuggestions.OFF_KEY, "") }
        edit.apply()
        DiagnosticsLog.info("suggestions.switched", mapOf("on" to on, "source" to source, "restoredTurnedOff" to restored,
            "line" to "smart suggestions switched ${if (on) "on" else "off"} (camera phone)"))
    }

    private fun nowS() = SystemClock.elapsedRealtime() / 1000.0

    /** Analysis thread, every frame: posts one engine step to the main thread twice a second. */
    private fun suggestTickDue(now: Long) {
        if (now - lastSuggestMs < (SmartSuggestions.TICK * 1000).toLong()) return
        lastSuggestMs = now
        mainHandler.post { suggestStep() }
    }

    /** The engine's inputs from what the controller keeps now (Android has no shimmer measure: always null). */
    private fun suggestionInputs(): SuggestionInputs {
        val ui = _state.value
        val s = ui.settings
        val caps = ui.caps
        val manual = s.exposureMode == ExposureMode.MANUAL
        val exposureS = (if (manual) s.exposureNs else ui.readout.exposureNs ?: 16_666_667L) / 1e9
        val iso = when {
            manual && s.isoAuto -> (ui.isoAuto?.photoIso ?: s.iso).toDouble()
            manual -> s.iso.toDouble()
            else -> (ui.readout.iso ?: 100).toDouble()
        }
        val saver = powerSaver.state.value
        val battery = warnings.batteryPercent.takeIf { it >= 0 && !warnings.charging }
        val gyro = motion.reading
        return SuggestionInputs(
            mode = s.shootMode, stackFrames = s.stackFrames, luckyOffered = true,
            autoExposure = !manual, isoAuto = manual && s.isoAuto, exposure = exposureS,
            deviceMaxExposure = (caps?.exposureMaxNs ?: 1_000_000_000L) / 1e9, iso = iso, maxISO = (caps?.isoMax ?: 3200).toDouble(),
            mean = ui.frameStats?.let { Tips.meanBrightness(it.histogram) }, clipped = ui.frameStats?.blownFraction?.toDouble(),
            meteringHighlights = s.metering == MeteringMode.HIGHLIGHTS, bracketOn = s.bracket.isOn,
            zoom = s.zoom.toDouble(), scope = s.cameraMode == CameraMode.SCOPE, ringFound = ui.eyepieceRing != null,
            // Still: the gyroscope under the battery package's still limit, looser in No scope (as the shake dot).
            sensorStill = motion.rotationSpeed < StillScene.ROTATION_STILL * ScopeModeRules.shakeScale(s.cameraMode),
            sensorKnown = gyro, veryShaky = ui.shake == Shake.SHAKING,
            pictureSpeed = imageShiftPxPerS?.toDouble(), shimmer = null,
            remotePressRecent = lastNotHeldPressMs > 0 &&
                SystemClock.elapsedRealtime() - lastNotHeldPressMs < (SmartSuggestions.REMOTE_PRESS_RECENT * 1000).toLong(),
            batteryUnplugged = battery, lowPowerMode = saver.systemSaver, hot = warnings.isHot, powerSaverOn = saver.on,
            mounting = ui.mounting,
            busy = ui.capturing || ui.repeatStatus != null || ui.recordingSince != null || ui.astroRunning ||
                ui.countdown != null || ui.waitingSteady || ui.progress != null || ui.exposing != null,
            unseen = screenDarkNow(),
        )
    }

    /** Main thread: one evaluation of the rules, its events logged and the chip shown or ended. */
    private fun suggestStep() {
        try {
            val ui = _state.value
            if (!ui.ready) return
            val now = nowS()
            if (readyAtMs > 0) suggestEngine.startedAt = readyAtMs / 1000.0
            val real = suggestionInputs()
            var inputs = real
            // No telescope (operator 2027-01-01): the finder's latest typed reason counts only while fresh (1.5 s; it reads
            // twice a second in Scope). Logged whenever counting starts or stops, with why.
            val nowMs = SystemClock.elapsedRealtime()
            val finder = ringFinderNoTelescope?.let { if (nowMs - it.first <= 1500L) it.second else null }
            val wasWhy = noTelescopeWatch.why
            // "Seen": the finder found a circle in 3 of its last 10 readings (one stray circle on a desk is not a telescope).
            val ntReading = noTelescopeWatch.step(now, real.scope, ringFinderConfirmed, real.zoom, real.mean, finder)
            inputs = inputs.copy(noTelescopeFor = ntReading.seconds, noTelescopeShare = ntReading.share)
            if (noTelescopeWatch.why != wasWhy) {
                DiagnosticsLog.info("suggest.no_telescope_watch", mapOf("why" to noTelescopeWatch.why.ifEmpty { "counting" },
                    "line" to "no telescope watch [NO_TELESCOPE_WATCH]: " +
                        (if (noTelescopeWatch.why.isEmpty()) "counting (Scope, no eyepiece circle seen)" else "not counting: ${noTelescopeWatch.why}") +
                        String.format(java.util.Locale.US, "; zoom %.1f×, mean %s, finder %s", real.zoom,
                            real.mean?.let { String.format(java.util.Locale.US, "%.3f", it) } ?: "n/a",
                            finder?.let { if (it) "no dark surround" else "other reason or a ring" } ?: "no fresh reading")))
            }
            // Debug builds: the device test's fixed measurements for one kind (diagFakeSuggestion, iOS -diagFakeSuggestion).
            LaunchFlags.fakeSuggestion?.let { Suggestion.of(it) }?.let { kind ->
                inputs = SmartSuggestions.fakeInputs(kind, inputs)
                if (!suggestForcedLogged) {
                    suggestForcedLogged = true
                    DiagnosticsLog.info("suggest.forced", mapOf("kind" to kind.key,
                        "line" to "SUGGEST_FORCED kind=${kind.key} (diagFakeSuggestion)"))
                }
            }
            var off = _suggestionsOff.value
            // ISO Auto needs manual exposure on this camera; without it the low-light hand-held chip could not act.
            if (ui.caps?.manualExposure == false) off = off + Suggestion.LOW_LIGHT_HANDHELD
            val events = suggestEngine.step(now, inputs, _suggestionsOn.value, off)
            for (e in events) suggestEvent(e)
        } catch (e: Exception) {
            DiagnosticsLog.warn("suggest.step_failed", mapOf("code" to "SUGGEST_STEP_FAILED", "exception" to e.javaClass.simpleName,
                "message" to e.message))
        }
    }

    private fun suggestEvent(e: SuggestionEvent) {
        when (e) {
            is SuggestionEvent.Shown -> {
                val c = e.chip
                DiagnosticsLog.info("suggest.shown", mapOf("kind" to c.kind.key, "action" to c.action.key, "detail" to c.detail,
                    "line" to "SUGGEST_SHOWN kind=${c.kind.key} action=${c.action.key} (camera phone); ${c.detail}"))
                _suggestion.value = c
                // Debug builds: the device test answers by itself (diagSuggestionAnswer accept / dismiss / neverAgain).
                LaunchFlags.fakeSuggestionAnswer?.let { SuggestionAnswer.of(it) }?.let { a ->
                    mainHandler.postDelayed({ answerSuggestion(a, c.kind, "diagSuggestionAnswer") }, 1_000)
                }
            }
            is SuggestionEvent.Ended -> {
                logSuggestAnswer(e)
                if (_suggestion.value?.at == e.chip.at) _suggestion.value = null
            }
            is SuggestionEvent.Suppressed -> DiagnosticsLog.info("suggest.suppressed", mapOf("kind" to (e.kind?.key ?: "any"),
                "reason" to e.reason, "detail" to e.detail,
                "line" to "SUGGEST_SUPPRESSED kind=${e.kind?.key ?: "any"} reason=${e.reason}; ${e.detail}"))
        }
    }

    private fun logSuggestAnswer(e: SuggestionEvent.Ended) {
        DiagnosticsLog.info("suggest.answer", mapOf("kind" to e.chip.kind.key, "answer" to e.answer.key,
            "after_s" to String.format(java.util.Locale.US, "%.1f", e.after),
            "line" to String.format(java.util.Locale.US, "SUGGEST_ANSWER kind=%s answer=%s after %.1f s (camera phone)",
                e.chip.kind.key, e.answer.key, e.after)))
    }

    /**
     * The chip's buttons (main thread): accept carries out the action through the ordinary functions (logged by them,
     * source "suggestion"), dismiss keeps the kind quiet for the session in this mode, neverAgain turns it off for good.
     */
    fun answerSuggestion(answer: SuggestionAnswer, kind: Suggestion, source: String = "chip") {
        val ended = suggestEngine.answer(answer, kind, nowS()) ?: run {
            DiagnosticsLog.info("suggest.answer_late", mapOf("kind" to kind.key, "answer" to answer.key, "source" to source))
            return
        }
        logSuggestAnswer(ended)
        _suggestion.value = null
        when (answer) {
            SuggestionAnswer.ACCEPT -> applySuggestion(ended.chip)
            SuggestionAnswer.NEVER_AGAIN -> {
                _suggestionsOff.value = _suggestionsOff.value + kind
                suggestPrefs.edit().putString(SmartSuggestions.OFF_KEY, SmartSuggestions.stored(_suggestionsOff.value)).apply()
                DiagnosticsLog.info("suggestion.turned_off", mapOf("kind" to kind.key, "off" to SmartSuggestions.stored(_suggestionsOff.value),
                    "line" to "suggestion turned off: ${kind.key}; off now: ${SmartSuggestions.stored(_suggestionsOff.value)}"))
            }
            else -> {}
        }
    }

    /** Main thread: the chip on screen ends without an answer (the camera closed). */
    private fun endSuggestionChip(why: String) {
        val chip = _suggestion.value ?: return
        suggestEngine.answer(SuggestionAnswer.EXCLUDED, chip.kind, nowS())?.let { logSuggestAnswer(it) }
        DiagnosticsLog.info("suggest.chip_ended", mapOf("kind" to chip.kind.key, "why" to why))
        _suggestion.value = null
    }

    private fun applySuggestion(chip: ShownSuggestion) {
        val src = "suggestion"
        DiagnosticsLog.info("suggest.apply", mapOf("kind" to chip.kind.key, "action" to chip.action.key, "source" to src))
        aspectSource = src   // "asked by" in the metering, bracket and settings lines
        try {
            when (chip.action) {
                SuggestionAction.POWER_SAVER -> powerSaver.setOn(true, src)
                SuggestionAction.BURST -> updateSettings { it.copy(shootMode = ShootMode.BURST) }
                SuggestionAction.STACK -> updateSettings { it.copy(shootMode = ShootMode.STACK) }
                SuggestionAction.LONG_STACK -> updateSettings { it.copy(shootMode = ShootMode.STACK, stackFrames = SmartSuggestions.LONG_STACK_FRAMES) }
                SuggestionAction.LUCKY -> updateSettings { it.copy(shootMode = ShootMode.LUCKY) }
                // Manual shutter at the suggested speed with ISO Auto (its ceiling as the person set it).
                SuggestionAction.ISO_AUTO -> {
                    val ns = ((chip.shutter ?: SmartSuggestions.DEFAULT_HANDHELD) * 1e9).toLong()
                    updateSettings { it.copy(exposureMode = ExposureMode.MANUAL, isoAuto = true, exposureNs = ns) }
                }
                SuggestionAction.PROTECT_HIGHLIGHTS -> updateSettings { it.copy(metering = MeteringMode.HIGHLIGHTS) }
                SuggestionAction.BRACKET -> updateSettings { it.copy(bracketShots = 3, bracketStepThirds = 3) }
                // No telescope: the ordinary Scope / No scope switch (logged and refused by it like any switch).
                SuggestionAction.NO_SCOPE -> setCameraMode(CameraMode.NO_SCOPE, src)
            }
        } finally { aspectSource = null }
    }

    private val flipPrefs = context.getSharedPreferences("flip", Context.MODE_PRIVATE)
    private val _flip = MutableStateFlow(FlipMode.of(flipPrefs.getString("mode", null)).also { FlipMode.current = it })
    /** ⋯ → Screen and power → Flip picture (plan E13, FlipMode.kt; this phone's choice, saved). */
    val flip: StateFlow<FlipMode> = _flip

    fun setFlip(mode: FlipMode, source: String) {
        val old = _flip.value
        if (old == mode) return
        // Not mid-run (as the iPhone): photos taken or still being saved, a video, Repeat, Lucky, a long stack or dark
        // frames would otherwise mix two flips (review E13 2026-12-27).
        val busy = flipBusyReason()
        if (busy != null) {
            DiagnosticsLog.warn("flip.refused", mapOf("to" to mode.key, "source" to source, "why" to busy,
                "line" to "flip: change to ${mode.key} refused while $busy (asked by $source)"))
            _state.update { it.copy(message = str(R.string.flip_refused)) }
            return
        }
        _flip.value = mode
        FlipMode.current = mode
        flipPrefs.edit().putString("mode", mode.key).apply()
        DiagnosticsLog.info("flip.mode", mapOf("from" to old.key, "to" to mode.key, "source" to source,
            "line" to "flip: picture ${old.key} -> ${mode.key} (asked by $source); preview and overlays by view transform, photos by EXIF orientation, no pixel cost"))
    }

    /** Why the flip can't change now (null: it can). */
    private fun flipBusyReason(): String? {
        val st = _state.value
        return FlipMode.busyReason(recording = recording, capturing = st.capturing, pendingSaves = st.pendingSaves,
            repeating = repeatRun != null, countdown = st.countdown != null || st.waitingSteady,
            astro = lucky != null || longRun != null || darkCollect != null || st.progress != null)
    }

    fun setDriftArrow(on: Boolean, source: String) {
        _driftArrowOn.value = on
        val mode = cameraMode
        driftPrefs.edit().putBoolean(driftKey(mode), on).apply()
        DiagnosticsLog.info("drift_arrow.switch", mapOf("on" to on, "source" to source, "mode" to mode.logName,
            "line" to "drift arrow switched ${if (on) "on" else "off"} in ${mode.logName} (camera phone)"))
    }

    /** Analysis thread: one picture match; once a second the arrow's state (logged whether or not it is shown). */
    private fun driftFrame(match: FloatArray, detailed: Boolean, dtS: Float, nowMs: Long, caps: CameraCaps, swZoom: Float) {
        val zoom = _state.value.settings.zoom
        // A zoom change starts the measurement again (the subject is re-centred, the scale changed).
        if (zoom != driftZoom) { driftZoom = zoom; drift.reset(); driftTracker.reset() }
        val (vx, vy) = DriftMeasure.uprightVelocity(match[0], match[1], dtS, caps.sensorOrientation, FrameAnalyzer.MOTION_GRID_W,
            FrameAnalyzer.MOTION_GRID_H, caps.jpegSize.width, caps.jpegSize.height, swZoom)
        drift.add(nowMs / 1000.0, vx, vy, measurable = detailed, jumped = match[2] > 0f)
        if (nowMs - driftCheckMs < 1000) return
        driftCheckMs = nowMs
        val field = DriftMeasure.field(caps.jpegSize.width, caps.jpegSize.height, caps.sensorOrientation, frameRing, swZoom)
        val reading = drift.reading()
        val status = driftTracker.update(reading, nowMs / 1000.0, field)
        driftLog.line(status, nowMs / 1000.0)?.let { line ->
            DiagnosticsLog.info("drift_arrow.state", mapOf("line" to line, "spread" to reading?.spread,
                "eyepieceCircle" to (field.circle != null)))
        }
        val shown = status.reading
        if (shown != _state.value.driftArrow) _state.update { it.copy(driftArrow = shown) }
    }

    /** The camera (re)started: the measurement starts again. */
    private fun resetDrift() {
        drift.reset(); driftTracker.reset(); driftZoom = Float.NaN
        if (_state.value.driftArrow != null) _state.update { it.copy(driftArrow = null) }
    }

    // ---- Field power saver on the camera (PowerSaverPolicy.kt; the iPhone's feat/powersaver) --------------------------

    /** The cap the repeating request has now (logged when it changes). */
    @Volatile private var saverCapApplied = false
    private var saverRangeLogged: String? = null

    /** Something that needs the camera's full rate: a shot, a recording, Repeat, or a mode that uses the live frames. */
    private fun busyForSaver(): Boolean {
        val ui = _state.value
        return recording || repeatRun != null || lucky != null || longRun != null || hsFrames != null || collector != null ||
            darkCollect != null || ui.capturing || ui.countdown != null || ui.waitingSteady || ui.settings.preCaptureS > 0f ||
            ui.settings.shootMode == ShootMode.VIDEO
    }

    private fun saverCapNow(): Boolean = PowerSaverPolicy.idleCap(powerSaver.state.value.on, busyForSaver())

    /** The phone's screen is dark now: Screen off, or the power saver while the browser watches (FieldPowerRules). */
    private fun screenDarkNow(): Boolean {
        val saver = powerSaver.state.value
        return FieldPowerRules.screenDark(_state.value.settings.screenOff, saver.on, saver.remoteWatching)
    }

    /** The saver, the remote or Screen off changed: drop or restore the preview. */
    private fun onScreenDarkChanged() {
        lastRemoteWatching = powerSaver.state.value.remoteWatching
        handler?.post { updateRepeating() }
        mainHandler.post { updateLevel("screen dark changed") }
    }

    /**
     * The browser remote's connection, once a second from RemoteControl (review 2026-12-27): only a real disconnect
     * wakes a Screen off it was watching through; a hidden tab (still connected, no longer asking for frames) does not.
     */
    fun remoteConnectionChanged(connected: Boolean) {
        val was = lastRemoteConnected
        lastRemoteConnected = connected
        if (RemoteWatch.wakeScreenOff(was, connected, _state.value.settings.screenOff)) {
            DiagnosticsLog.info("battery.screen_wake", mapOf("why" to "the browser remote disconnected"))
            updateSettings { it.copy(screenOff = false) }
        }
    }

    /**
     * In Video mode (and while recording) the frame rate is exact (Design/Video-Settings.md decision 5): the AE target
     * range [fps, fps] where offered, and with manual exposure a frame duration of 1/fps and a shutter at most 1/fps
     * (said once: "Shutter 1/30 s for 30 fps video"). The power saver's cap never applies here (busyForSaver).
     */
    private fun applyVideoFrameRate(b: CaptureRequest.Builder) {
        val st = _state.value
        if (!recording && st.settings.shootMode != ShootMode.VIDEO) return
        val fps = videoChoice?.fps ?: videoControls.offered.value?.used?.fps ?: return
        val caps = hwCaps ?: st.caps
        val s = st.settings
        if (s.exposureMode == ExposureMode.MANUAL && caps?.manualExposure == true) {
            val frameNs = 1_000_000_000L / fps
            val clamped = VideoFormatRules.shutterForRecording(s.exposureNs / 1e9, fps)
            b.set(CaptureRequest.SENSOR_FRAME_DURATION, frameNs)
            if (clamped != null) {
                b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, frameNs)
                if (recording && !shutterClampSaid) {
                    shutterClampSaid = true
                    DiagnosticsLog.info("video.exposure", mapOf("code" to "VIDEO_EXPOSURE", "line" to String.format(java.util.Locale.US,
                        "video exposure held [VIDEO_EXPOSURE]: shutter %.4f s shortened to 1/%d s for %d fps", s.exposureNs / 1e9, fps, fps)))
                    _state.update { it.copy(message = str(R.string.video_shutter_clamped, fps, fps)) }
                }
            }
        } else {
            val r = VideoCandidates.aeRange(videoControls.aeRanges, fps)
            b.set(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, android.util.Range(r.first, r.second))
        }
    }

    /** The repeating request at 15 fps while the saver is on and nothing is being taken, else the camera's own rate. */
    private fun applySaverFrameRate(b: CaptureRequest.Builder) {
        val capped = saverCapNow()
        val caps = hwCaps ?: _state.value.caps
        val s = _state.value.settings
        val still = capped && pictureStill
        val range = PowerSaverPolicy.cameraFpsRange(caps?.fpsRanges ?: emptyList(), capped, still)
        val priorityMode = caps != null && isoAutoPath(s, caps) == SlowShutterRules.AutoIsoPath.PRIORITY_MODE
        if (s.exposureMode == ExposureMode.MANUAL && caps?.manualExposure == true && !priorityMode) {
            // The live view's own shutter (≤ 1/15 s with a slow photo shutter, J3), not the photo's.
            val liveNs = liveNs(liveExposure(s, caps), caps)
            val normal = maxOf(liveNs, 33_333_333L)
            b.set(CaptureRequest.SENSOR_FRAME_DURATION, PowerSaverPolicy.frameDurationNs(liveNs, normal, capped, still))
        } else if (range != null) {
            b.set(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, android.util.Range(range.first, range.second))
        }
        saverCapApplied = capped
        val text = when {
            !capped -> "full rate"
            s.exposureMode == ExposureMode.MANUAL && !priorityMode ->
                "frame duration ≥ 1/${if (still) PowerSaverPolicy.STILL_CAMERA_FPS else PowerSaverPolicy.IDLE_CAMERA_FPS} s (manual exposure${if (still) ", picture still" else ""})"
            range != null -> "AE target ${range.first}-${range.second} fps${if (still) " (picture still 10 s)" else ""}"
            else -> "no range at or under ${PowerSaverPolicy.IDLE_CAMERA_FPS} fps offered: full rate"
        }
        if (text != saverRangeLogged) {
            saverRangeLogged = text
            DiagnosticsLog.info("power_saver.camera_rate", mapOf("capped" to capped, "rate" to text, "saverOn" to powerSaver.state.value.on,
                "busy" to busyForSaver(), "offered" to caps?.fpsRanges?.joinToString { "${it.first}-${it.second}" }))
        }
    }

    init {
        // The saver's switch reaches the camera's frame rate and the motion sensor at once.
        powerSaver.onCameraChange = { on ->
            motion.setRate(PowerSaverPolicy.motionHz(on), if (on) "field power saver on" else "field power saver off")
            handler?.post { updateRepeating() }
        }
        // Battery package: a dark screen drops the preview from the camera's request (and the browser leaving wakes it).
        powerSaver.onScreenDarkChange = { onScreenDarkChanged() }
        // Automatic (build 11): an automatic switch says so on the camera screen (the log line is FieldPowerSaver's).
        powerSaver.onNotice = { on, systemSaver, percent ->
            val text = when {
                on && systemSaver -> str(R.string.power_auto_on_system)
                on -> str(R.string.power_auto_on, percent ?: 0)   // Automatic is on only while unplugged, so percent is known
                percent == null -> str(R.string.power_auto_off_charging)
                else -> str(R.string.power_auto_off)
            }
            _state.update { it.copy(message = text) }
        }
        motion.setRate(PowerSaverPolicy.motionHz(powerSaver.state.value.on), "start")
    }

    // ---- photo -----------------------------------------------------------------------------------

    // Burst / Stack: frames collected as they arrive, then processed together on the save thread.
    private var collector: MutableList<CapturedFrame>? = null
    private var collectTarget = 0
    private var collectMode = ShootMode.SINGLE
    // Phone rotation at the start of each exposure, in capture order (paired with the JPEGs as they arrive).
    private val startRotations = java.util.ArrayDeque<Float>()
    @Volatile private var lastShotMoved = false
    @Volatile private var rawSkippedForZoom = false
    /** J15: this Single's RAW is the whole sensor while zoomed in Scope (said on screen); RAW refused for storage. */
    @Volatile private var rawWholeSensorZoomed = false
    @Volatile private var rawSkippedStorage = false
    /** J15: this Stack saves a 16-bit TIFF too (RAW on, storage allowing), decided at the press. */
    @Volatile private var stackTiffAtPress = false
    /** The RAW was skipped in No scope (the screen says so in the iPhone's words). */
    @Volatile private var rawSkippedNoScope = false
    /** Build 13: this Single is taken at Full resolution; Full refused for storage; its RAW not taken because of Full. */
    @Volatile private var fullAtPress = false
    @Volatile private var fullStorageLow = false
    @Volatile private var rawSkippedFull = false
    /** Build 13: why this Burst (RAW on) goes without RAW, said when it is saved; null when it has RAW or RAW is off. */
    @Volatile private var burstRawNotice: BurstRawRule.Notice? = null

    // Shutter delay (shot.timing, ShutterTiming.kt): the press, and the still shot in flight with its timestamps.
    // [immediate]: timer off and no Repeat, so the photo should follow the press at once. [picture]: the adjustments read at
    // the press (a queued press, PressQueue.kt); null: read when the photo is taken (timer, Steady, Repeat, trigger).
    private class PressMark(val source: String, val ns: Long, val immediate: Boolean, val picture: Adjustments? = null)
    @Volatile private var pendingPress: PressMark? = null
    /** Timer-off photo presses waiting for the camera thread, each with its own picture adjustments (build 13). */
    private val pressQueue = PressQueue()
    @Volatile private var drainRetryScheduled = false
    /** The picture adjustments of the shot being taken (read at the press or at the shot), used when its photos are saved. */
    @Volatile private var shotPicture: Adjustments? = null
    /** Shots since launch, for the shot.picture line (the iPhone's "shot N"). */
    private var pictureShotCount = 0L
    /** This Single takes a RAW (for the save limit: a photo with RAW counts 2); Single saves with RAW still running. */
    @Volatile private var singleRawAtShot = false
    private val savingRaw = java.util.concurrent.atomic.AtomicInteger(0)
    private class ShotClock(val source: String, val mode: ShootMode, val reference: String, val refNs: Long, val zsl: Boolean,
                            val zslOff: String?, val exposureMode: String, val timestampSource: Int?) {
        @Volatile var sensorNs: Long? = null
        @Volatile var startedNs: Long? = null
        @Volatile var zslResult: Boolean? = null
        /** When CameraCaptureSession.capture was called, and when the quick preview was on the thumbnail. */
        @Volatile var askedNs: Long? = null
        @Volatile var previewNs: Long? = null
    }
    @Volatile private var shotClock: ShotClock? = null

    /** Logs shot.timing for a still shot once its photo is saved (on the save thread). */
    private fun logShotTiming(c: ShotClock?, savedNs: Long?) {
        c ?: return
        val details = ShutterTiming.event(c.source, c.mode.name, c.reference, c.refNs, c.sensorNs, c.timestampSource, c.startedNs,
            savedNs, c.zsl, c.zslOff, c.zslResult, c.exposureMode, askedNs = c.askedNs, previewNs = c.previewNs)
        ShutterTiming.last = details
        DiagnosticsLog.info("shot.timing", details)
    }

    // Shutter sound (RegionShutterSound, R4): silent, except where the region requires the sound (Android 13+).
    private val regionSound: android.media.MediaActionSound? by lazy {
        val must = android.os.Build.VERSION.SDK_INT >= RegionShutterSound.FIRST_SDK && android.media.MediaActionSound.mustPlayShutterSound()
        val plays = RegionShutterSound.plays(android.os.Build.VERSION.SDK_INT, must)
        DiagnosticsLog.info("shutter.sound", mapOf("plays" to plays, "regionRequires" to must, "sdk" to android.os.Build.VERSION.SDK_INT,
            "line" to if (plays) "shutter sound: played for every photo (required in this region)" else "shutter sound: off (photos are silent)"))
        if (plays) android.media.MediaActionSound().apply { load(android.media.MediaActionSound.SHUTTER_CLICK) } else null
    }

    // Quick preview (QuickPreview.kt, J5): decoded on its own thread, never the camera's or the save thread.
    private val previewer = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-preview") }
    private val previewCount = java.util.concurrent.atomic.AtomicInteger(0)

    /** Shows the Single photo's [bytes] on the thumbnail at once (preview number [seq]); logs shot.preview with its times. */
    private fun showQuickPreview(bytes: ByteArray, clock: ShotClock?, seq: Int) {
        previewer.execute {
            val t0 = SystemClock.elapsedRealtimeNanos()
            val decoded = try {
                QuickPreview.decode(bytes)
            } catch (e: Throwable) {   // includes OutOfMemoryError: the photo is still saved; only its early thumbnail is lost
                DiagnosticsLog.warn("shot.preview_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
                null
            }
            if (decoded == null) {
                DiagnosticsLog.warn("shot.preview_failed", mapOf("why" to "JPEG not decodable", "bytes" to bytes.size))
                return@execute
            }
            val now = SystemClock.elapsedRealtimeNanos()
            clock?.previewNs = now
            _state.update { if (seq > it.quickPreviewSeq) it.copy(quickPreview = decoded.first, quickPreviewSeq = seq) else it }
            DiagnosticsLog.info("shot.preview", mapOf("how" to decoded.second, "px" to "${decoded.first.width}x${decoded.first.height}",
                "decodeMs" to ShutterTiming.ms(t0, now), "pressToPreviewMs" to clock?.let { ShutterTiming.ms(it.refNs, now) }))
        }
    }

    /** Camera shots since launch, for the PHOTO_QUALITY line's capture number. */
    private var photoQualityCount = 0L

    /** One line per camera shot (PHOTO_QUALITY, the iPhone's code): what was asked of the camera and what the app does after. */
    /**
     * Full resolution: the focus and metering regions baseRequest set (in the active array's coordinates) moved into the
     * maximum-resolution active array's (a request in that pixel mode reads them there). Without that array's size the
     * regions are removed (the camera then uses its whole frame; focus has already settled on the live picture).
     */
    private fun scaleRegionsToMaxRes(b: CaptureRequest.Builder, caps: CameraCaps) {
        val sx = if (caps.activeWidth > 0) caps.maxResActiveWidth.toDouble() / caps.activeWidth else 0.0
        val sy = if (caps.activeHeight > 0) caps.maxResActiveHeight.toDouble() / caps.activeHeight else 0.0
        for (key in listOf(CaptureRequest.CONTROL_AF_REGIONS, CaptureRequest.CONTROL_AE_REGIONS)) {
            val regions = b.get(key) ?: continue
            if (sx <= 0.0 || sy <= 0.0) { b.set(key, null); continue }
            b.set(key, regions.map { r ->
                MeteringRectangle((r.x * sx).toInt(), (r.y * sy).toInt(), (r.width * sx).toInt().coerceAtLeast(1),
                    (r.height * sy).toInt().coerceAtLeast(1), r.meteringWeight)
            }.toTypedArray())
        }
    }

    private fun logPhotoQuality(st: CameraSettings, caps: CameraCaps, kind: String, plan: PhotoQuality.Plan, raw: Boolean,
                                slowestNs: Long?, zsl: String, fullSize: Size? = null) {
        val live = plan.why == "live frames"
        fun mode(offered: Boolean) = when (plan.processing) {
            "FAST" -> "FAST"
            "HIGH_QUALITY" -> if (offered) "HIGH_QUALITY" else "template (HIGH_QUALITY not offered)"
            else -> if (live) "live" else "template"
        }
        val exposure = when {
            st.exposureMode == ExposureMode.MANUAL && caps.manualExposure ->
                "manual ISO ${photoIso(st).roundToInt()}${if (st.isoAuto) " (ISO Auto)" else ""} ${CameraMath.shutterText(st.exposureNs)}"
            slowestNs != null -> "auto, slowest 1/${Math.round(1e9 / slowestNs.coerceAtLeast(1))} (ISO raised)"
            else -> "auto EV ${st.evIndex}" + if (_state.value.aeLocked) " locked" else ""
        }
        val size = if (live) caps.analysisSize else fullSize ?: caps.jpegSize
        val line = PhotoQuality.line(++photoQualityCount, st.cameraMode, kind, plan, if (live) "live frames" else "STILL_CAPTURE",
            mode(caps.nrHighQuality), mode(caps.edgeHighQuality), zsl, size.width, size.height,
            shotScope.lens.key, st.zoom, caps.zoomKind.name.lowercase(java.util.Locale.US), exposure, raw,
            st.adjustments.isNeutral, caps.zoomKind == ZoomKind.SOFTWARE && st.zoom > 1.01f)
        DiagnosticsLog.info("photo.quality", mapOf("code" to "PHOTO_QUALITY", "mode" to st.cameraMode.key, "kind" to kind,
            "prioritization" to plan.prioritization.word, "line" to line))
    }

    private fun takePhoto() {
        val nowNs = SystemClock.elapsedRealtimeNanos()
        val press = pendingPress.also { pendingPress = null }
        // The last guard: reaching it while mounting means a path above missed its check (logged as an error).
        if (mountingFlag) {
            DiagnosticsLog.error("mounting.capture_blocked", mapOf("code" to "MOUNTING_CAPTURE_BLOCKED",
                "line" to MountingLog.blocked(MountingPath.Photo, CaptureSource.UNKNOWN, "a capture path above did not check mounting mode")))
            return
        }
        val s = session ?: return
        val reader = jpegReader ?: return
        val caps = hwCaps ?: _state.value.caps ?: return
        val st = _state.value.settings
        if (st.shootMode == ShootMode.VIDEO) { startVideo(); return }
        val mode = st.shootMode
        // The picture adjustments this shot is saved with: the press's for a queued press (build 13, iPhone pictureAtPress),
        // otherwise those in force now (timer, Steady, Repeat, motion trigger: the photo is taken now). Read here once and
        // used by every save of this shot (onJpeg, Burst/Stack, bracket, pre-capture), never again when the photo arrives.
        val atPress = press?.picture
        val picture = atPress ?: st.adjustments
        shotPicture = picture
        // A queued press's pre-capture window ends at the press (iPhone preCaptureTake), not when its capture runs.
        val pressMs = if (atPress != null && press != null) press.ns / 1_000_000L else null
        DiagnosticsLog.info("shot.picture", mapOf("code" to "PICTURE_AT_PRESS", "source" to (press?.source ?: "auto"),
            "atPress" to (atPress != null), "picture" to PressQueue.pictureText(picture),
            "line" to PressQueue.shotLine(++pictureShotCount, mode.name.lowercase(java.util.Locale.US), picture, atPress != null)))
        if (atPress != null && press != null) PressQueue.changedLine(atPress, st.adjustments, (nowNs - press.ns) / 1_000_000L)?.let {
            DiagnosticsLog.info("shot.picture_changed", mapOf("code" to "PICTURE_AT_PRESS", "source" to press.source,
                "atPress" to PressQueue.pictureText(atPress), "now" to PressQueue.pictureText(st.adjustments), "line" to it))
        }
        // Where and which way at the press: every photo of this shot (and its RAW, pre-capture frames) carries it.
        // Review 2026-12-27: the cool-down is checked again here, where every path arrives (shutter, timer, Steady,
        // Repeat, motion trigger), not only at the shutter's countdown.
        val isRun = mode == ShootMode.LUCKY || (mode == ShootMode.STACK && st.stackFrames > Stacker.FRAMES)
        if (isRun) {
            when (val start = CoolDown.atRunStart(phoneWarm, lastRunEndMs, SystemClock.elapsedRealtime(), coolDownPending)) {
                is CoolDown.Start.AlreadyWaiting -> {
                    DiagnosticsLog.info("battery.cool_down", mapOf("line" to "run asked for while one already waits out the cool-down: dropped"))
                    return
                }
                is CoolDown.Start.Wait -> {
                    val h = handler ?: return
                    coolDownPending = true
                    val coolS = ((start.ms + 999) / 1000).toInt()
                    DiagnosticsLog.info("battery.cool_down", mapOf("waitS" to coolS, "at" to "run start",
                        "line" to "phone warm: the run starts in $coolS s (last run ended ${(SystemClock.elapsedRealtime() - (lastRunEndMs ?: 0L)) / 1000} s ago)"))
                    _state.update { it.copy(message = str(R.string.cool_down_wait, coolS)) }
                    h.postDelayed({ coolDownPending = false; if (handler === h) takePhoto() }, start.ms)
                    return
                }
                is CoolDown.Start.Now -> {}
            }
        }
        shotGeo = snapshotGeo("photo")
        shotFlip = _flip.value
        shotScope = scopeNow()
        // Photos' aspect ratio at the press (never read at save time); a Repeat series keeps its first press's, so its
        // photos are all one size (star trails) and a moving eyepiece circle does not shift the series' crop.
        val series = repeatRun
        // Build 13 phone hold: read at the press (Scope from the calibration, No scope horizon level) and fixed for the
        // whole shot or run; a Repeat series keeps its first press's (one shape for its timelapse and star trails).
        val shotName = mode.name.lowercase(java.util.Locale.US)
        if (series == null) holdAtPress(shotName, caps)
        else shotHold = series.hold ?: holdAtPress("repeat series", caps).also { series.hold = it }
        shotCrop = if (series == null) aspectCropAtPress(shotName)
            else { if (!series.cropTaken) { series.crop = aspectCropAtPress("repeat series"); series.cropTaken = true }; series.crop }
        // Slow shutter J3: a manual shutter slower than 1/15 s is taken as its own still at the press (the live view stays
        // at 1/15 s or faster); beyond the camera's longest, a Single is a Long exposure (frames at that longest, averaged)
        // and each Burst / Stack frame is taken at that longest with its ISO raised.
        val plan = stillPlan(st, caps)
        val liveNow = if (st.exposureMode == ExposureMode.MANUAL && caps.manualExposure) liveExposure(st, caps) else null
        if (mode == ShootMode.LUCKY) {
            if (liveNow?.split == true) DiagnosticsLog.info("slow_shutter.press", mapOf("code" to "SLOW_SHUTTER", "mode" to mode.name,
                "line" to "[SLOW_SHUTTER] Lucky uses live frames: live view ${SlowShutterRules.secondsText(liveNow.duration)} s ISO ${liveNow.iso.roundToInt()}, not the photo's ${SlowShutterRules.secondsText(st.exposureNs / 1e9)} s"))
            startLucky(); return
        }
        if (plan !is SlowShutterRules.Still.LiveExposure && liveNow != null && !(mode == ShootMode.BURST && st.highSpeedBurst)) {
            DiagnosticsLog.info("slow_shutter.press", mapOf("code" to "SLOW_SHUTTER", "mode" to mode.name,
                "line" to SlowShutterRules.pressLine(st.exposureNs / 1e9, photoIso(st), plan, liveNow) +
                    if (plan is SlowShutterRules.Still.Stack && mode != ShootMode.SINGLE) " (${mode.name.lowercase(java.util.Locale.US)}: each frame at the camera's longest)" else ""))
        }
        // Full resolution chosen but this Single is a Long exposure or a bracket: taken at Standard, logged (build 13).
        val longExposure = mode == ShootMode.SINGLE && plan is SlowShutterRules.Still.Stack
        if (mode == ShootMode.SINGLE && (longExposure || st.bracket.isOn) && caps.fullPhoto != null && _photoResolution.value == PhotoResolution.FULL) {
            val why = FullResolutionRule.decide(true, PhotoResolution.FULL, RawShot.SINGLE, false, st.bracket.isOn, longExposure, fullInSession, true)
            DiagnosticsLog.info("photo.resolution_shot", mapOf("code" to "PHOTO_RESOLUTION", "line" to FullResolutionRule.captureLine(why,
                null, PixelSize(caps.jpegSize.width, caps.jpegSize.height), st.zoom.toDouble())))
        }
        if (mode == ShootMode.STACK && st.stackFrames > Stacker.FRAMES) { startLongStack(stillFrame(plan, caps)); return }
        if (mode == ShootMode.SINGLE && plan is SlowShutterRules.Still.Stack) { startLongExposure(plan, st.exposureNs / 1e9, caps); return }
        // Exposure bracketing (Bracketing.kt): a Single drive option; its photos are taken and saved by takeBracket. After
        // the Long exposure: a shutter past the camera's longest cannot be bracketed.
        if (mode == ShootMode.SINGLE && st.bracket.isOn) {
            if (st.preCaptureS > 0f) savePreCapture(caps)
            takeBracket(s, reader, caps, st)
            return
        }
        // Focus bracket (FocusBracket.kt, E14): a Single drive option too. A camera that cannot hold a lens distance (fixed
        // focus, no manual sensor control), or a lens that did not reach the first position, takes one normal photo instead.
        if (mode == ShootMode.SINGLE && st.bracket.isFocusOn) {
            val refusedBefore = focusBracketFallback.also { focusBracketFallback = null }
            val why = refusedBefore ?: FocusBracket.unsupportedReason(caps.minFocusDiopters, caps.manualFocus)
            if (why == null) {
                if (st.preCaptureS > 0f) savePreCapture(caps)
                takeFocusBracket(s, reader, caps, st)
                return
            }
            DiagnosticsLog.warn("focus_bracket.unsupported", mapOf("code" to "FOCUS_BRACKET", "camera" to caps.cameraId, "why" to why,
                "line" to "focus bracket: this camera cannot focus-bracket ($why), one normal photo taken [FOCUS_BRACKET]"))
            _state.update { it.copy(message = str(R.string.focus_bracket_unsupported)) }
            focusFallbackNote = true
        }
        val slowFrame = stillFrame(plan, caps)
        val count = when (mode) { ShootMode.BURST -> st.burst.shots; ShootMode.STACK -> Stacker.FRAMES; else -> 1 }
        // RAW too (J15, RawAndResolution.kt, the iPhone's rules): Single and Repeat at 1x, and zoomed in Scope (the zoom
        // stays on the main lens there and Camera2's RAW_SENSOR is always the whole sensor, so the same capture carries
        // it); never off 1x in No scope: below 1x No scope is on the ultra wide, whose RAW the DNG would label with the
        // main lens's calibration (RawSaver writes the logical camera's characteristics). Burst (build 13): every frame of
        // a burst of up to 10 carries its RAW (BurstRawRule); Stack saves a 16-bit TIFF.
        val raw = rawReader?.takeIf { rawInSession }
        val rawShot = when (mode) {
            ShootMode.SINGLE -> if (repeatRun != null) RawShot.REPEAT_SINGLE else RawShot.SINGLE
            ShootMode.BURST -> RawShot.BURST
            ShootMode.STACK -> RawShot.STACK
            else -> RawShot.VIDEO
        }
        val free = runCatching { android.os.StatFs(context.filesDir.path).availableBytes }.getOrNull()
        // Full resolution (build 13, FullResolutionRule): Single at 1x in the maximum-resolution mode, without RAW.
        val full = caps.fullPhoto
        val zoomed = !RawRule.allowed(st.zoom)
        val fullWhy = if (mode == ShootMode.SINGLE && full != null) FullResolutionRule.decide(true, _photoResolution.value, rawShot, zoomed,
            bracket = false, longExposure = false, inSession = fullInSession && fullReader != null,
            storageOk = LargeFileGuard.allows(free, LargeFileGuard.estimate(null, 0, fullPhotoPixels = full.width * full.height))) else null
        val useFull = fullWhy == FullResolutionRule.Why.FULL
        if (fullWhy != null) {
            val line = FullResolutionRule.captureLine(fullWhy, full?.let { PixelSize(it.width, it.height) },
                PixelSize(caps.jpegSize.width, caps.jpegSize.height), st.zoom.toDouble())
            if (fullWhy == FullResolutionRule.Why.LOW_STORAGE || fullWhy == FullResolutionRule.Why.NOT_IN_SESSION)
                DiagnosticsLog.warn("photo.resolution_shot", mapOf("code" to "PHOTO_RESOLUTION", "free" to free, "line" to line))
            else DiagnosticsLog.info("photo.resolution_shot", mapOf("code" to "PHOTO_RESOLUTION", "line" to line))
        }
        fullAtPress = useFull
        fullStorageLow = fullWhy == FullResolutionRule.Why.LOW_STORAGE
        var rawPlan = RawPlanRule.plan(rawShot, st.raw, RawKind.BAYER, raw != null, false, zoomed,
            st.cameraMode == CameraMode.NO_SCOPE, if (mode == ShootMode.BURST) count else 0)
        // High-speed burst frames come from the live stream: no RAW there (as the iPhone's "No RAW in burst" for live frames).
        if (mode == ShootMode.BURST && st.highSpeedBurst && rawPlan.takesRaw) rawPlan = RawPlanRule.Plan(skipped = RawPlanRule.Skip.MODE)
        if (rawPlan.takesRaw || rawPlan.stackTiff) {
            val px = caps.rawSize?.let { it.width * it.height } ?: (caps.activeWidth * caps.activeHeight)
            val needed = when {
                rawPlan.stackTiff -> LargeFileGuard.estimate(null, 0, tiffPixels = px)
                mode == ShootMode.BURST -> BurstRawRule.storageNeeded(count, px)
                else -> LargeFileGuard.estimate(RawKind.BAYER, px)
            }
            if (!LargeFileGuard.allows(free, needed)) {
                DiagnosticsLog.warn("raw.refused", mapOf("code" to "RAW_STORAGE_LOW", "needed" to needed, "free" to free,
                    "line" to "raw plan [RAW_PLAN] refused: ${LargeFileGuard.megabytes(needed)} needed, ${free?.let { LargeFileGuard.megabytes(it) } ?: "?"} free (1 GB must stay free)"))
                rawPlan = RawPlanRule.Plan(skipped = RawPlanRule.Skip.LOW_STORAGE)
            }
        }
        // A Full photo's capture holds only the maximum-resolution stream: its RAW is not taken (said on screen).
        if (useFull && rawPlan.takesRaw) {
            rawPlan = RawPlanRule.Plan(skipped = RawPlanRule.Skip.MODE)
            DiagnosticsLog.info("raw.skipped", mapOf("why" to "Full resolution (a maximum-resolution capture carries no RAW)"))
        }
        DiagnosticsLog.info("raw.plan", mapOf("line" to RawPlanRule.planLine(rawShot, rawPlan, st.zoom.toDouble()) +
            if (useFull && st.raw) " (Full resolution)" else ""))
        val wantRaw = st.raw && raw != null && mode == ShootMode.SINGLE
        val withRaw = mode == ShootMode.SINGLE && raw != null && rawPlan.takesRaw
        val burstWithRaw = mode == ShootMode.BURST && raw != null && rawPlan.inCapture != null
        singleRawAtShot = withRaw
        rawWholeSensorZoomed = withRaw && rawPlan.sensorFrameAfter
        stackTiffAtPress = rawPlan.stackTiff
        rawSkippedFull = wantRaw && useFull
        rawSkippedForZoom = wantRaw && !withRaw && !useFull && rawPlan.skipped != RawPlanRule.Skip.LOW_STORAGE
        rawSkippedNoScope = rawSkippedForZoom && st.cameraMode == CameraMode.NO_SCOPE
        rawSkippedStorage = wantRaw && rawPlan.skipped == RawPlanRule.Skip.LOW_STORAGE
        if (rawSkippedForZoom) DiagnosticsLog.info("raw.skipped", mapOf("zoom" to st.zoom, "mode" to st.cameraMode.key,
            "why" to if (rawSkippedNoScope) "No scope off the main lens (RAW only at 1x)" else "zoomed (RAW only at 1x)"))
        // Burst with RAW on but taken without it: the reason on screen when the burst is saved (the iPhone's words).
        burstRawNotice = if (mode == ShootMode.BURST && st.raw && raw != null && !burstWithRaw) BurstRawRule.notice(rawPlan.skipped) else null
        // A burst whose photos are already being saved keeps its RAW set (its last RAWs may still arrive); one never
        // handed to the save (an interrupted burst) is dropped.
        burstRaw?.let { if (it.handedOff) prevBurstRaw = it else abandonBurstRaw(it, "a new shot") }
        burstRaw = null
        if (burstWithRaw) {
            val dir = java.io.File(context.cacheDir, "burstraw").apply { mkdirs() }
            burstRaw = BurstRawSet(count, dir, manager.getCameraCharacteristics(caps.cameraId), orientationFor(caps),
                shotGeo?.position, shotFlip)
        }
        // The RAW and its photo share one name (as on the iPhone).
        if (withRaw) pendingRawName = PhotoNaming.next(context, ShootMode.SINGLE).also { pairedPhotoName = it }
        // Pre-capture: the live frames from just before the press are saved with the shot.
        // Sharpest from before the press (J11): Burst, or Single with Fast shutter; read before pre-capture empties the ring.
        if (st.preCaptureBest && (mode == ShootMode.BURST || (mode == ShootMode.SINGLE && st.fastShutter)))
            savePreCaptureSharpest(caps, pressMs ?: SystemClock.elapsedRealtime(), alsoSavedAll = st.preCaptureS > 0f)
        if (st.preCaptureS > 0f && (mode == ShootMode.SINGLE || mode == ShootMode.BURST)) savePreCapture(caps, pressMs)
        // High-speed burst: the frames come from the live stream (collected on the analysis thread).
        if (mode == ShootMode.BURST && st.highSpeedBurst) {
            hsTarget = count
            _state.update { it.copy(capturing = true, progress = "0/$count") }
            hsFrames = java.util.Collections.synchronizedList(ArrayList())
            DiagnosticsLog.info("shot.start", mapOf("mode" to "HIGH_SPEED_BURST", "frames" to count))
            logPhotoQuality(st, caps, "high-speed burst", PhotoQuality.liveFrames(), false, null, "no (live frames)")
            return
        }
        _state.update { it.copy(capturing = true, progress = if (count > 1) "0/$count" else null) }
        // Slowest: auto exposure slower than the limit is taken at the limit with ISO raised (same
        // brightness); the live picture keeps normal auto exposure, which keeps metering.
        val r = _state.value.readout
        val slowest = if (st.exposureMode == ExposureMode.AUTO && st.slowestNs > 0 && caps.manualExposure && r.exposureNs != null && r.iso != null)
            CameraMath.slowestLimit(r.exposureNs, r.iso, st.slowestNs, caps.isoMin, caps.isoMax) else null
        // Zero shutter lag: a frame the camera already took, when this photo needs nothing the live picture lacks.
        // What this shot asks the camera for (PhotoQuality): a No scope Single without fast shutter gets the camera's full
        // still processing and never a frame it already took (operator 2026-12-30: No scope much worse than the phone's camera).
        val quality = PhotoQuality.plan(st.cameraMode, mode, st.fastShutter)
        val zsl = ZslDecision.decide(caps.zsl, mode, withRaw || burstWithRaw, st.exposureMode == ExposureMode.MANUAL && caps.manualExposure, slowest != null)
            .let { if (it.on && !quality.zslAllowed) ZslDecision.Decision(false, "No scope full quality") else it }
            .let { if (it.on && useFull) ZslDecision.Decision(false, "full resolution") else it }
        val clock = ShotClock(press?.source ?: "auto", mode, if (press?.immediate == true) "press" else "shot start",
            if (press?.immediate == true) press.ns else nowNs, zsl.on, zsl.reason, st.exposureMode.name, caps.timestampSource)
        shotClock = clock
        val fullTarget = if (useFull) fullReader else null
        val rawSet = burstRaw.takeIf { burstWithRaw }
        try {
            val requests = (0 until count).map {
                val b = baseRequest(CameraDevice.TEMPLATE_STILL_CAPTURE) ?: return
                if (fullTarget != null && android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                    // Full resolution: only the maximum-resolution stream, in that pixel mode; focus and metering regions
                    // moved into the maximum-resolution array's coordinates (Camera2 SENSOR_PIXEL_MODE docs).
                    b.addTarget(fullTarget.surface)
                    b.set(CaptureRequest.SENSOR_PIXEL_MODE, android.hardware.camera2.CameraMetadata.SENSOR_PIXEL_MODE_MAXIMUM_RESOLUTION)
                    scaleRegionsToMaxRes(b, caps)
                } else b.addTarget(reader.surface)
                if (withRaw || burstWithRaw) b.addTarget(raw!!.surface)
                // Build 13 phone hold: the press's hold (Scope calibration / No scope horizon level), not the sensor's.
                b.set(CaptureRequest.JPEG_ORIENTATION, orientationFor(caps))
                b.set(CaptureRequest.JPEG_QUALITY, quality.jpegQuality.toByte())
                if (caps.zsl) b.set(CaptureRequest.CONTROL_ENABLE_ZSL, zsl.on)
                slowest?.let { (e, iso) ->
                    b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
                    b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, e)
                    b.set(CaptureRequest.SENSOR_SENSITIVITY, iso)
                    b.set(CaptureRequest.SENSOR_FRAME_DURATION, maxOf(e, 33_333_333L))
                    if (it == 0) DiagnosticsLog.info("slowest.applied", mapOf("autoExposureNs" to r.exposureNs, "autoIso" to r.iso,
                        "exposureNs" to e, "iso" to iso))
                }
                // Slow shutter J3: the photo's own shutter and ISO on this still (the live view is not touched).
                slowFrame?.let { f -> applyStillExposure(b, f) }
                when (quality.processing) {
                    // Fast shutter (Single): less noise reduction and sharpening per photo, so the next follows sooner.
                    "FAST" -> {
                        b.set(CaptureRequest.NOISE_REDUCTION_MODE, CaptureRequest.NOISE_REDUCTION_MODE_FAST)
                        b.set(CaptureRequest.EDGE_MODE, CaptureRequest.EDGE_MODE_FAST)
                    }
                    // No scope quality: the best noise reduction and sharpening, "prioritized over frame rate" (Android
                    // CaptureRequest docs), set explicitly where offered rather than trusting the template's default.
                    "HIGH_QUALITY" -> {
                        if (caps.nrHighQuality) b.set(CaptureRequest.NOISE_REDUCTION_MODE, CaptureRequest.NOISE_REDUCTION_MODE_HIGH_QUALITY)
                        if (caps.edgeHighQuality) b.set(CaptureRequest.EDGE_MODE, CaptureRequest.EDGE_MODE_HIGH_QUALITY)
                    }
                }
                if (mode == ShootMode.STACK) {
                    // Stack: exposure and colour held for every frame, so they can be averaged.
                    if (caps.aeLock && st.exposureMode == ExposureMode.AUTO) b.set(CaptureRequest.CONTROL_AE_LOCK, true)
                    if (caps.awbLock && !st.wbManual) b.set(CaptureRequest.CONTROL_AWB_LOCK, true)
                }
                b.build()
            }
            synchronized(startRotations) { startRotations.clear() }
            if (count > 1) { collector = ArrayList(); collectTarget = count; collectMode = mode }
            // J18: a 12-frame Stack shows the mean of the frames taken so far (not lined up; the saved photo is).
            stackStopAsked = false
            stackLive = if (mode == ShootMode.STACK && live == null) startLive(LiveCompositeRules.Kind.STACK) else null
            if (stackLive != null) liveExec.execute { stackPreview = null }
            // Slow shutter J3: the countdown while the slow still(s) expose; each delivery logged against what was asked.
            val slowDelivered = java.util.concurrent.atomic.AtomicInteger(0)
            if (slowFrame != null) _state.update { it.copy(exposing = Exposing(SystemClock.elapsedRealtime() + count * slowFrame.first / 1_000_000L)) }
            val callback = object : CameraCaptureSession.CaptureCallback() {
                override fun onCaptureStarted(session: CameraCaptureSession, request: CaptureRequest, timestamp: Long, frameNumber: Long) {
                    if (clock.startedNs == null) {   // first frame only
                        clock.startedNs = SystemClock.elapsedRealtimeNanos()
                        regionSound?.play(android.media.MediaActionSound.SHUTTER_CLICK)
                    }
                    synchronized(startRotations) { startRotations.add(motion.rotationSpeed) }
                }

                override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
                    val expNs = result.get(CaptureResult.SENSOR_EXPOSURE_TIME) ?: 0L
                    if (clock.sensorNs == null) {   // the first frame's exposure start; ZSL as the camera actually applied it
                        clock.sensorNs = result.get(CaptureResult.SENSOR_TIMESTAMP)
                        if (caps.zsl) clock.zslResult = result.get(CaptureResult.CONTROL_ENABLE_ZSL)
                    }
                    if (withRaw) { pendingRawResult = result; maybeSaveRaw() }
                    if (rawSet != null && !rawSet.abandoned) result.get(CaptureResult.SENSOR_TIMESTAMP)?.let { ts ->
                        rawSet.results[ts] = result; pairBurstRaw(rawSet, ts)
                    }
                    if (slowFrame != null) {
                        val k = slowDelivered.incrementAndGet()
                        val line = SlowShutterRules.deliveredLine(slowFrame.first / 1e9, slowFrame.second.toDouble(), expNs.takeIf { it > 0 }?.let { it / 1e9 },
                            result.get(CaptureResult.SENSOR_SENSITIVITY), if (count > 1) " (frame $k of $count)" else "")
                        val details = mapOf("code" to "SLOW_SHUTTER", "line" to line, "askedNs" to slowFrame.first, "askedIso" to slowFrame.second,
                            "gotNs" to expNs, "gotIso" to result.get(CaptureResult.SENSOR_SENSITIVITY),
                            "frameDurationNs" to result.get(CaptureResult.SENSOR_FRAME_DURATION))
                        if (line.endsWith("kept")) DiagnosticsLog.info("slow_shutter.delivered", details) else DiagnosticsLog.warn("slow_shutter.delivered", details)
                        if (k >= count) _state.update { it.copy(exposing = null) }
                    }
                    if (count == 1) {
                        // Single: warn when the phone turned enough during the exposure to blur it.
                        val rot = maxOf(motion.rotationSpeed, synchronized(startRotations) { startRotations.peekLast() ?: 0f })
                        lastShotMoved = MovedDuringShot.moved(rot, caps.focalPx * st.zoom, expNs / 1e9f)
                        DiagnosticsLog.info("photo.captured", mapOf(
                            "iso" to result.get(CaptureResult.SENSOR_SENSITIVITY), "exposureNs" to expNs,
                            "focusDiopters" to result.get(CaptureResult.LENS_FOCUS_DISTANCE), "zoom" to st.zoom,
                            "rotation" to rot, "moved" to lastShotMoved))
                    }
                }

                override fun onCaptureBufferLost(session: CameraCaptureSession, request: CaptureRequest, target: Surface, frameNumber: Long) {
                    // A burst frame's RAW the camera could not deliver (reader full or a camera error): that photo goes without.
                    if (rawSet != null && target === raw?.surface) {
                        rawSet.lost.incrementAndGet(); rawSet.done.countDown()
                        DiagnosticsLog.warn("raw.burst_lost", mapOf("code" to "RAW_BURST_LOST", "frameNumber" to frameNumber,
                            "line" to "raw burst [RAW_PLAN]: RAW of frame $frameNumber not delivered (${rawSet.lost.get()} lost)"))
                    }
                }

                override fun onCaptureFailed(session: CameraCaptureSession, request: CaptureRequest, failure: android.hardware.camera2.CaptureFailure) {
                    // J18: the rest of a Stack burst cancelled by Stop and keep fails as asked; not an error.
                    if (mode == ShootMode.STACK && SystemClock.elapsedRealtime() - stackAbortedAtMs < 3_000L) {
                        DiagnosticsLog.info("stack.cancelled_frame", mapOf("reason" to failure.reason))
                        return
                    }
                    collector = null
                    stackLive?.let { lv -> stackLive = null; endLiveScreen(lv); liveExec.execute { lv.end() } }
                    if (shotClock === clock) shotClock = null
                    rawSet?.let { abandonBurstRaw(it, "capture failed (camera reason ${failure.reason})") }
                    _state.update { it.copy(capturing = false, progress = null, exposing = null) }
                    if (slowFrame != null) DiagnosticsLog.warn("slow_shutter.delivered", mapOf("code" to "SLOW_SHUTTER",
                        "line" to "[SLOW_SHUTTER] still failed (camera reason ${failure.reason}) for asked ${SlowShutterRules.secondsText(slowFrame.first / 1e9)} s ISO ${slowFrame.second}"))
                    fail("CAPTURE_FAILED", str(R.string.err_capture_reason, failure.reason), fatal = false)
                }
            }
            if (count == 1) s.capture(requests[0], callback, handler) else s.captureBurst(requests, callback, handler)
            clock.askedNs = SystemClock.elapsedRealtimeNanos()
            DiagnosticsLog.info("shot.start", mapOf("mode" to mode.name, "frames" to count, "zsl" to zsl.on, "zslOff" to zsl.reason,
                "raw" to (withRaw || burstWithRaw), "full" to useFull))
            logPhotoQuality(st, caps, mode.name.lowercase(java.util.Locale.US), quality, withRaw || burstWithRaw, slowest?.first,
                if (zsl.on) "yes" else "no (${zsl.reason})", if (useFull) full else null)
        } catch (e: Exception) {
            collector = null
            shotClock = null
            rawSet?.let { abandonBurstRaw(it, "capture not started: ${e.message}") }
            fullAtPress = false
            stackLive?.let { lv -> stackLive = null; endLiveScreen(lv); liveExec.execute { lv.end() } }
            _state.update { it.copy(capturing = false, progress = null, exposing = null) }
            fail("CAPTURE_FAILED", str(R.string.err_capture), e, fatal = false)
        }
    }

    // ---- exposure bracketing (Bracketing.kt, Design/Bracketing.md) --------------------------------

    /** A bracket being taken: its id and plan, the photos received (in the order taken) and each one's capture result. */
    private class BracketRun(val id: String, val shots: List<Bracketing.Shot>, val manual: Boolean, val merge: Boolean = false) {
        val photos = ArrayList<ByteArray>()
        val results = arrayOfNulls<Pair<Long?, Int?>>(shots.size)
    }
    @Volatile private var bracketRun: BracketRun? = null
    /** Compensation steps added while a bracket without manual sensor control steps the auto exposure (0 otherwise). */
    @Volatile private var bracketCompSteps = 0
    /** Camera without manual sensor control: wait this long after each compensation step for auto exposure to settle. */
    private val bracketSettleMs = 700L

    /**
     * Camera thread. With manual sensor control: one burst of still requests at manual exposures around the exposure the
     * camera has now (auto: the live readout, which already includes the person's EV and the metering correction;
     * manual: the set shutter and ISO), shutter × 2^offset at the same ISO (Bracketing.manualPlan). Without it: one photo
     * per step with the AE compensation stepped and [bracketSettleMs] to settle (Bracketing.autoPlan in compensation
     * steps). RAW is not taken in a bracket. Each photo is logged with its asked and actual exposure.
     */
    private fun takeBracket(s: CameraCaptureSession, reader: android.media.ImageReader, caps: CameraCaps, st: CameraSettings) {
        // Build 13 phone hold: every photo of the bracket at the press's hold (the merge reads the first one's tag).
        val orient = orientationFor(caps)
        val set = st.bracket
        val id = Bracketing.newId()
        val r = _state.value.readout
        val manualMode = st.exposureMode == ExposureMode.MANUAL && caps.manualExposure
        val baseNs = if (manualMode) st.exposureNs else r.exposureNs
        val baseIso = if (manualMode) st.iso else r.iso
        val manual = caps.manualExposure && baseNs != null && baseIso != null
        val shots = if (manual) Bracketing.manualPlan(set, baseNs!! / 1e9, baseIso!!.toDouble(), caps.exposureMinNs / 1e9,
                caps.exposureMaxNs / 1e9, caps.isoMin.toDouble(), caps.isoMax.toDouble())
            else {
                val step = caps.evStep.toDouble().takeIf { it > 0 } ?: 1.0
                val now = (st.evIndex * step) + meterBiasEv
                Bracketing.autoPlan(set, now, caps.evMin * step, caps.evMax * step)
            }
        DiagnosticsLog.info("bracket.start", mapOf("code" to "BRACKET", "line" to "bracket $id: ${set.summary}, " +
            (if (manual) "manual exposures around ${if (manualMode) "the set" else "the auto"} exposure 1/${(1e9 / (baseNs ?: 1L)).toInt()} s ISO $baseIso (one burst)"
             else "AE compensation steps, ${bracketSettleMs} ms to settle each (no manual sensor control)") +
            (if (st.raw) "; RAW not taken in a bracket" else "") + " [BRACKET]"))
        shots.forEach { DiagnosticsLog.info("bracket.shot", mapOf("code" to "BRACKET", "line" to Bracketing.shotLine(id, it, shots.size))) }
        val run = BracketRun(id, shots, manual, merge = set.mergesExposures)
        bracketRun = run
        _state.update { it.copy(capturing = true, progress = "0/${shots.size}") }
        fun request(shot: Bracketing.Shot): CaptureRequest? {
            val b = baseRequest(CameraDevice.TEMPLATE_STILL_CAPTURE) ?: return null
            b.addTarget(reader.surface)
            b.set(CaptureRequest.JPEG_ORIENTATION, orient)
            b.set(CaptureRequest.JPEG_QUALITY, 95.toByte())
            if (caps.zsl) b.set(CaptureRequest.CONTROL_ENABLE_ZSL, false)
            if (caps.awbLock && !st.wbManual) b.set(CaptureRequest.CONTROL_AWB_LOCK, true)
            if (manual) {
                val ns = (shot.duration!! * 1e9).toLong()
                b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
                b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, ns)
                b.set(CaptureRequest.SENSOR_SENSITIVITY, kotlin.math.round(shot.iso!!).toInt())
                b.set(CaptureRequest.SENSOR_FRAME_DURATION, maxOf(ns, 33_333_333L))
            }
            b.setTag(shot.index - 1)
            return b.build()
        }
        val callback = object : CameraCaptureSession.CaptureCallback() {
            override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
                val i = request.tag as? Int ?: return
                if (i in run.results.indices) run.results[i] = result.get(CaptureResult.SENSOR_EXPOSURE_TIME) to result.get(CaptureResult.SENSOR_SENSITIVITY)
            }
            override fun onCaptureFailed(session: CameraCaptureSession, request: CaptureRequest, failure: android.hardware.camera2.CaptureFailure) {
                bracketRun = null; bracketCompSteps = 0
                _state.update { it.copy(capturing = false, progress = null) }
                handler?.post { updateRepeating() }
                fail("CAPTURE_FAILED", str(R.string.err_capture_reason, failure.reason), fatal = false)
            }
        }
        try {
            if (manual) {
                s.captureBurst(shots.mapNotNull { request(it) }, callback, handler)
            } else {
                val h = handler ?: return
                val step = caps.evStep.toDouble().takeIf { it > 0 } ?: 1.0
                val baseSteps = st.evIndex + kotlin.math.round(meterBiasEv / step).toInt()
                shots.forEachIndexed { k, shot ->
                    h.postDelayed({
                        if (bracketRun !== run) return@postDelayed
                        try {
                            bracketCompSteps = (kotlin.math.round(shot.targetBias!! / step).toInt() - baseSteps)
                            updateRepeating()
                            h.postDelayed({
                                if (bracketRun !== run) return@postDelayed
                                try { request(shot)?.let { s.capture(it, callback, h) } } catch (e: Exception) {
                                    fail("CAPTURE_FAILED", str(R.string.err_capture), e, fatal = false)
                                }
                            }, bracketSettleMs)
                        } catch (e: Exception) { fail("CAPTURE_FAILED", str(R.string.err_capture), e, fatal = false) }
                    }, k * (bracketSettleMs + 300))
                }
            }
            DiagnosticsLog.info("shot.start", mapOf("mode" to "BRACKET", "frames" to shots.size, "bracketId" to id))
        } catch (e: Exception) {
            bracketRun = null; bracketCompSteps = 0
            _state.update { it.copy(capturing = false, progress = null) }
            fail("CAPTURE_FAILED", str(R.string.err_capture), e, fatal = false)
        }
    }

    /** A bracket photo arrived; when all are in, each is saved as its own photo with its place and EV in its record. */
    private fun bracketFrame(run: BracketRun, bytes: ByteArray) {
        run.photos += bytes
        _state.update { it.copy(progress = "${run.photos.size}/${run.shots.size}") }
        if (run.photos.size < run.shots.size) return
        bracketRun = null
        if (bracketCompSteps != 0) { bracketCompSteps = 0; handler?.post { updateRepeating() } }
        val ui = _state.value
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = shotPicture ?: ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val crop = shotCrop
        _state.update { it.copy(capturing = false, progress = null, pendingSaves = it.pendingSaves + 1) }
        saver.execute {
            // Merge bracket (E3): the saved bytes of each photo, kept until the merge after the saves.
            val merging = ArrayList<BracketMerge.Input>()
            try {
                var first: android.net.Uri? = null
                run.photos.forEachIndexed { i, jpeg ->
                    val shot = run.shots[i]
                    val (ns, iso) = run.results[i] ?: (null to null)
                    val out = PhotoSaver.process(context.cacheDir, jpeg, swZoom, adjust, dark, crop)
                    val uri = PhotoSaver.saveJpeg(context, out, PhotoNaming.next(context, ShootMode.SINGLE) + ".jpg", flip)
                    if (first == null) first = uri
                    if (run.merge) merging += BracketMerge.Input(out, shot.index, shot.offsetEV, PhotoNaming.nameOf(context, uri))
                    recordSetup(uri, ShootMode.SINGLE, g, record = "justScope " + Bracketing.caption(shot, run.shots.size),
                        extra = Bracketing.recordFields(run.id, shot, run.shots.size) + mapOf("mode" to "Bracket",
                            "exposureSeconds" to ns?.let { it / 1e9 }, "iso" to iso), scope = sc)
                    DiagnosticsLog.info("bracket.saved", mapOf("code" to "BRACKET", "line" to String.format(java.util.Locale.US,
                        "bracket %s: photo %d of %d saved at %s EV, actual 1/%.0f s ISO %s (%s) [BRACKET]", run.id, shot.index, run.shots.size,
                        Bracketing.evText(shot.offsetEV), if (ns != null && ns > 0) 1e9 / ns else 0.0, iso?.toString() ?: "?",
                        PhotoNaming.logName(context, PhotoNaming.nameOf(context, uri) ?: "?"))))
                }
                _state.update { it.copy(message = str(R.string.bracket_saved, run.shots.size), photosSaved = it.photosSaved + 1,
                    lastPhoto = first ?: it.lastPhoto, pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {
                merging.clear()
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                fail("BRACKET_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
            // Then the merged photo, on this same save thread (behind the saves; a next press's photos wait behind it).
            if (run.merge && merging.size >= 2) saveMergedBracket(run.id, merging, g, flip, sc)
            else if (run.merge) DiagnosticsLog.warn("merge_bracket.skipped", mapOf("code" to "MERGE_BRACKET",
                "line" to "merged bracket ${run.id}: skipped, ${merging.size} photo(s) saved [MERGE_BRACKET]"))
        }
    }

    /** Save thread. Merges a saved exposure bracket (BracketMerge.kt) and saves the merged photo with its own record. */
    private fun saveMergedBracket(id: String, inputs: List<BracketMerge.Input>, g: CaptureGeo?, flip: FlipMode, sc: ShotScope) {
        _state.update { it.copy(pendingSaves = it.pendingSaves + 1) }
        try {
            val o = BracketMerge.merge(inputs, id, context.cacheDir, "justScope Android ${BuildConfig.VERSION_NAME} Merge bracket (experimental)")
            val jpeg = o.jpeg
            if (jpeg == null) {
                val why = when (o.refused?.code) {
                    "framing-changed", "small-overlap" -> R.string.merge_why_moved
                    "too-much-motion" -> R.string.merge_why_motion
                    "memory" -> R.string.merge_why_memory
                    else -> if (o.failure?.contains("OutOfMemory") == true) R.string.merge_why_memory else R.string.merge_why_other
                }
                _state.update { it.copy(message = str(R.string.merge_not_made, str(why)), pendingSaves = it.pendingSaves - 1) }
                return
            }
            val uri = PhotoSaver.saveJpeg(context, jpeg, PhotoNaming.next(context, ShootMode.SINGLE) + ".jpg", flip)
            recordSetup(uri, ShootMode.SINGLE, g, record = o.caption, extra = o.fields, scope = sc)
            DiagnosticsLog.info("merge_bracket.saved", mapOf("code" to "MERGE_BRACKET", "line" to "merged bracket $id: saved as " +
                PhotoNaming.logName(context, PhotoNaming.nameOf(context, uri) ?: "?") + " (${o.width}x${o.height}, ${jpeg.size} bytes) [MERGE_BRACKET]"))
            _state.update { it.copy(message = str(R.string.merge_bracket_saved), photosSaved = it.photosSaved + 1, lastPhoto = uri,
                pendingSaves = it.pendingSaves - 1) }
        } catch (e: Throwable) {
            _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
            fail("MERGE_BRACKET_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
        }
    }

    // ---- focus bracketing (FocusBracket.kt, Design/Focus-Bracketing.md, E14) ----------------------

    /** A focus bracket being taken: its id, plan (lens travel), the photos received and each one's reached position. */
    private class FocusRun(val id: String, val positions: List<Double>, val step: Double, val minFocus: Float) {
        val photos = ArrayList<ByteArray>()
        val taken = arrayOfNulls<FocusBracket.Taken>(positions.size)
    }
    @Volatile private var focusRun: FocusRun? = null
    /** The lens distance the repeating and still requests hold while a focus bracket runs (null otherwise). */
    @Volatile private var focusBracketDiopters: Float? = null
    @Volatile private var focusLensState: Int? = null
    @Volatile private var focusLensDiopters: Float? = null
    @Volatile private var focusLensAsked: Float? = null
    /** Why the last focus bracket fell back (the first position not reached): the next takePhoto takes one normal photo. */
    @Volatile private var focusBracketFallback: String? = null
    /** The next normal photo is a focus bracket's fallback (its message says so). */
    @Volatile private var focusFallbackNote = false

    /**
     * Camera thread. For each position (near to far): the repeating request holds the lens there (AF off,
     * LENS_FOCUS_DISTANCE), wait for LENS_STATE STATIONARY at that distance or [FocusBracket.SETTLE_MS], then one still
     * (no RAW) at the same distance; its capture result says where the lens was. Afterwards the focus is put back as it
     * was (the settings never changed: the override is dropped). The first position not reached: one normal photo.
     */
    private fun takeFocusBracket(s: CameraCaptureSession, reader: android.media.ImageReader, caps: CameraCaps, st: CameraSettings) {
        val h = handler ?: return
        // Build 13 phone hold: every photo of the focus bracket at the press's hold.
        val orient = orientationFor(caps)
        val minFocus = caps.minFocusDiopters
        val scope = st.cameraMode == CameraMode.SCOPE
        val step = FocusBracket.step(scope)
        val d0 = _state.value.readout.focusDiopters ?: (if (st.focusMode == FocusMode.MANUAL) st.focusDiopters else null)
        val t0 = d0?.let { FocusBracket.travel(it, minFocus) } ?: 1.0
        val positions = FocusBracket.plan(st.bracket.focusShots ?: 3, t0, step)
        val id = FocusBracket.newId()
        val wasFocus = when {
            st.focusMode == FocusMode.MANUAL -> String.format(java.util.Locale.US, "manual %.2f D", st.focusDiopters)
            afRegion != null -> "tap focus"
            else -> "continuous auto focus"
        }
        DiagnosticsLog.info("focus_bracket.plan", mapOf("code" to "FOCUS_BRACKET", "id" to id, "current" to t0, "step" to step,
            "positions" to positions.joinToString(" "), "minFocus" to minFocus, "lensNowDiopters" to d0,
            "line" to FocusBracket.planLine(id, t0, step, positions, "${caps.cameraId} (${shotScope.lens.recordName})", scope) +
                (if (d0 == null) " (lens position unknown: taken as infinity)" else "") + (if (st.raw) "; RAW not taken in a bracket" else "")))
        val run = FocusRun(id, positions, step, minFocus)
        focusRun = run
        _state.update { it.copy(capturing = true, progress = "0/${positions.size}") }

        fun finish(putBack: String) {
            focusBracketDiopters = null
            focusLensState = null; focusLensDiopters = null; focusLensAsked = null
            updateRepeating()
            DiagnosticsLog.info("focus_bracket.restored", mapOf("code" to "FOCUS_BRACKET", "line" to
                "focus bracket $id: focus put back ($wasFocus)$putBack [FOCUS_BRACKET]"))
        }
        fun abort(reason: String, e: Throwable? = null) {
            if (focusRun !== run) return
            focusRun = null
            finish("")
            _state.update { it.copy(capturing = false, progress = null) }
            fail("CAPTURE_FAILED", str(R.string.err_capture), e ?: IllegalStateException(reason), fatal = false)
        }

        // Set below (shoot and moveTo call each other).
        var moveTo: (Int) -> Unit = {}
        fun shoot(k: Int, startMs: Long) {
            if (focusRun !== run) return
            val d = FocusBracket.diopters(positions[k], minFocus)
            val b = baseRequest(CameraDevice.TEMPLATE_STILL_CAPTURE) ?: return abort("no request")
            b.addTarget(reader.surface)
            b.set(CaptureRequest.JPEG_ORIENTATION, orient)
            b.set(CaptureRequest.JPEG_QUALITY, 95.toByte())
            if (caps.zsl) b.set(CaptureRequest.CONTROL_ENABLE_ZSL, false)
            b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
            b.set(CaptureRequest.LENS_FOCUS_DISTANCE, d)
            b.setTag(k)
            val settled = SystemClock.elapsedRealtime() - startMs
            try {
                s.capture(b.build(), object : CameraCaptureSession.CaptureCallback() {
                    override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
                        val got = result.get(CaptureResult.LENS_FOCUS_DISTANCE)
                        val t = FocusBracket.Taken(k + 1, positions[k], got?.let { FocusBracket.travel(it, minFocus) }, settled)
                        run.taken[k] = t
                        DiagnosticsLog.info("focus_bracket.shot", mapOf("code" to "FOCUS_BRACKET", "index" to k + 1, "askedDiopters" to d,
                            "reachedDiopters" to got, "settleMs" to settled, "line" to FocusBracket.shotLine(id, t, positions.size)))
                        if (k + 1 < positions.size) moveTo(k + 1)
                        else {
                            DiagnosticsLog.info("focus_bracket.verdict", mapOf("code" to "FOCUS_BRACKET",
                                "line" to FocusBracket.verdictLine(id, run.taken.filterNotNull())))
                            finish("")
                        }
                    }
                    override fun onCaptureFailed(session: CameraCaptureSession, request: CaptureRequest, failure: android.hardware.camera2.CaptureFailure) {
                        abort("capture failed, reason ${failure.reason}")
                    }
                }, h)
            } catch (e: Exception) { abort("capture threw", e) }
        }

        // Hold the lens at position k, then wait (every 40 ms) for it to stop there, at most SETTLE_MS.
        moveTo = fun(k: Int) {
            if (focusRun !== run) return
            val d = FocusBracket.diopters(positions[k], minFocus)
            focusBracketDiopters = d
            focusLensState = null; focusLensDiopters = null; focusLensAsked = null
            updateRepeating()
            val start = SystemClock.elapsedRealtime()
            fun poll() {
                if (focusRun !== run) return
                val waited = SystemClock.elapsedRealtime() - start
                val got = focusLensDiopters
                val near = got != null && focusLensAsked == d && kotlin.math.abs(got - d) <= FocusBracket.TOLERANCE * minFocus
                val still = focusLensState == CaptureResult.LENS_STATE_STATIONARY
                if ((near && still) || waited >= FocusBracket.SETTLE_MS) {
                    if (k == 0 && !near) {
                        // The first position not reached: refused, one normal photo instead (as the iPhone).
                        val why = String.format(java.util.Locale.US, "the lens did not reach the first position (asked %.3f D, at %s after %d ms)",
                            d, got?.let { String.format(java.util.Locale.US, "%.3f D", it) } ?: "unknown", waited)
                        DiagnosticsLog.warn("focus_bracket.refused", mapOf("code" to "FOCUS_BRACKET", "line" to "focus bracket $id: refused, $why [FOCUS_BRACKET]"))
                        focusRun = null
                        finish("")
                        _state.update { it.copy(capturing = false, progress = null) }
                        focusBracketFallback = why
                        takePhoto()
                        return
                    }
                    shoot(k, start)
                } else h.postDelayed({ poll() }, 40)
            }
            h.postDelayed({ poll() }, 40)
        }

        DiagnosticsLog.info("shot.start", mapOf("mode" to "FOCUS_BRACKET", "frames" to positions.size, "bracketId" to id))
        moveTo(0)
    }

    /** A focus bracket photo arrived; when all are in, each is saved as its own photo with its lens position in its record. */
    private fun focusFrame(run: FocusRun, bytes: ByteArray) {
        run.photos += bytes
        _state.update { it.copy(progress = "${run.photos.size}/${run.positions.size}") }
        if (run.photos.size < run.positions.size) return
        focusRun = null
        val ui = _state.value
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = shotPicture ?: ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val crop = shotCrop
        _state.update { it.copy(capturing = false, progress = null, pendingSaves = it.pendingSaves + 1) }
        saver.execute {
            try {
                var first: android.net.Uri? = null
                run.photos.forEachIndexed { i, jpeg ->
                    val t = run.taken[i] ?: FocusBracket.Taken(i + 1, run.positions[i], null)
                    val out = PhotoSaver.process(context.cacheDir, jpeg, swZoom, adjust, dark, crop)
                    val uri = PhotoSaver.saveJpeg(context, out, PhotoNaming.next(context, ShootMode.SINGLE) + ".jpg", flip)
                    if (first == null) first = uri
                    recordSetup(uri, ShootMode.SINGLE, g, record = FocusBracket.caption(t.index, run.positions.size, t.asked),
                        extra = FocusBracket.recordFields(run.id, t, run.positions.size, run.step), scope = sc)
                    DiagnosticsLog.info("focus_bracket.saved", mapOf("code" to "FOCUS_BRACKET", "line" to String.format(java.util.Locale.US,
                        "focus bracket %s: photo %d of %d saved, lens %.3f (%s) [FOCUS_BRACKET]", run.id, t.index, run.positions.size, t.asked,
                        PhotoNaming.logName(context, PhotoNaming.nameOf(context, uri) ?: "?"))))
                }
                _state.update { it.copy(message = str(R.string.focus_bracket_saved, run.positions.size), photosSaved = it.photosSaved + 1,
                    lastPhoto = first ?: it.lastPhoto, pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                fail("FOCUS_BRACKET_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    // ---- live-frame shooting (high-speed burst, pre-capture) --------------------------------------

    private val preRing = PreCaptureRing()
    @Volatile private var hsFrames: MutableList<LiveFrame>? = null
    @Volatile private var hsTarget = 0

    private fun finishHighSpeed(frames: List<LiveFrame>, caps: CameraCaps) {
        val ui = _state.value
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = shotPicture ?: ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val burst = ui.settings.burst
        val run = repeatRun
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val crop = shotCrop?.forLiveFrames
        val whole = timelapseCopyFor(run, crop)
        // Build 13 phone hold: the live frames saved at the press's hold (they were portrait-only before, audit D4).
        val orient = orientationFor(caps)
        _state.update { it.copy(capturing = false, pendingSaves = it.pendingSaves + 1, progress = null) }
        saver.execute {
            try {
                val captured = frames.map { CapturedFrame(Yuv.toJpeg(it, orient, context.cacheDir), it.rotation,
                    if (it.sensorNs > 0) it.sensorNs else it.atMs * 1_000_000L) }
                val saved = ShotProcessing.saveBurst(context, captured, burst, swZoom, adjust, dark, flip, crop, whole)
                saved.forEach { recordSetup(it, ShootMode.BURST, g, scope = sc) }
                saved.firstOrNull()?.let { run?.add(it, flip) }
                DiagnosticsLog.info("burst.high_speed_saved", mapOf("frames" to frames.size, "size" to "${frames[0].w}x${frames[0].h}",
                    "spanMs" to frames.last().atMs - frames.first().atMs))
                _state.update { it.copy(message = str(R.string.burst_saved), photosSaved = it.photosSaved + 1,
                    lastPhoto = saved.firstOrNull() ?: it.lastPhoto, pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                fail("BURST_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    /** [pressMs]: a queued press's time (elapsedRealtime): the window ends there, not when its capture runs; null: now. */
    private fun savePreCapture(caps: CameraCaps, pressMs: Long? = null) {
        // Only pre-capture's own length: the ring may keep longer for the remote's seen frame.
        val nowMs = SystemClock.elapsedRealtime()
        val frames = if (pressMs != null) preRing.takeBefore(pressMs, _state.value.settings.preCaptureS)
            else preRing.take(nowMs, _state.value.settings.preCaptureS)
        if (pressMs != null) DiagnosticsLog.info("precapture.window", mapOf("frames" to frames.size,
            "line" to "pre-capture: ${frames.size} frames; window ends at the press, newest " +
                (frames.lastOrNull()?.let { String.format(java.util.Locale.US, "%.2f s before it", (pressMs - it.atMs) / 1000.0) } ?: "none") +
                String.format(java.util.Locale.US, ", capture started %.2f s after the press", (nowMs - pressMs) / 1000.0)))
        if (frames.isEmpty()) return
        val ui = _state.value
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = shotPicture ?: ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        // Frames from the live picture: since build 13 saved at the press's hold like the shot's other photos.
        val crop = shotCrop?.forLiveFrames
        val orient = orientationFor(caps)
        _state.update { it.copy(pendingSaves = it.pendingSaves + 1) }
        saver.execute {
            try {
                frames.forEach { f ->
                    val jpeg = PhotoSaver.process(context.cacheDir, Yuv.toJpeg(f, orient, context.cacheDir), swZoom, adjust, dark, crop)
                    val uri = PhotoSaver.saveJpeg(context, jpeg, PhotoNaming.next(context, ShootMode.SINGLE) + ".jpg", flip)
                    recordSetup(uri, ShootMode.SINGLE, g, scope = sc)
                }
                DiagnosticsLog.info("precapture.saved", mapOf("frames" to frames.size, "spanMs" to frames.last().atMs - frames.first().atMs))
                _state.update { it.copy(message = qty(R.plurals.pre_saved, frames.size), pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                fail("PRECAPTURE_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    /**
     * Remote "Also save the frame seen on the remote" (android-play, RemoteSeenFrame.kt): the live frame the browser
     * showed at its shutter click ([sensorNs]/[capturedMs]: when the camera took it), saved as an extra photo
     * "<time>_remote.jpg" next to the normal shot when the live-frame ring still holds it. Main thread, just before
     * the shutter press. Logs the frame's age at the click, so the shutter delay the remote adds can be seen.
     */
    fun saveSeenFrame(seq: Long, sensorNs: Long, capturedMs: Long, shownForMs: Long?) {
        val caps = _state.value.caps ?: return
        val clickMs = SystemClock.elapsedRealtime()
        val frames = preRing.peek()
        val base = mapOf("seq" to seq, "frameAgeMs" to clickMs - capturedMs, "shownForMs" to shownForMs, "ringFrames" to frames.size)
        val pick = SeenFrame.pick(frames, sensorNs, capturedMs)
        if (pick == null) {
            DiagnosticsLog.info("remote.seen_frame_missing", base + mapOf("why" to "no live frame kept from that moment"))
            return
        }
        val f = frames[pick.index]
        val ui = _state.value
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val g = snapshotGeo("photo")
        val flip = _flip.value   // the remote's click is this photo's press
        // Build 13 phone hold: its own press (main thread, just before the shutter press, which reads the hold again).
        val seenHold = holdAtPress("remote seen frame", caps)
        val orient = orientationFor(caps, seenHold)
        val crop = aspectCropAtPress("remote seen frame")?.forLiveFrames
        _state.update { it.copy(pendingSaves = it.pendingSaves + 1) }
        saver.execute {
            try {
                // Named like every other photo (PhotoNaming, iPhone pattern), with "_remote" for the frame seen.
                val stamp = PhotoNaming.next(context, ui.settings.shootMode)
                val jpeg = PhotoSaver.process(context.cacheDir, Yuv.toJpeg(f, orient, context.cacheDir), swZoom, adjust, dark, crop)
                val uri = PhotoSaver.saveJpeg(context, jpeg, "${stamp}_remote.jpg", flip)
                recordSetup(uri, ui.settings.shootMode, g)
                DiagnosticsLog.info("remote.seen_frame_saved", base + mapOf("exact" to pick.exact, "offsetMs" to pick.offsetMs,
                    "size" to "${f.w}x${f.h}", "saveMs" to SystemClock.elapsedRealtime() - clickMs))
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                fail("SEEN_FRAME_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    // J18: the 12-frame Stack's live composite (a preview-size running mean on liveExec) and its Stop and keep.
    @Volatile private var stackLive: LiveCompositeSession? = null
    @Volatile private var stackStopAsked = false
    /** liveExec only. */
    private var stackPreview: RunningMean? = null
    /** Photos of a Stack burst cancelled by Stop and keep that may still arrive: dropped until then (camera thread). */
    private var discardStackJpegs = 0
    private var discardUntilMs = 0L
    @Volatile private var stackAbortedAtMs = 0L

    /** liveExec: one Stack frame decoded at preview size into the preview mean, then the preview if due. */
    private fun stackPreviewFrame(session: LiveCompositeSession, bytes: ByteArray, n: Int) {
        try {
            val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= LiveCompositeRules.PREVIEW_LONG_SIDE) sample *= 2
            val bmp = android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size,
                android.graphics.BitmapFactory.Options().apply { inSampleSize = sample }) ?: return
            val px = IntArray(bmp.width * bmp.height)
            bmp.getPixels(px, 0, bmp.width, 0, 0, bmp.width, bmp.height)
            val (pw, ph) = LiveCompositeRules.previewSize(bmp.width, bmp.height)
            val small = LiveCompositeRules.sample(px, bmp.width, bmp.height, pw, ph)
            bmp.recycle()
            if (n == 1 || stackPreview == null) session.orientation = ReviewLoader.readOrientation { java.io.ByteArrayInputStream(bytes) }
            val mean = stackPreview?.takeIf { it.w == pw && it.h == ph } ?: RunningMean(pw, ph).also { stackPreview = it }
            mean.add(small)
            session.combined(mean.count) { Triple(mean.preview(pw, ph), pw, ph) }
        } catch (e: Throwable) {
            if (e is Error && e !is OutOfMemoryError) throw e
            DiagnosticsLog.warn("live_composite.frame_failed", mapOf("code" to "LIVE_COMPOSITE_FRAME_FAILED", "kind" to session.kind.key,
                "frame" to n, "exception" to e.javaClass.simpleName))
        }
    }

    /**
     * Camera thread: Stop and keep during a 12-frame Stack. With at least 2 frames in, the rest of the burst is
     * cancelled (abortCaptures; photos already on their way are dropped) and the frames in are combined as usual;
     * with fewer, it happens when the second arrives. The shutter itself never stops a 12-frame Stack (it is busy).
     */
    private fun maybeFinishStackEarly() {
        val list = collector ?: return
        if (!stackStopAsked || collectMode != ShootMode.STACK || list.size < 2 || list.size >= collectTarget) return
        val left = collectTarget - list.size
        stackAbortedAtMs = SystemClock.elapsedRealtime()
        discardStackJpegs = left
        discardUntilMs = stackAbortedAtMs + 2_000L
        try { session?.abortCaptures() } catch (e: Exception) {
            DiagnosticsLog.warn("stack.abort_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        }
        DiagnosticsLog.info("stack.stopped_early", mapOf("kept" to list.size, "of" to collectTarget, "cancelled" to left,
            "line" to "stack stopped with Stop and keep: ${list.size} of $collectTarget frames combined, $left cancelled"))
        _state.update { it.copy(exposing = null) }
        collectTarget = list.size
        completeCollect(list)
    }

    /** A Burst or Stack frame arrived; when all are in, hand them to the save thread. */
    private fun collect(bytes: ByteArray, sensorTs: Long = 0L) {
        val list = collector ?: return
        val rot = synchronized(startRotations) { startRotations.pollFirst() ?: motion.rotationSpeed }
        // Arrival time stands in for when the photo was taken (a near-constant delay after the exposure); the sensor
        // timestamp pairs a burst photo with its RAW (build 13).
        list += CapturedFrame(bytes, rot, SystemClock.elapsedRealtimeNanos(), sensorTs)
        _state.update { it.copy(progress = "${list.size}/$collectTarget") }
        if (collectMode == ShootMode.STACK) stackLive?.let { lv -> val n = list.size; liveExec.execute { stackPreviewFrame(lv, bytes, n) } }
        if (list.size < collectTarget) { maybeFinishStackEarly(); return }
        completeCollect(list)
    }

    private fun completeCollect(list: MutableList<CapturedFrame>) {
        collector = null
        val rawSet = burstRaw?.takeIf { collectMode == ShootMode.BURST && !it.abandoned }?.also { it.handedOff = true }
        val rawNotice = if (collectMode == ShootMode.BURST) burstRawNotice.also { burstRawNotice = null } else null
        stackLive?.let { lv ->
            stackLive = null
            endLiveScreen(lv)
            // After the frames still being previewed: the end line and the cadence self-check (no mean check: the saved
            // Stack picks the sharpest frames and lines them up, the preview is the plain mean of all).
            liveExec.execute { lv.end() }
        }
        val clock = shotClock.also { shotClock = null }
        val mode = collectMode
        val ui = _state.value
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = shotPicture ?: ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val burst = ui.settings.burst
        val run = repeatRun
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val crop = shotCrop
        val whole = timelapseCopyFor(run, crop)
        val stackTiff = stackTiffAtPress
        _state.update { it.copy(capturing = false, pendingSaves = it.pendingSaves + 1,
            progress = if (mode == ShootMode.STACK) str(R.string.combining) else null) }
        saver.execute {
            try {
                val manual = ui.settings.exposureMode == ExposureMode.MANUAL
                val expNs = if (manual) ui.settings.exposureNs else ui.readout.exposureNs ?: 0L
                val isoNow = if (manual) ui.settings.iso else ui.readout.iso ?: 0
                val stacked = if (mode == ShootMode.STACK) ShotProcessing.saveStack(context, list, swZoom, adjust, dark,
                        if (ui.darkInfo != null) DarkFrames.load(darkDir) else null, expNs / 1e9, isoNow.toFloat(), flip, crop, whole,
                        tiff = stackTiff) else null
                val kept = if (stacked != null) emptyList() else ShotProcessing.saveBurstKept(context, list, burst, swZoom, adjust, dark, flip, crop, whole)
                val saved = if (stacked != null) listOf(stacked.uri) else kept.map { it.uri }
                // Burst RAW (build 13): each kept photo's DNG under its name; the unkept frames' DNGs removed.
                val burstRawCount = rawSet?.let { finishBurstRaw(it, list, kept) }
                // Fewer than half of the sharpest frames lined up: worth saying (iPhone FewFramesLinedUp).
                val few = stacked != null && FewFramesLinedUp.isFew(stacked.used, stacked.intended)
                if (few) DiagnosticsLog.warn("stack.few_frames", mapOf("code" to "STACK_FEW_FRAMES", "used" to stacked!!.used,
                    "intended" to stacked.intended, "note" to "the view moved or too little detail; person told"))
                saved.forEach { recordSetup(it, mode, g, scope = sc) }
                logShotTiming(clock, SystemClock.elapsedRealtimeNanos())
                val last = saved.firstOrNull()
                last?.let { run?.add(it, flip) }   // a series' timelapse uses each shot's best photo (its whole picture)
                _state.update { it.copy(message = when {
                        few -> qty(R.plurals.stack_saved_few, stacked!!.used)
                        mode == ShootMode.STACK -> str(R.string.stack_saved)
                        rawNotice == BurstRawRule.Notice.TOO_LONG -> str(R.string.burst_raw_too_long)
                        rawNotice == BurstRawRule.Notice.ZOOMED -> str(R.string.burst_raw_needs_1x)
                        rawNotice == BurstRawRule.Notice.STORAGE -> str(R.string.burst_raw_storage_low)
                        burstRawCount != null && burstRawCount > 0 -> str(R.string.burst_saved_raw)
                        else -> str(R.string.burst_saved)
                    },
                    photosSaved = it.photosSaved + 1, lastPhoto = last ?: it.lastPhoto, pendingSaves = it.pendingSaves - 1, progress = null) }
            } catch (e: Throwable) {
                rawSet?.let { abandonBurstRaw(it, "burst not saved") }
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1, progress = null) }
                fail(if (mode == ShootMode.STACK) "STACK_NOT_SAVED" else "BURST_NOT_SAVED",
                    str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    private fun onJpeg(r: ImageReader) {
        val image = r.acquireNextImage() ?: return
        val sensorTs = image.timestamp
        val bytes = try {
            val buf = image.planes[0].buffer
            ByteArray(buf.remaining()).also { buf.get(it) }
        } finally {
            image.close()
        }
        if (darkCollect != null) { darkFrame(bytes); return }
        longRun?.let { if (it.awaiting) { longFrame(it, bytes); return } }
        if (collector != null) { collect(bytes, sensorTs); return }
        // J18: a photo of a Stack burst that Stop and keep cancelled (it was already on its way): not a photo of its own.
        if (discardStackJpegs > 0 && SystemClock.elapsedRealtime() < discardUntilMs) {
            discardStackJpegs--
            synchronized(startRotations) { startRotations.pollFirst() }
            DiagnosticsLog.info("stack.cancelled_frame_dropped", mapOf("left" to discardStackJpegs))
            return
        }
        bracketRun?.let { bracketFrame(it, bytes); return }
        focusRun?.let { focusFrame(it, bytes); return }
        synchronized(startRotations) { startRotations.pollFirst() }
        // The camera is free again now; adjusting and saving continue on the save thread, in the order taken.
        val ui = _state.value
        val moved = lastShotMoved
        // The one normal photo a focus bracket fell back to: its message says so (E14).
        val focusFellBack = focusFallbackNote.also { focusFallbackNote = false }
        val run = repeatRun   // the series this photo belongs to (for its timelapse)
        val noRaw = rawSkippedForZoom
        val noRawNoScope = rawSkippedNoScope
        val noRawStorage = rawSkippedStorage
        val wholeSensor = rawWholeSensorZoomed
        val isFull = fullAtPress.also { fullAtPress = false }
        val fullLowStorage = fullStorageLow.also { fullStorageLow = false }
        val noRawFull = rawSkippedFull.also { rawSkippedFull = false }
        val swZoom = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        // The shot's own adjustments (read at the press or the shot in takePhoto), not those in force as it arrives.
        val adjust = shotPicture ?: ui.settings.adjustments
        // A photo with RAW counts 2 toward the press queue's save limit until it is saved.
        val withRawSave = singleRawAtShot.also { singleRawAtShot = false }
        if (withRawSave) savingRaw.incrementAndGet()
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val name = (pairedPhotoName.also { pairedPhotoName = null } ?: PhotoNaming.next(context, ShootMode.SINGLE)) + ".jpg"
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val crop = shotCrop
        val whole = timelapseCopyFor(run, crop)
        val clock = shotClock.also { shotClock = null }
        _state.update { it.copy(capturing = false, pendingSaves = it.pendingSaves + 1) }
        // On the thumbnail now, while it is adjusted and saved behind (QuickPreview.kt).
        val seq = previewCount.incrementAndGet()
        showQuickPreview(bytes, clock, seq)
        saver.execute {
            val t0 = SystemClock.elapsedRealtime()
            try {
                // Full resolution: adjusted, cropped or zoomed by the app only when its pixels fit the memory rule
                // (FullResolutionRule.processInApp); otherwise saved as the camera made it, logged.
                val fullPx = if (isFull) android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    .also { android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size, it) }
                    .let { it.outWidth.toLong() * it.outHeight } else 0L
                val asMade = isFull && !FullResolutionRule.processInApp(fullPx, Runtime.getRuntime().maxMemory())
                if (asMade && (swZoom > 1.01f || !adjust.isNeutral || (crop != null && !crop.isWhole)))
                    DiagnosticsLog.warn("photo.resolution_as_made", mapOf("code" to "PHOTO_RESOLUTION", "pixels" to fullPx,
                        "heap" to Runtime.getRuntime().maxMemory(), "line" to "photo resolution [PHOTO_RESOLUTION] Full photo of " +
                            "${fullPx / 1_000_000} MP saved as the camera made it: picture adjustments, aspect ratio and app zoom " +
                            "need ${LargeFileGuard.megabytes(fullPx * 12)} of memory, the app has ${LargeFileGuard.megabytes(Runtime.getRuntime().maxMemory())}"))
                val out = if (asMade) bytes else PhotoSaver.process(context.cacheDir, bytes, swZoom, adjust, dark, crop, whole)
                val uri = PhotoSaver.saveJpeg(context, out, name, flip)
                logShotTiming(clock, SystemClock.elapsedRealtimeNanos())
                run?.add(uri, flip)
                recordSetup(uri, ShootMode.SINGLE, g, scope = sc)
                DiagnosticsLog.info("photo.saved", mapOf("name" to PhotoNaming.logName(context, name), "bytes" to out.size, "uri" to uri.toString(),
                    "softwareZoom" to swZoom, "adjusted" to (!adjust.isNeutral && !asMade), "adjustments" to adjust.toString(),
                    "processMs" to SystemClock.elapsedRealtime() - t0, "resolution" to if (isFull) "full" else "standard",
                    // J15: format, pixel size (header only) and bytes; its RAW, when taken, is logged by raw.saved.
                    "line" to SavedPhotoLine.text(PhotoNaming.logName(context, name), SavedPhotoLine.Part("JPEG",
                        android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                            .also { android.graphics.BitmapFactory.decodeByteArray(out, 0, out.size, it) }
                            .let { if (it.outWidth > 0) PixelSize(it.outWidth, it.outHeight) else null }, out.size.toLong()),
                        null, null)))
                _state.update { it.copy(message = str(when {
                        focusFellBack -> R.string.focus_bracket_unsupported
                        moved -> R.string.moved_during_shot
                        fullLowStorage -> R.string.full_storage_low
                        noRawFull -> R.string.raw_skipped_full
                        noRawNoScope -> R.string.raw_no_scope
                        noRaw -> R.string.raw_needs_1x
                        noRawStorage -> R.string.raw_storage_low
                        wholeSensor -> R.string.raw_whole_sensor_saved
                        else -> R.string.photo_saved
                    }),
                    photosSaved = it.photosSaved + 1, lastPhoto = uri, lastPhotoSeq = seq,
                    pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {   // includes OutOfMemoryError: a failed save must be reported, never lost silently
                // The quick preview of a photo that was not saved goes: the thumbnail must not show a photo that is not there.
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1,
                    quickPreview = if (it.quickPreviewSeq == seq) null else it.quickPreview) }
                fail("PHOTO_NOT_SAVED", str(R.string.err_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            } finally {
                if (withRawSave) savingRaw.decrementAndGet()
            }
        }
    }

    // ---- live-picture analysis -------------------------------------------------------------------

    private fun onAnalysisFrame(r: ImageReader, caps: CameraCaps, session: AnalysisSessions.Session) {
        val image = try { r.acquireLatestImage() } catch (e: IllegalStateException) { null } ?: return
        try {
            // A frame from a session that has ended (pause and reopen): drop it before touching any shared state.
            if (!analysisSessions.isCurrent(session)) return
            val plane = image.planes[0]
            val now = SystemClock.elapsedRealtime()
            val buf = plane.buffer
            // One reused array (AnalysisRates.kt): a new ~1.2 MB array per frame, up to 30 a second, kept the GC busy.
            // Every reader below uses it synchronously on this thread, before the next frame. The buffer belongs to
            // this camera session only, so an old session's late frame can never overwrite it.
            val bytes = session.luma.fill(buf.remaining()) { buf.get(it, 0, it.size) }
            if (session.luma.allocations != lumaAllocsLogged) {
                lumaAllocsLogged = session.luma.allocations
                DiagnosticsLog.info("analysis.luma_buffer", mapOf("bytes" to bytes.size, "allocations" to lumaAllocsLogged))
            }
            val frame = LumaFrame(bytes, image.width, image.height, plane.rowStride)
            if (!analysisSessions.isCurrent(session)) return   // checked again before each block that writes shared state
            checkHeat(now)
            val rates = analysisRates
            // Picture movement, 10 times a second as on the iPhone (5 when the phone is hot); it ran on every frame.
            val prev = prevGrid
            val grid = if (prev == null || AnalysisRates.due(now, prevGridMs, rates.motionMs)) FrameAnalyzer.motionGrid(frame) else null
            if (grid != null && prev != null && now > prevGridMs) {
                val match = FrameAnalyzer.shiftVector(prev, grid)
                val cells = kotlin.math.sqrt(match[0] * match[0] + match[1] * match[1])
                val photoPxPerCell = caps.jpegSize.width.toFloat() / FrameAnalyzer.MOTION_GRID_W
                val detailed = FrameAnalyzer.detail(grid) >= DriftMeasure.MIN_DETAIL
                val swZoom = if (caps.zoomKind == ZoomKind.SOFTWARE) _state.value.settings.zoom else 1f
                imageShiftPxPerS = if (!detailed) null
                    // Camera zoom (ratio or crop) is already in the analysis frames; in-app zoom is not.
                    else cells * photoPxPerCell * swZoom * 1000f / (now - prevGridMs)
                driftFrame(match, detailed, (now - prevGridMs) / 1000f, now, caps, swZoom)
                // Battery package: is the picture still (grid unchanged, no shift, phone not turning)? Only matters
                // while the saver caps the camera; then 10 s of stillness brings the camera to 10 fps.
                if (stillResetAsked) { stillResetAsked = false; stillScene.reset() }
                val stillSample = StillScene.stillSample(StillScene.meanAbsDiff(prev, grid), cells, motion.rotationSpeed)
                val stillNow = stillScene.update(now, stillSample)
                if (stillNow != pictureStill) {
                    pictureStill = stillNow
                    if (saverCapNow()) {
                        DiagnosticsLog.info("battery.still_picture", mapOf("still" to stillNow,
                            "effect" to if (stillNow) "camera ${PowerSaverPolicy.STILL_CAMERA_FPS} fps" else "camera ${PowerSaverPolicy.IDLE_CAMERA_FPS} fps"))
                        handler?.post { updateRepeating() }
                    }
                }
            }
            if (!analysisSessions.isCurrent(session)) return   // the camera closed during this frame
            if (grid != null) { prevGrid = grid; prevGridMs = now }
            // Lucky: every live frame is scored; only frames that will be kept are copied.
            lucky?.let { luckyFrame(it, image, bytes, plane.rowStride) }
            // Browser remote: ~10 frames a second, copied only while a paired browser is watching.
            val sentToRemote = remote.offerFrame(image, caps)
            // Live-picture notes: frame rate every frame, brightness twice a second.
            checkPicture(bytes, image.width, image.height, plane.rowStride, now, caps)
            // The eyepiece ring, twice a second on a 120 px wide grey copy (EyepieceRing.kt).
            // Read only from a frame whose own zoom is known and is the zoom asked for; otherwise the next frame tries.
            // Scope only (E23): No scope has no eyepiece, so the ring is not looked for at all (less work, not more).
            if (ScopeModeRules.readsEyepieceRing(_state.value.settings.cameraMode) && now - lastRingCheckMs >= EyepieceRing.CHECK_EVERY_MS &&
                checkRing(bytes, image.width, image.height, plane.rowStride, image.timestamp, now, caps)) lastRingCheckMs = now
            // The metering choice (Metering.kt), twice a second in both modes.
            if (now - lastMeterMs >= EyepieceRing.CHECK_EVERY_MS) {
                lastMeterMs = now
                try { meterStep(bytes, image.width, image.height, plane.rowStride, now, caps) } catch (e: Exception) {
                    DiagnosticsLog.warn("metering.failed", mapOf("code" to "METERING_FAILED", "exception" to e.javaClass.simpleName, "message" to e.message))
                }
            }
            // Smart suggestions (E29): one rules step on the main thread twice a second (a time check here, nothing per frame).
            suggestTickDue(now)
            // Live-frame shooting: high-speed burst takes every frame; pre-capture keeps 10 a second.
            val st0 = _state.value.settings
            // With the remote's "frame seen" switch on and a browser watching, the ring keeps exactly the frames sent
            // to the browser, for SeenFrame.KEEP_S seconds (pre-capture then saves its own length of them).
            val hs = hsFrames
            val preMode = st0.shootMode == ShootMode.SINGLE || st0.shootMode == ShootMode.BURST
            val seenWanted = st0.shootMode != ShootMode.VIDEO && remote.seenFrameWanted
            if (hs != null) {
                hs += LiveFrame(Yuv.fromImage(image), image.width, image.height, now, motion.rotationSpeed)
                _state.update { it.copy(progress = "${hs.size}/$hsTarget") }
                if (hs.size >= hsTarget) { hsFrames = null; finishHighSpeed(hs, caps) }
            } else if (seenWanted) {
                if (sentToRemote) preRing.add(LiveFrame(Yuv.fromImage(image), image.width, image.height, now, motion.rotationSpeed, image.timestamp),
                    SeenFrame.ringSeconds(if (preMode) st0.preCaptureS else 0f, true))
            } else if (preMode && (st0.preCaptureS > 0f || st0.preCaptureBest)) {
                val keepS = maxOf(st0.preCaptureS, if (st0.preCaptureBest) PreCaptureBest.WINDOW_S else 0f)
                if (preRing.wants(now, keepS))
                    preRing.add(LiveFrame(Yuv.fromImage(image), image.width, image.height, now, motion.rotationSpeed, image.timestamp), keepS)
            } else {
                preRing.clear()   // nothing keeps live frames now (e.g. the browser left): free their memory
            }
            val ui = _state.value
            val exposureS = (ui.readout.exposureNs ?: 10_000_000L) / 1e9f
            val blur = ShakeJudge.blurPx(motion.rotationSpeed, caps.focalPx * ui.settings.zoom, imageShiftPxPerS, exposureS)
            // No scope: looser limits for a hand or a tripod (E23; Scope keeps the magnified-scope limits).
            val shake = ShakeJudge.level(blur / ScopeModeRules.shakeScale(ui.settings.cameraMode))
            if (shake != ui.shake) _state.update { it.copy(shake = shake) }
            // Motion trigger, about 5 checks a second while armed and nothing else is shooting.
            if (now - lastTriggerMs >= 200) {
                lastTriggerMs = now
                checkTrigger(frame, caps, now)
            }
            // Histogram, blown areas, overview and peaking: about 6 times a second is enough to look live.
            if (!analysisSessions.isCurrent(session)) return
            if (AnalysisRates.due(now, lastStatsMs, rates.statsMs)) {
                lastStatsMs = now
                // Always measured: Haze needs the picture's dark level, for the live view and the photo.
                // Inside the eyepiece's circle only, when there is one: the black edge is not part of the picture.
                val stats = FrameAnalyzer.stats(frame, caps.sensorOrientation, circle = frameRing?.let {
                    FrameAnalyzer.Circle(it.centreX, it.centreY, it.radius) }, zebraLevel = ui.settings.zebraLevel)
                // Peaking at its own rate (halved when the phone is hot); between passes the last mask stays shown.
                if (!ui.settings.peaking) {
                    _state.update { it.copy(frameStats = stats, peakMask = null, peakArea = null) }
                } else if (AnalysisRates.due(now, lastPeakingMs, rates.peakingMs)) {
                    lastPeakingMs = now
                    val area = visibleArea
                    val peaks = FrameAnalyzer.peaking(frame, caps.sensorOrientation, area[0], area[1], area[2], area[3])
                    _state.update { it.copy(frameStats = stats, peakMask = peaks, peakArea = area.copyOf()) }
                } else {
                    _state.update { it.copy(frameStats = stats) }
                }
            }
            focusAid(frame, caps, now)
        } catch (e: Exception) {
            DiagnosticsLog.warn("analysis.frame_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        } finally {
            image.close()
        }
    }

    // ---- Eyepiece ring (EyepieceRing.kt; the iPhone's CameraModel ringMeasured / fitZoomToEyepiece) -----

    // Replaced (on the analysis thread) when No scope starts, so Scope later starts its ring reading afresh (E23).
    private var ringWatch = RingWatch()
    private var ringKeeper = RingKeeper()
    /** Each live frame's own zoom by sensor timestamp, filled from the capture results (camera thread). */
    private val frameZooms = FrameZoomLog()
    private var lastRingCheckMs = 0L
    /** Readings waiting for a frame's zoom, and the zoom asked for when a stale frame was last logged. */
    private var ringZoomMisses = 0
    private var ringStaleLogged = 0.0
    private var ringStaleLogMs = 0L
    /** The hint last logged (Side name, or "none"). */
    private var ringHintLogged = "none"
    /** The ring in the frame last read (sensor layout, at that frame's zoom), for the exposure warnings. */
    @Volatile private var frameRing: EyepieceRing.Ring? = null
    /** The ring as published (screen, remote), in zoom-1 terms: what Fit to eyepiece uses, from any zoom. */
    @Volatile private var publishedRing: EyepieceRing.Ring? = null
    /** The eyepiece ring's metering correction (EV): one part of the metering choice's (meterBiasEv). */
    @Volatile private var ringBiasEv = 0.0
    /** Metering choice's correction (EV) added to the person's EV in baseRequest (Metering.kt); the EV setting is never changed. */
    @Volatile private var meterBiasEv = 0.0
    /** Analysis thread: the metering choice's parts and log lines (Metering.kt MeteringWatch), twice a second. */
    private val meteringWatch = MeteringWatch()
    private var lastMeterMs = 0L

    /**
     * Analysis thread, twice a second: the metering choice's correction from the ring's, the area measured in a 120 px
     * grey copy (Centre-weighted; Spot only on a camera without AE regions, else for the log) and the blown share of the
     * last statistics (Protect highlights). Applied to the repeating request only when it changes (≥ 0.15 EV).
     */
    private fun meterStep(y: ByteArray, w: Int, h: Int, stride: Int, now: Long, caps: CameraCaps) {
        val ui = _state.value
        val s = ui.settings
        val mode = s.metering
        meteringWatch.setMode(mode)
        meteringWatch.appSpot = caps.aeRegions < 1
        val area = if (mode.needsAreaMeasure) {
            val (small, smallH) = EyepieceRing.downsample(y, w, h, stride)
            val circle = frameRing?.let { Metering.Circle(it.centreX, it.centreY, it.radius) }
            val (sx, sy) = spotPoint(s, caps)
            Metering.measure(mode, small, EyepieceRing.SEARCH_WIDTH, smallH, circle, sx.toDouble(), sy.toDouble())
        } else null
        val blown = if (mode.needsBlownShare) ui.frameStats?.blownFraction?.toDouble() else null
        val out = meteringWatch.update(ringBiasEv, area, blown, s.exposureMode == ExposureMode.AUTO && !ui.aeLocked, now / 1000.0)
        out.lines.forEach { DiagnosticsLog.info("metering", mapOf("code" to "METERING", "line" to it, "mode" to mode.raw)) }
        if (out.biasChanged || meterBiasEv != meteringWatch.bias) {
            meterBiasEv = meteringWatch.bias
            handler?.post { updateRepeating() }
        }
    }

    /** The spot's centre in the analysis frame's sensor layout (0..1): the tap point, else the picture's centre. */
    private fun spotPoint(s: CameraSettings, caps: CameraCaps): Pair<Float, Float> {
        val (nx, ny) = _state.value.tapPoint ?: (0.5f to 0.5f)
        return CameraMath.viewToSensor(nx, ny, caps.sensorOrientation)
    }

    /** Spot on a camera with AE regions: a full-weight region at the spot (null otherwise: the camera meters as usual). */
    private fun spotRegion(s: CameraSettings, caps: CameraCaps): Array<MeteringRectangle>? {
        if (s.metering != MeteringMode.SPOT || caps.aeRegions < 1) return null
        val (sx, sy) = spotPoint(s, caps)
        return arrayOf(MeteringRectangle(sensorRect(sx, sy, caps), MeteringRectangle.METERING_WEIGHT_MAX))
    }

    /** Camera thread: the zoom a capture result says its frame was taken at (frames are never zoomed in the app). */
    private fun appliedZoom(request: CaptureRequest, result: CaptureResult): Double {
        val caps = hwCaps ?: return 1.0
        return when (caps.zoomKind) {
            ZoomKind.RATIO -> (result.get(CaptureResult.CONTROL_ZOOM_RATIO) ?: request.get(CaptureRequest.CONTROL_ZOOM_RATIO) ?: 1f).toDouble()
            ZoomKind.CROP -> (result.get(CaptureResult.SCALER_CROP_REGION) ?: request.get(CaptureRequest.SCALER_CROP_REGION))
                ?.let { if (it.width() > 0) caps.activeWidth.toDouble() / it.width() else 1.0 } ?: 1.0
            ZoomKind.SOFTWARE -> 1.0
        }
    }

    /**
     * Analysis thread: looks for the ring in a frame whose zoom is known and is the zoom asked for, keeps a ring seen at
     * a lower zoom while only an arc is in view (RingKeeper), keeps the metering on the image only, publishes and logs
     * changes. Returns false when this frame could not be read (its zoom not known yet, or not the zoom asked for).
     */
    private fun checkRing(y: ByteArray, w: Int, h: Int, stride: Int, timestampNs: Long, now: Long, caps: CameraCaps): Boolean {
        val ui = _state.value
        val s = ui.settings
        val frameZoom = frameZooms.zoomOf(timestampNs)
        if (frameZoom == null) {
            if (++ringZoomMisses == 30) DiagnosticsLog.warn("eyepiece.ring_no_zoom", mapOf("code" to "RING_NO_FRAME_ZOOM",
                "line" to "eyepiece ring: 30 frames without their zoom in the capture results; ring not read", "zoomKind" to caps.zoomKind.name))
            return false
        }
        ringZoomMisses = 0
        // Frames are zoomed by the camera (ratio or crop); zoom in the app never reaches them.
        val asked = if (caps.zoomKind == ZoomKind.SOFTWARE) 1.0 else s.zoom.toDouble()
        if (!EyepieceRing.sameZoom(frameZoom, asked)) {
            // Logged once per zoom asked, at most every 2 s (a slider drag asks many).
            if (asked != ringStaleLogged && now - ringStaleLogMs >= 2000) {
                ringStaleLogged = asked; ringStaleLogMs = now
                DiagnosticsLog.info("eyepiece.ring", mapOf("line" to String.format(java.util.Locale.US,
                    "eyepiece ring: reading skipped, frame at zoom %.2f while %.2f is asked", frameZoom, asked)))
            }
            return false
        }
        var found: EyepieceRing.Result? = null
        val reading = try {
            val (small, smallH) = EyepieceRing.downsample(y, w, h, stride)
            val f = EyepieceRing.find(small, EyepieceRing.SEARCH_WIDTH, smallH)
            found = f
            ringKeeper.next(f, frameZoom, now, motion.rotationSpeed.toDouble(), small, EyepieceRing.SEARCH_WIDTH, smallH)
        } catch (e: Exception) {
            DiagnosticsLog.warn("eyepiece.ring_failed", mapOf("code" to "RING_CHECK_FAILED",
                "exception" to e.javaClass.simpleName, "message" to e.message, "frame" to "${w}x$h"))
            return true
        }
        found?.let { noteRingReason(it, now, frameZoom) }
        frameRing = reading.frame
        val out = ringWatch.measured(reading.result, reading.frame, frameZoom, caps.zoomMax.toDouble(),
            s.exposureMode == ExposureMode.AUTO && !ui.aeLocked)
        val ring = ringWatch.published
        val screen = ring?.let { EyepieceRing.uprightOffset(it, caps.sensorOrientation) }
        (reading.lines + out.lines).forEach { line ->
            DiagnosticsLog.info("eyepiece.ring", mapOf("line" to line, "frameZoom" to frameZoom, "screenOffset" to screen?.let {
                String.format(java.util.Locale.US, "%+.2f,%+.2f", it.first, it.second) }))
        }
        // The ring's correction is one part of the metering choice's (meterStep applies it within half a second).
        if (out.biasChanged) ringBiasEv = ringWatch.bias
        if (out.publishedChanged || out.biasChanged) {
            publishedRing = ring
            val info = if (ring == null || screen == null) null else EyepieceRing.Info(
                EyepieceRing.fitZoom(ring, caps.zoomMax.toDouble()), screen.first, screen.second, ringWatch.bias)
            _state.update { it.copy(eyepieceRing = info) }
            // Eyepiece square's live mask follows the circle.
            if (out.publishedChanged) refreshAspectMask()
        }
        // The hint the Zoom tab shows, logged with the screen offset each time it changes (follow-up B, as the iPhone).
        val hintSide = screen?.let { EyepieceRing.side(it.first, it.second) }
        val hintKey = hintSide?.name ?: "none"
        if (hintKey != ringHintLogged) {
            ringHintLogged = hintKey
            DiagnosticsLog.info("eyepiece.ring", mapOf("line" to "eyepiece ring: hint " +
                (hintSide?.let { "\"${EyepieceRing.hintEnglish(it)}\"" } ?: "none") + " (screen offset " +
                (screen?.let { String.format(java.util.Locale.US, "%+.2f,%+.2f", it.first, it.second) } ?: "none") + ")",
                "frameZoom" to frameZoom))
        }
        return true
    }

    /** Analysis thread: the finder's reasons counted over 30 s in Scope ([RING_REASONS] line), for tuning and the device check. */
    private val ringReasonTally = HashMap<String, Int>()
    private var ringReasonTallySinceMs: Long? = null

    /**
     * Analysis thread (operator 2027-01-01, "No telescope seen"): the finder's own reading (before a kept ring stands in
     * for it), as a typed reason, for NoTelescopeWatch on the main thread; and the reasons tallied, logged every 30 s.
     */
    private fun noteRingReason(found: EyepieceRing.Result, now: Long, frameZoom: Double) {
        val reasonName = when (found) {
            is EyepieceRing.Result.Found -> { ringFinderNoTelescope = now to false; "ring" }
            is EyepieceRing.Result.None -> {
                ringFinderNoTelescope = now to found.saysNoTelescope
                // partialArc by how dark its dark side is (tens of levels), as on the iPhone.
                found.kind.key + (found.dark?.let { "(dark ${(it / 10).toInt() * 10}s)" } ?: "")
            }
        }
        ringFinderHits = ((ringFinderHits shl 1) or (if (found is EyepieceRing.Result.Found) 1 else 0)) and 0x3FF
        ringReasonTally[reasonName] = (ringReasonTally[reasonName] ?: 0) + 1
        val since = ringReasonTallySinceMs
        if (since == null) { ringReasonTallySinceMs = now; return }
        if (now - since >= 30_000L) {
            // [RING_REASONS]: what the finder said over 30 s in Scope (tuning the no-telescope reasons; device check).
            val parts = ringReasonTally.entries.sortedByDescending { it.value }.joinToString(", ") { "${it.key} ${it.value}" }
            DiagnosticsLog.info("eyepiece.ring_reasons", mapOf("line" to "eyepiece ring: finder readings over 30 s [RING_REASONS]: $parts; zoom " +
                String.format(java.util.Locale.US, "%.1f", frameZoom)))
            ringReasonTally.clear()
            ringReasonTallySinceMs = now
        }
    }

    /** Zoom just far enough to crop the ring away (the Zoom tab's and the remote's "Fit to eyepiece"). */
    fun fitToEyepiece(source: String) {
        val ui = _state.value
        val caps = ui.caps
        val zoom = ui.settings.zoom.toDouble()
        // No scope has no eyepiece (E23): Fit to eyepiece is hidden there; a remote asking for it is told so.
        if (!ScopeModeRules.showsFitToEyepiece(ui.settings.cameraMode)) {
            DiagnosticsLog.info("eyepiece.fit", mapOf("source" to source, "mode" to ui.settings.cameraMode.logName,
                "line" to "eyepiece ring: Fit to eyepiece not offered in No scope; zoom left at %.2f".format(java.util.Locale.US, zoom)))
            _state.update { it.copy(message = str(R.string.fit_scope_only)) }
            return
        }
        val r = publishedRing
        if (r == null || caps == null) {
            DiagnosticsLog.info("eyepiece.fit", mapOf("source" to source, "line" to String.format(java.util.Locale.US,
                "eyepiece ring: Fit to eyepiece – no ring seen, zoom left at %.2f", zoom)))
            _state.update { it.copy(message = str(R.string.ring_none)) }
            return
        }
        // The published ring is in zoom-1 terms, so its fit factor is the zoom to set, from any zoom (in or out).
        val target = EyepieceRing.fitZoom(r, caps.zoomMax.toDouble())
        DiagnosticsLog.info("eyepiece.fit", mapOf("source" to source, "line" to String.format(java.util.Locale.US,
            "eyepiece ring: Fit to eyepiece, zoom %.2f → %.2f (circle off-centre %+.2f,%+.2f)%s", zoom, target, r.offsetX, r.offsetY,
            if (target >= caps.zoomMax) "; limited by the maximum zoom" else ""), "keptFromZoom" to ringKeeper.kept?.zoomSeen))
        updateSettings { it.copy(zoom = target.toFloat()) }
    }

    // ---- Photos' aspect ratio (AspectRatio.kt, feat/aspectratio) -------------------------------------------

    /** Who asked for the aspect ratio change in progress (setAspectRatio), for the log line. */
    @Volatile private var aspectSource: String? = null

    /**
     * Photos' aspect ratio from the Shoot tab's More… card ("screen") or a remote ("remote"): saved with the mode's
     * camera settings; Eyepiece square in No scope is used as 1:1 (updateSettings logs it). The camera is not touched.
     */
    fun setAspectRatio(ratio: AspectRatio, source: String) {
        aspectSource = source
        try { updateSettings { it.copy(aspectRatio = ratio) } } finally { aspectSource = null }
    }

    /** The metering choice (Metering.kt) from the Exposure tab ("screen") or a remote: per mode; updateSettings logs it. */
    fun setMetering(mode: MeteringMode, source: String) {
        aspectSource = source
        try { updateSettings { it.copy(metering = mode) } } finally { aspectSource = null }
    }

    /** Single's exposure bracketing (Bracketing.kt) from the Shoot tab's More… card or a remote; updateSettings logs it. */
    fun setBracket(b: BracketSettings, source: String) {
        val c = b.clamped()
        aspectSource = source
        try {
            updateSettings { it.copy(bracketShots = c.shots, bracketStepThirds = c.stepThirds, bracketMerge = c.merge == true,
                focusBracketShots = c.focusShots ?: 0) }
        } finally { aspectSource = null }
    }

    /** The zebra level (ZebraLevel.kt), per phone; choosing one turns the exposure warnings on, so it shows. */
    fun setZebraLevel(level: Int, source: String) {
        val l = ZebraLevel.from(level)
        val before = _state.value.settings
        DiagnosticsLog.info("zebra.level", mapOf("code" to "ZEBRA_LEVEL", "line" to
            "zebras: level ${before.zebraLevel} % → $l % (marked from ${ZebraLevel.threshold(l)} of 255, solid from ${ZebraLevel.solid(l)}; asked by $source)" +
                (if (!before.exposureWarnings) "; exposure warnings turned on" else "") + " [ZEBRA_LEVEL]"))
        updateSettings { it.copy(zebraLevel = l, exposureWarnings = true) }
    }

    /**
     * The eyepiece circle in the upright picture a photo is saved from, at the zoom now (AspectRing: the zoom-1 ring
     * mapped to the camera's zoom, turned upright, scaled by the in-app zoom), or null when no circle is seen.
     */
    private fun aspectRing(s: CameraSettings, caps: CameraCaps?): PictureCircle? {
        val r1 = publishedRing ?: return null
        if (caps == null) return null
        val software = caps.zoomKind == ZoomKind.SOFTWARE
        return AspectRing.inPicture(r1, if (software) 1.0 else s.zoom.toDouble(), if (software) s.zoom.toDouble() else 1.0,
            caps.sensorOrientation)
    }

    /** The crop a photo taken now gets and the circle it was placed on; null for the whole picture (4:3, Video mode). */
    /**
     * Auto's shape shown now (build 13, AutoAspect: Eyepiece square or the whole picture), kept between readings for its
     * margin; null when Auto is not in use.
     */
    @Volatile private var autoShape: AutoShape? = null

    /**
     * Auto (Scope's default): the shape for the eyepiece circle now, with the margin from the shape shown before; a
     * change is logged (ASPECT_RATIO, the iPhone's line). Null when Auto is not in use.
     */
    private fun autoShapeNow(s: CameraSettings, caps: CameraCaps?): AutoShape? {
        if (AspectRatio.usable(s.aspectRatio, s.cameraMode.key) != AspectRatio.AUTO || s.shootMode == ShootMode.VIDEO) {
            autoShape = null
            return null
        }
        val before = autoShape
        val next = AutoAspect.decide(before?.shape, AutoAspect.coverage(aspectRing(s, caps), AspectCrop.FRAME_ASPECT))
        autoShape = next
        if (before?.shape != next.shape) DiagnosticsLog.info("aspect_ratio.auto", mapOf("code" to "ASPECT_RATIO", "shape" to next.shape.recordName,
            "from" to before?.shape?.recordName, "coverage" to next.coverage?.let { Math.round(it * 100) / 100.0 },
            "line" to AutoAspect.changedLine(next)))
        return next
    }

    private fun aspectCropNow(s: CameraSettings = _state.value.settings): Pair<AspectCrop, PictureCircle?>? {
        if (s.shootMode == ShootMode.VIDEO) return null
        val chosen = AspectRatio.usable(s.aspectRatio, s.cameraMode.key)
        val auto = chosen == AspectRatio.AUTO
        val ratio = if (auto) autoShapeNow(s, _state.value.caps)?.shape ?: AspectRatio.STANDARD else chosen.also { autoShape = null }
        if (ratio == AspectRatio.STANDARD) return null
        val ring = if (ratio == AspectRatio.EYEPIECE_SQUARE) aspectRing(s, _state.value.caps) else null
        return AspectCrop.plan(ratio, AspectCrop.FRAME_ASPECT, ring?.centreX, ring?.centreY, ring?.radius).copy(auto = auto) to ring
    }

    /**
     * At a press: the crop this shot's photos get (taken now, never at save time) at the shot's hold (holdAtPress runs
     * first), logged with the circle used; Auto's choice and why logged too (ASPECT_CROP, the iPhone's line).
     */
    private fun aspectCropAtPress(shot: String): AspectCrop? {
        val s = _state.value.settings
        if (AspectRatio.usable(s.aspectRatio, s.cameraMode.key) == AspectRatio.AUTO && s.shootMode != ShootMode.VIDEO) {
            val shape = autoShapeNow(s, _state.value.caps)
            if (shape != null) DiagnosticsLog.info("aspect_ratio.auto_press", mapOf("code" to "ASPECT_CROP", "shot" to shot,
                "shape" to shape.shape.recordName, "coverage" to shape.coverage?.let { Math.round(it * 100) / 100.0 },
                "line" to AutoAspect.pressLine(shape, shot)))
        }
        val (plain, ring) = aspectCropNow(s) ?: return null
        val crop = plain.atHold(shotHold.angle)
        DiagnosticsLog.info("aspect_ratio.press", mapOf("code" to "ASPECT_CROP", "ratio" to crop.ratio.recordName,
            "cropSource" to crop.source, "crop" to crop.sent.joinToString(","), "ring" to ring?.text, "clamped" to crop.clamped,
            "auto" to crop.auto, "hold" to shotHold.angle,
            "shot" to shot, "line" to "aspect ratio: ${if (crop.auto) "Auto as " else ""}${crop.ratio.recordName} taken at the press for $shot (" + when (crop.source) {
                "ring" -> "around the eyepiece circle ${ring?.text}" + if (crop.clamped) ", clamped to the frame" else ""
                "centre" -> "no eyepiece circle seen, frame centre"
                else -> "centred"
            } + ", hold ${shotHold.angle}°) [ASPECT_CROP]"))
        return crop
    }

    /** The live picture's mask (state aspectMask), when the ratio, mode, zoom or the eyepiece circle change. */
    private fun refreshAspectMask() {
        val mask = aspectCropNow()?.first
        if (mask != _state.value.aspectMask) _state.update { it.copy(aspectMask = mask) }
    }

    /**
     * Where a Repeat timelapse's whole-picture copy of this shot's photo goes (null: none needed: no series, no
     * timelapse, star trails make the timelapse's frames, or the photo is not cropped).
     */
    private fun timelapseCopyFor(run: RepeatRunState?, crop: AspectCrop?): java.io.File? {
        if (run == null || crop == null || crop.isWhole || !run.plan.timelapse || run.plan.trails) return null
        return java.io.File(context.cacheDir, "timelapse-whole-${run.startMs}-${run.copies.incrementAndGet()}.jpg")
    }

    // ---- Focus number (loupe) and scope focus helper ---------------------------------------------------

    private val focusTracker = FocusTracker()
    private val focusGate = FocusRateGate()
    private val helperTracker = FocusHelperTracker()
    private val helperFeedback = FocusFeedback()
    private val feedbackPlayer = FocusFeedbackPlayer(context)
    @Volatile private var focusResetAsked: String? = null
    private var focusAidOn = false
    private var lastFocusLogMs = 0L
    /** The loupe's state before the helper turned it on (put back at Done). */
    private var loupeBeforeHelper = false

    /**
     * Analysis thread: while the loupe is open (or the helper runs), the loupe's area is measured 5 times a second
     * (iPhone FocusAid.swift); the helper's tracker, sound and vibration are fed from the same readings.
     */
    private fun focusAid(frame: LumaFrame, caps: CameraCaps, now: Long) {
        val ui = _state.value
        val on = ui.settings.loupe || ui.scopeFocusOn
        if (!on) {
            if (focusAidOn) {
                focusAidOn = false; focusGate.closed(); focusTracker.reset()
                _state.update { it.copy(focusReading = null) }
                DiagnosticsLog.info("focus.aid_off")
            }
            return
        }
        if (!focusAidOn) {
            focusAidOn = true; focusGate.opened(now); focusTracker.reset()
            DiagnosticsLog.info("focus.aid_on", mapOf("area" to visibleArea.joinToString { "%.3f".format(java.util.Locale.US, it) }))
        }
        if (focusGate.firstReadingOverdue(now)) DiagnosticsLog.warn("focus.aid_self_check", mapOf("result" to "FAIL",
            "why" to "no reading within ${FocusRateGate.FIRST_READING_LIMIT_MS} ms of the loupe opening"))
        if (!focusGate.due(now)) return
        val area = visibleArea
        val r = FocusArea.sensorRect(area, caps.sensorOrientation, frame.w, frame.h)
        val m = FocusMeter.measure(frame, r[0], r[1], r[2], r[3]) ?: return
        focusGate.measured(now)?.let { ms -> DiagnosticsLog.info("focus.aid_self_check", mapOf("result" to "PASS", "firstReadingMs" to ms)) }
        focusResetAsked?.let { source ->
            focusResetAsked = null
            focusTracker.reset()
            if (ui.scopeFocusOn) helperTracker.reset()
            DiagnosticsLog.info("focus.best_reset", mapOf("source" to source))
        }
        val (reading, reason) = focusTracker.update(m.score, m.starSize, (area[0] + area[2]) / 2.0, (area[1] + area[3]) / 2.0, ui.settings.zoom.toDouble())
        reason?.let { DiagnosticsLog.info("focus.best_reset", mapOf("source" to it)) }
        var helper: FocusHelperReading? = null
        if (ui.scopeFocusOn) {
            helper = helperTracker.add(m.score.toDouble(), m.starSize?.toDouble(), m.brightness.toDouble())
            val cue = helperFeedback.update(helper, ui.focusSound, ui.focusHaptic)
            if (cue.toneHz != null || cue.haptic) feedbackPlayer.play(cue)
            if (cue.click || cue.haptic) DiagnosticsLog.info("focus.helper_at_best", mapOf("score" to "%.2f".format(java.util.Locale.US, helper.score),
                "best" to "%.2f".format(java.util.Locale.US, helper.best), "sound" to ui.focusSound, "haptic" to ui.focusHaptic))
        }
        _state.update { it.copy(focusReading = reading, helperReading = helper ?: it.helperReading) }
        if (now - lastFocusLogMs >= 5000) {
            lastFocusLogMs = now
            DiagnosticsLog.info("focus.reading", mapOf("text" to reading.text, "rect" to r.joinToString(), "helper" to helper?.numbers,
                "hint" to helper?.hint?.name))
        }
    }

    /** Tapping the loupe's focus number starts the best again (as the iPhone). */
    fun resetFocusBest() { focusResetAsked = "tap"; }

    /**
     * Scope focus helper (iPhone FocusHelperUI.swift / CameraModel.startScopeFocus): holds the phone's lens, opens
     * the loupe, and guides the user while they turn the scope's focus knob. Refused while shooting.
     */
    fun startScopeFocus() {
        handler?.post {
            val ui = _state.value
            if (ui.scopeFocusOn) return@post
            if (!ScopeModeRules.showsScopeFocus(ui.settings.cameraMode)) {
                DiagnosticsLog.info("focus.helper_refused", mapOf("why" to "No scope mode (the assistant is for a scope's focus knob)"))
                _state.update { it.copy(message = str(R.string.scope_focus_scope_only)) }
                return@post
            }
            if (!ui.ready || ui.capturing || ui.progress != null || recording || repeatRun != null || lucky != null || longRun != null ||
                ui.countdown != null || ui.waitingSteady) {
                DiagnosticsLog.info("focus.helper_refused", mapOf("why" to "camera not running or busy"))
                _state.update { it.copy(message = str(R.string.scope_focus_needs_idle)) }
                return@post
            }
            loupeBeforeHelper = ui.settings.loupe
            helperTracker.reset(); helperFeedback.stop()
            val held = holdCameraSettings(focusOnly = true)
            _state.update { it.copy(scopeFocusOn = true, helperReading = null) }
            if (!loupeBeforeHelper) updateSettings { it.copy(loupe = true) }
            DiagnosticsLog.info("focus.helper_start", mapOf("lensDiopters" to held.focusDiopters, "manualLens" to (hwCaps?.manualFocus == true),
                "sound" to ui.focusSound, "haptic" to ui.focusHaptic))
        }
    }

    fun stopScopeFocus(source: String) {
        val ui = _state.value
        if (!ui.scopeFocusOn) return
        releaseCameraSettings()
        helperFeedback.stop(); feedbackPlayer.stop()
        _state.update { it.copy(scopeFocusOn = false, helperReading = null) }
        if (!loupeBeforeHelper && _state.value.settings.loupe) updateSettings { it.copy(loupe = false) }
        DiagnosticsLog.info("focus.helper_stop", mapOf("source" to source, "best" to ui.helperReading?.best, "hint" to ui.helperReading?.hint?.name))
    }

    fun setFocusSound(on: Boolean) {
        _state.update { it.copy(focusSound = on) }
        if (!on && !_state.value.focusHaptic) helperFeedback.stop()
        DiagnosticsLog.info("focus.helper_sound", mapOf("on" to on))
    }

    fun setFocusHaptic(on: Boolean) {
        _state.update { it.copy(focusHaptic = on) }
        DiagnosticsLog.info("focus.helper_haptic", mapOf("on" to on))
    }

    // ---- Lucky (Moon and planets) ------------------------------------------------------------------

    /** One Lucky run: its frame bookkeeping, and what the photo records about the camera at the start. */
    private class LuckyRunState(val run: LuckyImaging.Run<LiveFrame>, val startMs: Long, val takenMillis: Long,
                                val exposureNs: Long?, val iso: Int?, val zoom: Float, val held: Hold) {
        /** Build 13 phone hold: the result's orientation, from the hold at the press (set by startLucky). */
        @Volatile var photoHold: ShotHold = ShotHold.PORTRAIT
        val gaps = FrameGaps()
        @Volatile var lastShownHandled = -1
    }
    @Volatile private var lucky: LuckyRunState? = null

    /**
     * One press in Lucky mode (iPhone: LuckyCapture.runLucky): hold focus, exposure and white balance, then score
     * the target's number of live frames, keeping the sharpest; ends at its frame count, its time limit or a press.
     */
    private fun startLucky() {
        val st = _state.value
        val s = st.settings
        val target = s.luckyTarget
        // Memory first (review H1, 2026-12-27): the kept and spare frames are held until the run ends, then combined.
        // Spares are cut to fit the heap budget, and the larger live-frame size is given up if even the kept frames
        // would not fit at it.
        val keep = LuckyImaging.keepCount(target.frameCount, target.keepFraction)
        val wantedSpares = AlignmentFallback.spareCount(keep)
        val rt = Runtime.getRuntime()
        val maxMemory = rt.maxMemory()
        val usedMemory = rt.totalMemory() - rt.freeMemory()
        val bigSize = st.caps?.luckySize
        val bigPlan = bigSize?.let { LuckyMemory.plan(maxMemory, it.width, it.height, keep, wantedSpares, usedMemory) }
        val useBig = bigPlan?.fits == true
        val normalSize = st.caps?.analysisSize
        val plan = if (useBig) bigPlan else normalSize?.let { LuckyMemory.plan(maxMemory, it.width, it.height, keep, wantedSpares, usedMemory) }
        val planned = if (useBig) bigSize else normalSize
        DiagnosticsLog.info("lucky.memory", mapOf("size" to planned?.let { "${it.width}x${it.height}" }, "keep" to keep,
            "spares" to (plan?.spares ?: wantedSpares), "sparesWanted" to wantedSpares, "fits" to plan?.fits,
            "estimateMB" to plan?.estimateBytes?.div(1_000_000), "budgetMB" to plan?.budgetBytes?.div(1_000_000),
            "maxMemoryMB" to maxMemory / 1_000_000, "usedMB" to usedMemory / 1_000_000, "largerSizeDropped" to (bigSize != null && !useBig)))
        if (plan != null && !plan.fits) DiagnosticsLog.warn("lucky.memory_tight", mapOf("estimateMB" to plan.estimateBytes / 1_000_000,
            "budgetMB" to plan.budgetBytes / 1_000_000, "note" to "no spares; the run may still run out of memory"))
        val run = LuckyImaging.Run<LiveFrame>(target, spares = plan?.spares ?: wantedSpares)
        val exposureNs = if (s.exposureMode == ExposureMode.MANUAL) s.exposureNs else st.readout.exposureNs
        val iso = if (s.exposureMode == ExposureMode.MANUAL) s.iso else st.readout.iso
        val shutterText = exposureNs?.let { CameraMath.shutterText(it) } ?: "?"
        DiagnosticsLog.info("lucky.start", mapOf("target" to target.name, "targetShown" to target.label, "frames" to run.frames, "keep" to run.keep,
            "exposureNs" to exposureNs, "iso" to iso, "zoom" to s.zoom, "focus" to s.focusMode.name,
            "timeLimitS" to run.timeLimitSeconds))
        // Air moves in hundredths of a second: longer shutters blur every frame the same way.
        if (exposureNs != null && exposureNs / 1e9 > LuckyImaging.LONGEST_USEFUL_SHUTTER) {
            DiagnosticsLog.warn("lucky.long_shutter", mapOf("exposureNs" to exposureNs))
            _state.update { it.copy(message = str(R.string.lucky_long_shutter, shutterText)) }
        }
        warnings.checkStorage()
        val held = holdCameraSettings()
        _state.update { it.copy(capturing = true, astroRunning = true, progress = "0/${run.frames}") }
        val begin: () -> Unit = {
            val state = LuckyRunState(run, SystemClock.elapsedRealtime(), System.currentTimeMillis(), exposureNs, iso, s.zoom, held)
            state.photoHold = shotHold   // takePhoto read it at the press
            lucky = state
            remote.frames.runActive = true   // battery package: the browser stream pauses while the run uses every frame
            handler?.postDelayed({
                if (lucky === state) finishLucky(String.format(java.util.Locale.US, "time limit %.0f s", run.timeLimitSeconds))
            }, (run.timeLimitSeconds * 1000).toLong())
            Unit
        }
        // Larger live frames for the run where the camera delivers them at 30 a second (iPhone 12: 1504 x 1128).
        val big = if (useBig) bigSize else null
        if (big == null || recording || !switchAnalysisSize(big, "lucky start", photoRaw = false, onReady = begin)) {
            DiagnosticsLog.info("lucky.frame_size", mapOf("size" to st.caps?.analysisSize?.let { "${it.width}x${it.height}" },
                "why" to when {
                    bigSize == null -> "no larger size at 30 frames a second"
                    !useBig -> "larger size would not fit in memory"
                    else -> "normal size kept"
                }))
            begin()
        }
    }

    /**
     * Camera thread: the live-frame reader at [size] (Lucky's larger frames, or back to the normal size after the run),
     * then the session rebuilt with it; [onReady] runs once configured. False (nothing changed) when the camera isn't
     * open or doesn't support that combination of streams, so the caller carries on at the normal size.
     */
    private fun switchAnalysisSize(size: Size, why: String, photoRaw: Boolean, onReady: () -> Unit): Boolean {
        val camera = device ?: return false
        val caps = _state.value.caps ?: return false
        val h = analysisHandler ?: return false
        val old = analysisReader ?: return false
        if (old.width == size.width && old.height == size.height) { onReady(); return true }
        val reader = ImageReader.newInstance(size.width, size.height, ImageFormat.YUV_420_888, 3)
        val preview = previewSurface ?: run { reader.close(); return false }
        val outs = mutableListOf(OutputConfiguration(preview), OutputConfiguration(reader.surface))
        jpegReader?.let { outs += OutputConfiguration(it.surface) }
        if (photoRaw) rawReader?.let { outs += OutputConfiguration(it.surface) }
        val probe = SessionConfiguration(SessionConfiguration.SESSION_REGULAR, outs, executor!!,
            object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(s: CameraCaptureSession) {}
                override fun onConfigureFailed(s: CameraCaptureSession) {}
            })
        if (!runCatching { camera.isSessionConfigurationSupported(probe) }.getOrDefault(false)) {
            reader.close()
            DiagnosticsLog.warn("lucky.frame_size_unsupported", mapOf("size" to "${size.width}x${size.height}", "why" to why))
            return false
        }
        // A new analysis session for the new reader (feat/androidanalysis): frames still finishing on the old reader
        // stop touching the shared analysis state, and this reader gets its own brightness buffer.
        val analysisSession = analysisSessions.begin()
        reader.setOnImageAvailableListener({ r -> onAnalysisFrame(r, caps, analysisSession) }, h)
        analysisReader = reader
        prevGrid = null
        val started = SystemClock.elapsedRealtime()
        configureSession(camera, caps, null, photoRaw = photoRaw) {
            old.close()
            DiagnosticsLog.info("lucky.frame_size", mapOf("size" to "${size.width}x${size.height}", "why" to why,
                "switchMs" to (SystemClock.elapsedRealtime() - started)))
            onReady()
        }
        return true
    }

    /** Analysis thread: offers one live frame to the run. [y] is the brightness plane with its row stride. */
    private fun luckyFrame(state: LuckyRunState, image: android.media.Image, y: ByteArray, rowStride: Int) {
        val run = state.run
        val w = image.width; val h = image.height
        // The run is ended on the camera thread: every use of it is under its lock.
        val done = synchronized(run) {
            if (run.done) return
            repeat(state.gaps.arrived(image.timestamp)) { run.skipBusy() }
            try {
                run.offer(AstroPixels.fromNv21(y, w, h, rowStride)) {
                    LiveFrame(Yuv.fromImage(image), w, h, SystemClock.elapsedRealtime(), motion.rotationSpeed, image.timestamp, turn = motion.turn())
                }
            } catch (e: Exception) {
                run.unusable("frame could not be read")
                DiagnosticsLog.warn("lucky.frame_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
                false
            }
        }
        val handled = synchronized(run) { run.handled }
        if (handled - state.lastShownHandled >= 5 || done) {
            state.lastShownHandled = handled
            _state.update { it.copy(progress = "${minOf(handled, run.frames)}/${run.frames}") }
        }
        if (done || SystemClock.elapsedRealtime() - state.startMs > run.timeLimitSeconds * 1000) {
            val reason = run.stopReason ?: String.format(java.util.Locale.US, "time limit %.0f s", run.timeLimitSeconds)
            handler?.post { if (lucky === state) finishLucky(reason) }
        }
    }

    /** Ends the Lucky run (camera thread): logs the frames, then lines up, combines and saves on the save thread. */
    private fun finishLucky(reason: String) {
        val state = lucky ?: return
        lucky = null
        remote.frames.runActive = false; lastRunEndMs = SystemClock.elapsedRealtime()
        val run = state.run
        val (q, kept) = synchronized(run) { run.finish(reason); Pair(run.qualities.sorted(), run.kept) }
        val spareFrames = synchronized(run) { run.spareFrames }
        releaseCameraSettings()
        // Back to the normal live-frame size (and RAW for photos) once the run's frames are in.
        _state.value.caps?.let { c ->
            val r = analysisReader
            if (r != null && (r.width != c.analysisSize.width || r.height != c.analysisSize.height)) {
                switchAnalysisSize(c.analysisSize, "lucky end", photoRaw = true) {}
            }
        }
        val seconds = maxOf(0.001, (SystemClock.elapsedRealtime() - state.startMs) / 1000.0)
        DiagnosticsLog.info("lucky.frames", mapOf("stop" to run.stopReason, "seconds" to "%.1f".format(java.util.Locale.US, seconds),
            "received" to run.received, "receivedPerS" to "%.1f".format(java.util.Locale.US, run.received / seconds),
            "scored" to run.measured, "usablePerS" to "%.1f".format(java.util.Locale.US, run.measured / seconds),
            "skippedBusy" to run.skippedBusy, "unusable" to run.unmeasured.toString(),
            "scores" to if (q.isEmpty()) "none" else "best %.2f, median %.2f, worst %.2f, kept down to %.2f".format(java.util.Locale.US,
                q.last(), q[q.size / 2], q.first(), kept.lastOrNull()?.second?.quality ?: 0f),
            "objectPx" to (kept.firstOrNull()?.second?.objectSide?.toInt() ?: 0), "fills" to (kept.firstOrNull()?.second?.filled == true),
            "size" to kept.firstOrNull()?.first?.let { "${it.w}x${it.h}" }))
        val reached = run.stopReason == "all frames taken"
        DiagnosticsLog.info("lucky.self_check_frames", mapOf("result" to if (reached) "PASS" else "FAIL",
            "frames" to run.frames, "stop" to run.stopReason))
        _state.update { it.copy(capturing = false, astroRunning = false, progress = null) }
        if (kept.isEmpty()) {
            val why = run.unmeasured.maxByOrNull { it.value }?.key ?: "no frames arrived"
            DiagnosticsLog.warn("lucky.self_check_usable", mapOf("result" to "FAIL", "why" to why))
            fail("LUCKY_NOTHING", str(R.string.lucky_nothing), fatal = false)
            return
        }
        val caps = _state.value.caps ?: return
        val ui = _state.value
        val swZoom = if (caps.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val repeat = repeatRun
        // Photos' aspect ratio at the press: only the combined photo is cropped (frames from the live picture).
        val crop = shotCrop?.forLiveFrames
        val whole = timelapseCopyFor(repeat, crop)
        val configuration = _setups.value.configInUse
        _state.update { it.copy(pendingSaves = it.pendingSaves + 1, message = str(R.string.lucky_lining_up, kept.size, run.measured)) }
        saver.execute {
            val t0 = SystemClock.elapsedRealtime()
            try {
                val gyroAssist = AlignDiagnostics.gyroAssist(context)
                val out = LuckyCombine.run(kept, spareFrames, gyroAssist) ?: throw java.io.IOException("the frames could not be combined")
                val d = out.result.drift
                DiagnosticsLog.info("lucky.combined", mapOf("used" to out.result.used.size, "of" to kept.size, "rejected" to out.result.rejected.size,
                    "fromSpares" to out.result.fromSpares, "spares" to spareFrames.size, "byDrift" to out.result.byDrift,
                    "offDrift" to out.result.offDrift, "byMotion" to out.result.byMotion, "gyroAssist" to gyroAssist,
                    "circle" to (out.circle?.let { "%.0f,%.0f r%.0f".format(java.util.Locale.US, it.cx, it.cy, it.r) } ?: "none"),
                    "drift" to (d?.let { "%.1f,%.1f px/s spread %.1f px (%d frames)".format(java.util.Locale.US, it.vx, it.vy, it.spread, it.samples) } ?: "none"),
                    "largestShiftPx" to "%.1f".format(java.util.Locale.US, out.largestShift), "ms" to SystemClock.elapsedRealtime() - t0))
                DiagnosticsLog.info("lucky.align_frames", mapOf("frames" to out.result.notes.joinToString(" | ")))
                val withTurn = (kept + spareFrames).count { it.first.turn != null }
                val m = out.result.motion
                DiagnosticsLog.info("lucky.motion_model", if (m != null) mapOf("samples" to m.samples,
                    "fitPx" to "%.1f".format(java.util.Locale.US, m.residual), "framesWithTurn" to withTurn)
                    else mapOf("model" to "none", "framesWithTurn" to withTurn,
                        "needs" to "${AlignmentFallback.MotionModel.MINIMUM_SAMPLES} lined-up frames that turned, fit within ${AlignmentFallback.MotionModel.MAX_RESIDUAL.toInt()} px"))
                val level = if (out.brightnessOk) "PASS" else "FAIL"
                val details = mapOf("result" to level, "stack" to "%.4f".format(java.util.Locale.US, out.stackBrightness),
                    "frames" to "%.4f".format(java.util.Locale.US, out.framesBrightness))
                if (out.brightnessOk) DiagnosticsLog.info("lucky.self_check_brightness", details)
                else DiagnosticsLog.warn("lucky.self_check_brightness", details)
                val jpeg = PhotoSaver.process(context.cacheDir, Yuv.argbToJpeg(out.argb, out.w, out.h, orientationFor(caps, state.photoHold), context.cacheDir),
                    swZoom, adjust, dark, crop, whole)
                val uri = PhotoSaver.saveJpeg(context, jpeg, PhotoNaming.next(context, ShootMode.LUCKY) + ".jpg", flip)
                val record = LuckyImaging.Record(run.target, out.result.used.size, run.measured, (state.exposureNs ?: 0L) / 1e9,
                    (state.iso ?: 0).toFloat(), state.zoom.toDouble(),
                    lensPosition = if (ui.settings.focusMode == FocusMode.MANUAL) ui.settings.focusDiopters else state.held.focusDiopters,
                    configuration = configuration, takenMillis = state.takenMillis)
                recordSetup(uri, ShootMode.LUCKY, g, record.text, mapOf("target" to run.target.label,
                    "framesTaken" to run.measured, "framesUsed" to out.result.used.size), scope = sc)
                repeat?.add(uri, flip)
                DiagnosticsLog.info("lucky.saved", mapOf("uri" to uri.toString(), "bytes" to jpeg.size, "size" to "${out.w}x${out.h}",
                    "used" to out.result.used.size, "of" to run.measured, "ms" to SystemClock.elapsedRealtime() - t0))
                // Fewer than half of the sharpest frames kept lined up: the view moved (iPhone FewFramesLinedUp).
                // The message names no target (E30: "Saved Lucky Moon" on a photo of something else).
                val few = FewFramesLinedUp.isFew(out.result.used.size, kept.size)
                if (few) DiagnosticsLog.warn("lucky.few_frames", mapOf("code" to "LUCKY_FEW_FRAMES", "used" to out.result.used.size,
                    "intended" to kept.size, "note" to "the view moved or too little detail; person told"))
                _state.update { it.copy(message = if (few) str(R.string.lucky_saved_few, out.result.used.size, kept.size)
                        else str(R.string.lucky_saved, out.result.used.size, run.measured),
                    photosSaved = it.photosSaved + 1, lastPhoto = uri, pendingSaves = it.pendingSaves - 1) }
            } catch (e: Throwable) {
                _state.update { it.copy(pendingSaves = it.pendingSaves - 1) }
                // Out of memory is told apart (review H1): logged with the frame size and count, and told to the person
                // through the same message (AppLanguage.cause names memory as the cause).
                if (e is OutOfMemoryError) DiagnosticsLog.error("lucky.out_of_memory", mapOf("code" to "LUCKY_OUT_OF_MEMORY",
                    "frames" to kept.size + spareFrames.size, "size" to kept.firstOrNull()?.first?.let { "${it.w}x${it.h}" },
                    "maxMemoryMB" to Runtime.getRuntime().maxMemory() / 1_000_000))
                fail("LUCKY_NOT_SAVED", str(R.string.lucky_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    // ---- Long stack (50–300 frames) and dark frames --------------------------------------------------

    /** Long-stack frames are combined here, one at a time, while the next is taken (never more than 2 waiting). */
    private val stackExec = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-longstack") }
    private val darkDir get() = java.io.File(context.filesDir, "dark")

    /**
     * [frameOverride]: each frame is taken at [exposureNs] / [iso] with AE off (slow shutter J3: a Stack frame slower than
     * 1/15 s, or a Long exposure's frame at the camera's longest); [longExposureS]: the Long exposure's asked total (null:
     * a long stack).
     */
    private class LongRun(val total: Int, val startMs: Long, val exposureNs: Long?, val iso: Int?, val zoom: Float,
                          val frameOverride: Boolean = false, val longExposureS: Double? = null) {
        @Volatile var stopAsked = false
        @Volatile var awaiting = false
        @Volatile var taken = 0
        @Volatile var skippedInARow = 0
        @Volatile var onStars = true
        @Volatile var firstJpeg: ByteArray? = null
        /** Build 13 phone hold: every frame's orientation, from the hold at the press (beginLongRun). */
        @Volatile var photoHold: ShotHold = ShotHold.PORTRAIT
        val waiting = java.util.concurrent.atomic.AtomicInteger(0)
        /** Created on the stack thread (it loads the dark master there). */
        var stack: LongStack? = null
        var hotLogged = false
        /** Build 13: the result is also saved as a 16-bit TIFF (RAW on, storage allowing), decided at the press. */
        var tiff = false
        /** J18: the result so far on the screen and the remote (null inside a star-trail series, which shows its own). */
        var live: LiveCompositeSession? = null
    }

    /**
     * Build 13: whether a long stack or Long exposure also saves its result as a 16-bit TIFF (the iPhone's rule: RAW on;
     * refused when under 1 GB would stay free). Logged with the [RAW_PLAN] line.
     */
    private fun longStackTiff(st: CameraSettings, caps: CameraCaps): Boolean {
        var plan = RawPlanRule.plan(RawShot.LONG_STACK, st.raw, RawKind.BAYER, caps.raw, false, false, false)
        if (plan.stackTiff) {
            val needed = LargeFileGuard.estimate(null, 0, tiffPixels = caps.jpegSize.width * caps.jpegSize.height)
            val free = runCatching { android.os.StatFs(context.filesDir.path).availableBytes }.getOrNull()
            if (!LargeFileGuard.allows(free, needed)) {
                DiagnosticsLog.warn("raw.refused", mapOf("code" to "RAW_STORAGE_LOW", "needed" to needed, "free" to free,
                    "line" to "raw plan [RAW_PLAN] refused: ${LargeFileGuard.megabytes(needed)} needed, ${free?.let { LargeFileGuard.megabytes(it) } ?: "?"} free (1 GB must stay free)"))
                plan = RawPlanRule.Plan(skipped = RawPlanRule.Skip.LOW_STORAGE)
            }
        }
        DiagnosticsLog.info("raw.plan", mapOf("line" to RawPlanRule.planLine(RawShot.LONG_STACK, plan, st.zoom.toDouble())))
        return plan.stackTiff
    }
    @Volatile private var longRun: LongRun? = null

    // ---- J18: watch a long exposure build up (LiveComposite.kt, Design/Live-Long-Exposure.md) ----------------

    /** The run whose result so far is on the screen and the remote; null when none. */
    @Volatile private var live: LiveCompositeSession? = null
    /** The 12-frame Stack's and the star trails' preview work (decoding at preview size), off the camera thread. */
    private val liveExec = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-livecomposite") }

    private fun startLive(kind: LiveCompositeRules.Kind, startMs: Long = SystemClock.elapsedRealtime()): LiveCompositeSession {
        live?.let { endLiveScreen(it) }
        val session = LiveCompositeSession(kind, startMs,
            publish = { u -> _state.update { it.copy(liveComposite = u) } },
            remoteWatching = { remote.frames.watching },
            remoteJpeg = { remote.frames.publishComposite(it) })
        live = session
        remote.frames.compositeActive = true
        session.start()
        return session
    }

    /** The live view comes back on both screens (any thread); the session's end line is written by its owner. */
    private fun endLiveScreen(session: LiveCompositeSession) {
        session.close()
        if (live === session) {
            live = null
            remote.frames.compositeActive = false
        }
    }

    /**
     * Stop and keep (the button over the result, or the remote's): ends the run now and saves what has built up, as
     * when the run ends by itself. A long stack / Long exposure stops before its next frame; a 12-frame Stack keeps the
     * frames already in (at least 2, the rest of its burst is cancelled); a star-trail series stops and its trail is made.
     */
    fun stopAndKeep(from: String) {
        val session = live ?: run {
            DiagnosticsLog.info("live_composite.stop_and_keep_ignored", mapOf("from" to from, "why" to "no run building up"))
            return
        }
        session.stopAsked(from)
        val h = handler ?: return
        h.post {
            when (session.kind) {
                LiveCompositeRules.Kind.STAR_TRAILS -> stopRepeat(RepeatStop.USER)
                LiveCompositeRules.Kind.STACK -> { stackStopAsked = true; maybeFinishStackEarly() }
                else -> longRun?.let { it.stopAsked = true }
            }
        }
    }

    /**
     * One press in Stack with more than 12 frames (iPhone: LongStackCapture.runLongStack): photos taken one after
     * another with focus, exposure and white balance held, each combined as it arrives; stops at the shutter, the
     * frame count, a critically hot phone, Repeat's battery-stop level, or 10 frames in a row not lined up.
     */
    private fun startLongStack(slowFrame: Pair<Long, Int>? = null) {
        val st = _state.value
        val s = st.settings
        // Slow shutter J3: a manual shutter slower than 1/15 s is each frame's own (the live view stays at 1/15 s).
        val caps = hwCaps ?: st.caps ?: return
        val manual = s.exposureMode == ExposureMode.MANUAL && caps.manualExposure
        val exposureNs = slowFrame?.first ?: if (manual) liveNs(liveExposure(s, caps), caps) else st.readout.exposureNs
        val iso = slowFrame?.second ?: if (manual) photoIso(s).roundToInt() else st.readout.iso
        val run = LongRun(s.stackFrames, SystemClock.elapsedRealtime(), exposureNs, iso, s.zoom, frameOverride = slowFrame != null)
        run.tiff = longStackTiff(s, caps)
        DiagnosticsLog.info("longstack.start", mapOf("frames" to run.total, "exposureNs" to exposureNs, "iso" to iso,
            "exposure" to if (s.exposureMode == ExposureMode.MANUAL) (if (slowFrame != null) "manual, each frame a slow still" else "manual") else "auto (held)",
            "dark" to (st.darkInfo?.summary ?: "none kept"), "thermal" to thermalStatus(), "battery" to warnings.batteryPercent,
            "batteryStop" to s.repeatBattery))
        beginLongRun(run, st)
    }

    /**
     * Slow shutter J3: a Single beyond the camera's longest shutter is a Long exposure, n frames at that longest, each
     * at the plan's ISO, combined by the long stack's running mean (aligned as the long stack aligns).
     */
    private fun startLongExposure(plan: SlowShutterRules.Still.Stack, photoS: Double, caps: CameraCaps) {
        val st = _state.value
        val frame = stillFrame(plan, caps) ?: return
        val run = LongRun(plan.frames, SystemClock.elapsedRealtime(), frame.first, frame.second, st.settings.zoom,
            frameOverride = true, longExposureS = photoS)
        DiagnosticsLog.info("slow_shutter.long_exposure", mapOf("code" to "SLOW_SHUTTER", "frames" to plan.frames, "frameNs" to frame.first,
            "frameIso" to frame.second, "askedS" to photoS, "totalS" to plan.frames * plan.frameDuration, "darkerStops" to plan.darkerStops,
            "dark" to (st.darkInfo?.summary ?: "none kept"),
            "line" to String.format(java.util.Locale.US, "[SLOW_SHUTTER] Long exposure %s s: %d × %s s at ISO %d, averaged (total %s s)",
                SlowShutterRules.secondsText(photoS), plan.frames, SlowShutterRules.secondsText(frame.first / 1e9), frame.second,
                SlowShutterRules.secondsText(plan.frames * frame.first / 1e9))))
        // Frames are combined, so no RAW; with RAW on the result is also a 16-bit TIFF (build 13, as the iPhone).
        run.tiff = longStackTiff(st.settings, caps)
        beginLongRun(run, st)
    }

    private fun beginLongRun(run: LongRun, st: CameraUiState) {
        warnings.checkStorage()
        holdCameraSettings()
        run.photoHold = shotHold   // takePhoto read it at the press: one orientation for every frame (they line up)
        longRun = run
        // J18: watch it build up (a star-trail series keeps showing its trail instead).
        if (live == null) run.live = startLive(if (run.longExposureS != null) LiveCompositeRules.Kind.LONG_EXPOSURE else LiveCompositeRules.Kind.LONG_STACK, run.startMs)
        remote.frames.runActive = true   // battery package: the browser stream pauses during the long stack
        _state.update { it.copy(capturing = true, astroRunning = true, progress = "0/${run.total}") }
        val exposureNs = run.exposureNs
        val iso = run.iso
        stackExec.execute {
            val master = if (_state.value.darkInfo != null) DarkFrames.load(darkDir) else null
            run.stack = LongStack(master, (exposureNs ?: 0L) / 1e9, (iso ?: 0).toFloat())
        }
        handler?.post { longNext(run) }
    }

    private fun thermalStatus(): Int = (context.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager).currentThermalStatus

    /**
     * Analysis thread, every 10 s: reads the thermal status and the 10 s headroom forecast and sets the analysis rates
     * (AnalysisRates.kt). A change is logged with both readings, so a slow live picture on a hot phone is explained.
     */
    private fun checkHeat(now: Long) {
        if (!AnalysisRates.due(now, lastHeatCheckMs, AnalysisRates.HEAT_CHECK_MS)) return
        lastHeatCheckMs = now
        val status = try { powerManager.currentThermalStatus } catch (e: Exception) { 0 }
        val headroom = try { powerManager.getThermalHeadroom(10) } catch (e: Exception) { Float.NaN }
        if (!heatState.update(now, status, headroom)) return
        // Battery package: the same heat rule caps the browser stream (6/s) and starts the cool-down between runs.
        phoneWarm = heatState.warm
        remote.frames.warm = heatState.warm
        DiagnosticsLog.info("battery.heat", mapOf("warm" to heatState.warm, "thermalStatus" to status,
            "headroom10s" to if (headroom.isNaN()) "unknown" else "%.2f".format(java.util.Locale.US, headroom),
            "effect" to if (heatState.warm) "remote stream at most ${StreamPolicy.WARM_FPS}/s; ${CoolDown.AFTER_RUN_MS / 1000} s cool-down between Lucky or long-stack runs" else "normal"))
        val rates = AnalysisRates.forHeat(heatState.warm)
        if (rates != analysisRates) {
            analysisRates = rates
            DiagnosticsLog.info("analysis.rates", mapOf("line" to rates.summary, "thermalStatus" to status,
                "headroom10s" to if (headroom.isNaN()) "unknown" else "%.2f".format(java.util.Locale.US, headroom)))
        }
    }

    /** Camera thread: stop, wait for the combining to catch up, or take the next frame. */
    private fun longNext(run: LongRun) {
        if (longRun !== run || run.awaiting) return
        val thermal = thermalStatus()
        if (thermal >= android.os.PowerManager.THERMAL_STATUS_SEVERE && !run.hotLogged) {
            run.hotLogged = true
            DiagnosticsLog.warn("longstack.hot", mapOf("frame" to run.taken + 1, "thermal" to thermal))
        }
        val batteryStop = _state.value.settings.repeatBattery
        val battery = warnings.batteryPercent
        when (LongStackRules.next(run.stopAsked, thermal >= android.os.PowerManager.THERMAL_STATUS_CRITICAL, battery, batteryStop,
            run.skippedInARow, run.onStars, run.taken, run.total)) {
            LongStackRules.Stop.SHUTTER -> return finishLongStack(run, "stopped with the shutter", str(R.string.stop_shutter))
            LongStackRules.Stop.HOT -> return finishLongStack(run, "phone too hot (thermal critical)", str(R.string.stop_hot))
            LongStackRules.Stop.BATTERY -> return finishLongStack(run, "battery at $battery% (stop at $batteryStop%)",
                str(R.string.stop_battery, battery, batteryStop))
            LongStackRules.Stop.STARS_LEFT -> return finishLongStack(run, "stars left the view", str(R.string.stop_stars_left, LongStack.MAX_SKIPPED_IN_A_ROW))
            LongStackRules.Stop.SCENE_LOST -> return finishLongStack(run, "the scene could not be lined up", str(R.string.stop_scene_lost, LongStack.MAX_SKIPPED_IN_A_ROW))
            LongStackRules.Stop.ALL_TAKEN -> return finishLongStack(run, "all frames taken", null)
            null -> {}
        }
        // One frame combined while the next is taken; never more (memory).
        if (run.waiting.get() >= 2) { handler?.postDelayed({ longNext(run) }, 50); return }
        val s = session; val reader = jpegReader; val caps = hwCaps ?: _state.value.caps
        val b = baseRequest(CameraDevice.TEMPLATE_STILL_CAPTURE)
        if (s == null || reader == null || caps == null || b == null) return finishLongStack(run, "camera not ready", str(R.string.err_capture))
        try {
            b.addTarget(reader.surface)
            b.set(CaptureRequest.JPEG_ORIENTATION, orientationFor(caps, run.photoHold))
            b.set(CaptureRequest.JPEG_QUALITY, 95.toByte())
            b.set(CaptureRequest.NOISE_REDUCTION_MODE, CaptureRequest.NOISE_REDUCTION_MODE_FAST)
            b.set(CaptureRequest.EDGE_MODE, CaptureRequest.EDGE_MODE_FAST)
            // Slow shutter J3: the frame's own shutter and ISO (the live view between frames stays at 1/15 s or faster).
            val frameNs = run.exposureNs; val frameIso = run.iso
            val slow = if (run.frameOverride && frameNs != null && frameIso != null) frameNs to frameIso else null
            slow?.let { applyStillExposure(b, it) }
            if (slow != null) {
                val left = (run.total - run.taken).coerceAtLeast(1)
                _state.update { it.copy(exposing = Exposing(SystemClock.elapsedRealtime() + left * slow.first / 1_000_000L,
                    if (run.longExposureS != null) run.taken + 1 else 0, if (run.longExposureS != null) run.total else 0)) }
            }
            val frameNo = run.taken + 1
            run.awaiting = true
            s.capture(b.build(), object : CameraCaptureSession.CaptureCallback() {
                override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
                    slow ?: return
                    // Every Long exposure frame, a long stack's first and any not kept (up to 300 frames).
                    val gotNs = result.get(CaptureResult.SENSOR_EXPOSURE_TIME)
                    val line = SlowShutterRules.deliveredLine(slow.first / 1e9, slow.second.toDouble(), gotNs?.let { it / 1e9 },
                        result.get(CaptureResult.SENSOR_SENSITIVITY), " (frame $frameNo of ${run.total})")
                    val kept = line.endsWith("kept")
                    if (run.longExposureS != null || frameNo == 1 || !kept) {
                        val details = mapOf("code" to "SLOW_SHUTTER", "line" to line, "askedNs" to slow.first, "gotNs" to gotNs,
                            "gotIso" to result.get(CaptureResult.SENSOR_SENSITIVITY))
                        if (kept) DiagnosticsLog.info("slow_shutter.delivered", details) else DiagnosticsLog.warn("slow_shutter.delivered", details)
                    }
                }

                override fun onCaptureFailed(session: CameraCaptureSession, request: CaptureRequest, failure: android.hardware.camera2.CaptureFailure) {
                    run.awaiting = false
                    DiagnosticsLog.warn("longstack.frame_failed", mapOf("frame" to run.taken + 1, "reason" to failure.reason))
                    finishLongStack(run, "frame ${run.taken + 1} failed (camera reason ${failure.reason})", str(R.string.err_capture_reason, failure.reason))
                }
            }, handler)
        } catch (e: Exception) {
            run.awaiting = false
            DiagnosticsLog.warn("longstack.frame_failed", mapOf("frame" to run.taken + 1, "exception" to e.javaClass.simpleName, "message" to e.message))
            finishLongStack(run, "frame ${run.taken + 1} failed: ${e.message}", str(R.string.err_capture))
        }
    }

    /** Camera thread: a long-stack photo arrived; it is combined on the stack thread. */
    private fun longFrame(run: LongRun, jpeg: ByteArray) {
        run.awaiting = false
        val n = ++run.taken
        if (run.firstJpeg == null) run.firstJpeg = jpeg
        _state.update { it.copy(progress = "$n/${run.total}") }
        run.waiting.incrementAndGet()
        stackExec.execute {
            try {
                val stack = run.stack ?: return@execute
                val bmp = android.graphics.BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size)
                val line = if (bmp == null) "long stack frame $n: skipped (could not be read)" else {
                    val px = IntArray(bmp.width * bmp.height)
                    bmp.getPixels(px, 0, bmp.width, 0, 0, bmp.width, bmp.height)
                    val w = bmp.width; val h = bmp.height
                    bmp.recycle()
                    val l = stack.add(px, w, h, n)
                    run.live?.let { lv ->
                        if (n == 1) lv.orientation = ReviewLoader.readOrientation { java.io.ByteArrayInputStream(jpeg) }
                        lv.combined(stack.combined) { stack.preview() }
                    }
                    if (n == 1 && stack.darkUsed != null) DiagnosticsLog.info("longstack.dark", mapOf("used" to stack.darkUsed,
                        "master" to (_state.value.darkInfo?.summary ?: "none")))
                    l
                }
                run.skippedInARow = stack.skippedInARow
                run.onStars = stack.alignment == LongStack.Alignment.STARS
                DiagnosticsLog.info("longstack.frame", mapOf("line" to line))
            } catch (e: Throwable) {
                DiagnosticsLog.warn("longstack.frame_failed", mapOf("frame" to n, "exception" to e.javaClass.simpleName, "message" to e.message))
            } finally {
                run.waiting.decrementAndGet()
            }
        }
        longNext(run)
    }

    /** Camera thread: ends the long stack; the frames still waiting are combined, then the result is saved. */
    private fun finishLongStack(run: LongRun, reason: String, shown: String?) {
        if (longRun !== run) return
        longRun = null
        // J18: the live view comes back now; the end line and self-checks follow once the last frames are combined.
        run.live?.let { endLiveScreen(it) }
        remote.frames.runActive = false; lastRunEndMs = SystemClock.elapsedRealtime()
        releaseCameraSettings()
        _state.update { it.copy(capturing = false, astroRunning = false, progress = str(R.string.combining), pendingSaves = it.pendingSaves + 1, exposing = null) }
        val ui = _state.value
        val caps = ui.caps
        val swZoom = if (caps?.zoomKind == ZoomKind.SOFTWARE) ui.settings.zoom else 1f
        val adjust = ui.settings.adjustments
        val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
        val g = shotGeo
        val flip = shotFlip
        val sc = shotScope
        val repeat = repeatRun
        // Photos' aspect ratio at the press: only the combined photo is cropped.
        val crop = shotCrop
        val whole = timelapseCopyFor(repeat, crop)
        stackExec.execute {
            val t0 = SystemClock.elapsedRealtime()
            try {
                val stack = run.stack
                val skipped = stack?.skipped?.values?.sum() ?: 0
                val combined = stack?.combined ?: 0
                DiagnosticsLog.info("longstack.stopped", mapOf("reason" to reason, "taken" to run.taken, "combined" to combined,
                    "skipped" to skipped, "why" to stack?.skipped?.toString(), "alignment" to stack?.alignment?.name,
                    "seconds" to (SystemClock.elapsedRealtime() - run.startMs) / 1000))
                val counted = combined + skipped == run.taken
                DiagnosticsLog.info("longstack.self_check_count", mapOf("result" to if (counted) "PASS" else "FAIL",
                    "combined" to combined, "skipped" to skipped, "taken" to run.taken))
                val result = stack?.result()
                run.live?.let { lv ->
                    lv.end(stack?.preview()?.let { LiveCompositeRules.meanLuma(it.first) }, result?.second)
                }
                val first = run.firstJpeg
                if (result == null || first == null) {
                    _state.update { it.copy(progress = null, pendingSaves = it.pendingSaves - 1,
                        message = str(R.string.stack_nothing, shown ?: str(R.string.stop_all_taken))) }
                    DiagnosticsLog.warn("longstack.nothing", mapOf("reason" to reason))
                    return@execute
                }
                val (argb, mean) = result
                stack!!
                val kept = LongStackRules.brightnessKept(mean, stack.frameMeans)
                val details = mapOf("result" to if (kept) "PASS" else "FAIL", "stack" to "%.4f".format(java.util.Locale.US, mean),
                    "frames" to "%.4f".format(java.util.Locale.US, stack.frameMeans.average()))
                if (kept) DiagnosticsLog.info("longstack.self_check_brightness", details) else DiagnosticsLog.warn("longstack.self_check_brightness", details)
                _state.update { it.copy(message = qty(R.plurals.stack_combining_n, combined)) }
                val opts = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                android.graphics.BitmapFactory.decodeByteArray(first, 0, first.size, opts)
                val bmp = android.graphics.Bitmap.createBitmap(argb, opts.outWidth, opts.outHeight, android.graphics.Bitmap.Config.ARGB_8888)
                val jpeg = PhotoSaver.processBitmap(context.cacheDir, bmp, first, swZoom, adjust, dark, crop, whole)
                val base = PhotoNaming.next(context, ShootMode.STACK)
                val uri = PhotoSaver.saveJpeg(context, jpeg, "$base.jpg", flip)
                // Build 13: with RAW on, the 16-bit TIFF from the running mean (linear light, before the 8-bit photo and
                // its adjustments), as Stack's (StackTiff). A failure never touches the photo already saved.
                val meanImg = stack.meanImage
                if (run.tiff && meanImg != null) {
                    val tt = SystemClock.elapsedRealtime()
                    try {
                        val orientation = android.media.ExifInterface(java.io.ByteArrayInputStream(first))
                            .getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION, android.media.ExifInterface.ORIENTATION_NORMAL)
                        val (tiffUri, size) = StackTiff.save(context, meanImg, base, flip.composeExif(orientation))
                        DiagnosticsLog.info("stack.tiff_saved", mapOf("uri" to tiffUri.toString(), "ms" to SystemClock.elapsedRealtime() - tt,
                            "kind" to if (run.longExposureS != null) "long exposure" else "long stack", "frames" to combined,
                            "line" to SavedPhotoLine.text(PhotoNaming.logName(context, "${base}_16bit.tif"),
                                SavedPhotoLine.Part("TIFF", PixelSize(meanImg.w, meanImg.h), size), null, null)))
                    } catch (e: Throwable) {
                        DiagnosticsLog.error("stack.tiff_failed", mapOf("code" to "STACK_TIFF_NOT_SAVED", "error" to (e.message ?: e.javaClass.simpleName),
                            "kind" to if (run.longExposureS != null) "long exposure" else "long stack",
                            "note" to "the stack photo is saved; only its 16-bit TIFF is missing"))
                    }
                }
                val longS = run.longExposureS
                val frameText = run.exposureNs?.let { CameraMath.shutterText(it) } ?: "?"
                val record = (if (longS != null)
                        "justScope Long exposure ${SlowShutterRules.secondsText(longS)} s: $combined of ${run.taken} frames × $frameText"
                    else "justScope Long stack $combined of ${run.taken} frames" + (run.exposureNs?.let { ", $frameText" } ?: "")) +
                    (run.iso?.let { ", ISO $it" } ?: "") +
                    ", aligned ${stack.alignment?.text ?: "?"}" + if (stack.darkUsed == true) ", dark frames subtracted" else ""
                recordSetup(uri, ShootMode.STACK, g, record, mapOf("framesTaken" to run.taken, "framesUsed" to combined,
                    "alignment" to stack.alignment?.name, "darkUsed" to stack.darkUsed, "longExposureS" to longS), scope = sc)
                repeat?.add(uri, flip)
                DiagnosticsLog.info(if (longS != null) "slow_shutter.long_exposure_saved" else "longstack.saved", mapOf("uri" to uri.toString(),
                    "combined" to combined, "taken" to run.taken, "bytes" to jpeg.size, "ms" to SystemClock.elapsedRealtime() - t0,
                    "line" to record))
                _state.update { it.copy(progress = null, pendingSaves = it.pendingSaves - 1, photosSaved = it.photosSaved + 1, lastPhoto = uri,
                    message = when {
                        longS != null && shown == null -> str(R.string.slow_shutter_long_saved, combined, frameText)
                        shown == null -> str(R.string.stack_saved_of, combined)
                        else -> str(R.string.stack_saved_stopped, combined, shown)
                    }) }
            } catch (e: Throwable) {
                _state.update { it.copy(progress = null, pendingSaves = it.pendingSaves - 1) }
                fail("LONG_STACK_NOT_SAVED", str(R.string.stack_not_saved, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    // Dark frames: DarkFrames.FRAME_COUNT photos at the stack's manual shutter and ISO, averaged as they arrive.
    @Volatile private var darkCollect: DarkRun? = null
    private class DarkRun(val exposureNs: Long, val iso: Int) {
        var received = 0
        var acc: DarkAccumulator? = null
        val waiting = java.util.concurrent.atomic.AtomicInteger(0)
    }

    /** "Take dark frames (cap the scope first)" (iPhone: DarkFrameCapture.takeDarkFrames). */
    fun takeDarkFrames() {
        if (mountingBlocks(MountingPath.DarkFrames, CaptureSource.ON_SCREEN_SHUTTER)) return
        val h = handler ?: return
        h.post {
            val ui = _state.value
            val s = ui.settings
            if (!ui.ready || ui.capturing || ui.progress != null || recording || repeatRun != null || lucky != null || longRun != null) {
                DiagnosticsLog.info("dark.not_taken", mapOf("why" to "camera busy or not running"))
                _state.update { it.copy(message = str(R.string.dark_busy)) }
                return@post
            }
            if (s.exposureMode != ExposureMode.MANUAL) {
                DiagnosticsLog.warn("dark.not_taken", mapOf("why" to "exposure is automatic (manual shutter and ISO needed)"))
                _state.update { it.copy(message = str(R.string.dark_need_manual)) }
                return@post
            }
            val sess = session; val reader = jpegReader; val caps = hwCaps ?: ui.caps
            if (sess == null || reader == null || caps == null) return@post
            // Slow shutter J3: the frames a stack would take (a slow still, or a Long exposure's frame at the camera's longest).
            val frame = stillFrame(stillPlan(s, caps), caps) ?: (liveNs(liveExposure(s, caps), caps) to photoIso(s).roundToInt())
            DiagnosticsLog.info("dark.start", mapOf("frames" to DarkFrames.FRAME_COUNT, "exposureNs" to frame.first, "iso" to frame.second,
                "photoExposureNs" to s.exposureNs))
            holdCameraSettings()
            val run = DarkRun(frame.first, frame.second)
            try {
                val requests = (0 until DarkFrames.FRAME_COUNT).map {
                    val b = baseRequest(CameraDevice.TEMPLATE_STILL_CAPTURE) ?: throw IllegalStateException("camera closed")
                    applyStillExposure(b, frame)
                    b.addTarget(reader.surface)
                    b.set(CaptureRequest.JPEG_ORIENTATION, caps.sensorOrientation)
                    b.set(CaptureRequest.JPEG_QUALITY, 95.toByte())
                    b.build()
                }
                darkCollect = run
                _state.update { it.copy(capturing = true, progress = str(R.string.dark_progress, 0, DarkFrames.FRAME_COUNT)) }
                sess.captureBurst(requests, object : CameraCaptureSession.CaptureCallback() {
                    override fun onCaptureFailed(session: CameraCaptureSession, request: CaptureRequest, failure: android.hardware.camera2.CaptureFailure) {
                        if (darkCollect !== run) return
                        darkCollect = null
                        releaseCameraSettings()
                        _state.update { it.copy(capturing = false, progress = null) }
                        fail("DARK_FAILED", str(R.string.dark_failed, str(R.string.err_capture_reason, failure.reason)), fatal = false)
                    }
                }, handler)
            } catch (e: Exception) {
                darkCollect = null
                releaseCameraSettings()
                _state.update { it.copy(capturing = false, progress = null) }
                fail("DARK_FAILED", str(R.string.dark_failed, AppLanguage.cause(context, e)), e, fatal = false)
            }
        }
    }

    /** Camera thread: one dark frame arrived; averaged on the stack thread; the last one makes the master. */
    private fun darkFrame(jpeg: ByteArray) {
        val run = darkCollect ?: return
        val n = ++run.received
        _state.update { it.copy(progress = str(R.string.dark_progress, n, DarkFrames.FRAME_COUNT)) }
        val last = n >= DarkFrames.FRAME_COUNT
        if (last) {
            darkCollect = null
            releaseCameraSettings()
            _state.update { it.copy(capturing = false, progress = null) }
        }
        stackExec.execute {
            try {
                val bmp = android.graphics.BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size)
                if (bmp != null) {
                    val px = IntArray(bmp.width * bmp.height)
                    bmp.getPixels(px, 0, bmp.width, 0, 0, bmp.width, bmp.height)
                    val acc = run.acc ?: DarkAccumulator(bmp.width, bmp.height).also { run.acc = it }
                    if (!acc.add(px)) DiagnosticsLog.warn("dark.frame_skipped", mapOf("frame" to n, "why" to "size differs"))
                    bmp.recycle()
                } else DiagnosticsLog.warn("dark.frame_skipped", mapOf("frame" to n, "why" to "could not be read"))
                if (last) keepDarkMaster(run)
            } catch (e: Throwable) {
                if (last) fail("DARK_FAILED", str(R.string.dark_failed, AppLanguage.cause(context, e)), e, fatal = false)
                else DiagnosticsLog.warn("dark.frame_failed", mapOf("frame" to n, "exception" to e.javaClass.simpleName))
            }
        }
    }

    /** Stack thread: the master from the averaged frames; refused (with the reason) when too bright. */
    private fun keepDarkMaster(run: DarkRun) {
        val master = run.acc?.master(run.exposureNs / 1e9, run.iso.toFloat(), System.currentTimeMillis())
        if (master == null) {
            DiagnosticsLog.warn("dark.failed", mapOf("why" to "no frame could be read"))
            fail("DARK_FAILED", str(R.string.dark_failed, "0/${DarkFrames.FRAME_COUNT}"), fatal = false)
            return
        }
        val info = master.info
        val problem = DarkFrames.problem(info.mean)
        if (problem != null) {
            DiagnosticsLog.warn("dark.self_check", mapOf("result" to "FAIL", "mean" to "%.4f".format(java.util.Locale.US, info.mean), "why" to problem))
            _state.update { it.copy(message = str(R.string.dark_too_bright, "%.3f".format(info.mean), "%.2f".format(DarkFrames.MAX_MEAN))) }
            return
        }
        DiagnosticsLog.info("dark.self_check", mapOf("result" to "PASS", "mean" to "%.4f".format(java.util.Locale.US, info.mean)))
        try {
            DarkFrames.save(master, darkDir)
            DiagnosticsLog.info("dark.kept", mapOf("summary" to info.summary, "size" to "${info.width}x${info.height}",
                "mean" to "%.4f".format(java.util.Locale.US, info.mean)))
            _state.update { it.copy(darkInfo = info, message = str(R.string.dark_kept, darkSummary(info))) }
        } catch (e: Exception) {
            fail("DARK_NOT_KEPT", str(R.string.dark_not_kept, AppLanguage.cause(context, e)), e, fatal = false)
        }
    }

    fun removeDarkFrames() {
        stackExec.execute {
            DarkFrames.remove(darkDir)
            DiagnosticsLog.info("dark.removed")
            _state.update { it.copy(darkInfo = null, message = str(R.string.dark_removed)) }
        }
    }

    /** "1/4 s ISO 800, 8 frames, 37 hot pixels" in the app's language. */
    fun darkSummary(info: DarkFrames.Info): String = str(R.string.dark_summary,
        CameraMath.shutterText((info.exposureSeconds * 1e9).toLong()), info.iso.toInt(), info.frames, info.hotPixels)

    init {
        // The kept master's description, so the Stack card shows it from the start.
        stackExec.execute { DarkFrames.loadInfo(darkDir)?.let { info -> _state.update { it.copy(darkInfo = info) } } }
    }

    // ---- Setups (framings and configurations) ----------------------------------------------------

    // Ready-made configurations are built from the user's current settings, as on the iPhone.
    // Lists saved before 2026-12-25 first get their ready-made ids (once, logged), so the offers below see them.
    // E23: everything saved before the modes is marked Scope first (once, logged with counts), so existing users see
    // nothing change until they choose No scope.
    // Scope focus at infinity: configurations and last settings whose Scope focus came only from defaults go to infinity,
    // once (logged with counts); a focus the user saved in their own configuration stays (ScopeFocusRule.migrate).
    private val _setups = MutableStateFlow(SetupsStore.migrateModes(SetupsStore.migrateReadyMadeIds(SetupsStore.load(context)))
        .let { migrateScopeFocusAtStart(it) }
        .withActionOnce(_state.value.settings)
        // J4: every configuration's mount written once (logged with counts); scenes offered later read theirs by id.
        .let { SetupsStore.migrateMounts(it) }
        .also { SetupsStore.save(context, it) })

    private fun migrateScopeFocusAtStart(m: SetupsModel): SetupsModel {
        val before = _state.value.settings
        val (next, last) = SetupsStore.migrateScopeFocus(m, before)
        if (last != before) { _state.update { it.copy(settings = last) }; SettingsStore.save(context, last) }
        return next
    }
    val setups: StateFlow<SetupsModel> = _setups

    /** A configuration's name as shown now: a ready-made one in the app's language, a user's as typed. */
    fun shownConfigName(name: String): String = _setups.value.shownName(name, ReadyMade.label(context))

    /** Refuses (message, log) a new or renamed configuration's name that a ready-made configuration shows or stores. */
    private fun readyMadeNameTaken(name: String, self: String?, event: String): Boolean {
        val m = _setups.value
        if (!m.takenByReadyMade(name, ReadyMade.allLabels(context), self)) return false
        // The ready-made one is named (the app's own name); the typed name is not logged.
        val clash = m.readyMade.entries.firstOrNull { (stored, id) -> stored != self &&
            (ReadyMade.allLabels(context)(id) + stored).any { it.equals(name.trim(), ignoreCase = true) } }?.value
        DiagnosticsLog.warn(event, mapOf("code" to "CONFIG_NAME_TAKEN", "readyMade" to clash, "renaming" to (self != null)))
        _state.update { it.copy(message = str(R.string.config_name_taken, name.trim())) }
        return true
    }

    init {
        geo.setEnabled(_setups.value.recordLocation)
        geo.scopeAimApplies = ScopeModeRules.showsAimCalibration(cameraMode)
        offerNightConfigurationsOnce()
        // E23: the mode the app starts in (remembered across launches; Scope for everyone before), and the presets per mode.
        _setups.value.let { m ->
            val saved = context.getSharedPreferences("camera-settings", Context.MODE_PRIVATE).getString(CameraMode.SETTINGS_KEY, null)
            DiagnosticsLog.info("scope_mode.launch", mapOf("code" to "SCOPE_MODE_LAUNCH", "line" to ScopeModeLog.launch(cameraMode, saved),
                "mode" to cameraMode.key, "zoom" to _state.value.settings.zoom,
                "scopeConfigs" to m.configsOf(CameraMode.SCOPE).size, "noScopeConfigs" to m.configsOf(CameraMode.NO_SCOPE).size,
                "noScopeFramings" to m.framings.count { it.mode == CameraMode.NO_SCOPE }, "framings" to m.framings.size))
            DiagnosticsLog.info("mount.launch", mapOf("code" to "MOUNT_LAUNCH", "mount" to m.currentMount(cameraMode).key,
                "line" to MountLog.launch(m.mount, m.currentMount(cameraMode), cameraMode)))
        }
        // Each mode's own settings and selected configuration (ScopeModeSettings): No scope left before this build starts
        // from the Photo default once.
        modeSettingsAtLaunch()
        Thread({ restoreLastPhoto() }, "last-photo-restore").start()
        mountingAtLaunch()
    }

    /** After a restart, the thumbnail shows the newest justScope photo again, so Review can be opened (LastPhotoRestore). */
    private fun restoreLastPhoto() {
        val t0 = android.os.SystemClock.elapsedRealtime()
        val found = try {
            LastPhotoRestore.newest(context.contentResolver)
        } catch (e: Exception) {
            DiagnosticsLog.error("last_photo.restore_failed", mapOf("code" to "LAST_PHOTO_RESTORE_FAILED"), e)
            return
        }
        _state.update { it.copy(lastPhoto = LastPhotoRestore.pick(it.lastPhoto, found)) }
        DiagnosticsLog.info("last_photo.restored", mapOf("found" to (found != null),
            "photo" to found?.lastPathSegment?.let { "#$it" }, "ms" to android.os.SystemClock.elapsedRealtime() - t0))
    }

    /**
     * The night configurations Moon, Planets, Stars and Night scene (iPhone NightSetups.swift), once per install, built
     * from the current settings; each logged as added or not (and why); each added one read back from the saved file
     * and compared (self-check).
     */
    private fun offerNightConfigurationsOnce() {
        // Two batches, each offered once by its own flag: the four night ones, then Meteors and Aurora (build 12).
        val (night, nightOutcome) = _setups.value.withNightOnce(_state.value.settings)
        val (next, skyOutcome) = night.withSkyOnce(_state.value.settings)
        val outcome = nightOutcome + skyOutcome
        if (outcome.isEmpty()) return
        _setups.value = next
        SetupsStore.save(context, next)
        val saved = SetupsStore.load(context)
        outcome.forEach { (name, added) ->
            if (!added) {
                DiagnosticsLog.info("setups.night_not_added", mapOf("name" to name, "why" to "a configuration of that name already exists (kept as it is)"))
                return@forEach
            }
            val built = next.configs[name]!!
            val back = saved.configs[name]
            val diff = if (back == null) listOf("missing") else SetupsModel.changes(SetupsModel.apply(back, CameraSettings()), built)
            DiagnosticsLog.info("setups.night_added", mapOf("name" to name, "mode" to built["shootMode"], "selfCheck" to if (diff.isEmpty()) "PASS" else "FAIL",
                "differences" to diff.joinToString()))
        }
    }

    private fun changeSetups(event: String, details: Map<String, Any?> = emptyMap(), f: (SetupsModel) -> SetupsModel) {
        val next = f(_setups.value)
        _setups.value = next
        SetupsStore.save(context, next)
        // Names the user typed are never logged: only counts and positions.
        DiagnosticsLog.info(event, details + mapOf("configs" to next.configs.size, "framings" to next.framings.size))
    }

    /** What differs from the configuration in use (setting keys), or null when none is in use / it is missing. */
    fun setupChanges(): List<String>? {
        val m = _setups.value
        val c = m.configInUse?.let { m.configs[it] } ?: return null
        return SetupsModel.changes(_state.value.settings, c)
    }

    /**
     * Why loading a configuration waits now, or null. E23 review: also while photos are still being saved and while the
     * motion trigger is armed (a configuration can switch mode, which those refuse), each with its own words.
     */
    private fun loadRefusal(): Int? {
        val ui = _state.value
        return when {
            ui.capturing || ui.progress != null || recording || repeatRun != null || ui.countdown != null || ui.waitingSteady -> R.string.load_waits
            ui.pendingSaves > 0 -> R.string.load_waits_saving
            ui.settings.armed -> R.string.load_waits_armed
            else -> null
        }
    }

    /** Loads a configuration (waits for nothing: refused while shooting, as loading mid-shot would change it). */
    fun loadConfig(name: String): Boolean {
        val c = _setups.value.configs[name] ?: return false
        loadRefusal()?.let { why ->
            DiagnosticsLog.info("setups.load_refused", mapOf("index" to _setups.value.configs.keys.indexOf(name),
                "why" to when (why) { R.string.load_waits_saving -> "photos being saved"; R.string.load_waits_armed -> "trigger armed"; else -> "shooting" }))
            _state.update { it.copy(message = str(why)) }; return false
        }
        val nightBefore = _state.value.settings.nightMode
        val before = _state.value.settings
        // The configuration carries its night mode and theme (Design/Themes.md): a carried theme since deleted, or none
        // (older configurations), keeps the theme in use.
        val carry = ThemeCarry.load((c["nightMode"] as? Boolean) ?: before.nightMode, c["themeId"] as? String,
            before.nightMode, before.themeId, _themes.value)
        // A preset of the other mode switches mode, and says so (E23 design section 5).
        val presetMode = CameraMode.of(c[CameraMode.SETTINGS_KEY])
        if (presetMode != before.cameraMode) DiagnosticsLog.info("scope_mode.preset", mapOf("code" to "SCOPE_MODE_PRESET",
            "line" to ScopeModeLog.preset(_setups.value.configs.keys.indexOf(name), presetMode, before.cameraMode)))
        // A No scope scene names its lens (lensChoice): this phone's zoom for it, 1x when it has no such lens.
        val lensZoom = LensKind.of(c[SetupsModel.LENS_CHOICE])?.let { k ->
            LensChoice.ratioFor(k, _state.value.caps?.lensButtons(CameraMode.NO_SCOPE) ?: emptyList()) }
        modeSource = "preset"
        val selectedBefore = _setups.value.configInUse
        try {
            // A preset of the other mode: that mode's own settings first (what the preset does not set comes from them,
            // never from the mode being left), then the preset over them (ScopeModeSettings: the configuration wins).
            updateSettings { cur ->
                val base = if (presetMode != cur.cameraMode) ScopeModeSettings.onEntry(presetMode, cur, ScopeModeStore.kept(context, presetMode)).first else cur
                SetupsModel.apply(c, base).copy(nightMode = carry.night, themeId = carry.themeId).let { s -> lensZoom?.let { z -> s.copy(zoom = z) } ?: s }
            }
        } finally { modeSource = null }
        val modeSwitched = _state.value.settings.cameraMode.takeIf { it != before.cameraMode }
        if (modeSwitched != null) logSelected(modeSwitched, name, selectedBefore)
        // Night mode changes the whole screen: the message says so (iPhone cba89ab, operator 2026-12-19: a configuration
        // turned the screen red with nothing saying why or how to undo it).
        val nightAfter = _state.value.settings.nightMode
        val night = if (nightAfter != nightBefore) nightAfter else null
        // J4: loading a configuration sets the current mount (its mode was set above).
        val mountWas = _setups.value.currentMount(before.cameraMode)
        val mount = _setups.value.mountOf(name)
        DiagnosticsLog.info("mount.set", mapOf("code" to "MOUNT_SET", "mount" to mount.key, "was" to mountWas.key,
            "line" to MountLog.loaded(configLogName(name) ?: "?", mount, mountWas, _state.value.settings.cameraMode)))
        changeSetups("setups.load_config", mapOf("index" to _setups.value.configs.keys.indexOf(name),
            "nightMode" to (night?.let { if (it) "turned on" else "turned off" } ?: "unchanged"),
            "theme" to if (carry.changed) _themes.value.logName(themeInUse()) else "unchanged",
            "mode" to (modeSwitched?.let { "switched to ${it.logName}" } ?: "unchanged"))) { it.loaded(name).copy(mount = mount.key) }
        val shown = shownConfigName(name)
        _state.update { it.copy(message = when {
            modeSwitched != null -> str(if (modeSwitched == CameraMode.NO_SCOPE) R.string.config_loaded_no_scope else R.string.config_loaded_scope, shown)
            night == true -> str(R.string.config_loaded_night_on, shown)
            night == false -> str(R.string.config_loaded_night_off, shown)
            carry.changed -> str(R.string.config_loaded_theme, shown, themeName(themeInUse()))
            else -> str(R.string.config_loaded, shown)
        }) }
        // Tap locks belong to the old picture.
        unlockTap()
        // A Scope configuration loads with focus at infinity unless it chose another focus on purpose (ScopeFocusRule).
        if (presetMode == CameraMode.SCOPE) applyScopeFocus(ScopeFocusRule.Event.LOAD,
            ScopeFocusRule.profileOf(name, c, hwCaps?.minFocusDiopters ?: 0f), loadName = shownConfigName(name))
        return true
    }

    /**
     * Pins a configuration to the Settings button's quick choice, or unpins it (five at most, QuickSettings.kt). A
     * sixth is refused with a message. Logged with positions only (names the user typed are never logged).
     */
    fun pinConfig(name: String, on: Boolean) {
        val m = _setups.value
        val index = m.configs.keys.indexOf(name)
        val next = m.pin(name, on)
        if (next == null) {
            DiagnosticsLog.warn("setups.pin_refused", mapOf("index" to index, "found" to (index >= 0), "pinned" to m.pinned.size,
                "why" to if (index < 0) "configuration not found" else "${QuickSettings.COUNT} are pinned already"))
            if (index >= 0) _state.update { it.copy(message = str(R.string.pin_full)) }
            return
        }
        changeSetups("setups.pin", mapOf("index" to index, "on" to on, "pinned" to next.pinned.size,
            "quick" to next.quickList(cameraMode).joinToString { "${next.configs.keys.indexOf(it.name)}:${it.source.name.lowercase()}" })) { next }
    }

    fun useFraming(name: String) {
        val f = _setups.value.framings.firstOrNull { it.name == name } ?: return
        changeSetups("setups.use_framing", mapOf("index" to _setups.value.framings.indexOf(f), "mode" to f.mode.logName)) { it.copy(framingInUse = name) }
        if (_setups.value.configs.containsKey(f.config)) loadConfig(f.config)
        else _state.update { it.copy(message = str(R.string.config_not_found)) }
        // A framing remembers its mode (Q1): choosing it ends in that mode (after its configuration, which may carry another).
        if (cameraMode != f.mode) setCameraMode(f.mode, "framing")
    }

    fun saveConfigNew(name: String) {
        if (readyMadeNameTaken(name, null, "setups.save_new_refused")) return
        changeSetups("setups.save_new") { it.saveNew(name, _state.value.settings, scopeFocusChosenNow()) }
        logMountSaved(name)
    }
    fun saveConfigHere(name: String) {
        changeSetups("setups.save_here") { it.saveHere(name, _state.value.settings, scopeFocusChosenNow()) }
        logMountSaved(name)
    }

    private fun logMountSaved(name: String) {
        val m = _setups.value.mountOf(name)
        DiagnosticsLog.info("mount.saved", mapOf("code" to "MOUNT_SAVED", "mount" to m.key, "line" to MountLog.saved(configLogName(name) ?: "?", m)))
    }

    /** J4: the editor's mount for a configuration (a mount of its own mode only), logged with the values. */
    fun setConfigMount(name: String, mount: Mount) {
        val m = _setups.value
        val was = m.mountOf(name)
        val next = m.withConfigMount(name, mount)
        if (next == null) {
            DiagnosticsLog.warn("mount.edit_refused", mapOf("code" to "MOUNT_EDIT", "mount" to mount.key,
                "line" to MountLog.refused(configLogName(name) ?: "?", mount.key, if (m.configs.containsKey(name)) "not a ${m.modeOf(name).key} mount" else "not found")))
            return
        }
        changeSetups("mount.edit", mapOf("code" to "MOUNT_EDIT", "mount" to mount.key, "was" to was.key,
            "line" to MountLog.edited(configLogName(name) ?: "?", mount, was))) { next }
    }

    /** A deliberate save in Scope records the focus only when it is not at infinity (ScopeFocusRule.focusChosenOnSave). */
    private fun scopeFocusChosenNow(): Boolean {
        val s = _state.value.settings
        val chosen = ScopeFocusRule.focusChosenOnSave(s.cameraMode, scopeAtInfinity(s))
        if (chosen) DiagnosticsLog.info("scope_focus.saved_chosen", mapOf("code" to "SCOPE_FOCUS_MANUAL",
            "focus" to s.focusMode.name, "lens" to nowLens(s)))
        return chosen
    }
    fun renameConfig(old: String, new: String) {
        if (readyMadeNameTaken(new, old, "setups.rename_refused")) return
        val wasReadyMade = _setups.value.readyMade[old]
        changeSetups("setups.rename_config", mapOf("readyMade" to wasReadyMade)) { it.renameConfig(old, new, ReadyMade.allLabels(context)) }
        // A ready-made one renamed to a name of its own keeps its id (no rename); otherwise it is now the user's name.
        if (wasReadyMade != null) DiagnosticsLog.info("setups.ready_made_renamed", mapOf("id" to wasReadyMade,
            "keptReadyMade" to (_setups.value.readyMade[old] == wasReadyMade)))
    }
    fun deleteConfig(name: String) = changeSetups("setups.delete_config") { it.deleteConfig(name) }
    fun saveFraming(oldName: String?, f: Framing) {
        // A new framing belongs to the mode in use; an edited one keeps its own (E23 Q1).
        val mode = oldName?.let { n -> _setups.value.framings.firstOrNull { it.name == n }?.mode } ?: cameraMode
        changeSetups("setups.save_framing", mapOf("new" to (oldName == null), "mode" to mode.logName)) {
            val fm = f.copy(mode = mode)
            if (oldName == null) it.addFraming(fm) else it.replaceFraming(oldName, fm)
        }
    }
    fun deleteFraming(name: String) = changeSetups("setups.delete_framing") { it.deleteFraming(name) }
    fun renameField(i: Int, name: String) = changeSetups("setups.rename_field", mapOf("field" to i)) {
        it.copy(fieldNames = it.fieldNames.mapIndexed { j, n -> if (j == i) name else n })
    }
    fun setRecordInPhotos(on: Boolean) = changeSetups("setups.record_in_photos", mapOf("on" to on)) { it.copy(recordInPhotos = on) }

    fun setRecordLocation(on: Boolean) {
        changeSetups("setups.record_location", mapOf("on" to on)) { it.copy(recordLocation = on) }
        geo.setEnabled(on)
    }

    /**
     * Where and which way now, for one photo or video ("Record location and direction"), logged without the
     * coordinates. Null when the switch is off.
     */
    // ---- live-picture notes (PictureNotes.kt; iPhone CameraPictureChecks.swift) --------------------

    private val darkWatch = DarkPictureWatch()
    private val rateWatch = FrameRateWatch()
    private val meterWatch = MeterWatch()
    private var lastLumaMs = 0L
    private var darkCauseLogged: String? = null
    private var longLogged = false

    /** Analysis thread: one live frame's Y plane. Updates the notes and logs each change (always on). */
    private fun checkPicture(y: ByteArray, w: Int, h: Int, stride: Int, now: Long, caps: CameraCaps) {
        val t = now / 1000.0
        val ui = _state.value
        val s = ui.settings
        val manual = s.exposureMode == ExposureMode.MANUAL
        rateWatch.frame(t)?.let { (rate, changed) ->
            if (changed == true) DiagnosticsLog.warn("picture.slow", mapOf("line" to String.format(java.util.Locale.US,
                "live picture slow: %.1f fps for %d s (below %.0f); shutter %s: %s", rate, FrameRateWatch.SLOW_FOR, FrameRateWatch.SLOW_BELOW,
                ui.readout.exposureNs?.let { CameraMath.shutterText(it) } ?: "?",
                if (ui.readout.exposureNs?.let { LongShutter.isLong(it) } == true) "long shutter (each frame waits for the exposure)" else "phone busy")))
            else if (changed == false) DiagnosticsLog.info("picture.rate_back", mapOf("line" to String.format(java.util.Locale.US, "live picture back to %.1f fps", rate)))
        }
        val shutter = if (manual) s.exposureNs else ui.readout.exposureNs
        // The live view's own shutter: with a slow photo shutter it stays at 1/15 s (J3), so no "long shutter" note then.
        val liveShutter = if (manual && caps.manualExposure) liveNs(liveExposure(s, caps), caps) else shutter
        val long = liveShutter != null && LongShutter.isLong(liveShutter)
        if (long != longLogged) {
            longLogged = long
            DiagnosticsLog.info("picture.long_shutter", mapOf("line" to if (long) "long shutter ${CameraMath.shutterText(liveShutter!!)}: live picture updates slowly (note shown)"
                else "shutter back to ${liveShutter?.let { CameraMath.shutterText(it) } ?: "?"}: live picture at normal speed"))
        }
        var notes = ui.notes.copy(longShutterNs = if (long) liveShutter else null,
            slowFps = if (!long && rateWatch.isSlow) rateWatch.lastRate.roundToIntSafe() else null)
        if (now - lastLumaMs >= 500) {
            lastLumaMs = now
            val mean = PictureChecks.meanLuma(y, w, h, stride)
            // ISO Auto (J14): this twice-a-second mean luma is the app loop's meter (no added per-frame work).
            if (mean != null) autoIsoTick(mean, s, caps, ui)
            if (mean != null) {
                val ev = s.evIndex * caps.evStep
                val iso = if (manual) s.iso else ui.readout.iso ?: 0
                val shutterNs = shutter ?: 0L
                val cause = PictureChecks.darkCause(ev, ui.aeLocked, manual, shutterNs, iso)
                val changed = darkWatch.update(mean, t)
                val percent = (mean * 100).roundToIntSafe()
                if (changed == false) {
                    darkCauseLogged = null
                    DiagnosticsLog.info("picture.bright_again", mapOf("line" to "picture brightness back to normal ($percent % mean)"))
                } else if (darkWatch.isDark && (changed == true || cause.joinToString(", ") != darkCauseLogged)) {
                    darkCauseLogged = cause.joinToString(", ")
                    DiagnosticsLog.warn("picture.dark", mapOf("line" to "picture very dark: $percent % mean brightness" +
                        (if (changed == true) " for ${DarkPictureWatch.DARK_FOR.toInt()} s; " else ", settings changed while dark; ") +
                        (if (cause.isEmpty()) "no setting explains it (auto exposure, EV 0): the scene is dark" else "likely cause: ${cause.joinToString(", ")}") +
                        "; shutter ${CameraMath.shutterText(shutterNs)}, ISO $iso, EV ${String.format(java.util.Locale.US, "%.1f", ev)}" +
                        (if (s.screenOff) "; screen is off" else "")))
                }
                notes = notes.copy(darkCause = if (darkWatch.isDark && cause.isNotEmpty()) PictureNoteState.DarkCause(
                    ev.takeIf { it <= -0.5f }, if (manual) shutterNs else null, if (manual) iso else null, !manual && ui.aeLocked) else null)
                // Manual exposure far below what the picture needs: estimated (Android gives no meter reading in manual).
                val offset = PictureChecks.estimatedOffsetStops(mean)
                val m = meterWatch.update(manual, offset, t)
                if (m.started) DiagnosticsLog.info("picture.meter_far_below", mapOf("line" to String.format(java.util.Locale.US,
                    "manual exposure about %.1f stops darker than the picture needs (estimated from its brightness, %d %% mean; no meter on Android in manual)",
                    -offset, percent)))
                if (m.cleared) DiagnosticsLog.info("picture.meter_ok", mapOf("line" to "manual exposure no longer far below the picture's need"))
                notes = notes.copy(meterStops = meterWatch.warnStops)
            }
        }
        if (notes != ui.notes) _state.update { it.copy(notes = notes) }
    }

    private fun Double.roundToIntSafe(): Int = if (isFinite()) kotlin.math.round(this).toInt() else 0

    /** Shutter time of the shot being saved (epoch ms), for the just-taken check's log line. */
    @Volatile private var shotAtMs = 0L

    /**
     * "A photo just taken must already be there" (JustTaken.kt): looks the saved item up in the gallery for up to
     * 10 s; if it never appears, the user sees the warning with its log reference.
     */
    private fun checkJustTaken(uri: android.net.Uri) {
        JustTaken.checkInBackground(context, uri, shotAtMs) { result ->
            result.warning(context)?.let { w -> _state.update { it.copy(message = w) } }
        }
    }

    private fun snapshotGeo(what: String): CaptureGeo? {
        val g = geo.snapshotForShot() ?: return null
        // Truthful (2026-12-29): a press still waiting for a fresh fix has not decided its position yet; the photo's
        // location.written line says what went in.
        if (geo.waitsForFreshFix(g)) DiagnosticsLog.info("location.snapshot", mapOf("for" to what, "atPress" to g.logText,
            "position" to "decided when the photo is saved (waits up to ${LocationPlan.SHOT_WAIT_MS} ms for a fresh fix)"))
        else DiagnosticsLog.info("location.snapshot", mapOf("for" to what, "recorded" to g.logText))
        return g
    }

    /**
     * Writes into a saved photo: the setup caption when "Record setup in photos" is on, and [g] (where and which
     * way at the press) when "Record location and direction" is on. Either can be on alone.
     * [record]: how a combined photo was made (Lucky, long stack, star trails), always written into the photo's
     * description (as the iPhone does), ahead of the setup caption; [extra] goes into the full setup record.
     */
    private fun recordSetup(uri: android.net.Uri, mode: ShootMode, pressGeo: CaptureGeo? = null, record: String? = null,
                            extra: Map<String, Any?> = emptyMap(), published: Boolean = true, scope: ShotScope = shotScope) {
        // "When I move": the position bound to the shot (a fix within 1 min and 50 m of the press, waiting up to 1.5 s
        // after the press on this save thread for the precise fix the press asked for), else left out (review 2026-12-27).
        val g = geo.refineForShot(pressGeo)
        // What goes into this photo, exactly (the press line may have been written before the position was decided).
        if (g != null) DiagnosticsLog.info("location.written", mapOf("recorded" to g.logText))
        // Every saved photo: check it really is in the gallery (as on the iPhone). Videos and timelapses are
        // checked by their callers once published (this runs before they appear in the gallery).
        if (published) checkJustTaken(uri)
        val m = _setups.value
        val geoPart = g?.takeIf { !it.isEmpty }
        if (!m.recordInPhotos) {
            if (geoPart != null || record != null) try {
                CaptureMetadata.write(context, uri, record, null, geoPart)
            } catch (e: Exception) {
                DiagnosticsLog.warn("location.write_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
            }
            return
        }
        val r = _state.value.readout
        val framing = m.framings.firstOrNull { it.name == m.framingInUse }
        val changes = setupChanges()
        val session = PhotoNaming.settings(context).sessionName.ifEmpty { null }
        val photoName = PhotoNaming.nameOf(context, uri)
        // The caption is read by people (the app's language, a ready-made configuration's shown name); the settings
        // record below keeps the stored name.
        val setupCaption = SetupCaption.caption(mode, framing?.name, m.configInUse?.let { m.shownName(it, ReadyMade.label(context)) }, !changes.isNullOrEmpty(), r.exposureNs, r.iso, _state.value.settings.zoom,
            SetupCaption.words(context, mode), session, photoName,
            // The mode at the press (carried with the shot), never the mode at save time (review 2026-12-29).
            noScope = if (scope.mode == CameraMode.NO_SCOPE) str(R.string.mode_no_scope) else null)
        val caption = if (record != null) record + " · " + setupCaption.removePrefix("justScope · ") else setupCaption
        val full = org.json.JSONObject().apply {
            put("app", "justScope Android ${BuildConfig.VERSION_NAME}")
            record?.let { put("record", it) }
            extra.forEach { (k, v) -> if (v != null) put(k, v) }
            framing?.let { f -> put("framing", f.name); put("details", org.json.JSONObject(m.fieldNames.zip(f.details).toMap())) }
            m.configInUse?.let { put("configuration", it) }
            changes?.let { put("changed", org.json.JSONArray(it)) }
            session?.let { put("sessionName", it) }
            photoName?.let { put("photoName", it) }
            // E23: the mode and the lens at the press (design section 5). The shared record names: "scopeMode" Scope / No scope, "lens" ultra wide / wide / telephoto.
            put("scopeMode", scope.mode.logName)
            put("lens", scope.lens.recordName)
            // Photos' aspect ratio (the shared record names, as the iPhone): only when this photo was cropped.
            PhotoSaver.cropOf(uri)?.let { d ->
                put("aspectRatio", d.crop.ratio.recordName)
                put("cropRect", AspectCrop.rectText(d.rect))
                put("cropSource", d.crop.source)
            }
            put("settings", org.json.JSONObject(SetupsModel.configOf(_state.value.settings)))
        }
        try {
            CaptureMetadata.write(context, uri, caption, full.toString(), geoPart)
        } catch (e: Exception) {
            DiagnosticsLog.warn("setups.caption_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }

    // ---- motion trigger --------------------------------------------------------------------------

    private val triggerGate = TriggerGate()
    private var lastTriggerMs = 0L
    private var lastTriggerLogMs = 0L

    /** Runs on the analysis thread. */
    private fun checkTrigger(frame: LumaFrame, caps: CameraCaps, now: Long) {
        val ui = _state.value
        val s = ui.settings
        if (!s.armed || s.trigger == TriggerSensitivity.OFF) {
            if (ui.triggerState != null) { triggerGate.reset(); _state.update { it.copy(triggerState = null) } }
            return
        }
        val busy = !ui.ready || ui.capturing || ui.progress != null || ui.countdown != null || ui.waitingSteady || recording
        if (busy) return
        // Only inside the eyepiece circle when there is one (its edge stays put while the scene drifts).
        val circle = SceneMotionDetector.circle(frameRing, frame.w, frame.h, caps.sensorOrientation)
        val st = triggerGate.update(SceneMotionDetector.grid(frame, caps.sensorOrientation), s.trigger, motion.rotationSpeed, now, circle)
        // Always-on: the measured whole-picture shift, what is left after it is taken out, and the decision, once a second
        // and on every fire (a drifting scene firing Armed was found this way, 0.4.0 emulator test 2026-12-27).
        val r = triggerGate.last
        if (r != null && (r.fire || now - lastTriggerLogMs >= 1000)) {
            lastTriggerLogMs = now
            val cellPx = SceneMotionDetector.CENTRE * DriftMeasure.uprightSize(frame.w, frame.h, caps.sensorOrientation).first / SceneMotionDetector.W
            fun round(v: Float, places: Int): Double { val k = Math.pow(10.0, places.toDouble()); return Math.round(v * k) / k }
            DiagnosticsLog.info("trigger.check", mapOf(
                "shiftX" to round(r.shiftX, 2), "shiftY" to round(r.shiftY, 2), "cellPx" to round(cellPx, 1),
                "score" to round(r.score, 4), "threshold" to s.trigger.threshold?.let { round(it, 4) },
                "fired" to r.fire, "state" to st.name, "pictureMoved" to r.pictureMoved, "circleCells" to if (circle != null) r.insideCells else null,
                "changeX" to r.changeX?.let { round(it, 2) }, "changeY" to r.changeY?.let { round(it, 2) }))
        }
        val shown = if (st == TriggerState.PAUSED) TriggerState.PAUSED else TriggerState.ARMED
        if (shown != ui.triggerState) _state.update { it.copy(triggerState = shown) }
        // Mounting: the trigger stays armed and takes nothing.
        if (st == TriggerState.FIRE && mountingBlocks(MountingPath.MotionTrigger, CaptureSource.MOTION_TRIGGER)) {
            triggerGate.shotTaken(now)
            return
        }
        if (st == TriggerState.FIRE) {
            DiagnosticsLog.info("trigger.fire", mapOf("sensitivity" to s.trigger.name, "mode" to s.shootMode.name))
            _state.update { it.copy(message = str(R.string.motion_detected)) }
            val video = s.shootMode == ShootMode.VIDEO
            // The 5 s wait starts when the shot (or the 10 s video) is over.
            triggerGate.shotTaken(now + if (video) 10_000 else 0)
            handler?.post {
                if (video) {
                    startVideo()
                    handler?.postDelayed({ if (recording) stopVideo() }, 10_000)
                } else takePhoto()
            }
        }
    }

    // ---- Macro and the autofocus range (J16/J17, MacroRules.kt, Design/Macro.md, Design/Focus-Range-Limit.md) -------

    /** Macro should run now: chosen, in No scope, not mounting. */
    private fun macroWanted(s: CameraSettings = _state.value.settings): Boolean = s.macro && MacroRules.allowed(s.cameraMode) && !mountingFlag

    /**
     * The Focus tab's Macro switch and the remote's setMacro. Refused (logged, said) in Scope, while mounting and while
     * a run holds the lens; true when the setting is now [on].
     */
    fun setMacro(on: Boolean, source: String): Boolean {
        val s = _state.value.settings
        val why = when {
            !MacroRules.allowed(s.cameraMode) -> "Scope"
            mountingFlag -> "mounting"
            on != s.macro && runningForLens() -> "busy"
            else -> null
        }
        if (why != null) {
            DiagnosticsLog.warn("macro.refused", mapOf("code" to "MACRO", "reason" to why, "source" to source, "line" to MacroLog.refused(why, source)))
            say(str(when (why) { "Scope" -> R.string.macro_refused_scope; "mounting" -> R.string.mounting_banner; else -> R.string.macro_refused_busy }))
            return false
        }
        macroAskedBy = source
        updateSettings { it.copy(macro = on) }
        return _state.value.settings.macro == on
    }

    /** The Focus tab's More… "Autofocus range" and the remote's setFocusRange: No scope only (logged either way). */
    fun setFocusRange(range: FocusRange, source: String): Boolean {
        val s = _state.value.settings
        val why = when {
            !FocusRange.offered(s.cameraMode) -> "Scope"
            mountingFlag -> "mounting"
            else -> null
        }
        if (why != null) {
            DiagnosticsLog.warn("focus_range.refused", mapOf("code" to "FOCUS_RANGE", "reason" to why, "source" to source,
                "line" to FocusRangeLog.refused(range, why, source)))
            say(str(if (why == "Scope") R.string.focus_range_refused_scope else R.string.mounting_banner))
            return false
        }
        DiagnosticsLog.info("focus_range.chosen", mapOf("code" to "FOCUS_RANGE", "range" to range.raw, "source" to source,
            "line" to FocusRangeLog.chosen(range, s.cameraMode, source)))
        updateSettings { it.copy(focusRange = range) }
        return true
    }

    /** Macro follows the setting, the mode and mounting (on the main thread, so changes from anywhere are taken in order). */
    private fun syncMacro(why: String) { mainHandler.post { syncMacroNow(why) } }

    private fun syncMacroNow(why: String) {
        val plan = macroPlan ?: return   // the camera has not opened yet: checked again once it has (macroCameraReady)
        val s = _state.value.settings
        val run = macroRun
        val want = macroWanted(s)
        if (want && run == null) startMacro(plan, macroAskedBy ?: why)
        else if (!want && run != null) stopMacro(run, when {
            !s.macro -> "switched off by ${macroAskedBy ?: why}"
            s.cameraMode != CameraMode.NO_SCOPE -> "Scope"
            mountingFlag -> "mounting"
            else -> why
        })
        macroAskedBy = null
    }

    private fun startMacro(plan: MacroRules.AndroidPlan, by: String) {
        val caps = hwCaps ?: return
        val s = _state.value.settings
        macroRun = MacroRun(plan, SystemClock.elapsedRealtime())
        clearRange("Macro on")
        DiagnosticsLog.info("macro.start", mapOf("code" to "MACRO", "plan" to plan.plan.raw, "camera" to plan.cameraId,
            "access" to plan.access.word, "by" to by))
        when {
            plan.plan == MacroPlan.MAIN_CLOSEST -> {
                // The main lens: back to 1x when the zoom is on another lens, focus held at the closest (baseRequest), peaking on.
                val toWide = LensChoice.lensAt(s.zoom, caps.lensButtons(CameraMode.NO_SCOPE)) != LensKind.WIDE
                val turnPeakingOn = !s.peaking
                macroTurnedPeakingOn = turnPeakingOn
                if (toWide || turnPeakingOn) updateSettings { it.copy(zoom = if (toWide) 1f else it.zoom, peaking = true) }
                val line = MacroLog.onMainClosest(plan.capability.mainMinMM, plan.capability.whyNotUltraWide, caps.minFocusDiopters, turnPeakingOn)
                DiagnosticsLog.info("macro.on", mapOf("code" to "MACRO", "minFocusDiopters" to caps.minFocusDiopters, "line" to line))
                if (!caps.manualFocus) DiagnosticsLog.warn("macro.no_manual_focus", mapOf("code" to "MACRO",
                    "line" to "[MACRO] this camera cannot hold a focus distance: autofocus stays continuous (move the phone until sharp)"))
                say(str(R.string.macro_main_closest))
            }
            plan.access == MacroRules.Access.STANDALONE -> {
                // Its own camera id: the camera reopens on it (logged with the crop once it runs, macroCameraReady).
                if (caps.cameraId != plan.cameraId) {
                    macroOpenId = plan.cameraId
                    reopenCamera("macro on")
                } else logMacroOn(plan, caps)
                say(str(R.string.macro_on_lens))
            }
            else -> {
                logMacroOn(plan, caps)
                say(str(R.string.macro_on_lens))
            }
        }
        handler?.post { updateRepeating() }
        if (plan.access != MacroRules.Access.STANDALONE || caps.cameraId == plan.cameraId) mainHandler.postDelayed({ macroSelfCheck() }, 1500)
    }

    /** The "on" line for Macro's close-focus lens (its own camera once it runs, or the logical camera's ultra wide). */
    private fun logMacroOn(plan: MacroRules.AndroidPlan, caps: CameraCaps) {
        val user = _state.value.settings.zoom.toDouble()
        val deviceZoom = (macroDeviceZoom(macroRun, caps, _state.value.settings.zoom) ?: 1f).toDouble()
        val line = when {
            plan.fixedFocus -> MacroLog.onMacroModule(caps.cameraId, plan.moduleHyperfocalMM, deviceZoom, user)
            plan.access == MacroRules.Access.STANDALONE -> MacroLog.onUltraWide(plan.capability.ultraWideMinMM, deviceZoom, user,
                "ultraWide (camera ${caps.cameraId})", FocusRange.NEAR.raw)
            else -> MacroLog.onUltraWide(plan.capability.ultraWideMinMM, deviceZoom, user,
                "ultraWide (physical ${plan.cameraId} of logical camera ${caps.cameraId} at its ultra wide zoom; uncropped: a crop would switch lens)",
                FocusRange.NEAR.raw)
        }
        DiagnosticsLog.info("macro.on", mapOf("code" to "MACRO", "camera" to caps.cameraId, "deviceZoom" to deviceZoom,
            "wideFactor" to plan.wideFactor, "minFocusDiopters" to caps.minFocusDiopters, "line" to line))
    }

    private fun stopMacro(run: MacroRun, reason: String) {
        macroRun = null
        val s = _state.value.settings
        val focusBack = if (s.focusMode == FocusMode.MANUAL) String.format(java.util.Locale.US, "lens %.3f D", s.focusDiopters) else "auto"
        DiagnosticsLog.info("macro.off", mapOf("code" to "MACRO", "plan" to run.plan.plan.raw, "reason" to reason,
            "seconds" to (SystemClock.elapsedRealtime() - run.startMs) / 1000.0, "line" to MacroLog.off(run.plan.plan, reason, focusBack)))
        if (macroTurnedPeakingOn) {
            macroTurnedPeakingOn = false
            if (s.peaking) updateSettings { it.copy(peaking = false) }
        }
        clearRange("Macro off")
        if (macroOpenId != null) {
            macroOpenId = null
            reopenCamera("macro off")
        }
        handler?.post { updateRepeating() }
    }

    /** Closes and opens the camera again (Macro's own camera id on or off); the open picks the id (openCamera). */
    private fun reopenCamera(reason: String) {
        mainHandler.post {
            closeCamera(reason)
            maybeOpen()
        }
    }

    /** Macro's own camera would not open: Macro falls back to the main lens's closest focus, logged at error level. */
    private fun macroCameraFailed(why: String) {
        val id = macroOpenId
        DiagnosticsLog.error("macro.camera_failed", mapOf("code" to "MACRO", "camera" to id, "why" to why,
            "line" to "[MACRO] camera $id would not open ($why): falling back to the main lens's closest focus"))
        macroPlan = macroPlan?.let { p -> p.copy(capability = p.capability.copy(plan = MacroPlan.MAIN_CLOSEST,
            whyNotUltraWide = "camera $id would not open"), cameraId = null, access = MacroRules.Access.NONE, fixedFocus = false) }
        macroRun = null
        macroOpenId = null
        _state.update { it.copy(macroPlan = MacroPlan.MAIN_CLOSEST) }
        reopenCamera("macro camera failed")
    }

    /** Main, once a camera session runs: the plan and the range's support logged, Macro started if it is wanted. */
    private fun macroCameraReady() {
        val caps = hwCaps ?: return
        val plan = macroPlan
        val supported = FocusRangeClamp.supported(caps.focusCalibration, caps.manualFocus)
        _state.update { it.copy(macroPlan = plan?.plan ?: MacroPlan.MAIN_CLOSEST, focusRangeSupported = supported) }
        if (plan != null && caps.cameraId != plan.cameraId) {
            DiagnosticsLog.info("macro.capability", mapOf("code" to "MACRO", "plan" to plan.plan.raw, "camera" to plan.cameraId,
                "access" to plan.access.word, "fixedFocus" to plan.fixedFocus, "wideFactor" to plan.wideFactor,
                "line" to MacroLog.capability(plan.capability, macroSeen)))
        }
        if (!supported && rangeUnsupportedLoggedFor != caps.cameraId) {
            rangeUnsupportedLoggedFor = caps.cameraId
            DiagnosticsLog.info("focus_range.unsupported", mapOf("code" to "FOCUS_RANGE",
                "line" to FocusRangeLog.unsupported(caps.cameraId, caps.focusCalibration, caps.manualFocus)))
        }
        val run = macroRun
        if (run != null && run.plan.access == MacroRules.Access.STANDALONE && caps.cameraId == run.plan.cameraId) {
            logMacroOn(run.plan, caps)
            mainHandler.postDelayed({ macroSelfCheck() }, 1500)
        }
        syncMacroNow("camera start")
        val s = _state.value.settings
        if (s.cameraMode == CameraMode.NO_SCOPE && (s.macro || s.focusRange != FocusRange.FULL)) logRangeApplied(s, "camera start")
    }

    /** The camera's zoom while Macro uses its close-focus lens, or null (the person's zoom applies). */
    private fun macroDeviceZoom(run: MacroRun?, caps: CameraCaps, userZoom: Float): Float? {
        val plan = run?.plan ?: return null
        if (plan.plan != MacroPlan.ULTRA_WIDE) return null
        return when {
            caps.cameraId == plan.cameraId -> MacroRules.ultraWideZoom(userZoom.toDouble(), plan.wideFactor,
                (if (caps.zoomKind == ZoomKind.RATIO) caps.zoomMaxAll else caps.zoomMax).toDouble()).toFloat()
            plan.access == MacroRules.Access.LOGICAL_ZOOM -> caps.zoomMin
            else -> null
        }
    }

    /** 1.5 s after Macro starts: the lens actually streaming, the camera's zoom and focus read back (FAIL at error level). */
    private fun macroSelfCheck() {
        val run = macroRun ?: return
        val caps = hwCaps ?: return
        val ui = _state.value
        val zoom = (lastResultZoom ?: macroDeviceZoom(run, caps, ui.settings.zoom) ?: ui.settings.zoom).toDouble()
        val focus = ui.readout.focusDiopters
        val physical = lastActivePhysical
        val (lens, ok) = when {
            run.plan.plan == MacroPlan.MAIN_CLOSEST ->
                "main (camera ${caps.cameraId}${physical?.let { ", physical $it" } ?: ""})" to
                    (caps.manualFocus && (ui.settings.focusMode == FocusMode.MANUAL ||
                        (focus != null && abs(focus - caps.minFocusDiopters) <= caps.minFocusDiopters * 0.1f)))
            run.plan.access == MacroRules.Access.STANDALONE -> "camera ${caps.cameraId}" to (caps.cameraId == run.plan.cameraId)
            else -> "physical ${physical ?: "not reported"} of camera ${caps.cameraId}" to
                (abs(zoom - caps.zoomMin) <= 0.05 && (physical == null || physical == run.plan.cameraId))
        }
        val line = MacroLog.selfCheck(run.plan.plan, lens, zoom, focus ?: -1f, ok)
        val details = mapOf("code" to "MACRO", "result" to if (ok) "PASS" else "FAIL", "line" to line)
        if (ok) DiagnosticsLog.info("macro.self_check", details) else DiagnosticsLog.error("macro.self_check", details)
    }

    /**
     * Macro's plan from the characteristics (no model list): the main lens (the logical camera's main physical lens, or
     * the camera itself), every other physical lens (reachable through the logical camera's zoom when it is the ultra
     * wide the zoom reaches) and every other back camera id. Null (logged) when the characteristics cannot be read.
     */
    private fun computeMacroPlan(): MacroRules.AndroidPlan? = try {
        val backIds = backCameraIds()
        val mainId = mainBackId(backIds)
        val mc = manager.getCameraCharacteristics(mainId)
        fun cam(id: String, access: MacroRules.Access): MacroRules.AndroidCamera {
            val c = manager.getCameraCharacteristics(id)
            val f = c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.firstOrNull() ?: 0f
            val sz = c.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
            val eq = if (f > 0f && sz != null && sz.width > 0f) CameraMath.equivalentFocal(f, sz.width, sz.height).toDouble() else 0.0
            val minF = (c.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f).toDouble()
            val af = c.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES)?.contains(CameraCharacteristics.CONTROL_AF_MODE_AUTO) == true
            return MacroRules.AndroidCamera(id, eq, minF, (c.get(CameraCharacteristics.LENS_INFO_HYPERFOCAL_DISTANCE) ?: 0f).toDouble(),
                af && minF > 0, c.get(CameraCharacteristics.LENS_INFO_FOCUS_DISTANCE_CALIBRATION) ?: MacroRules.CALIBRATION_UNCALIBRATED, access)
        }
        val physical = try { mc.physicalCameraIds.toList() } catch (_: Exception) { emptyList() }
        // The logical camera's zoom reaches its ultra wide only when the ratio range goes below 1 (LensChoice.buttons).
        val zoomReachesWide = (mc.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)?.lower ?: 1f) < 0.95f
        val physCams = physical.mapNotNull { pid -> runCatching { cam(pid, if (pid in backIds) MacroRules.Access.STANDALONE else MacroRules.Access.NONE) }.getOrNull() }
        val mainIdx = CameraMath.mainLensIndex(physCams.map { it.focalEqMm.toFloat() })
        val main = physCams.getOrNull(mainIdx) ?: cam(mainId, MacroRules.Access.STANDALONE)
        val mainEq = main.focalEqMm
        val others = physCams.filter { it.id != main.id }.map { p ->
            // A hidden physical ultra wide: reachable through the logical camera's zoom when that reaches below 1.
            if (p.access == MacroRules.Access.NONE && zoomReachesWide && mainEq > 0 && p.focalEqMm > 0 &&
                p.focalEqMm < mainEq * LensChoice.ULTRA_WIDE_BELOW) p.copy(access = MacroRules.Access.LOGICAL_ZOOM) else p
        } + backIds.filter { it != mainId && it !in physical }.mapNotNull { runCatching { cam(it, MacroRules.Access.STANDALONE) }.getOrNull() }
        val plan = MacroRules.androidPlan(main, others)
        macroSeen = "camera $mainId (main ${main.id}: ${fmtCam(main)}; others: " +
            others.joinToString("; ") { "${it.id} ${fmtCam(it)} ${it.access.word}" }.ifEmpty { "none" } + ")"
        DiagnosticsLog.info("macro.plan", mapOf("code" to "MACRO", "plan" to plan.plan.raw, "camera" to plan.cameraId,
            "access" to plan.access.word, "fixedFocus" to plan.fixedFocus, "wideFactor" to plan.wideFactor, "seen" to macroSeen))
        plan
    } catch (e: Exception) {
        DiagnosticsLog.warn("macro.plan_failed", mapOf("code" to "MACRO", "error" to e.toString(),
            "line" to "[MACRO] capability not read (${e.javaClass.simpleName}): Macro uses the main lens's closest focus"))
        MacroRules.androidPlan(null, emptyList())
    }

    private fun fmtCam(c: MacroRules.AndroidCamera) = String.format(java.util.Locale.US, "%.0f mm eq, closest %.1f D, hyperfocal %.1f D, AF %s, %s",
        c.focalEqMm, c.minFocusDiopters, c.hyperfocalDiopters, if (c.autofocus) "yes" else "no", FocusRangeLog.calibrationWord(c.calibration))

    /** The range in effect, as it is applied on this camera (one line). */
    private fun logRangeApplied(s: CameraSettings, reason: String) {
        val caps = hwCaps ?: return
        val macroOn = s.macro && s.cameraMode == CameraMode.NO_SCOPE
        val eff = FocusRange.effective(s.focusRange, s.cameraMode, macroOn)
        DiagnosticsLog.info("focus_range.applied", mapOf("code" to "FOCUS_RANGE", "chosen" to s.focusRange.raw, "applied" to eff.raw,
            "line" to FocusRangeLog.appliedAndroid(s.focusRange, eff, s.cameraMode, macroOn,
                FocusRangeClamp.supported(caps.focusCalibration, caps.manualFocus), reason, caps.minFocusDiopters.toDouble())))
    }

    /** Ends a clamp or a manual hold (any thread); logged when one was on. */
    private fun clearRange(why: String) {
        val had = rangeClampDiopters != null || rangeHoldDiopters != null
        rangeClampDiopters = null; rangeHoldDiopters = null
        synchronized(rangeClampTimes) { rangeClampTimes.clear() }
        if (!had) return
        DiagnosticsLog.info("focus_range.released", mapOf("code" to "FOCUS_RANGE", "line" to FocusRangeLog.released(rangeInEffect, why)))
        _state.update { it.copy(focusRangeHold = null) }
        handler?.post { updateRepeating() }
    }

    /**
     * Camera thread, with the readout (5 a second): the app-side range limit (FocusRangeClamp). Only in No scope with
     * continuous autofocus (no manual focus, tap lock, held run, Macro's held lens, mounting), on a camera that reports
     * calibrated distances. A settled distance outside the range: AF off at the edge for 2 s; the third within 20 s holds
     * manual focus at the edge until the range, Macro, the focus mode or the camera changes.
     */
    private fun rangeTick(r: Readout, now: Long) {
        val s = _state.value.settings
        val caps = hwCaps ?: return
        val run = macroRun
        val eff = FocusRange.effective(s.focusRange, s.cameraMode, run != null)
        val applies = eff != FocusRange.FULL && s.focusMode == FocusMode.AUTO && afRegion == null && hold == null &&
            pauseLockedFocus == null && run?.plan?.plan != MacroPlan.MAIN_CLOSEST && run?.plan?.fixedFocus != true &&
            !mountingFlag && !_state.value.scopeFocusOn && FocusRangeClamp.supported(caps.focusCalibration, caps.manualFocus)
        if (!applies || eff != rangeInEffect) {
            if (rangeClampDiopters != null || rangeHoldDiopters != null) clearRange(if (!applies) "range not in use" else "range changed")
            rangeInEffect = eff
            if (!applies) return
        }
        if (rangeHoldDiopters != null) return
        rangeClampDiopters?.let {
            if (now < rangeClampUntilMs) return
            rangeClampDiopters = null
            DiagnosticsLog.info("focus_range.released", mapOf("code" to "FOCUS_RANGE", "line" to FocusRangeLog.released(eff, "after the 2 s hold")))
            updateRepeating()
            return
        }
        val times = synchronized(rangeClampTimes) {
            while (rangeClampTimes.isNotEmpty() && now - rangeClampTimes.first() >= FocusRangeClamp.FALLBACK_WINDOW_MS) rangeClampTimes.removeFirst()
            rangeClampTimes.toList()
        }
        val focus = r.focusDiopters?.toDouble()
        when (val d = FocusRangeClamp.decide(eff, FocusRangeClamp.settled(r.afState), focus, true, caps.minFocusDiopters.toDouble(), times, now)) {
            FocusRangeClamp.Decision.Leave -> {}
            is FocusRangeClamp.Decision.Clamp -> {
                synchronized(rangeClampTimes) { rangeClampTimes.addLast(now) }
                rangeClampUntilMs = now + FocusRangeClamp.HOLD_MS
                rangeClampDiopters = d.diopters.toFloat()
                DiagnosticsLog.info("focus_range.clamp", mapOf("code" to "FOCUS_RANGE", "range" to eff.raw, "from" to focus, "to" to d.diopters,
                    "afState" to r.afState, "line" to FocusRangeLog.clamped(eff, focus ?: 0.0, d.diopters, times.size + 1)))
                updateRepeating()
            }
            is FocusRangeClamp.Decision.HoldManual -> {
                synchronized(rangeClampTimes) { rangeClampTimes.clear() }
                rangeHoldDiopters = d.diopters.toFloat()
                DiagnosticsLog.warn("focus_range.hold", mapOf("code" to "FOCUS_RANGE", "range" to eff.raw, "from" to focus, "to" to d.diopters,
                    "line" to FocusRangeLog.holding(eff, d.diopters)))
                _state.update { it.copy(focusRangeHold = d.diopters.toFloat()) }
                updateRepeating()
            }
        }
    }

    // ---- Mounting mode (Mounting.kt, Design/Mounting-Mode.md; the iPhone's MountingCapture.swift) -------------------

    /** True (logged, with a short message at most every 2 s) when mounting mode is on and the capture must not start. */
    private fun mountingBlocks(path: MountingPath, source: CaptureSource): Boolean {
        if (!mountingFlag) return false
        DiagnosticsLog.warn("mounting.capture_blocked", mapOf("code" to "MOUNTING_CAPTURE_BLOCKED", "path" to path.name,
            "source" to source.text, "line" to MountingLog.blocked(path, source)))
        val now = SystemClock.elapsedRealtime()
        if (now - mountingMessageMs >= 2000) {
            mountingMessageMs = now
            _state.update { it.copy(message = str(R.string.mounting_banner)) }
        }
        return true
    }

    /** A browser-remote command while mounting: true when it is refused (logged here as blocked or refused). */
    fun mountingRefuses(cmd: RemoteCommand, source: String): Boolean {
        if (!mountingFlag) return false
        return when (MountingRules.decide(cmd)) {
            MountingDecision.ALLOW -> false
            MountingDecision.CAPTURE -> { mountingBlocks(MountingPath.Command(cmd.logName()), CaptureSource.REMOTE); true }
            MountingDecision.REFUSE -> {
                DiagnosticsLog.warn("mounting.command_refused", mapOf("code" to "MOUNTING_COMMAND_REFUSED", "command" to cmd.logName(),
                    "source" to source, "line" to MountingLog.refused(cmd.logName(), source)))
                true
            }
        }
    }

    /** Volume keys: whether they take a photo ("Side buttons take a photo" off: left to Android, so the volume changes). */
    fun volumeKeyTakesPhoto(): Boolean = _sideButtons.value

    /** A volume-key press that takes a photo: logged with what came of it (a clamp pressing the keys shows up here). */
    fun sideButtonPressed() {
        DiagnosticsLog.info("side_button.event", mapOf("code" to "SIDE_BUTTON_EVENT",
            "line" to MountingLog.sideButton(if (mountingFlag) "mounting mode: ignored" else "shutter sent")))
        shutter("volume")
    }

    /** J6: whether a volume-up press waits for a hold (the setting on and mounting mode off). */
    fun volumeUpWaitsForHold(): Boolean = VolumeHold.armsHold(_volumeHold.value, mountingFlag)

    /** J6: a volume-up hold (or a release found past the hold): toggles the picture hold's lock at the centre. */
    fun volumeHoldToggleLock(what: String, heldMs: Long) {
        val before = _state.value.holdLock
        val step = VolumeHold.toggle(before)
        when (step) {
            VolumeHold.Step.LOCK -> holdLockAt(0.5f, 0.5f, "volume up hold")
            VolumeHold.Step.UNLOCK -> { unlockTap(); _state.update { it.copy(message = str(R.string.volume_hold_unlocked)) } }
        }
        DiagnosticsLog.info("side_button.volume_hold", mapOf("code" to "VOLUME_HOLD", "heldMs" to heldMs, "step" to step.name.lowercase(),
            "lockBefore" to before, "lockAfter" to _state.value.holdLock,
            "line" to VolumeHold.logLine(what, heldMs, "${step.log}; lock was ${if (before) "on" else "off"}")))
    }

    /** J6: the end of a volume-up press that waited for a hold. */
    fun volumeUpReleased(release: VolumeHold.Release, heldMs: Long) {
        when (release) {
            VolumeHold.Release.SHUTTER -> {
                DiagnosticsLog.info("side_button.volume_hold", mapOf("code" to "VOLUME_HOLD", "heldMs" to heldMs, "step" to "shutter",
                    "line" to VolumeHold.logLine("released", heldMs, release.log)))
                sideButtonPressed()
            }
            VolumeHold.Release.TOGGLE_LOCK_LATE -> volumeHoldToggleLock("released", heldMs)
            VolumeHold.Release.NOTHING_HOLD_DONE -> DiagnosticsLog.info("side_button.volume_hold", mapOf("code" to "VOLUME_HOLD",
                "heldMs" to heldMs, "step" to "nothing", "line" to VolumeHold.logLine("released", heldMs, release.log)))
        }
    }

    fun setVolumeHold(on: Boolean, source: String) {
        _volumeHold.value = on
        mountingPrefs.edit().putBoolean(VolumeHold.PREF_KEY, on).apply()
        DiagnosticsLog.info("volume_hold.setting", mapOf("on" to on, "source" to source))
    }

    /** Build 13: Standard or Full for the Scope mode in use (Shoot → More…), kept per mode; logged, the session follows. */
    fun setPhotoResolution(choice: PhotoResolution, source: String) {
        val mode = _state.value.settings.cameraMode
        if (_photoResolution.value == choice) return
        _photoResolution.value = choice
        photoPrefs.edit().putString(PhotoResolution.settingsKey(mode), choice.key).apply()
        logPhotoResolution("on a change by $source")
        refreshFullStream("resolution choice")
    }

    private fun logPhotoResolution(event: String) {
        val caps = _state.value.caps ?: return
        val sizes = listOfNotNull(PixelSize(caps.jpegSize.width, caps.jpegSize.height), caps.fullPhoto?.let { PixelSize(it.width, it.height) })
        DiagnosticsLog.info("photo.resolution", mapOf("code" to "PHOTO_RESOLUTION",
            "line" to ResolutionRule.line(_state.value.settings.cameraMode.key, _photoResolution.value, sizes, event)))
    }

    /**
     * Build 13: puts the maximum-resolution stream into the session or takes it out when Full could start or stop being
     * used (choice, shooting mode, Scope mode). Not while a shot, a run or a recording uses the session: the press then
     * decides from what the session has (Standard when the stream is not in it, logged).
     */
    private fun refreshFullStream(why: String) {
        val h = handler ?: return
        h.post {
            val camera = device ?: return@post
            val caps = _state.value.caps ?: return@post
            val want = android.os.Build.VERSION.SDK_INT >= FullResolutionRule.MIN_SDK && caps.cameraId !in fullRefused &&
                FullResolutionRule.wantsStream(caps.fullPhoto != null, _photoResolution.value, _state.value.settings.shootMode, recording)
            if (want == fullInSession) return@post
            val busy = recording || preRoll != null || lucky != null || longRun != null || collector != null || bracketRun != null ||
                darkCollect != null || _state.value.capturing || repeatRun != null
            DiagnosticsLog.info("photo.resolution_stream", mapOf("code" to "PHOTO_RESOLUTION", "want" to want, "busy" to busy,
                "line" to "photo resolution [PHOTO_RESOLUTION] maximum-resolution stream ${if (want) "added" else "removed"} ($why)" +
                    if (busy) ": not now, the camera is busy (the next session follows)" else ""))
            if (!busy) configureSession(camera, caps, null)
        }
    }

    fun setSideButtons(on: Boolean, source: String) {
        _sideButtons.value = on
        mountingPrefs.edit().putBoolean(SIDE_BUTTONS_KEY, on).apply()
        DiagnosticsLog.info("side_buttons.setting", mapOf("on" to on, "source" to source))
    }

    fun setMounting(on: Boolean, source: String) = if (on) enterMounting(source) else leaveMounting(source)

    private fun enterMounting(source: String) {
        if (mounting.isOn) {
            DiagnosticsLog.info("mounting.already_on", mapOf("code" to "MOUNTING_ALREADY_ON",
                "line" to MountingLog.alreadyOn(source, mounting.askedBy ?: "?")))
            return
        }
        if (_state.value.scopeFocusOn) {
            DiagnosticsLog.warn("mounting.refused", mapOf("code" to "MOUNTING_REFUSED", "line" to MountingLog.refusedOn(source)))
            _state.update { it.copy(message = str(R.string.mounting_finish_assistant)) }
            return
        }
        // Android keeps the person's settings from the start, so they are saved even before the camera runs.
        val saved = MountingSettings.of(_state.value.settings)
        mounting.turnOn(source, saved, SystemClock.elapsedRealtime())
        mountingFlag = true
        mainHandler.post { updateLevel("mounting on") }   // posted: also reached from init (mounting at launch)
        syncMacro("mounting")   // J16: mounting holds the main lens at infinity; Macro comes back after Done
        mountingPrefs.edit().putBoolean(MOUNTING_ON_KEY, true).putString(MOUNTING_BY_KEY, source).apply()
        _state.update { it.copy(mounting = true, preflight = null) }
        DiagnosticsLog.info("mounting.on", mapOf("code" to "MOUNTING_ON", "source" to source, "line" to MountingLog.on(source)))
        stopCapturesForMounting()
        DiagnosticsLog.info("mounting.saved", mapOf("code" to "MOUNTING_SAVED", "line" to MountingLog.saved(saved)))
        applyMountedCamera(saved)
    }

    private fun leaveMounting(source: String) {
        val t = mounting.turnOff(SystemClock.elapsedRealtime())
        if (t !is MountingMachine.Transition.Left) {
            DiagnosticsLog.info("mounting.not_on", mapOf("code" to "MOUNTING_NOT_ON", "line" to MountingLog.notOn(source)))
            return
        }
        mountingFlag = false
        mainHandler.post { updateLevel("mounting off") }
        syncMacro("mounting done")
        mountingPrefs.edit().remove(MOUNTING_ON_KEY).remove(MOUNTING_BY_KEY).apply()
        _state.update { it.copy(mounting = false) }
        DiagnosticsLog.info("mounting.off", mapOf("code" to "MOUNTING_OFF", "source" to source, "afterS" to t.afterSeconds,
            "line" to MountingLog.off(source, t.afterSeconds)))
        // E23 Q9: finishing mounting opens the current mode's preset list where Done was pressed (the phone or the
        // browser); picking nothing just closes it. The mode itself never changes here.
        if (!ScopeModeRules.presetsAfterMounting(LaunchFlags.testLaunch, LaunchFlags.presetsAfterMounting)) {
            DiagnosticsLog.info("scope_mode.presets_after_mounting", mapOf("code" to "SCOPE_MODE_PRESETS_AFTER_MOUNTING",
                "line" to "scope mode: presets after mounting [SCOPE_MODE_PRESETS_AFTER_MOUNTING] skipped (test launch without diagPresetsAfterMounting)"))
        } else {
        val prompt = PresetsPrompt((_presetsPrompt.value?.seq ?: 0) + 1, source)
        _presetsPrompt.value = prompt
        val rows = _setups.value.presetList(cameraMode).size
        DiagnosticsLog.info("scope_mode.presets_after_mounting", mapOf("code" to "SCOPE_MODE_PRESETS_AFTER_MOUNTING", "mode" to cameraMode.key,
            "where" to if (prompt.remote) "browser" else "phone", "count" to rows, "seq" to prompt.seq,
            "line" to ScopeModeLog.presetsAfterMounting(cameraMode, if (prompt.remote) source else "camera phone", rows)))
        }
        val restore = t.restore
        if (restore == null) {
            DiagnosticsLog.info("mounting.restored", mapOf("code" to "MOUNTING_RESTORED", "line" to MountingLog.nothingToRestore()))
            return
        }
        restoreAfterMounting(restore)
    }

    /** At start: mounting mode was on when the app closed, so the camera is set again (the saved settings are the person's). */
    private fun mountingAtLaunch() {
        if (!mountingPrefs.getBoolean(MOUNTING_ON_KEY, false)) return
        val first = mountingPrefs.getString(MOUNTING_BY_KEY, null) ?: "?"
        enterMounting("launch (on when the app closed; first asked by $first)")
    }

    /** Ends what is running or waiting, so nothing is taken while mounting. A photo already being taken finishes and is saved. */
    private fun stopCapturesForMounting() {
        if (recording) {
            handler?.post { stopVideo() }
            DiagnosticsLog.info("mounting.stopped", mapOf("what" to "recording", "note" to "the video is saved"))
        }
        if (repeatRun != null) {
            handler?.post { stopRepeat(RepeatStop.USER) }
            DiagnosticsLog.info("mounting.stopped", mapOf("what" to "Repeat"))
        }
        longRun?.let { it.stopAsked = true; DiagnosticsLog.info("mounting.stopped", mapOf("what" to "long stack", "note" to "what was combined is kept")) }
        if (lucky != null) {
            handler?.post { finishLucky("mounting mode") }
            DiagnosticsLog.info("mounting.stopped", mapOf("what" to "Lucky", "note" to "the frames so far are combined and saved"))
        }
        val ui = _state.value
        if (ui.countdown != null || ui.waitingSteady) {
            DiagnosticsLog.info("mounting.stopped", mapOf("what" to "timer or Steady wait", "note" to "blocked when it comes due"))
        }
        if (ui.capturing) DiagnosticsLog.info("mounting.stopped", mapOf("what" to "photo being taken", "note" to "it finishes and is saved"))
    }

    /** Zoom 1x, manual focus at infinity (LENS_FOCUS_DISTANCE 0), automatic exposure at EV 0; read back 1.5 s later. */
    private fun applyMountedCamera(saved: MountingSettings) {
        // A tap or hold lock is momentary: ended, not restored (as the iPhone's press-and-hold lock).
        afRegion = null; aeRegion = null; forgetPauseLock("mounting mode")
        _state.update { it.copy(tapPoint = null, afLocked = false, aeLocked = false, holdLock = false) }
        val mounted = saved.mounted()
        updateSettings { mounted.applyTo(it) }
        DiagnosticsLog.info("mounting.set", mapOf("code" to "MOUNTING_SET", "line" to MountingLog.set(mounted),
            "manualFocusAvailable" to (hwCaps?.manualFocus)))
        mainHandler.postDelayed({
            if (!mountingFlag) return@postDelayed
            val ui = _state.value
            DiagnosticsLog.info("mounting.readback", mapOf("code" to "MOUNTING_READBACK", "zoom" to ui.settings.zoom,
                "focusDiopters" to ui.readout.focusDiopters, "afState" to ui.readout.afState, "iso" to ui.readout.iso,
                "exposureNs" to ui.readout.exposureNs, "ready" to ui.ready))
        }, 1500)
    }

    /** The settings saved at "on" put back, Lock AE once auto exposure has settled; checked 3 s later. */
    private fun restoreAfterMounting(s: MountingSettings) {
        updateSettings { s.copy(aeLocked = false).applyTo(it) }
        DiagnosticsLog.info("mounting.restored", mapOf("code" to "MOUNTING_RESTORED", "line" to MountingLog.restoring(s)))
        if (s.aeLocked && !s.exposureManual) {
            // Locked again once automatic exposure has settled, as at launch (it holds the light of now).
            mainHandler.postDelayed({
                if (mountingFlag || _state.value.aeLocked) return@postDelayed
                setAeLock(true)
                DiagnosticsLog.info("mounting.ae_relocked", mapOf("note" to "exposure locked again after settling"))
            }, 1500)
        }
        mainHandler.postDelayed({
            if (mountingFlag) return@postDelayed
            val (line, ok) = MountingLog.restoreCheck(s, MountingSettings.of(_state.value.settings))
            if (ok) DiagnosticsLog.info("mounting.restore_check", mapOf("code" to "MOUNTING_RESTORE_CHECK", "result" to "PASS", "line" to line))
            else DiagnosticsLog.error("mounting.restore_check", mapOf("code" to "MOUNTING_RESTORE_CHECK", "result" to "FAIL", "line" to line))
        }, 3000)
    }

    // ---- Scope / No scope (ScopeMode.kt, plan E23, design E23-Scope-NoScope-Modes.md) -----------------------------------

    /** Who asked for the mode change updateSettings is about to make (the switch, a preset, a framing, the remote). */
    private var modeSource: String? = null
    /** The lens-lock refusals since the last logged one, and when that was (rate limit). */
    private var lensLockRefusals = 0
    private var lensLockLoggedMs = -LENS_LOCK_LOG_MS

    /** The preset list offered after mounting (Q9): [seq] grows each time; [remote] when Done came from the browser. */
    data class PresetsPrompt(val seq: Int, val source: String) {
        val remote: Boolean get() = source.startsWith("remote")
    }
    private val _presetsPrompt = MutableStateFlow<PresetsPrompt?>(null)
    val presetsPrompt: StateFlow<PresetsPrompt?> = _presetsPrompt

    /** The current mode. */
    val cameraMode: CameraMode get() = _state.value.settings.cameraMode

    /** A run that keeps the lens in No scope: a shot or burst being taken, Stack, Lucky, a long stack, video, Repeat. */
    private fun runningForLens(): Boolean {
        val ui = _state.value
        return recording || repeatRun != null || lucky != null || longRun != null || hsFrames != null || darkCollect != null ||
            ui.capturing || ui.progress != null
    }

    /**
     * The Scope / No scope switch (the top bar's button, the remote's switch). Refused while mounting (mounting never
     * switches mode) and while something is being taken; logged either way. A running scope focus assistant is
     * stopped (as iOS). True when the mode is now [mode].
     */
    fun setCameraMode(mode: CameraMode, source: String): Boolean {
        val ui = _state.value
        val from = ui.settings.cameraMode
        if (from == mode) {
            DiagnosticsLog.info("scope_mode.unchanged", mapOf("mode" to mode.key, "source" to source))
            return true
        }
        val why = ScopeModeRules.switchRefusal(mounting = mountingFlag, capturing = ui.capturing || ui.progress != null,
            recording = recording, repeating = repeatRun != null, astro = lucky != null || longRun != null || darkCollect != null,
            countdown = ui.countdown != null || ui.waitingSteady, savesPending = ui.pendingSaves > 0, armed = ui.settings.armed)
        if (why != null) {
            DiagnosticsLog.warn("scope_mode.refused", mapOf("code" to "SCOPE_MODE_REFUSED", "from" to from.key, "to" to mode.key,
                "source" to source, "reason" to why, "pendingSaves" to ui.pendingSaves, "line" to ScopeModeLog.refused(mode, source, why)))
            // Each reason its own words (the iPhone's).
            _state.update { it.copy(message = str(when (why) {
                "mounting" -> R.string.mode_refused_mounting
                "recording" -> R.string.mode_refused_recording
                "repeating" -> R.string.mode_refused_repeating
                "long stack" -> R.string.mode_refused_long_stack
                "saving" -> R.string.mode_refused_saving
                "timer" -> R.string.mode_refused_timer
                "armed" -> R.string.mode_refused_armed
                else -> R.string.mode_refused_capturing
            })) }
            return false
        }
        if (ui.scopeFocusOn) stopScopeFocus("mode switch")
        modeSource = source
        try { updateSettings { it.copy(cameraMode = mode) } } finally { modeSource = null }
        _state.update { it.copy(message = str(if (mode == CameraMode.NO_SCOPE) R.string.mode_now_no_scope else R.string.mode_now_scope)) }
        return _state.value.settings.cameraMode == mode
    }

    /** The camera's EV per step for the log (1/6 when not known yet). */
    private fun evStepForLog(): Float = (hwCaps ?: _state.value.caps)?.evStep?.takeIf { it > 0f } ?: (1f / 6)

    /** A configuration's name for the log: a ready-made one by its id, one the person typed as "‹text N›" (never the text). */
    private fun configLogName(name: String?): String? {
        name ?: return null
        val m = _setups.value
        return m.readyMade[name] ?: "‹text ${m.configs.keys.indexOf(name)}›"
    }

    /** The line for the settings a mode starts with (SCOPE_MODE_SETTINGS), with what differs from the Photo default in No scope. */
    private fun logModeSettings(s: CameraSettings, source: ScopeModeSettings.Source, event: String) {
        val notPhoto = if (s.cameraMode == CameraMode.NO_SCOPE) ScopeModeSettings.differencesFromPhoto(s, evStepForLog()) else null
        DiagnosticsLog.info("scope_mode.settings", mapOf("code" to "SCOPE_MODE_SETTINGS", "mode" to s.cameraMode.key,
            "from" to source.label, "at" to event, "line" to ScopeModeSettingsLog.entered(s.cameraMode, source, event,
                ScopeModeSettings.summary(s), notPhoto)))
    }

    /**
     * A switch (by the switch, the remote, a configuration or a framing): the mode left keeps its camera settings and
     * its selected configuration; the mode entered has its own (restored in updateSettings) and, unless a configuration
     * brought it, the configuration remembered for it if it still exists and is that mode's, else none.
     */
    private fun modeSettingsSwitched(before: CameraSettings, next: CameraSettings, source: ScopeModeSettings.Source, fromConfiguration: Boolean) {
        ScopeModeStore.keep(context, before.cameraMode, before)
        DiagnosticsLog.info("scope_mode.settings_kept", mapOf("code" to "SCOPE_MODE_SETTINGS", "mode" to before.cameraMode.key,
            "line" to ScopeModeSettingsLog.kept(before.cameraMode, ScopeModeSettings.summary(before))))
        // The mode entered now has kept settings too, so a later launch in it starts from them (not the Photo default).
        ScopeModeStore.keep(context, next.cameraMode, next)
        logModeSettings(next, source, "switch")
        val m = _setups.value
        val was = m.configInUse
        ScopeModeStore.setSelected(context, before.cameraMode, was?.takeIf { m.configs.containsKey(it) && m.modeOf(it) == before.cameraMode })
        // A configuration being loaded selects itself (loadConfig logs it); a framing keeps the configuration it loaded.
        if (fromConfiguration) {
            if (modeSource == "framing") logSelected(next.cameraMode, was, was)
            return
        }
        selectForMode(next.cameraMode, "switch")
    }

    /** The configuration (and framing) shown as selected in [mode]: the one remembered for it, never the other mode's. */
    private fun selectForMode(mode: CameraMode, event: String) {
        val m = _setups.value
        val was = m.configInUse
        val existing = m.configs.keys.map { it to m.modeOf(it) }
        val remembered = ScopeModeSettings.selectedOnEntry(ScopeModeStore.selected(context, mode), existing, mode)
        // At launch the one in use stays when it is this mode's (it is newer than the one remembered on leaving).
        val now = if (event == "launch") ScopeModeSettings.selectedOnEntry(was, existing, mode) ?: remembered else remembered
        val framing = m.framingInUse?.takeIf { n -> m.framings.firstOrNull { it.name == n }?.mode == mode }
        if (now != was || framing != m.framingInUse) {
            changeSetups("scope_mode.selected_changed", mapOf("mode" to mode.key, "at" to event,
                "framingCleared" to (framing != m.framingInUse))) { it.copy(configInUse = now, framingInUse = framing) }
        }
        logSelected(mode, now, was)
    }

    private fun logSelected(mode: CameraMode, now: String?, was: String?) {
        DiagnosticsLog.info("scope_mode.selected", mapOf("code" to "SCOPE_MODE_SETTINGS", "mode" to mode.key,
            "line" to ScopeModeSettingsLog.selected(mode, configLogName(now), configLogName(was))))
    }

    /**
     * At launch: the live settings are the mode's own, except a phone left in No scope before this build (nothing kept
     * for No scope yet), which starts No scope from the Photo default once; the selected configuration is the mode's.
     */
    private fun modeSettingsAtLaunch() {
        val live = _state.value.settings
        val kept = ScopeModeStore.kept(context, live.cameraMode) != null
        val stored = context.getSharedPreferences("camera-settings", Context.MODE_PRIVATE).all.isNotEmpty()
        val (s, source) = ScopeModeSettings.atLaunch(live, kept, stored)
        if (s != live) {
            _state.update { it.copy(settings = s, aeLocked = s.aeLocked) }
            SettingsStore.save(context, s)
        }
        if (s.cameraMode == CameraMode.NO_SCOPE && !kept) ScopeModeStore.keep(context, CameraMode.NO_SCOPE, s)
        logModeSettings(s, source, "launch")
        selectForMode(s.cameraMode, "launch")
    }

    /** After any change of mode (switch, preset, framing, remote): the scope aids follow, logged with lens and zoom. */
    private fun modeChanged(before: CameraSettings, next: CameraSettings, source: String) {
        val lenses = _state.value.caps?.lenses ?: emptyList()
        val lensFrom = if (before.cameraMode == CameraMode.NO_SCOPE) LensChoice.lensAt(before.zoom, lenses) else LensKind.WIDE
        val lensTo = if (next.cameraMode == CameraMode.NO_SCOPE) LensChoice.lensAt(next.zoom, lenses) else LensKind.WIDE
        DiagnosticsLog.info("scope_mode.switch", mapOf("code" to "SCOPE_MODE_SWITCH", "from" to before.cameraMode.key, "to" to next.cameraMode.key,
            "source" to source, "lensFrom" to lensFrom.key, "lensTo" to lensTo.key, "zoomFrom" to before.zoom, "zoomTo" to next.zoom,
            "line" to ScopeModeLog.switched(before.cameraMode, next.cameraMode, source, lensTo, next.zoom)))
        // A preset or framing that brought No scope also stops a running scope focus assistant (as the switch does).
        if (next.cameraMode == CameraMode.NO_SCOPE && _state.value.scopeFocusOn) stopScopeFocus("mode switch")
        if (!ScopeModeRules.readsEyepieceRing(next.cameraMode)) {
            // No scope meters the whole frame: the ring and its metering correction go (read again back in Scope).
            frameRing = null; publishedRing = null; ringBiasEv = 0.0
            // No telescope: the finder's readings start again in the next stay in Scope.
            ringFinderHits = 0; ringFinderNoTelescope = null
            // The ring readers are used on the analysis thread only: replaced there (or here when no camera runs).
            val fresh = { ringWatch = RingWatch(); ringKeeper = RingKeeper() }
            analysisHandler?.post(fresh) ?: fresh()
            _state.update { it.copy(eyepieceRing = null) }
            refreshAspectMask()
            handler?.post { updateRepeating() }
        }
        // Into Scope: focus at infinity (a preset's own load applies its focus itself).
        if (next.cameraMode == CameraMode.SCOPE && source != "preset") mainHandler.post { applyScopeFocus(ScopeFocusRule.Event.MODE_SWITCH) }
        geo.scopeAimApplies = ScopeModeRules.showsAimCalibration(next.cameraMode)
        // Each mode keeps its own drift arrow switch (on in Scope, off in No scope by default, Q3).
        _driftArrowOn.value = driftPrefs.getBoolean(driftKey(next.cameraMode), ScopeModeRules.driftArrowDefault(next.cameraMode))
        resetDrift()
        updateLevel("mode ${next.cameraMode.logName}")
        selfCheck("switch")
    }

    /** The always-on self-check (design section 8), after each switch and when the camera opens. */
    private fun selfCheck(why: String) {
        val ui = _state.value
        val s = ui.settings
        val fails = ScopeModeRules.selfCheck(s.cameraMode, fitShown = ScopeModeRules.showsFitToEyepiece(s.cameraMode),
            scopeFocusShown = ScopeModeRules.showsScopeFocus(s.cameraMode), scopeFocusRunning = ui.scopeFocusOn,
            ringUsed = publishedRing != null || ringBiasEv != 0.0, zoom = s.zoom, mainLimit = ui.caps?.zoomMax ?: Float.MAX_VALUE)
        val buttons = ui.caps?.lensButtons(s.cameraMode) ?: emptyList()
        // "virtual": No scope across the logical camera's lenses; "wide": the main lens only (Scope, or one lens).
        val camera = if (s.cameraMode == CameraMode.NO_SCOPE && buttons.isNotEmpty()) "virtual" else "wide"
        val line = ScopeModeLog.selfCheck(fails.isEmpty(), s.cameraMode, ScopeModeRules.showsFitToEyepiece(s.cameraMode),
            ScopeModeRules.showsScopeFocus(s.cameraMode), ScopeModeRules.readsEyepieceRing(s.cameraMode), camera, fails)
        val details = mapOf("code" to "SCOPE_MODE_SELF_CHECK", "mode" to s.cameraMode.key, "why" to why, "zoom" to s.zoom,
            "lens" to LensChoice.lensAt(s.zoom, buttons).key, "line" to line)
        if (fails.isEmpty()) DiagnosticsLog.info("scope_mode.self_check", details + mapOf("result" to "PASS"))
        else DiagnosticsLog.error("scope_mode.self_check", details + mapOf("result" to "FAIL", "failures" to fails.joinToString("; ")))
    }

    // Lens change timing (design section 8: "each lens change, with the time it took"): only while one is pending, the
    // capture results are read for the zoom and the active physical camera (no steady per-frame work).
    private class LensChange(val from: LensKind, val to: LensKind, val zoom: Float, val startMs: Long) { var physicalBefore: String? = null }
    @Volatile private var lensChange: LensChange? = null

    private fun lensChangeStarted(before: CameraSettings, next: CameraSettings, caps: CameraCaps) {
        val lenses = caps.lensButtons(next.cameraMode).ifEmpty { caps.lensButtons(before.cameraMode) }
        if (lenses.isEmpty() || hwCaps?.zoomKind != ZoomKind.RATIO) return
        val from = LensChoice.lensAt(before.zoom, lenses)
        val to = LensChoice.lensAt(next.zoom, lenses)
        if (from == to) return
        lensChange = LensChange(from, to, next.zoom, SystemClock.elapsedRealtime())
        DiagnosticsLog.info("lens.change_asked", mapOf("mode" to next.cameraMode.logName, "from" to from.key, "to" to to.key,
            "zoomFrom" to before.zoom, "zoomTo" to next.zoom))
    }

    /** Camera thread, while a lens change is pending: done once a frame comes at the new zoom (logged with the time). */
    private fun checkLensChange(lc: LensChange, result: CaptureResult, now: Long) {
        val zoom = result.get(CaptureResult.CONTROL_ZOOM_RATIO) ?: return
        val physical = result.get(CaptureResult.LOGICAL_MULTI_CAMERA_ACTIVE_PHYSICAL_ID)
        val ms = now - lc.startMs
        if (abs(zoom - lc.zoom) > 0.02f) {
            if (lc.physicalBefore == null) lc.physicalBefore = physical
            if (ms > LENS_CHANGE_TIMEOUT_MS) {
                lensChange = null
                DiagnosticsLog.warn("lens.change", mapOf("code" to "LENS_CHANGE_SLOW", "from" to lc.from.key, "to" to lc.to.key,
                    "asked" to lc.zoom, "frameZoom" to zoom, "ms" to ms,
                    "line" to "lens: ${lc.from.key} -> ${lc.to.key} not reached within $ms ms (frames still at ${"%.2f".format(java.util.Locale.US, zoom)}x)"))
            }
            return
        }
        lensChange = null
        DiagnosticsLog.info("scope_mode.lens", mapOf("code" to "SCOPE_MODE_LENS", "from" to lc.from.key, "to" to lc.to.key, "zoom" to lc.zoom,
            "ms" to ms, "physicalBefore" to lc.physicalBefore, "physicalNow" to physical,
            "line" to ScopeModeLog.lens(lc.from, lc.to, lc.zoom, ms, cameraMode)))
    }

    /** "Level" in ⋯ → Screen and power (No scope only; the shared key levelIndicator, on by default, this phone's). */
    private val levelPrefs = context.getSharedPreferences("level", Context.MODE_PRIVATE)
    private val _levelOn = MutableStateFlow(levelPrefs.getBoolean("levelIndicator", true))
    val levelOn: StateFlow<Boolean> = _levelOn

    fun setLevelIndicator(on: Boolean, source: String) {
        _levelOn.value = on
        levelPrefs.edit().putBoolean("levelIndicator", on).apply()
        DiagnosticsLog.info("level.switch", mapOf("on" to on, "source" to source, "line" to "level line switched ${if (on) "on" else "off"} (camera phone)"))
        updateLevel("switch ${if (on) "on" else "off"}")
    }

    /**
     * "Front/back tilt" in ⋯ → Screen and power, right after Level and only while it is on (operator 2026-12-30: "is
     * there any way to put also a front and back level helper so tilt front and back not just side to side?"): the
     * readout under the level line of where the camera points, up or down. Key levelPitch, on by default, this phone's.
     */
    private val _levelPitchOn = MutableStateFlow(levelPrefs.getBoolean("levelPitch", true))
    val levelPitchOn: StateFlow<Boolean> = _levelPitchOn

    fun setLevelPitch(on: Boolean, source: String) {
        _levelPitchOn.value = on
        levelPrefs.edit().putBoolean("levelPitch", on).apply()
        DiagnosticsLog.info("level.pitch_switch", mapOf("on" to on, "source" to source,
            "line" to "level pitch switched ${if (on) "on" else "off"} ($source)"))
    }

    // ---- Phone hold (build 13, PhoneHold.kt; audit D4 / D5) ------------------------------------------------------------

    /** The display's rotation in degrees as the activity sees it (MainActivity.reportDisplayRotation; 0 on a phone). */
    @Volatile private var displayRotationDeg = 0
    private val _displayRotation = MutableStateFlow(0)
    /** The display's rotation (D5): the preview turns its picture by minus it (CameraScreen). */
    val displayRotation: StateFlow<Int> = _displayRotation

    /**
     * D5: the display's rotation changed (or is first known). The frames' upright orientation in the camera's caps is
     * worked out again from the sensor's own (CameraCaps.rawSensorOrientation), so every live-picture mapping, the
     * photos and the level stay right on a landscape-native tablet or a foldable. Logged with the window size.
     */
    fun setDisplayRotation(deg: Int, windowWdp: Int, windowHdp: Int, why: String) {
        val changed = deg != displayRotationDeg
        displayRotationDeg = deg
        _displayRotation.value = deg
        val c = _state.value.caps
        if (changed && c != null) {
            hwCaps = hwCaps?.let { it.copy(sensorOrientation = PhoneHold.uprightOrientation(it.rawSensorOrientation, deg)) }
            _state.update { s -> s.copy(caps = s.caps?.let { it.copy(sensorOrientation = PhoneHold.uprightOrientation(it.rawSensorOrientation, deg)) }) }
        }
        if (changed) {
            // The level line and No scope's hold were worked out with the old rotation (found on the tablet emulator: the
            // line stood vertical after the display turned back): both start afresh from the next reading.
            if (levelMonitor.running) { levelMonitor.stop(); levelMonitor.start() }
            holdMonitor.reset()
            if (holdMonitor.running) { holdMonitor.stop(); holdMonitor.start() }
        }
        val sensor = c?.rawSensorOrientation
        if (changed || why == "resume" && displayLogged != Triple(deg, windowWdp, windowHdp)) {
            displayLogged = Triple(deg, windowWdp, windowHdp)
            val line = if (sensor != null) PhoneHold.displayLine(sensor, deg, windowWdp, windowHdp)
                else "phone hold: display rotation $deg°, window ${windowWdp}x$windowHdp dp (camera not open yet) [${PhoneHold.CODE}]"
            val details = mapOf("code" to PhoneHold.CODE, "displayRotation" to deg, "sensorOrientation" to sensor,
                "upright" to sensor?.let { PhoneHold.uprightOrientation(it, deg) }, "windowDp" to "${windowWdp}x$windowHdp",
                "why" to why, "line" to line)
            if (line.contains("WARNING")) DiagnosticsLog.warn("hold.display", details) else DiagnosticsLog.info("hold.display", details)
        }
    }
    private var displayLogged: Triple<Int, Int, Int>? = null

    /**
     * D5: at each camera open, the sensor, the display's rotation and the upright orientation the live picture and the
     * photos use; a WARNING when the camera's picture comes out landscape on this portrait layout (it is then
     * centre-cropped into the 3:4 picture box).
     */
    private fun logDisplayAtOpen(caps: CameraCaps) {
        val (w, h) = displayLogged?.let { it.second to it.third } ?: (0 to 0)
        val line = PhoneHold.displayLine(caps.rawSensorOrientation, displayRotationDeg, w, h)
        val details = mapOf("code" to PhoneHold.CODE, "displayRotation" to displayRotationDeg, "sensorOrientation" to caps.rawSensorOrientation,
            "upright" to caps.sensorOrientation, "windowDp" to "${w}x$h", "why" to "camera open", "line" to line)
        if (line.contains("WARNING")) DiagnosticsLog.warn("hold.display", details) else DiagnosticsLog.info("hold.display", details)
    }

    /** No scope's hold from gravity (HoldMonitor, about 5 readings a second); never runs in Scope. */
    private val holdMonitor = HoldMonitor(context, displayRotation = { displayRotationDeg }) { hold, roll -> onHoldChanged(hold, roll) }
    private val _phoneHold = MutableStateFlow(PhoneHold.UPRIGHT)
    /**
     * The hold the camera screen's icons and the remote follow: No scope's live hold (or the fake one), always upright
     * in Scope (the screen and the remote show what the eyepiece shows, fixed).
     */
    val phoneHold: StateFlow<Int> = _phoneHold
    /** The hold of the shot being taken (set at each press, PhoneHold), read by every save path of that shot. */
    @Volatile private var shotHold: ShotHold = ShotHold(PhoneHold.UPRIGHT, HoldSource.NO_READING)

    /** Sensor thread: No scope's hold changed (a quarter turn, past the margin). */
    private fun onHoldChanged(hold: Int, roll: Double) {
        if (_state.value.settings.cameraMode != CameraMode.NO_SCOPE) return
        val before = _phoneHold.value
        if (LaunchFlags.fakeHold == null) _phoneHold.value = hold
        DiagnosticsLog.info("hold.changed", mapOf("code" to PhoneHold.CODE, "hold" to hold, "from" to before,
            "rollDeg" to Math.round(roll * 10) / 10.0, "fake" to LaunchFlags.fakeHold,
            "line" to PhoneHold.changedLine(before, hold, roll) + (LaunchFlags.fakeHold?.let { " (-diagFakeHold $it° in use)" } ?: "")))
    }

    /** Starts or stops No scope's hold sensor: No scope, the camera running, the screen lit; [why] is logged. */
    private fun updateHoldSensor(why: String) {
        val noScope = _state.value.settings.cameraMode == CameraMode.NO_SCOPE
        val want = noScope && device != null && !screenDarkNow() && LaunchFlags.fakeHold == null
        val shown = when {
            LaunchFlags.fakeHold != null && noScope -> PhoneHold.valid(LaunchFlags.fakeHold)
            noScope -> holdMonitor.hold ?: PhoneHold.UPRIGHT
            else -> PhoneHold.UPRIGHT
        }
        if (_phoneHold.value != shown) _phoneHold.value = shown
        if (!noScope && holdMonitor.hold != null) holdMonitor.reset()
        if (want == holdMonitor.running) return
        if (want) holdMonitor.start() else holdMonitor.stop()
        DiagnosticsLog.info("hold.sensor", mapOf("code" to PhoneHold.CODE, "on" to want, "why" to why, "available" to holdMonitor.available,
            "mode" to _state.value.settings.cameraMode.logName,
            "line" to "phone hold sensor ${if (want) "on (accelerometer, about 5 readings a second)" else "off"} ($why) [${PhoneHold.CODE}]"))
    }

    /** The hold a photo taken now gets: Scope from the calibration (never live gravity), No scope horizon level. */
    private fun holdNow(): ShotHold {
        val fake = LaunchFlags.fakeHold
        return if (_state.value.settings.cameraMode == CameraMode.SCOPE) {
            val cal = geo.aimCalibration.value
            PhoneHold.scope(cal != null, cal?.rollDeg, fake)
        } else PhoneHold.noScope(holdMonitor.hold, holdMonitor.flat, holdMonitor.rollDeg, fake)
    }

    /**
     * At a press: the hold this shot's photos, RAW, video and frames get (fixed for the whole shot or run), logged with
     * its source and the orientation it writes. [caps]: for the orientation in the log.
     */
    private fun holdAtPress(shot: String, caps: CameraCaps?): ShotHold {
        val h = holdNow()
        shotHold = h
        val orientation = caps?.let { PhoneHold.outputOrientation(it.sensorOrientation, h.angle) }
        DiagnosticsLog.info("hold.press", mapOf("code" to PhoneHold.CODE, "shot" to shot, "hold" to h.angle, "source" to h.source.name,
            "rollDeg" to h.rollDeg?.let { Math.round(it * 10) / 10.0 }, "orientation" to orientation,
            "mode" to _state.value.settings.cameraMode.logName,
            "line" to PhoneHold.pressLine(shot, h, _state.value.settings.cameraMode == CameraMode.SCOPE)))
        return h
    }

    /** The orientation (JPEG_ORIENTATION, EXIF, DNG, TIFF, video hint) for [hold] on this camera and screen. */
    private fun orientationFor(caps: CameraCaps, hold: ShotHold = shotHold): Int = PhoneHold.outputOrientation(caps.sensorOrientation, hold.angle)

    // The No scope level (Q4): the accelerometer at the UI rate, only while No scope is on and the camera runs. The
    // front/back tilt comes from the same smoothed gravity (no second sensor).
    // In Scope with a scope calibration the tilt is the scope's elevation (feat/scopelevelcal); No scope ignores it.
    private val levelMonitor = LevelMonitor(context, onTilt = { tilt -> onLevel(tilt) },
        onPitch = { pitch, calibrated -> onLevelPitch(pitch, calibrated) },
        scopeAxis = { LevelMath.pitchAxis(_state.value.settings.cameraMode, geo.aimCalibration.value) })
    private var levelWasLevel: Boolean? = null
    private var pitchWasLevel: Boolean? = null
    private var levelLogMs = 0L

    /** Starts or stops the level sensor for the current mode and camera state; [why] is logged. */
    /**
     * Starts or stops the level sensor; [why] is logged. Only while the line can be seen (review 2026-12-29): No scope,
     * the camera running, the Level switch on, the screen lit, not mounting, the loupe not covering the line.
     */
    private fun updateLevel(why: String) {
        // Build 13: No scope's hold sensor follows the same moments (camera, mode, screen, mounting).
        updateHoldSensor(why)
        val s = _state.value.settings
        // Also while "Calibrate scope level" counts down: its readings come from this sensor (feat/scopelevelcal).
        val want = (ScopeModeRules.showsLevel(s.cameraMode) && device != null && _levelOn.value && !screenDarkNow() &&
            !mountingFlag && !s.loupe) || (device != null && _scopeLevelCountdown.value != null)
        if (want == levelMonitor.running) return
        if (want) levelMonitor.start() else {
            levelMonitor.stop(); _levelRoll.value = null; _levelPitch.value = null; _levelTilted.value = false
            _levelPitchCalibrated.value = false
        }
        levelWasLevel = null; pitchWasLevel = null
        DiagnosticsLog.info("level.sensor", mapOf("on" to want, "why" to why, "available" to levelMonitor.available))
    }

    // The level's own small state (review 2026-12-29: not in CameraUiState, so a 0.5° step redraws the line only).
    private val _levelRoll = MutableStateFlow<Double?>(null)
    /** The phone's roll in 0.5° steps (clockwise positive; null: not shown, flat, or no sensor). */
    val levelRoll: StateFlow<Double?> = _levelRoll
    private val _levelPitch = MutableStateFlow<Double?>(null)
    /** Where the back camera points, in 0.5° steps (positive up, LevelMath.pitchDegrees; null: not shown or no sensor). */
    val levelPitch: StateFlow<Double?> = _levelPitch
    private val _levelTilted = MutableStateFlow(false)
    /** Tilted past the level tip's limit (Tips.LEVEL_TIP_DEG): changes rarely, for the "!" tip. */
    val levelTilted: StateFlow<Boolean> = _levelTilted

    /** Sensor thread: the roll shown changed (0.5° steps with a 0.2° band, LevelMath.updated). */
    private fun onLevel(roll: Double?) {
        // Running only for "Calibrate scope level" with the Level switch off: nothing is drawn. D5 (build 13): the roll
        // as the screen sees it (a landscape-native tablet shown in portrait adds the display's rotation).
        val shown = roll?.let { PhoneHold.screenRoll(it, displayRotationDeg) }.takeIf { _levelOn.value }
        _levelRoll.value = shown
        _levelTilted.value = shown != null && abs(LevelMath.tilt(shown)) > Tips.LEVEL_TIP_DEG
        logLevelState()
    }

    /**
     * Sensor thread: the front/back tilt shown changed (the same steps and band, LevelMath.updatedPitch); [calibrated]: it
     * is the scope's elevation (Scope with a scope calibration), logged once per change (level.pitch_source).
     */
    private fun onLevelPitch(pitch: Double?, calibrated: Boolean) {
        _levelPitch.value = pitch.takeIf { _levelOn.value }
        if (pitchSourceLogged != calibrated) {
            pitchSourceLogged = calibrated
            val mode = _state.value.settings.cameraMode
            DiagnosticsLog.info("level.pitch_source", mapOf("calibrated" to calibrated, "mode" to mode.logName,
                "cameraToScopeDeg" to geo.aimCalibration.value?.offsetDeg?.let { Math.round(it * 10) / 10.0 },
                "line" to LevelMath.pitchSourceLine(calibrated, geo.aimCalibration.value?.offsetDeg, mode)))
        }
        _levelPitchCalibrated.value = calibrated
        logLevelState()
    }

    private val _levelPitchCalibrated = MutableStateFlow(false)
    /** The tilt shown is the scope's own elevation (Scope, calibrated by "Calibrate scope level"), not the camera's. */
    val levelPitchCalibrated: StateFlow<Boolean> = _levelPitchCalibrated
    @Volatile private var pitchSourceLogged: Boolean? = null

    // ---- "Calibrate scope level" (⋯ menu, Scope only; feat/scopelevelcal, the iPhone's ScopeLevelCalibration) ----

    private val _scopeLevelCountdown = MutableStateFlow<Int?>(null)
    /** The hold-still countdown shown (3, 2, 1), null when no calibration is running. */
    val scopeLevelCountdown: StateFlow<Int?> = _scopeLevelCountdown
    private var scopeLevelRun = 0

    /** ⋯ "Calibrate scope level": the countdown, the level sensor on meanwhile, then the level method. Main thread. */
    fun startScopeLevelCalibration(source: String) {
        if (!ScopeLevelCalibration.offered(_state.value.settings.cameraMode) || _scopeLevelCountdown.value != null) return
        val run = ++scopeLevelRun
        DiagnosticsLog.info("level.calibrate_start", mapOf("source" to source, "line" to ScopeLevelCalibration.startedLine(source)))
        val steps = ScopeLevelCalibration.countdown
        _scopeLevelCountdown.value = steps.first()
        updateLevel("scope level calibration")
        // A later run or Cancel moves scopeLevelRun on, so these do nothing then.
        steps.drop(1).forEachIndexed { i, n ->
            mainHandler.postDelayed({ if (run == scopeLevelRun) _scopeLevelCountdown.value = n }, (i + 1) * 1000L)
        }
        mainHandler.postDelayed({ if (run == scopeLevelRun) finishScopeLevelCalibration(source) }, ScopeLevelCalibration.HOLD_SECONDS * 1000L)
    }

    /** Cancel on the countdown. Main thread. */
    fun cancelScopeLevelCalibration(source: String) {
        if (_scopeLevelCountdown.value == null) return
        scopeLevelRun++
        _scopeLevelCountdown.value = null
        DiagnosticsLog.info("level.calibrate_cancel", mapOf("source" to source, "line" to ScopeLevelCalibration.cancelledLine(source)))
        updateLevel("scope level calibration cancelled")
    }

    private fun finishScopeLevelCalibration(source: String) {
        val gravity = levelMonitor.recentGravity()
        _scopeLevelCountdown.value = null
        val (result, _) = geo.calibrateLevel(gravity, source, displayRotationDeg)
        say(when (result) {
            GeoSource.CalibrateResult.OK -> str(R.string.scope_level_calibrated,
                String.format(java.util.Locale.getDefault(), "%.1f", geo.aimCalibration.value?.offsetDeg ?: 0.0))
            GeoSource.CalibrateResult.MOVED -> str(R.string.scope_level_hold_still)
            GeoSource.CalibrateResult.NO_READINGS -> str(R.string.aim_calibrate_failed)
        })
        updateLevel("scope level calibration done")
    }

    /** level.state: when the line turns level or tilted, or the camera starts or stops pointing level (at most every 2 s). */
    private fun logLevelState() {
        val roll = _levelRoll.value
        val pitch = _levelPitch.value
        val level = roll?.let { LevelMath.isLevel(it) }
        val pitchLevel = pitch?.let { LevelMath.isPitchLevel(it) }
        val now = SystemClock.elapsedRealtime()
        if ((level != levelWasLevel || pitchLevel != pitchWasLevel) && now - levelLogMs >= 2000) {
            levelWasLevel = level; pitchWasLevel = pitchLevel; levelLogMs = now
            val pitchText = if (pitch == null) "" else String.format(java.util.Locale.US, ", pitch %+.1f° (%s)", pitch,
                if (pitchLevel == true) "pointing level" else if (pitch > 0) "pointing up" else "pointing down")
            DiagnosticsLog.info("level.state", mapOf("rollDeg" to roll, "tiltDeg" to roll?.let { LevelMath.tilt(it) }, "level" to level,
                "pitchDeg" to pitch, "pitchLevel" to pitchLevel,
                "line" to (if (roll == null) "level: phone flat, no horizon" else String.format(java.util.Locale.US,
                    "level: roll %+.1f°, tilt %+.1f° (%s)", roll, LevelMath.tilt(roll), if (level == true) "level" else "tilted")) + pitchText))
        }
    }

    /** The drift arrow's switch per mode: "on" (Scope, as before) and the shared key "driftArrow.noScope" (No scope). */
    private fun driftKey(mode: CameraMode) = if (mode == CameraMode.SCOPE) "on" else "driftArrow.noScope"

    /** The E23 scenes, once per install, when the camera has opened (a scene's lens needs this phone's lens buttons). */
    private fun offerModeScenesOnce(caps: CameraCaps) {
        val (next, outcome) = _setups.value.withScenesOnce(_state.value.settings, caps.lenses, caps.evStep)
        if (outcome.isEmpty()) return
        _setups.value = next
        SetupsStore.save(context, next)
        outcome.forEach { (name, added) ->
            val c = next.configs[name]
            if (added) DiagnosticsLog.info("setups.scene_added", mapOf("name" to name, "mode" to next.modeOf(name).logName,
                "shoot" to c?.get("shootMode"), "zoom" to c?.get("zoom")))
            else DiagnosticsLog.info("setups.scene_not_added", mapOf("name" to name, "why" to "a configuration of that name already exists (kept as it is)"))
        }
    }

    // ---- helpers ---------------------------------------------------------------------------------

    private fun sensorRect(sx: Float, sy: Float, caps: CameraCaps): Rect {
        // With CONTROL_ZOOM_RATIO the region coordinates cover the zoomed picture across the whole active
        // array. With the crop-region fallback they are full-sensor coordinates inside the crop.
        // In-app (SOFTWARE) zoom is undone by the screen before the tap arrives here.
        val zoom = if (caps.zoomKind == ZoomKind.CROP) _state.value.settings.zoom else 1f
        val w = caps.activeWidth; val h = caps.activeHeight
        val cw = w / zoom; val ch = h / zoom
        val fx = ((w - cw) / 2 + sx * cw) / w
        val fy = ((h - ch) / 2 + sy * ch) / h
        val a = CameraMath.meteringRect(fx, fy, w, h)
        return Rect(a[0], a[1], a[2], a[3])
    }

    private fun fail(code: String, message: String, t: Throwable? = null, fatal: Boolean = true) {
        val ref = DiagnosticsLog.error("error", mapOf("code" to code, "message" to message), t)
        _state.update { it.copy(error = str(R.string.err_suffix, message, code, ref), ready = if (fatal) false else it.ready) }
    }

    /** A user-visible string in the phone's (or the app's chosen) language. */
    private fun str(id: Int, vararg args: Any): String = context.getString(id, *args)

    /** A counted text (R.plurals) whose words agree with [count]: Czech has one, few and other forms. */
    private fun qty(id: Int, count: Int): String = context.resources.getQuantityString(id, count, count)
}
