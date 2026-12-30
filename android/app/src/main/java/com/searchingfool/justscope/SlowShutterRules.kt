// File: android/app/src/main/java/com/searchingfool/justscope/SlowShutterRules.kt
// Description: The rules for a slow shutter with a smooth live view (J3, Design/Slow-Shutter.md) and shutter priority with
//              Auto ISO (J14, Design/Shutter-Priority.md); the Android port of DigiScope/SlowShutterRules.swift, same
//              numbers and log wording ([SLOW_SHUTTER], [AUTO_ISO]). Pure Kotlin, JVM-tested in SlowShutterRulesTest:
//              - the live view never runs slower than 1/15 s; a slower photo shutter is matched by a higher live ISO;
//              - the press takes the photo shutter once (a still request), or beyond the camera's longest shutter a
//                Long exposure of n frames at that longest, averaged, each frame's ISO raised to keep the brightness;
//              - Auto ISO: the ISO that brings the metered offset to zero within the ceiling, with a dead band and a
//                step limit; the ISO ceiling and Slowest (auto shutter limit) lists;
//              - Android only: the choice between Android 16's shutter-priority AE mode and the app's own loop, the
//                full-screen drag's readout note, and the press / delivery log lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.roundToLong

object SlowShutterRules {
    /** The live view's slowest shutter (operator 2026-12-30): longer frames make it a slide show. */
    const val LIVE_SLOWEST = 1.0 / 15
    /** The longest shutter offered; beyond the camera's own longest it is a Long exposure. */
    const val LONGEST_OFFERED = 30.0
    /** Stops beyond 1 s, 1/3 stop apart (seconds). */
    val LONG_STOPS: List<Double> = listOf(1.3, 1.6, 2.0, 2.5, 3.2, 4.0, 5.0, 6.0, 8.0, 10.0, 13.0, 15.0, 20.0, 25.0, 30.0)
    /** A delivered photo within this fraction of the asked shutter "kept" it. */
    const val KEPT_TOLERANCE = 0.03

    private fun log2(x: Double) = ln(x) / ln(2.0)

    // ---- Live view ----

    data class Live(
        val duration: Double,
        val iso: Double,
        /** The live view is darker than the photo by this many stops (the ISO range stopped it); 0 normally. */
        val darkerStops: Double,
        /** True when the photo's shutter is slower than the live view's. */
        val split: Boolean,
    )

    /**
     * The live view's exposure for a photo shutter [photoDuration] at [photoISO]: the same when it is 1/15 s or faster,
     * else 1/15 s at an ISO raised by the same stops, within the camera's ISO range.
     */
    fun live(photoDuration: Double, photoISO: Double, minISO: Double, maxISO: Double): Live {
        if (photoDuration <= LIVE_SLOWEST * 1.001) return Live(photoDuration, photoISO, 0.0, false)
        val wanted = photoISO * photoDuration / LIVE_SLOWEST
        val iso = min(maxISO, max(minISO, wanted))
        return Live(LIVE_SLOWEST, iso, max(0.0, log2(wanted / iso)), true)
    }

    // ---- The press ----

    sealed class Still {
        /** The camera's own exposure is the photo's (1/15 s or faster). */
        object LiveExposure : Still()
        /** One still request at this shutter and ISO. */
        data class Single(val duration: Double, val iso: Double) : Still()
        /**
         * A Long exposure: [frames] at [frameDuration], each at [iso], averaged; [darkerStops] > 0 when the ISO range
         * stopped the match.
         */
        data class Stack(val frames: Int, val frameDuration: Double, val iso: Double, val darkerStops: Double) : Still()

        val name: String get() = when (this) {
            is LiveExposure -> "live"
            is Single -> "single"
            is Stack -> "long exposure"
        }
    }

    /** How a press takes a photo at [duration], [iso] on a camera whose longest shutter is [deviceMax]. */
    fun still(duration: Double, iso: Double, deviceMax: Double, minISO: Double, maxISO: Double): Still {
        if (duration <= LIVE_SLOWEST * 1.001) return Still.LiveExposure
        if (deviceMax <= 0 || duration <= deviceMax * 1.001)
            return Still.Single(min(duration, if (deviceMax > 0) deviceMax else duration), min(maxISO, max(minISO, iso)))
        val n = stackFrames(duration, deviceMax)
        // Averaged frames: each frame alone must have the photo's brightness (ISO × shutter), so its ISO rises by
        // S / deviceMax; the n frames together gather the light of n × deviceMax ≥ S seconds.
        val wanted = iso * duration / deviceMax
        val frameISO = min(maxISO, max(minISO, wanted))
        return Still.Stack(n, deviceMax, frameISO, max(0.0, log2(wanted / frameISO)))
    }

    /** Frames of [frame] seconds that make at least [total] seconds (a hair over a whole number does not add a frame). */
    fun stackFrames(total: Double, frame: Double): Int {
        if (frame <= 0 || total <= 0) return 1
        return max(1, ceil(total / frame - 0.001).toInt())
    }

    /** True when the delivered exposure kept the asked one. */
    fun kept(asked: Double, delivered: Double): Boolean = asked > 0 && abs(delivered - asked) <= asked * KEPT_TOLERANCE

    // ---- Shutter stops ----

    /**
     * The manual shutter stops offered: the 1/3-stop list up to 1 s, then the long stops up to [LONGEST_OFFERED]; within
     * the camera's fastest, and ([longExposure] false) no slower than its longest.
     */
    fun photoStops(base: List<Double>, minDuration: Double, deviceMax: Double, longExposure: Boolean): List<Double> {
        val last = base.lastOrNull() ?: 0.0
        val all = base + LONG_STOPS.filter { it > last * 1.001 }
        val slowest = if (longExposure) LONGEST_OFFERED else deviceMax
        return all.filter { it >= minDuration * 0.999 && it <= slowest * 1.001 }
    }

    // ---- Auto ISO (shutter priority) ----

    /** ISO ceilings offered (null = Max, the camera's highest); the default. */
    val ISO_CEILINGS: List<Double?> = listOf(400.0, 800.0, 1600.0, 3200.0, null)
    val DEFAULT_CEILING: Double? = 1600.0
    /** The loop's tick (s), dead band and largest step (EV). */
    const val AUTO_ISO_INTERVAL = 0.5
    const val AUTO_ISO_DEAD_BAND = 1.0 / 6
    const val AUTO_ISO_MAX_STEP = 1.5

    /** The ceiling as saved in the camera settings (0 = Max); the settings' choices in the order shown. */
    const val CEILING_MAX_SETTING = 0
    val CEILING_SETTINGS: List<Int> = ISO_CEILINGS.map { it?.roundToInt() ?: CEILING_MAX_SETTING }
    val DEFAULT_CEILING_SETTING: Int = DEFAULT_CEILING?.roundToInt() ?: CEILING_MAX_SETTING
    fun ceilingOf(setting: Int): Double? = if (setting <= 0) null else setting.toDouble()

    data class AutoISO(
        val photoISO: Double,
        val liveISO: Double,
        /** The photo is darker (> 0) or brighter (< 0) than metered by this many stops (ceiling or lowest ISO). */
        val shortStops: Double,
        val correction: Double,
    )

    /**
     * The next ISO from the metered offset (EV, positive = brighter than the target), or null inside the dead band.
     * [liveISO]/[liveDuration]: what the live view runs at now; [photoDuration]: the user's shutter.
     */
    fun autoISO(offset: Double, liveISO: Double, liveDuration: Double, photoDuration: Double,
                ceiling: Double?, minISO: Double, maxISO: Double): AutoISO? {
        if (!offset.isFinite() || liveISO <= 0 || liveDuration <= 0 || photoDuration <= 0) return null
        val c = -offset
        if (abs(c) < AUTO_ISO_DEAD_BAND) return null
        val step = min(AUTO_ISO_MAX_STEP, max(-AUTO_ISO_MAX_STEP, c))
        val product = liveISO * liveDuration * 2.0.pow(step)
        val top = min(maxISO, ceiling ?: maxISO)
        val photoISO = min(max(minISO, top), max(minISO, product / photoDuration))
        val live = min(maxISO, max(minISO, photoISO * photoDuration / liveDuration))
        return AutoISO(photoISO, live, log2(product / (photoISO * photoDuration)), step)
    }

    /** The metered offset from a live frame's mean luma (0...1, gamma-encoded): Android without a priority mode. */
    fun offsetFromLuma(meanY: Double): Double {
        val linear = max(1e-4, min(1.0, meanY)).pow(2.2)
        return min(4.0, max(-4.0, log2(linear / 0.18)))
    }

    /** Auto exposure's longest shutter (Slowest): null = Any, then 1/15 … 1/2000 s. */
    val SLOWEST_CHOICES: List<Double?> = listOf(null, 1.0 / 15, 1.0 / 30, 1.0 / 60, 1.0 / 125, 1.0 / 250, 1.0 / 500, 1.0 / 1000, 1.0 / 2000)
    /** The same in nanoseconds as the camera settings keep it (0 = Any). */
    val SLOWEST_CHOICES_NS: List<Long> = SLOWEST_CHOICES.map { s -> s?.let { (it * 1e9).roundToLong() } ?: 0L }

    // ---- Android 16 shutter priority (CONTROL_AE_PRIORITY_MODE) ----

    /** CameraMetadata.CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY (API 36). */
    const val PRIORITY_MODE_EXPOSURE_TIME = 2
    /** Android 16 (Build.VERSION_CODES.BAKLAVA): the first with CONTROL_AE_PRIORITY_MODE. */
    const val PRIORITY_MODE_API = 36

    enum class AutoIsoPath(val text: String) { APP_LOOP("app loop"), PRIORITY_MODE("Android priority mode") }

    /**
     * Which path ISO Auto takes: the camera's own shutter-priority AE where CONTROL_AE_AVAILABLE_PRIORITY_MODES offers it
     * on API 36+, else the app's loop.
     */
    fun autoIsoPath(availablePriorityModes: IntArray?, sdk: Int): AutoIsoPath =
        if (sdk >= PRIORITY_MODE_API && availablePriorityModes?.contains(PRIORITY_MODE_EXPOSURE_TIME) == true) AutoIsoPath.PRIORITY_MODE
        else AutoIsoPath.APP_LOOP

    /**
     * The photo ISO the priority mode's live ISO stands for ([liveISO] at [liveDuration], the photo at [photoDuration]),
     * and whether it is above the ceiling (then the app loop takes over).
     */
    fun priorityPhotoISO(liveISO: Double, liveDuration: Double, photoDuration: Double): Double =
        if (photoDuration <= 0) liveISO else liveISO * liveDuration / photoDuration

    fun overCeiling(photoISO: Double, ceiling: Double?, maxISO: Double): Boolean = photoISO > min(maxISO, ceiling ?: maxISO) * 1.01

    // ---- The full-screen drag's readout note ----

    sealed class DragNote {
        object None : DragNote()
        /** "photo 1 s · live view 1/15 s". */
        data class Split(val photo: Double, val live: Double) : DragNote()
        /** "Long exposure 8 × 1 s". */
        data class LongExposure(val frames: Int, val frameDuration: Double) : DragNote()
    }

    fun dragNote(seconds: Double, deviceMax: Double): DragNote = when {
        seconds <= LIVE_SLOWEST * 1.001 -> DragNote.None
        deviceMax > 0 && seconds > deviceMax * 1.001 -> DragNote.LongExposure(stackFrames(seconds, deviceMax), deviceMax)
        else -> DragNote.Split(seconds, LIVE_SLOWEST)
    }

    // ---- Texts (numbers only) and log lines ----

    /** "1/500", "0.5", "8" (seconds, without the unit). */
    fun secondsText(s: Double): String {
        if (s <= 0) return "–"
        if (s < 0.3) return "1/${(1 / s).roundToInt()}"
        val text = String.format(Locale.US, "%.1f", s)
        return if (text.endsWith(".0")) text.dropLast(2) else text
    }

    fun ceilingText(c: Double?): String = c?.let { it.toInt().toString() } ?: "Max"

    fun liveLine(photoDuration: Double, photoISO: Double, live: Live): String =
        String.format(Locale.US, "[SLOW_SHUTTER] live view %s s ISO %.0f for photo %s s ISO %.0f%s",
            secondsText(live.duration), live.iso, secondsText(photoDuration), photoISO,
            if (live.darkerStops > 0.05) String.format(Locale.US, " (live view %.1f stops darker: ISO range)", live.darkerStops) else "")

    fun autoISOLine(a: AutoISO, offset: Double, liveDuration: Double, photoDuration: Double, ceiling: Double?, path: String): String =
        String.format(Locale.US, "[AUTO_ISO] metered %+.2f EV, step %+.2f EV: photo %s s ISO %.0f, live %s s ISO %.0f, ceiling %s, short %+.2f stops (%s)",
            offset, a.correction, secondsText(photoDuration), a.photoISO, secondsText(liveDuration), a.liveISO,
            ceilingText(ceiling), a.shortStops, path)

    /** The press: what is asked of the camera (Android: a separate still CaptureRequest, or a Long exposure). */
    fun pressLine(asked: Double, askedISO: Double, plan: Still, live: Live): String = when (plan) {
        is Still.LiveExposure -> String.format(Locale.US, "[SLOW_SHUTTER] press: photo %s s ISO %.0f is the live view's own exposure",
            secondsText(asked), askedISO)
        is Still.Single -> String.format(Locale.US,
            "[SLOW_SHUTTER] press: photo %s s ISO %.0f asked as one still request (TEMPLATE_STILL_CAPTURE, AE off) at %s s ISO %.0f; live view stays %s s ISO %.0f",
            secondsText(asked), askedISO, secondsText(plan.duration), plan.iso, secondsText(live.duration), live.iso)
        is Still.Stack -> String.format(Locale.US,
            "[SLOW_SHUTTER] press: photo %s s ISO %.0f asked as a Long exposure of %d × %s s at ISO %.0f each (averaged, total %s s)%s; live view stays %s s ISO %.0f",
            secondsText(asked), askedISO, plan.frames, secondsText(plan.frameDuration), plan.iso,
            secondsText(plan.frames * plan.frameDuration),
            if (plan.darkerStops > 0.05) String.format(Locale.US, ", %.1f stops darker: ISO range", plan.darkerStops) else "",
            secondsText(live.duration), live.iso)
    }

    /** The delivery: the CaptureResult's exposure time and sensitivity against what was asked, "kept" or "CLAMPED". */
    fun deliveredLine(askedS: Double, askedISO: Double, gotS: Double?, gotISO: Int?, frame: String = ""): String {
        val ok = gotS != null && kept(askedS, gotS) && (gotISO == null || kept(askedISO, gotISO.toDouble()) || abs(gotISO - askedISO) <= 1.0)
        return String.format(Locale.US, "[SLOW_SHUTTER] delivered%s %s s ISO %s for asked %s s ISO %.0f: %s",
            frame, gotS?.let { secondsText(it) } ?: "?", gotISO?.toString() ?: "?", secondsText(askedS), askedISO,
            if (ok) "kept" else "CLAMPED")
    }
}
