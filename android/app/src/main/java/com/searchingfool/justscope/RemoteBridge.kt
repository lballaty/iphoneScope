// File: android/app/src/main/java/com/searchingfool/justscope/RemoteBridge.kt
// Description: Connects the browser remote to the camera through CameraController's public methods only, the same
//              ones the phone's own buttons call (shutter, updateSettings, tapToFocus, afCentre, allAuto, nudgeFocus,
//              setAeLock, unlockTap, cancelTimer, loadConfig, useFraming). Every command runs on the main thread, as
//              a button press does, and is logged with its source ("remote: Edge on Windows", as the iPhone logs
//              "asked by remote"); framing and configuration names are never logged (only found/not found and the
//              index). Controls this camera lacks (manual exposure, manual white balance, RAW, …) are refused with
//              NOT_AVAILABLE, as the phone hides them. The page's press-and-hold commands call the controller's hold
//              actions (holdLockAt, resetTab, resetControl, togglePin, holdFitToEyepiece, toggleNightMode); the
//              last-photo actions run on a background thread for the remote's last photo only, and a move to the
//              trash is asked on the phone's screen (PhoneRequests).
//              state() is what the page shows: settings, locks, readout, manual exposure and white balance, picture
//              adjustments, Shoot More…, screen options, Repeat, trigger, Setups names, warnings, REC, messages, the
//              phone's choice lists, and the number of the last photo taken while the remote is on. It carries no
//              file paths, device ids or locations (the page is plain HTTP on the local network). It also keeps the
//              remote's live picture in step with the phone's Enhanced view (RemoteFrames.adjustments).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code):
//              setups state carries the ready-made configurations' ids (readyMade) for the page's localized names
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): setups.presets for the page's shutter hold; its hold "presets" is logged by the phone
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): command aspectRatio; state aspectRatio (raw) and aspectCrop ([x, y, w, h] or null)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): commands metering and bracket; state metering (raw) and bracket {shots, stepThirds}
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): commands videoSettings and photoVideo (J10); state videoSettings, videoOffered,
//               audioLevel; the old videoStabilization switch maps to Standard / Off; the remote's tap, unlock, All auto
//               and AE unlock pass their source so a refusal while recording names the remote
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and Sharpest from before the press (J11, PreRoll.kt)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a): slow shutter J3 / ISO Auto J14 in the state (exposure.nsMaxPhoto,
//               deviceMaxNs, isoAuto, isoCeiling, autoIso, and slowShutter: live view, exposingSeconds, longExposureFrames);
//               exposureTime accepts up to the longest offered (30 s) in photo modes
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): state bracket carries merge / focusShots when set, and
//               bracketExtras true; the bracket command's merge is kept from the phone when a remote does not send it
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): commands setMacro / setFocusRange; state macro {on, plan, focusRange,
//               focusRangeSupported} (J16/J17, the iPhone's MacroState)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c): state.liveComposite (kind, blend, frames, elapsedSeconds) and command stopAndKeep (J18)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): state.hold (the camera phone's hold, PhoneHold angle; No scope only, as the
//               iPhone's RemoteState.hold), so the browser turns the picture upright in No scope

package com.searchingfool.justscope

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class RemoteBridge(private val controller: CameraController, private val frames: RemoteFrames,
                   private val seenFrameOn: () -> Boolean = { false }) {
    private val main = Handler(Looper.getMainLooper())

    // The last photo the remote may fetch: only one taken since the remote was switched on.
    private var photoBaseline: android.net.Uri? = null
    private var photoCurrent: android.net.Uri? = null
    private var photoNumber = 0

    /** Remote switched on: photos taken before now are never served. */
    @Synchronized fun startSession() {
        photoBaseline = controller.state.value.lastPhoto
        photoCurrent = null
        photoNumber = 0
    }

    /** The last photo taken in this remote session, with its number (1, 2, …), or null. */
    @Synchronized fun sessionPhoto(): Pair<Int, android.net.Uri>? {
        val uri = controller.state.value.lastPhoto ?: return null
        if (uri == photoBaseline) return null
        if (uri != photoCurrent) { photoCurrent = uri; photoNumber++ }
        return photoNumber to uri
    }

    private fun running(ui: CameraUiState) = ui.recordingSince != null || ui.repeatStatus != null || ui.astroRunning

    /**
     * Runs [cmd] on the main thread and waits (at most 2 s) for it to be handed to the camera. Throws CommandError
     * when the camera cannot do it now (no camera yet, control not on this phone, Repeat in Video mode, …).
     */
    fun apply(cmd: RemoteCommand, source: String) {
        DiagnosticsLog.info("remote.command", mapOf("command" to cmd.logName(), "source" to source) + details(cmd))
        var error: Throwable? = null
        val done = CountDownLatch(1)
        main.post {
            try { run(cmd, source) } catch (e: Throwable) { error = e } finally { done.countDown() }
        }
        if (!done.await(2, TimeUnit.SECONDS)) throw CommandError("TIMEOUT", "the app did not answer in time")
        error?.let { e ->
            if (e is CommandError) {
                DiagnosticsLog.info("remote.command_refused", mapOf("command" to cmd.logName(), "code" to e.code, "source" to source))
                throw e
            }
            val ref = DiagnosticsLog.error("remote.command_failed", mapOf("code" to "REMOTE_COMMAND_FAILED", "command" to cmd.logName(),
                "source" to source), e)
            throw CommandError("FAILED", "failed (ref $ref)")
        }
    }

    /** Values worth logging (numbers and choices only; never text from the browser). */
    private fun details(cmd: RemoteCommand): Map<String, Any?> = when (cmd) {
        is RemoteCommand.Shutter -> mapOf("expectRunning" to cmd.expectRunning, "seenSeq" to cmd.seenSeq, "shownForMs" to cmd.shownForMs)
        is RemoteCommand.Mode -> mapOf("value" to cmd.mode.name)
        is RemoteCommand.Timer -> mapOf("value" to cmd.seconds)
        is RemoteCommand.Zoom -> mapOf("value" to cmd.value)
        is RemoteCommand.FocusStep -> mapOf("value" to cmd.direction)
        is RemoteCommand.FocusPosition -> mapOf("value" to cmd.position)
        is RemoteCommand.Tap -> mapOf("x" to cmd.u, "y" to cmd.v, "region" to cmd.region.header(), "lock" to cmd.lock)
        is RemoteCommand.ResetTabCmd -> mapOf("tab" to cmd.tab.name.lowercase())
        is RemoteCommand.ResetControlCmd -> mapOf("slider" to cmd.control.tag)
        is RemoteCommand.LastPhoto -> mapOf("action" to cmd.action.name.lowercase(), "photo" to cmd.photo)
        is RemoteCommand.HoldShortcut -> mapOf("hold" to cmd.hold.logName, "result" to cmd.result, "row" to cmd.row)
        is RemoteCommand.Ev -> mapOf("value" to cmd.index)
        is RemoteCommand.AeLock -> mapOf("value" to cmd.locked)
        is RemoteCommand.WbLock -> mapOf("value" to cmd.locked)
        is RemoteCommand.RepeatRun -> mapOf("start" to cmd.start)
        is RemoteCommand.RepeatSettings -> mapOf("every" to cmd.every, "shots" to cmd.shots, "minutes" to cmd.minutes,
            "battery" to cmd.battery, "timelapse" to cmd.timelapse, "trails" to cmd.trails, "on" to cmd.on, "fps" to cmd.fps)
        is RemoteCommand.Trigger -> mapOf("value" to cmd.sensitivity.name)
        is RemoteCommand.Armed -> mapOf("value" to cmd.armed)
        is RemoteCommand.Loupe -> mapOf("on" to cmd.on, "x" to cmd.x, "y" to cmd.y)
        is RemoteCommand.Exposure -> mapOf("value" to cmd.mode.name)
        is RemoteCommand.Iso -> mapOf("value" to cmd.iso)
        is RemoteCommand.ExposureTime -> mapOf("value" to cmd.ns)
        is RemoteCommand.Slowest -> mapOf("value" to cmd.ns)
        is RemoteCommand.WbMode -> mapOf("value" to cmd.mode.name)
        is RemoteCommand.WbTemp -> mapOf("value" to cmd.kelvin)
        is RemoteCommand.WbTint -> mapOf("value" to cmd.tint)
        is RemoteCommand.WbPresetChoice -> mapOf("value" to cmd.preset.key)
        is RemoteCommand.Picture -> mapOf("haze" to cmd.haze, "detail" to cmd.detail, "edge" to cmd.edge, "contrast" to cmd.contrast,
            "shadows" to cmd.shadows, "highlights" to cmd.highlights, "enhanced" to cmd.enhanced).filterValues { it != null }
        is RemoteCommand.ShootOptions -> mapOf("burstShots" to cmd.burstShots, "burstKeep" to cmd.burstKeep, "stackFrames" to cmd.stackFrames,
            "luckyTarget" to cmd.luckyTarget?.name, "raw" to cmd.raw, "videoStabilization" to cmd.videoStabilization,
            "fastShutter" to cmd.fastShutter, "highSpeedBurst" to cmd.highSpeedBurst, "preCapture" to cmd.preCapture).filterValues { it != null }
        is RemoteCommand.Options -> mapOf("peaking" to cmd.peaking, "exposureWarnings" to cmd.exposureWarnings, "nightMode" to cmd.nightMode,
            "tapMode" to cmd.tapMode?.name, "screenOff" to cmd.screenOff, "brightView" to cmd.brightView,
            "powerSaver" to cmd.powerSaver, "powerThreshold" to cmd.powerThreshold).filterValues { it != null }
        // Framing and configuration names are user text: only found/not found and the index are logged (in run()).
        is RemoteCommand.UseFraming, is RemoteCommand.LoadConfig -> emptyMap()
        // Ready-made ids as they are; the user's own as "custom n" (theme.chosen logs it the same way).
        is RemoteCommand.SetTheme -> mapOf("theme" to (ThemeCatalog.readyMade(cmd.id)?.id ?: "custom"))
        is RemoteCommand.SetMounting -> mapOf("value" to cmd.on)
        is RemoteCommand.SetCameraMode -> mapOf("value" to cmd.mode.key)
        is RemoteCommand.SetAspectRatio -> mapOf("value" to cmd.ratio.raw)
        is RemoteCommand.SetMetering -> mapOf("value" to cmd.mode.raw)
        is RemoteCommand.SetBracket -> mapOf("shots" to cmd.bracket.shots, "stepThirds" to cmd.bracket.stepThirds,
            "merge" to (if (cmd.mergeSent) cmd.bracket.merge == true else "not sent"), "focusShots" to (cmd.bracket.focusShots ?: 0))
        is RemoteCommand.SetMacro -> mapOf("value" to cmd.on)
        is RemoteCommand.SetFocusRange -> mapOf("value" to cmd.range.raw)
        else -> emptyMap()
    }

    /** Keeps the remote's live picture in step with the phone's Enhanced view (cheap: called with each state). */
    private fun syncFrameLook(s: CameraSettings) {
        frames.adjustments = if (s.enhancedView && !s.adjustments.isNeutral) s.adjustments else null
    }

    /** A press that starts an immediate photo (no timer, not video, camera free): only then is the seen frame saved. */
    private fun seenFrameApplies(ui: CameraUiState): Boolean =
        ui.ready && !ui.capturing && ui.progress == null && ui.settings.timerSeconds == 0 && ui.settings.shootMode != ShootMode.VIDEO &&
            !ui.scopeFocusOn

    private fun saveSeenFrame(seq: Long, shownForMs: Long?) {
        val e = frames.seen.find(seq)
        if (e == null) {
            DiagnosticsLog.info("remote.seen_frame_missing", mapOf("seq" to seq, "shownForMs" to shownForMs, "why" to "frame number no longer known"))
            return
        }
        controller.saveSeenFrame(seq, e.sensorNs, e.capturedMs, shownForMs)
    }

    private fun run(cmd: RemoteCommand, source: String) {
        val c = controller
        val ui = c.state.value
        val caps = ui.caps
        fun needCamera() = caps ?: throw CommandError("NO_CAMERA", "the camera is not open")
        // Mounting mode: captures are blocked and camera changes refused (logged by the controller); the page says why.
        if (c.mountingRefuses(cmd, source)) throw CommandError("MOUNTING", "mounting mode: shutter off")
        when (cmd) {
            is RemoteCommand.SetMounting -> c.setMounting(cmd.on, source)
            // Scope / No scope (E23): the phone refuses while something is being taken (logged there; its message reaches the page).
            is RemoteCommand.SetCameraMode -> if (!c.setCameraMode(cmd.mode, source)) throw CommandError("BUSY", "the mode changes when the camera is free")
            // Photos' aspect ratio: Eyepiece square in No scope is used as 1:1 (logged by the controller).
            is RemoteCommand.SetAspectRatio -> c.setAspectRatio(cmd.ratio, source)
            // Metering choice and Single's bracketing (build 13): logged by the controller.
            is RemoteCommand.SetMetering -> c.setMetering(cmd.mode, source)
            // An older remote sends no "merge": the phone's own Merge setting stays.
            is RemoteCommand.SetBracket -> c.setBracket(if (cmd.mergeSent) cmd.bracket
                else cmd.bracket.copy(merge = c.state.value.settings.bracket.merge), source)
            // Macro and the autofocus range (J16/J17): No scope only; the phone logs the refusal and says why.
            is RemoteCommand.SetMacro -> if (!c.setMacro(cmd.on, source)) throw CommandError(
                if (ui.settings.cameraMode == CameraMode.SCOPE) "NOT_AVAILABLE" else "BUSY",
                if (ui.settings.cameraMode == CameraMode.SCOPE) "Macro is for No scope only" else "Macro changes when the camera is free")
            is RemoteCommand.SetFocusRange -> if (!c.setFocusRange(cmd.range, source)) throw CommandError("NOT_AVAILABLE", "the autofocus range is for No scope only")
            is RemoteCommand.Shutter -> {
                needCamera()
                val isRunning = running(ui)
                if (cmd.expectRunning != null && cmd.expectRunning != isRunning) return   // stale click: already done
                // As the phone's own shutter button: during a countdown or the Steady wait, a press cancels it.
                if (ui.countdown != null || ui.waitingSteady) { c.cancelTimer(); return }
                // "Also save the frame seen on the remote": before the shot, which may empty the live-frame ring.
                if (seenFrameOn() && cmd.seenSeq != null && !isRunning && seenFrameApplies(ui)) saveSeenFrame(cmd.seenSeq, cmd.shownForMs)
                c.shutter(source)
            }
            RemoteCommand.CancelTimer -> c.cancelTimer()
            RemoteCommand.StopAndKeep -> c.stopAndKeep("remote")
            is RemoteCommand.Mode -> c.updateSettings { it.copy(shootMode = cmd.mode) }
            is RemoteCommand.Timer -> c.updateSettings { it.copy(timerSeconds = cmd.seconds) }
            is RemoteCommand.Zoom -> c.updateSettings { it.copy(zoom = cmd.value) }   // the camera clamps to its range
            is RemoteCommand.FocusStep -> {
                if (!needCamera().manualFocus) throw CommandError("NOT_AVAILABLE", "this camera has no manual focus")
                // The phone's steps: 1/400 of the focus range; − = nearer (more diopters).
                val step = caps!!.minFocusDiopters / 400f
                c.nudgeFocus(if (cmd.direction < 0) step else -step)
            }
            RemoteCommand.FocusInfinity -> {
                if (!needCamera().manualFocus) throw CommandError("NOT_AVAILABLE", "this camera has no manual focus")
                c.nudgeFocus(null, infinity = true)
            }
            is RemoteCommand.FocusPosition -> {
                val k = needCamera()
                if (!k.manualFocus) throw CommandError("NOT_AVAILABLE", "this camera has no manual focus")
                // The phone's square-root slider: fine steps near infinity.
                c.updateSettings { it.copy(focusMode = FocusMode.MANUAL, focusDiopters = cmd.position * cmd.position * k.minFocusDiopters) }
            }
            RemoteCommand.AfCentre -> { needCamera(); c.afCentre() }
            // With no ring seen the phone says so (its message reaches the page's banner) and logs it.
            RemoteCommand.FitZoomToEyepiece -> { needCamera(); c.fitToEyepiece("remote") }
            RemoteCommand.AllAuto -> c.allAuto(source)
            RemoteCommand.Unlock -> c.unlockTap(source)
            is RemoteCommand.Tap -> {
                needCamera()
                val (x, y) = RemoteGeometry.toPicture(cmd.u, cmd.v, cmd.region)
                if (cmd.lock) c.holdLockAt(x, y, source) else c.tapToFocus(x, y, source = source)
            }
            // Video settings and the Photo / Video switch (J10): the phone's own methods; refused while recording.
            is RemoteCommand.SetVideoSettings -> {
                needCamera()
                if (ui.recordingSince != null) throw CommandError("RECORDING", "video settings stay as they are while recording")
                val old = c.videoControls.settings.value
                // The browser cannot grant the phone's microphone: sound needs the permission given on the phone first.
                if (cmd.settings.sound && !old.sound && !c.videoControls.hasMicPermission())
                    throw CommandError("MIC_PERMISSION", "allow the microphone on the camera phone first (turn Sound on there)")
                c.setVideoSettings(cmd.settings, source)
            }
            is RemoteCommand.PhotoVideo -> {
                needCamera()
                if (!c.setPhotoVideo(cmd.video, source)) throw CommandError("BUSY", "not while recording or during a Repeat run")
            }
            // Press and hold from the page (Design/Press-And-Hold.md): the phone's own hold actions.
            is RemoteCommand.ResetTabCmd -> { needCamera(); c.resetTab(cmd.tab, source) }
            is RemoteCommand.ResetControlCmd -> {
                val k = needCamera()
                if (cmd.control == ResetControl.EV && k.evMax <= k.evMin) throw CommandError("NOT_AVAILABLE", "this camera has no exposure compensation")
                c.resetControl(cmd.control, source)
            }
            is RemoteCommand.LastPhoto -> lastPhoto(cmd, source)
            is RemoteCommand.Pin -> {
                if (!c.setups.value.configs.containsKey(cmd.name)) throw CommandError("NOT_FOUND", "no such configuration")
                c.togglePin(cmd.name, source)
            }
            is RemoteCommand.HoldShortcut -> when (cmd.hold) {
                Hold.ZOOM_1X -> { needCamera(); c.holdFitToEyepiece(source) }
                Hold.MORE -> c.toggleNightMode(source)
                // The shutter's hold: the page shows the preset list (from "presets" below); the phone logs it.
                Hold.PRESETS -> c.logPresets(cmd.result ?: "shown", cmd.row, source)
                // The page opens its own full Settings list; the phone only logs it.
                else -> DiagnosticsLog.info(cmd.hold.event, mapOf("source" to source))
            }
            is RemoteCommand.Ev -> {
                val k = needCamera()
                if (k.evMax <= k.evMin) throw CommandError("NOT_AVAILABLE", "this camera has no exposure compensation")
                c.updateSettings { it.copy(evIndex = cmd.index.coerceIn(k.evMin, k.evMax)) }
            }
            is RemoteCommand.AeLock -> {
                if (!needCamera().aeLock) throw CommandError("NOT_AVAILABLE", "this camera cannot lock exposure")
                c.setAeLock(cmd.locked, source)
            }
            is RemoteCommand.WbLock -> {
                if (!needCamera().awbLock) throw CommandError("NOT_AVAILABLE", "this camera cannot lock white balance")
                c.updateSettings { it.copy(wbLocked = cmd.locked, wbManual = false) }
            }
            is RemoteCommand.RepeatRun -> {
                needCamera()
                if (cmd.start) {
                    if (ui.repeatStatus != null) return   // already running
                    if (ui.settings.shootMode == ShootMode.VIDEO) throw CommandError("NOT_IN_VIDEO", "Repeat is not available in Video mode")
                    if (running(ui) || ui.countdown != null || ui.waitingSteady) throw CommandError("BUSY", "the camera is busy")
                    if (!ui.settings.repeatOn) c.updateSettings { it.copy(repeatOn = true) }
                    c.shutter(source)
                } else {
                    // Stops a running series (and its Steady wait), or the countdown before its first shot.
                    if (ui.repeatStatus != null || (ui.settings.repeatOn && (ui.countdown != null || ui.waitingSteady))) c.cancelTimer()
                }
            }
            is RemoteCommand.RepeatSettings -> c.updateSettings {
                var s = it
                cmd.on?.let { v -> s = s.copy(repeatOn = v) }
                cmd.every?.let { v -> s = s.copy(repeatEvery = v) }
                cmd.battery?.let { v -> s = s.copy(repeatBattery = v) }
                cmd.timelapse?.let { v -> s = s.copy(repeatTimelapse = v) }
                cmd.trails?.let { v -> s = s.copy(repeatTrails = v) }
                cmd.fps?.let { v -> s = s.copy(repeatFps = v) }
                // At least one limit stays on, as on the phone's Repeat card.
                cmd.shots?.let { v -> s = s.copy(repeatShots = v, repeatMinutes = if (v == 0 && s.repeatMinutes == 0) 60 else s.repeatMinutes) }
                cmd.minutes?.let { v -> s = s.copy(repeatMinutes = v, repeatShots = if (v == 0 && s.repeatShots == 0) 30 else s.repeatShots) }
                s
            }
            is RemoteCommand.Trigger -> c.updateSettings {
                // Off also disarms, as on the iPhone.
                it.copy(trigger = cmd.sensitivity, armed = if (cmd.sensitivity == TriggerSensitivity.OFF) false else it.armed)
            }
            is RemoteCommand.Armed -> {
                if (cmd.armed && ui.settings.trigger == TriggerSensitivity.OFF) throw CommandError("TRIGGER_OFF", "set a trigger sensitivity first")
                c.updateSettings { it.copy(armed = cmd.armed) }
            }
            is RemoteCommand.Loupe -> {
                frames.loupeOn = cmd.on; frames.loupeX = cmd.x; frames.loupeY = cmd.y
            }
            is RemoteCommand.Exposure -> {
                if (cmd.mode == ExposureMode.MANUAL) {
                    needManualExposure(needCamera())
                    c.updateSettings { manualFrom(it, ui) }
                } else c.updateSettings { it.copy(exposureMode = ExposureMode.AUTO) }
            }
            is RemoteCommand.Iso -> {
                val k = needManualExposure(needCamera())
                if (cmd.iso !in k.isoMin..k.isoMax) throw CommandError("BAD_VALUE", "value: outside this camera's ISO range")
                c.updateSettings { manualFrom(it, ui).copy(iso = cmd.iso) }
            }
            is RemoteCommand.ExposureTime -> {
                val k = needManualExposure(needCamera())
                // Slow shutter J3: photo modes go to 30 s (a Long exposure beyond the camera's longest).
                val longest = FullScreenGestureRules.longestNs(k.exposureMaxNs, ui.settings.shootMode == ShootMode.VIDEO)
                if (cmd.ns !in k.exposureMinNs..longest) throw CommandError("BAD_VALUE", "value: outside this camera's shutter range")
                c.updateSettings { manualFrom(it, ui).copy(exposureNs = cmd.ns) }
            }
            is RemoteCommand.Slowest -> {
                // The phone offers Slowest only on cameras with manual exposure (it limits the shutter auto picks).
                needManualExposure(needCamera())
                c.updateSettings { it.copy(slowestNs = cmd.ns) }
            }
            is RemoteCommand.WbMode -> {
                val k = needCamera()
                when (cmd.mode) {
                    RemoteCommand.WbChoice.AUTO -> c.updateSettings { it.copy(wbLocked = false, wbManual = false) }
                    RemoteCommand.WbChoice.LOCK -> {
                        if (!k.awbLock) throw CommandError("NOT_AVAILABLE", "this camera cannot lock white balance")
                        c.updateSettings { it.copy(wbLocked = true, wbManual = false) }
                    }
                    RemoteCommand.WbChoice.MANUAL -> {
                        needManualWb(k)
                        c.updateSettings { manualWbFrom(it, ui) }
                    }
                }
            }
            is RemoteCommand.WbTemp -> {
                needManualWb(needCamera())
                c.updateSettings { manualWbFrom(it, ui).copy(wbKelvin = cmd.kelvin) }
            }
            is RemoteCommand.WbPresetChoice -> {
                val k = needCamera()
                if (cmd.preset !in WbPreset.offered(k.awbModes, k.manualWb))
                    throw CommandError("NOT_AVAILABLE", "this camera cannot use the ${cmd.preset.key} white balance")
                c.setWbPreset(cmd.preset, "browser remote")
            }
            is RemoteCommand.WbTint -> {
                needManualWb(needCamera())
                c.updateSettings { manualWbFrom(it, ui).copy(wbTint = cmd.tint) }
            }
            is RemoteCommand.Picture -> c.updateSettings {
                it.copy(haze = cmd.haze ?: it.haze, detail = cmd.detail ?: it.detail, edgeProtection = cmd.edge ?: it.edgeProtection,
                    contrast = cmd.contrast ?: it.contrast, shadows = cmd.shadows ?: it.shadows, highlights = cmd.highlights ?: it.highlights,
                    enhancedView = cmd.enhanced ?: it.enhancedView)
            }
            is RemoteCommand.UseFraming -> {
                val index = c.setups.value.framings.indexOfFirst { it.name == cmd.name }
                DiagnosticsLog.info("remote.setups", mapOf("kind" to "framing", "found" to (index >= 0), "index" to index, "source" to source))
                if (index < 0) throw CommandError("NOT_FOUND", "no framing of that name")
                if (busyForLoad(ui)) throw CommandError("BUSY", "loading waits until the photo, video or Repeat run is over")
                c.useFraming(cmd.name)
            }
            is RemoteCommand.SetTheme -> {
                if (!c.chooseTheme(cmd.id, source)) throw CommandError("NOT_FOUND", "no theme of that id")
            }
            is RemoteCommand.LoadConfig -> {
                val index = c.setups.value.configs.keys.indexOf(cmd.name)
                DiagnosticsLog.info("remote.setups", mapOf("kind" to "config", "found" to (index >= 0), "index" to index, "source" to source))
                if (index < 0) throw CommandError("NOT_FOUND", "no configuration of that name")
                if (busyForLoad(ui) || !c.loadConfig(cmd.name)) throw CommandError("BUSY", "loading waits until the photo, video or Repeat run is over")
            }
            is RemoteCommand.ShootOptions -> {
                if (cmd.raw == true && !needCamera().raw) throw CommandError("NOT_AVAILABLE", "this camera does not offer RAW")
                c.updateSettings {
                    it.copy(burstShots = cmd.burstShots ?: it.burstShots,
                        burstKeep = cmd.burstKeep?.let { k -> if (k >= RemoteCommand.KEEP_ALL_POSITION) BurstSettings.KEEP_ALL else k } ?: it.burstKeep,
                        stackFrames = cmd.stackFrames ?: it.stackFrames, luckyTarget = cmd.luckyTarget ?: it.luckyTarget,
                        raw = cmd.raw ?: it.raw, videoStabilization = cmd.videoStabilization ?: it.videoStabilization,
                        fastShutter = cmd.fastShutter ?: it.fastShutter, highSpeedBurst = cmd.highSpeedBurst ?: it.highSpeedBurst,
                        preCaptureS = cmd.preCapture ?: it.preCaptureS,
                        preRollS = cmd.preRoll ?: it.preRollS, preCaptureBest = cmd.preCaptureBest ?: it.preCaptureBest)
                }
                // An older page's "Stabilize video" switch feeds the video settings (decision 3): on = Standard, off = Off.
                cmd.videoStabilization?.let { on ->
                    if (ui.recordingSince == null) c.setVideoSettings(c.videoControls.settings.value.copy(
                        stabilization = if (on) VideoStabilization.STANDARD else VideoStabilization.OFF), "$source (old Stabilize video switch)")
                }
            }
            is RemoteCommand.Options -> {
                // Field power saver (iPhone 3d966a3): turning the phone's screen on while the saver darkens it
                // switches the saver off, as on the iPhone's remote; the threshold first, then the switch.
                cmd.powerThreshold?.let { c.powerSaver.setThreshold(it, source) }
                cmd.powerMode?.let { c.powerSaver.setMode(it, source) }
                cmd.powerSaver?.let { c.powerSaver.setOn(it, source) }
                if (cmd.screenOff == false && c.powerSaver.state.value.on && c.powerSaver.state.value.remoteWatching) {
                    c.powerSaver.setOn(false, "$source (screen on)")
                }
                val settingsChange = cmd.copy(powerSaver = null, powerThreshold = null, powerMode = null)
                if (settingsChange != RemoteCommand.Options()) c.updateSettings {
                    it.copy(peaking = cmd.peaking ?: it.peaking, exposureWarnings = cmd.exposureWarnings ?: it.exposureWarnings,
                        nightMode = cmd.nightMode ?: it.nightMode, tapMode = cmd.tapMode ?: it.tapMode,
                        screenOff = cmd.screenOff ?: it.screenOff, brightView = cmd.brightView ?: it.brightView)
                }
            }
        }
    }

    /**
     * The page's last-photo hold menu: only the last photo taken while the remote is on (number [cmd].photo), as the
     * remote's safety rule says. Runs off the main thread (gallery calls); a move to the trash is asked on the phone's
     * screen (PhoneRequests), so it waits for someone at the phone; the phone's message reaches the page.
     */
    private fun lastPhoto(cmd: RemoteCommand.LastPhoto, source: String) {
        val (n, uri) = sessionPhoto() ?: throw CommandError("NO_PHOTO", "no photo taken while the remote is on")
        if (n != cmd.photo) throw CommandError("NOT_LAST_PHOTO", "only the last photo taken while the remote is on")
        val c = controller
        Thread({
            val info = c.lastPhotoActions.load(uri)
            if (info == null) {
                DiagnosticsLog.info(Hold.THUMBNAIL.event, mapOf("action" to cmd.action.name.lowercase(), "result" to "photo gone", "source" to source))
                c.sayRes(R.string.hold_photo_gone)
                return@Thread
            }
            c.lastPhotoActions.run(cmd.action, info, source,
                ask = { sender, cb ->
                    if (!PhoneRequests.ask(PhoneRequests.Request(sender, cmd.action.name.lowercase(), cb))) {
                        DiagnosticsLog.warn("hold.phone_request_unshown", mapOf("code" to "HOLD_NO_CAMERA_SCREEN", "what" to cmd.action.name.lowercase()))
                        cb(false)
                    }
                },
                said = { c.say(it) }, trashed = { c.forgetLastPhoto(it) })
        }, "justScope-remote-last-photo").start()
    }

    private fun needManualExposure(k: CameraCaps): CameraCaps =
        if (k.manualExposure) k else throw CommandError("NOT_AVAILABLE", "this camera has no manual exposure")

    private fun needManualWb(k: CameraCaps): CameraCaps =
        if (k.manualWb) k else throw CommandError("NOT_AVAILABLE", "this camera cannot set white balance by hand")

    /** Manual exposure starting from what Auto measured, so the picture does not jump (as the phone's Manual button). */
    private fun manualFrom(s: CameraSettings, ui: CameraUiState): CameraSettings =
        if (s.exposureMode == ExposureMode.MANUAL) s
        else s.copy(exposureMode = ExposureMode.MANUAL, iso = ui.readout.iso ?: s.iso, exposureNs = ui.readout.exposureNs ?: s.exposureNs)

    /** Manual white balance starting from the temperature Auto measured (as the phone's Manual button). */
    private fun manualWbFrom(s: CameraSettings, ui: CameraUiState): CameraSettings =
        if (s.wbManual) s.copy(wbLocked = false)
        else s.copy(wbManual = true, wbLocked = false, wbKelvin = ui.readout.kelvin ?: s.wbKelvin)

    /** As CameraController.loadConfig: not while a photo, video, Repeat run, countdown or Steady wait is going on, nor
     *  (E23 review) while photos are still being saved or the motion trigger is armed. */
    private fun busyForLoad(ui: CameraUiState) = ui.capturing || ui.progress != null || ui.recordingSince != null ||
        ui.repeatStatus != null || ui.countdown != null || ui.waitingSteady || ui.pendingSaves > 0 || ui.settings.armed

    /** What the page shows, as JSON. */
    fun state(warnings: List<PhoneWarning>, battery: Int): String {
        val ui = controller.state.value
        val s = ui.settings
        val caps = ui.caps
        val o = JSONObject()
        o.put("ready", ui.ready)
        o.put("camera", caps != null)
        // Mounting mode (same JSON names as the iPhone's link state).
        o.put("mounting", ui.mounting)
        o.put("mountingSupported", true)
        // The drift arrow (same JSON names as the iPhone's RemoteState: degrees, leavesIn); the page has its own switch.
        o.put("driftArrow", ui.driftArrow?.toJson() ?: JSONObject.NULL)
        o.put("driftArrowSupported", true)
        // Photos' aspect ratio (AspectRatio.kt): the value in use (raw), and the part a photo keeps as [x, y, width,
        // height] of the upright picture (4 decimals), null for the whole picture (4:3) and in Video mode.
        o.put(AspectRatio.KEY, AspectRatio.usable(s.aspectRatio, s.cameraMode.key).raw)
        o.put("aspectCrop", ui.aspectMask?.let { JSONArray(it.sent) } ?: JSONObject.NULL)
        // Build 13 phone hold: how the camera phone is held (90 upright, 0 / 180 sideways, 270 upside down; PhoneHold).
        // No scope only (the iPhone's RemoteState.hold), so the page turns the (portrait) picture upright; left out in
        // Scope (the eyepiece's view stays fixed). An older page ignores it.
        if (s.cameraMode == CameraMode.NO_SCOPE) o.put("hold", controller.phoneHold.value)
        // Metering choice and Single's bracketing (build 13; the iPhone's RemoteState names "metering" and "bracket").
        o.put(MeteringMode.KEY, s.metering.raw)
        // E3/E14: "merge" / "focusShots" only when set (the iPhone's optional fields); bracketExtras true = this camera
        // phone has Merge bracket and the focus bracket, so a remote offers them (an older camera phone omits it).
        o.put("bracket", s.bracket.toJson())
        o.put("bracketExtras", true)
        // Macro and the autofocus range (J16/J17; the iPhone's RemoteState.macro, MacroState): on (No scope's setting in
        // No scope), the plan, the chosen range and whether this camera takes one. The page shows them in No scope only.
        o.put("macro", JSONObject().apply {
            put("on", s.macro && s.cameraMode == CameraMode.NO_SCOPE)
            put("plan", ui.macroPlan.raw)
            put("focusRange", s.focusRange.raw)
            put("focusRangeSupported", ui.focusRangeSupported)
        })
        // Flip picture (FlipMode.kt, E13): the page flips its picture and overlay the same way (CSS, no pixel cost), un-flips
        // its taps, and turns the drift arrow and the eyepiece hint to the side shown. The frames stay the camera's own.
        o.put("flip", controller.flip.value.key)
        o.put("mode", s.shootMode.name)
        o.put("timer", s.timerSeconds)
        o.put("zoom", s.zoom.toDouble())
        // E23: the mode, and the zoom range and lens buttons it allows (No scope: the phone's lenses; Scope: the main lens).
        // The shared state names (Design/Scope-Modes.md): scopeMode, minZoom, lensZooms (null in Scope or with one lens),
        // activeLens; lensLocked is Android's (the page greys the lens buttons during a run).
        val bounds = caps?.bounds(s.cameraMode)
        val lenses = caps?.lensButtons(s.cameraMode) ?: emptyList()
        o.put("zoomMax", (bounds?.max ?: 1f).toDouble())
        o.put("minZoom", (bounds?.min ?: 1f).toDouble())
        o.put("scopeMode", s.cameraMode.key)
        o.put("lensZooms", if (lenses.isEmpty()) JSONObject.NULL else JSONArray(lenses.map { it.ratio.toDouble() }))
        o.put("activeLens", LensChoice.lensAt(s.zoom, lenses).key)
        o.put("lensLocked", ScopeModeRules.lensLocked(s.cameraMode, running(ui) || ui.capturing || ui.progress != null))
        // Finishing mounting from the page opens the page's preset list (Q9); the phone's own Done opens the phone's.
        controller.presetsPrompt.value?.takeIf { it.remote }?.let { o.put("presetsPrompt", it.seq) }
        // The eyepiece's image circle as the phone sees it now (null: no ring seen), as the iPhone's RemoteState.eyepieceRing;
        // side: where an off-centre circle sits on the screen (RIGHT, LEFT, LOW, HIGH) or null.
        o.put("eyepieceRing", ui.eyepieceRing?.let { r -> JSONObject().apply {
            put("fitZoom", r.fitZoom); put("offsetX", r.offsetX); put("offsetY", r.offsetY)
            put("meteringCorrection", r.meteringCorrection); put("side", r.side?.name ?: JSONObject.NULL)
        } } ?: JSONObject.NULL)
        o.put("focus", JSONObject().apply {
            put("mode", s.focusMode.name)
            put("locked", ui.afLocked || s.focusMode == FocusMode.MANUAL)
            put("manualAvailable", caps?.manualFocus == true)
            // The scope focus assistant holds the lens: the page's three-finger pinch then does not focus (as the phone's).
            put("assistant", ui.scopeFocusOn)
            put("position", if (caps != null && caps.minFocusDiopters > 0) kotlin.math.sqrt(s.focusDiopters / caps.minFocusDiopters).toDouble() else 0.0)
            put("text", CameraMath.focusText(if (s.focusMode == FocusMode.MANUAL) s.focusDiopters else (ui.readout.focusDiopters ?: s.focusDiopters)))
        })
        o.put("exposure", JSONObject().apply {
            put("mode", s.exposureMode.name)
            put("locked", ui.aeLocked || s.exposureMode == ExposureMode.MANUAL)
            put("aeLocked", ui.aeLocked)
            put("lockAvailable", caps?.aeLock == true)
            put("ev", s.evIndex)
            put("evMin", caps?.evMin ?: 0)
            put("evMax", caps?.evMax ?: 0)
            put("evStep", (caps?.evStep ?: 0f).toDouble())
            put("manualAvailable", caps?.manualExposure == true)
            put("iso", s.iso)
            put("isoMin", caps?.isoMin ?: 0)
            put("isoMax", caps?.isoMax ?: 0)
            put("ns", s.exposureNs)
            put("nsMin", caps?.exposureMinNs ?: 0L)
            put("nsMax", caps?.exposureMaxNs ?: 0L)
            put("shutterText", CameraMath.shutterText(s.exposureNs))
            put("slowestNs", s.slowestNs)
            // Slow shutter J3 and ISO Auto J14 (the page shows them when it knows them; an older page ignores them).
            put("nsMaxPhoto", caps?.let { FullScreenGestureRules.longestNs(it.exposureMaxNs, s.shootMode == ShootMode.VIDEO) } ?: 0L)
            put("deviceMaxNs", caps?.exposureMaxNs ?: 0L)
            put("isoAuto", s.isoAuto)
            put("isoCeiling", s.isoCeiling)
            ui.isoAuto?.let { a -> put("autoIso", JSONObject().apply {
                put("iso", a.photoIso); put("shortStops", a.shortStops); put("path", a.path.text) }) }
        })
        o.put("slowShutter", JSONObject().apply {
            if (caps != null && s.exposureMode == ExposureMode.MANUAL) {
                val live = SlowShutterRules.live(s.exposureNs / 1e9, (ui.isoAuto?.photoIso ?: s.iso).toDouble(), caps.isoMin.toDouble(), caps.isoMax.toDouble())
                put("liveNs", FullScreenGestureRules.ns(live.duration)); put("liveIso", live.iso.toInt()); put("liveDarkerStops", live.darkerStops)
            }
            ui.exposing?.let { e ->
                put("exposingSeconds", e.secondsLeft(SystemClock.elapsedRealtime()))
                if (e.frames > 0) { put("longExposureFrame", e.frame); put("longExposureFrames", e.frames) }
            }
        })
        o.put("wb", JSONObject().apply {
            put("locked", s.wbLocked || s.wbManual)
            put("manual", s.wbManual)
            put("mode", when { s.wbManual -> "MANUAL"; s.wbLocked -> "LOCK"; else -> "AUTO" })
            put("lockAvailable", caps?.awbLock == true)
            put("manualAvailable", caps?.manualWb == true)
            ui.readout.kelvin?.let { put("kelvin", it) }
            put("temp", s.wbKelvin)
            put("tint", s.wbTint)
            // White-balance presets (J7): the one in use ("" = Custom or Lock) and the ones this camera can take.
            put("preset", WbPreset.matching(s)?.key ?: "")
            put("presets", JSONArray(caps?.let { WbPreset.offered(it.awbModes, it.manualWb).map { p -> p.key } } ?: listOf("auto")))
        })
        o.put("picture", JSONObject().apply {
            put("haze", s.haze); put("detail", s.detail); put("edge", s.edgeProtection); put("contrast", s.contrast)
            put("shadows", s.shadows); put("highlights", s.highlights); put("enhanced", s.enhancedView)
            put("moreChanged", s.hiddenChanges("Colour", false).isNotEmpty())
        })
        o.put("shoot", JSONObject().apply {
            val b = s.burst
            put("burstShots", b.shots)
            put("burstKeep", if (b.keepsAll) RemoteCommand.KEEP_ALL_POSITION else b.keep)
            put("stackFrames", s.stackFrames)
            put("luckyTarget", s.luckyTarget.name)
            put("raw", s.raw)
            put("rawAvailable", caps?.raw == true)
            // The old switch for older pages: on when the stabilisation in effect is not Off.
            put("videoStabilization", controller.videoControls.settings.value.effectiveStabilization(s.cameraMode.key) != VideoStabilization.OFF)
            put("fastShutter", s.fastShutter)
            put("highSpeedBurst", s.highSpeedBurst)
            put("preCapture", s.preCaptureS.toDouble())
            put("preRoll", s.preRollS)
            put("preRollArmed", ui.preRollArmed)
            put("preCaptureBest", s.preCaptureBest)
            put("moreChanged", s.hiddenChanges("Shoot", ui.darkInfo != null).isNotEmpty())
        })
        o.put("options", JSONObject().apply {
            put("peaking", s.peaking); put("exposureWarnings", s.exposureWarnings); put("nightMode", s.nightMode)
            put("tapMode", s.tapMode.name); put("screenOff", s.screenOff); put("brightView", s.brightView)
            val saver = controller.powerSaver.state.value
            put("powerSaver", saver.on)
            // An older page reads the threshold (0 = Off); this page reads the setting.
            put("powerThreshold", if (saver.mode == FieldPowerMode.OFF) 0 else saver.threshold); put("powerMode", saver.mode.key)
            put("screenDark", FieldPowerRules.screenDark(s.screenOff, saver.on, saver.remoteWatching))
            // Battery package: Android's Battery saver switched the field power saver on (the page says so).
            put("systemSaver", saver.systemSaver)
        })
        // Video settings (J10): the settings, this camera's choices and what a recording gets, and the sound level while
        // recording with sound (dBFS in 2 dB steps; null otherwise). An older page ignores them.
        val vc = controller.videoControls
        o.put("videoSettings", vc.settings.value.toJson())
        o.put("videoOffered", vc.offered.value?.toJson() ?: JSONObject.NULL)
        o.put("audioLevel", vc.audioLevel.value ?: JSONObject.NULL)
        // Battery package: the live picture pauses while a Lucky or long-stack run uses every frame (the page says so).
        o.put("streamPaused", frames.runActive && !frames.compositeActive)
        // J18: a run's result building up (the picture is that result): kind, blend, frames, elapsed seconds.
        ui.liveComposite?.let { lc ->
            o.put("liveComposite", JSONObject().apply {
                put("kind", lc.kind.key); put("blend", lc.kind.blend.key); put("frames", lc.frames)
                put("elapsedSeconds", ((SystemClock.elapsedRealtime() - lc.startMs) / 1000.0))
            })
        }
        // The theme in use (Design/Themes.md): the page applies its role colours as CSS variables and lists the themes
        // so it can choose one (command "theme").
        o.put("theme", ThemeRemote.json(controller.themeInUse(), controller.themes.value, controller::themeName))
        // The phone's own choice lists, so the page offers exactly what the phone does.
        o.put("choices", JSONObject().apply {
            put("slowest", JSONArray(CameraSettings.SLOWEST_CHOICES))
            put("stackFrames", JSONArray(LongStack.FRAME_CHOICES))
            put("preCapture", JSONArray(CameraSettings.PRE_CAPTURE_CHOICES.map { it.toDouble() }))
            put("fps", JSONArray(RepeatPlan.FPS_CHOICES))
            put("burstShots", JSONArray(listOf(BurstSettings.SHOTS.first, BurstSettings.SHOTS.last)))
            put("brightMax", CameraSettings.BRIGHT_MAX)
            put("powerThresholds", JSONArray(FieldPowerRules.THRESHOLDS))
            put("powerLevel", controller.powerSaver.state.value.threshold)
            put("kelvin", JSONArray(listOf(WhiteBalance.KELVIN_MIN, WhiteBalance.KELVIN_MAX)))
            put("tint", WhiteBalance.TINT_RANGE)
        })
        // Framing and configuration names, for the page's Setups list (shown there as plain text, never logged).
        val setups = controller.setups.value
        o.put("setups", JSONObject().apply {
            put("framings", JSONArray(setups.framings.map { it.name }))
            put("configs", JSONArray(setups.configs.keys.toList()))
            // Ready-made configurations (stored name → id): the page shows their name in its language (T.readyMade)
            // and still sends the stored name.
            put("readyMade", JSONObject(setups.readyMade))
            put("framingInUse", setups.framingInUse ?: JSONObject.NULL)
            put("configInUse", setups.configInUse ?: JSONObject.NULL)
            // The Settings button's quick choice (five at most: pinned first, then recent, QuickSettings.kt) and which are pinned.
            put("quick", JSONArray(setups.quickList(s.cameraMode).map { it.name }))
            // E23: the mode the lists are filtered by, and each configuration's mode (the page's "All settings…" lists
            // both under two headings).
            put("scopeMode", s.cameraMode.key)
            put("modes", JSONObject(setups.configs.keys.associateWith { setups.modeOf(it).key }))
            put("pinned", JSONArray(setups.pinned.filter { setups.configs.containsKey(it) }))
            // The shutter hold's preset list (QuickSettings.presets: pinned, ready-made, recent), name and why.
            put("presets", JSONArray(setups.presetList(s.cameraMode).map { JSONObject().put("name", it.name).put("source", it.source.logName) }))
            put("changed", setups.configInUse?.let { n -> setups.configs[n]?.let { c -> SetupsModel.changes(s, c).isNotEmpty() } } ?: false)
        })
        syncFrameLook(s)
        o.put("readout", JSONObject().apply {
            ui.readout.iso?.let { put("iso", it) }
            ui.readout.exposureNs?.let { put("shutter", CameraMath.shutterText(it)) }
        })
        o.put("repeat", JSONObject().apply {
            put("on", s.repeatOn)
            put("every", s.repeatEvery)
            put("shots", s.repeatShots)
            put("minutes", s.repeatMinutes)
            put("battery", s.repeatBattery)
            put("timelapse", s.repeatTimelapse)
            put("trails", s.repeatTrails)
            put("fps", s.repeatFps)
            ui.repeatStatus?.let { r ->
                put("status", JSONObject().apply {
                    put("taken", r.taken); put("total", r.total); put("next", r.nextSeconds); put("battery", r.battery)
                })
            }
        })
        o.put("trigger", JSONObject().apply {
            put("sensitivity", s.trigger.name)
            put("armed", s.armed)
            ui.triggerState?.let { put("state", it.name) }
        })
        o.put("running", running(ui))
        ui.countdown?.let { o.put("countdown", it) }
        o.put("waitingSteady", ui.waitingSteady)
        o.put("capturing", ui.capturing)
        ui.progress?.let { o.put("progress", it) }
        o.put("pendingSaves", ui.pendingSaves)
        ui.recordingSince?.let { o.put("recordingSeconds", ((SystemClock.elapsedRealtime() - it) / 1000).coerceAtLeast(0)) }
        o.put("shake", ui.shake.name)
        ui.message?.let { o.put("message", it) }
        ui.error?.let { o.put("error", it) }
        o.put("battery", battery)
        o.put("warnings", JSONArray().apply {
            warnings.forEach { w -> put(JSONObject().apply { put("kind", w.kind.name); put("level", w.level.name)
                if (w.kind == WarnKind.BATTERY) put("value", w.value) }) }
        })
        sessionPhoto()?.let { (n, _) -> o.put("photo", n) }
        o.put("loupe", JSONObject().apply { put("on", frames.loupeOn); put("x", frames.loupeX.toDouble()); put("y", frames.loupeY.toDouble()) })
        return o.toString()
    }
}
