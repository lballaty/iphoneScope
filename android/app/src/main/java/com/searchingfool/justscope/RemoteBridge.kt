// File: android/app/src/main/java/com/searchingfool/justscope/RemoteBridge.kt
// Description: Connects the browser remote to the camera through CameraController's public methods only, the same
//              ones the phone's own buttons call (shutter, updateSettings, tapToFocus, afCentre, allAuto, nudgeFocus,
//              setAeLock, unlockTap, cancelTimer). Every command runs on the main thread, as a button press does,
//              and is logged with its source ("remote: Edge on Windows", as the iPhone logs "asked by remote").
//              state() is what the page shows: settings, locks, readout, Repeat, trigger, warnings, REC, messages,
//              and the number of the last photo taken while the remote is on. It carries no file paths, device
//              ids or locations (the page is plain HTTP on the local network).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class RemoteBridge(private val controller: CameraController, private val frames: RemoteFrames) {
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
        is RemoteCommand.Shutter -> mapOf("expectRunning" to cmd.expectRunning)
        is RemoteCommand.Mode -> mapOf("value" to cmd.mode.name)
        is RemoteCommand.Timer -> mapOf("value" to cmd.seconds)
        is RemoteCommand.Zoom -> mapOf("value" to cmd.value)
        is RemoteCommand.FocusStep -> mapOf("value" to cmd.direction)
        is RemoteCommand.FocusPosition -> mapOf("value" to cmd.position)
        is RemoteCommand.Tap -> mapOf("x" to cmd.u, "y" to cmd.v, "region" to cmd.region.header())
        is RemoteCommand.Ev -> mapOf("value" to cmd.index)
        is RemoteCommand.AeLock -> mapOf("value" to cmd.locked)
        is RemoteCommand.WbLock -> mapOf("value" to cmd.locked)
        is RemoteCommand.RepeatRun -> mapOf("start" to cmd.start)
        is RemoteCommand.RepeatSettings -> mapOf("every" to cmd.every, "shots" to cmd.shots, "minutes" to cmd.minutes,
            "battery" to cmd.battery, "timelapse" to cmd.timelapse, "trails" to cmd.trails, "on" to cmd.on)
        is RemoteCommand.Trigger -> mapOf("value" to cmd.sensitivity.name)
        is RemoteCommand.Armed -> mapOf("value" to cmd.armed)
        is RemoteCommand.Loupe -> mapOf("on" to cmd.on, "x" to cmd.x, "y" to cmd.y)
        else -> emptyMap()
    }

    private fun run(cmd: RemoteCommand, source: String) {
        val c = controller
        val ui = c.state.value
        val caps = ui.caps
        fun needCamera() = caps ?: throw CommandError("NO_CAMERA", "the camera is not open")
        when (cmd) {
            is RemoteCommand.Shutter -> {
                needCamera()
                val isRunning = running(ui)
                if (cmd.expectRunning != null && cmd.expectRunning != isRunning) return   // stale click: already done
                // As the phone's own shutter button: during a countdown or the Steady wait, a press cancels it.
                if (ui.countdown != null || ui.waitingSteady) c.cancelTimer() else c.shutter(source)
            }
            RemoteCommand.CancelTimer -> c.cancelTimer()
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
            RemoteCommand.AllAuto -> c.allAuto()
            RemoteCommand.Unlock -> c.unlockTap()
            is RemoteCommand.Tap -> {
                needCamera()
                val (x, y) = RemoteGeometry.toPicture(cmd.u, cmd.v, cmd.region)
                c.tapToFocus(x, y)
            }
            is RemoteCommand.Ev -> {
                val k = needCamera()
                if (k.evMax <= k.evMin) throw CommandError("NOT_AVAILABLE", "this camera has no exposure compensation")
                c.updateSettings { it.copy(evIndex = cmd.index.coerceIn(k.evMin, k.evMax)) }
            }
            is RemoteCommand.AeLock -> {
                if (!needCamera().aeLock) throw CommandError("NOT_AVAILABLE", "this camera cannot lock exposure")
                c.setAeLock(cmd.locked)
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
        }
    }

    /** What the page shows, as JSON. */
    fun state(warnings: List<PhoneWarning>, battery: Int): String {
        val ui = controller.state.value
        val s = ui.settings
        val caps = ui.caps
        val o = JSONObject()
        o.put("ready", ui.ready)
        o.put("camera", caps != null)
        o.put("mode", s.shootMode.name)
        o.put("timer", s.timerSeconds)
        o.put("zoom", s.zoom.toDouble())
        o.put("zoomMax", (caps?.zoomMax ?: 1f).toDouble())
        o.put("focus", JSONObject().apply {
            put("mode", s.focusMode.name)
            put("locked", ui.afLocked || s.focusMode == FocusMode.MANUAL)
            put("manualAvailable", caps?.manualFocus == true)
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
        })
        o.put("wb", JSONObject().apply {
            put("locked", s.wbLocked || s.wbManual)
            put("manual", s.wbManual)
            put("lockAvailable", caps?.awbLock == true)
            ui.readout.kelvin?.let { put("kelvin", it) }
        })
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
