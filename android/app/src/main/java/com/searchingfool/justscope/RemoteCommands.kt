// File: android/app/src/main/java/com/searchingfool/justscope/RemoteCommands.kt
// Description: The browser remote's commands, the counterpart of the iPhone's RemoteCommand (RemoteLink.swift).
//              A command arrives as one small JSON object ({"cmd":"zoom","value":2.5}); parse() turns it into a
//              RemoteCommand or refuses it with a code, so the bridge only ever sees checked values: known names,
//              finite numbers in range, choices from the app's own lists. RemoteGeometry maps a click on the
//              remote's picture (whole picture, or the 4x loupe area) back to the upright camera picture, which is
//              what the camera's tap focus takes. Pure JVM code (org.json), unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.json.JSONObject

/** The area of the upright camera picture (0..1, origin top-left) that a remote frame shows. */
data class FrameRegion(val x0: Float, val y0: Float, val x1: Float, val y1: Float) {
    val w get() = x1 - x0
    val h get() = y1 - y0
    fun header() = String.format(java.util.Locale.US, "%.5f,%.5f,%.5f,%.5f", x0, y0, x1, y1)

    companion object {
        val FULL = FrameRegion(0f, 0f, 1f, 1f)
    }
}

object RemoteGeometry {
    const val LOUPE_SCALE = 4f

    /**
     * The picture area a frame shows: the whole picture (divided by the app's own zoom on cameras that zoom in the
     * app), or the loupe's quarter-each-way area centred on ([lx], [ly]), kept inside the picture.
     */
    fun frameRegion(softwareZoom: Float, loupe: Boolean, lx: Float, ly: Float): FrameRegion {
        val scale = softwareZoom.coerceAtLeast(1f) * (if (loupe) LOUPE_SCALE else 1f)
        val half = 0.5f / scale
        val cx = (if (loupe) lx else 0.5f).coerceIn(half, 1f - half)
        val cy = (if (loupe) ly else 0.5f).coerceIn(half, 1f - half)
        return FrameRegion(cx - half, cy - half, cx + half, cy + half)
    }

    /** A click at ([u], [v]) on a frame showing [r] → the spot in the whole upright picture, both 0..1. */
    fun toPicture(u: Float, v: Float, r: FrameRegion): Pair<Float, Float> =
        Pair((r.x0 + u.coerceIn(0f, 1f) * r.w).coerceIn(0f, 1f), (r.y0 + v.coerceIn(0f, 1f) * r.h).coerceIn(0f, 1f))
}

/** A refused command: [code] is machine-readable and goes back to the page with the message. */
class CommandError(val code: String, message: String) : Exception(message)

sealed class RemoteCommand {
    /** Shutter press. [expectRunning], when sent, is what the page showed: a press meant to start does nothing if
     *  something is already running (and the other way round), so a repeated or late click cannot flip it back. */
    data class Shutter(val expectRunning: Boolean?) : RemoteCommand()
    object CancelTimer : RemoteCommand()
    data class Mode(val mode: ShootMode) : RemoteCommand()
    data class Timer(val seconds: Int) : RemoteCommand()
    data class Zoom(val value: Float) : RemoteCommand()
    /** Fine focus step: −1 = nearer, +1 = further (the app's − and + buttons). */
    data class FocusStep(val direction: Int) : RemoteCommand()
    object FocusInfinity : RemoteCommand()
    /** Manual focus position on the app's square-root slider, 0 = infinity … 1 = closest. */
    data class FocusPosition(val position: Float) : RemoteCommand()
    object AfCentre : RemoteCommand()
    object AllAuto : RemoteCommand()
    object Unlock : RemoteCommand()
    /** Tap focus at ([u], [v]) on the frame the page was showing, which covered [region]. */
    data class Tap(val u: Float, val v: Float, val region: FrameRegion) : RemoteCommand()
    data class Ev(val index: Int) : RemoteCommand()
    data class AeLock(val locked: Boolean) : RemoteCommand()
    data class WbLock(val locked: Boolean) : RemoteCommand()
    data class RepeatRun(val start: Boolean) : RemoteCommand()
    /** Repeat settings; null fields stay as they are. */
    data class RepeatSettings(val every: Int?, val shots: Int?, val minutes: Int?, val battery: Int?,
                              val timelapse: Boolean?, val trails: Boolean?, val on: Boolean? = null) : RemoteCommand()
    data class Trigger(val sensitivity: TriggerSensitivity) : RemoteCommand()
    data class Armed(val armed: Boolean) : RemoteCommand()
    /** The remote's own loupe (the phone's screen is not changed): on/off and its centre in the upright picture. */
    data class Loupe(val on: Boolean, val x: Float, val y: Float) : RemoteCommand()

    /** Short form for the log (no free text from the browser is ever logged). */
    fun logName(): String = when (this) {
        is Shutter -> "shutter"; CancelTimer -> "cancelTimer"; is Mode -> "mode"; is Timer -> "timer"; is Zoom -> "zoom"
        is FocusStep -> "focusStep"; FocusInfinity -> "focusInfinity"; is FocusPosition -> "focusPosition"
        AfCentre -> "afCentre"; AllAuto -> "allAuto"; Unlock -> "unlock"; is Tap -> "tap"; is Ev -> "ev"
        is AeLock -> "aeLock"; is WbLock -> "wbLock"; is RepeatRun -> "repeat"; is RepeatSettings -> "repeatSettings"
        is Trigger -> "trigger"; is Armed -> "armed"; is Loupe -> "loupe"
    }

    companion object {
        /** Stop-after choices offered on the phone's Repeat card. */
        val REPEAT_SHOTS = listOf(0, 10, 30, 100, 300)
        val REPEAT_MINUTES = listOf(0, 10, 30, 60, 120)

        fun parse(text: String): RemoteCommand {
            val o = try { JSONObject(text) } catch (e: Exception) { throw CommandError("BAD_JSON", "not a JSON object") }
            val cmd = o.optString("cmd", "")
            return when (cmd) {
                "shutter" -> Shutter(if (o.has("expectRunning")) bool(o, "expectRunning") else null)
                "cancelTimer" -> CancelTimer
                "mode" -> Mode(enumOf<ShootMode>(o, "value"))
                "timer" -> Timer(int(o, "value").also { if (it !in CameraSettings.TIMER_CHOICES) bad("value", "not a timer choice") })
                "zoom" -> Zoom(num(o, "value", 1.0, 100.0).toFloat())
                "focusStep" -> FocusStep(int(o, "value").also { if (it != -1 && it != 1) bad("value", "must be -1 or 1") })
                "focusInfinity" -> FocusInfinity
                "focusPosition" -> FocusPosition(num(o, "value", 0.0, 1.0).toFloat())
                "afCentre" -> AfCentre
                "allAuto" -> AllAuto
                "unlock" -> Unlock
                "tap" -> {
                    val r = o.optJSONArray("region")?.let { a ->
                        if (a.length() != 4) bad("region", "needs 4 numbers")
                        val v = (0 until 4).map { i -> a.optDouble(i, Double.NaN).also { d -> if (!d.isFinite() || d < 0 || d > 1) bad("region", "out of range") } }
                        FrameRegion(v[0].toFloat(), v[1].toFloat(), v[2].toFloat(), v[3].toFloat())
                    } ?: FrameRegion.FULL
                    if (r.x1 <= r.x0 || r.y1 <= r.y0) bad("region", "empty")
                    Tap(num(o, "x", 0.0, 1.0).toFloat(), num(o, "y", 0.0, 1.0).toFloat(), r)
                }
                "ev" -> Ev(int(o, "value").also { if (it !in -100..100) bad("value", "out of range") })
                "aeLock" -> AeLock(bool(o, "value"))
                "wbLock" -> WbLock(bool(o, "value"))
                "repeat" -> RepeatRun(bool(o, "start"))
                "repeatSettings" -> RepeatSettings(
                    every = optChoice(o, "every", RepeatPlan.EVERY_CHOICES),
                    shots = optChoice(o, "shots", REPEAT_SHOTS),
                    minutes = optChoice(o, "minutes", REPEAT_MINUTES),
                    battery = optChoice(o, "battery", RepeatPlan.BATTERY_CHOICES),
                    timelapse = if (o.has("timelapse")) bool(o, "timelapse") else null,
                    trails = if (o.has("trails")) bool(o, "trails") else null,
                    on = if (o.has("on")) bool(o, "on") else null,
                )
                "trigger" -> Trigger(enumOf<TriggerSensitivity>(o, "value"))
                "armed" -> Armed(bool(o, "value"))
                "loupe" -> Loupe(bool(o, "on"), if (o.has("x")) num(o, "x", 0.0, 1.0).toFloat() else 0.5f,
                    if (o.has("y")) num(o, "y", 0.0, 1.0).toFloat() else 0.5f)
                "" -> throw CommandError("NO_COMMAND", "cmd missing")
                else -> throw CommandError("UNKNOWN_COMMAND", "unknown command")
            }
        }

        private fun bad(field: String, why: String): Nothing = throw CommandError("BAD_VALUE", "$field: $why")

        private fun num(o: JSONObject, k: String, lo: Double, hi: Double): Double {
            val v = o.opt(k) as? Number ?: bad(k, "number needed")
            val d = v.toDouble()
            if (!d.isFinite() || d < lo || d > hi) bad(k, "out of range")
            return d
        }

        private fun int(o: JSONObject, k: String): Int {
            val v = o.opt(k) as? Number ?: bad(k, "number needed")
            val d = v.toDouble()
            if (!d.isFinite() || d != Math.rint(d) || d < Int.MIN_VALUE || d > Int.MAX_VALUE) bad(k, "whole number needed")
            return d.toInt()
        }

        private fun bool(o: JSONObject, k: String): Boolean = o.opt(k) as? Boolean ?: bad(k, "true or false needed")

        private fun optChoice(o: JSONObject, k: String, choices: List<Int>): Int? =
            if (!o.has(k)) null else int(o, k).also { if (it !in choices) bad(k, "not one of the choices") }

        private inline fun <reified E : Enum<E>> enumOf(o: JSONObject, k: String): E {
            val s = o.opt(k) as? String ?: bad(k, "name needed")
            return enumValues<E>().firstOrNull { it.name == s } ?: bad(k, "unknown choice")
        }
    }
}
