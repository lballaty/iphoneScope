// File: android/app/src/main/java/com/searchingfool/justscope/DriftArrow.kt
// Description: The drift arrow's rules, a port of the iPhone's DigiScope/DriftArrow.swift and of PictureDrift
//              (DigiScope/ImageMotionMeter.swift), Design/Night-and-Astro.md section 8. From the picture-movement
//              meter's steady drift (PictureDrift: time-weighted mean velocity over 5 s) it decides whether the arrow
//              shows, which way it points on the upright picture, and the time until the subject leaves the view.
//                - The arrow shows only for a steady drift: at least `minimumSpeed`, above the tremor floor (a share
//                  of the checks' scatter), and agreeing with the readings about 5 and 11 s earlier (direction within
//                  `maximumTurn`, speed within a factor `maximumSpeedRatio`).
//                - Time to leave: the subject is taken to have been centred when the measurement last (re)started; the
//                  field is the photo's rectangle, cut by the eyepiece's image circle when one is seen. When that time
//                  has run out the badge says to re-centre.
//                - Hides beyond `showWithin` (`hideBeyond` once shown).
//              Pure Kotlin (no android.*), so DriftArrowTest checks every rule on the JVM. DriftArrowLog writes the
//              always-on log lines with the iPhone's wording.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.json.JSONObject
import java.util.Locale
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** Swift's `rounded()` (to nearest, halves away from zero); kotlin.math.round rounds halves to even. */
private fun swiftRounded(d: Double): Double = if (d >= 0) floor(d + 0.5) else -floor(-d + 0.5)

/**
 * What the badge shows: on the wire in the remote state (names `degrees` and `leavesIn`: don't rename).
 * degrees: where the subject is heading on the upright picture, clockwise from "right" (0 right, 90 down, 180 left,
 * 270 up), in steps of DriftArrow.degreeStep. leavesIn: seconds until it leaves the view, rounded as shown (whole
 * seconds under 2 min, whole minutes above); 0: the time has run out (re-centre).
 */
data class DriftArrowReading(val degrees: Int, val leavesIn: Int) {
    fun toJson(): JSONObject = JSONObject().put("degrees", degrees).put("leavesIn", leavesIn)

    companion object {
        fun fromJson(o: JSONObject?): DriftArrowReading? {
            if (o == null || !o.has("degrees") || !o.has("leavesIn")) return null
            return try {
                DriftArrowReading(o.getInt("degrees"), o.getInt("leavesIn"))
            } catch (e: Exception) {
                null
            }
        }
    }
}

object DriftArrow {
    /** Slower than this (photo px/s) counts as still: no arrow. */
    const val minimumSpeed: Float = 2.0f
    /** The tremor floor: a reading must also be at least this share of its checks' scatter (PictureDrift.Reading.spread). */
    const val spreadShare: Float = 0.2f
    /** The earlier readings compared with: about this many seconds before, the nearest within `compareTolerance`. */
    val compareAfter: List<Double> = listOf(5.0, 11.0)
    const val compareTolerance: Double = 1.5
    /** History kept (seconds). */
    const val historySeconds: Double = 14.0
    /** Readings that far apart agree when their directions differ by no more than this (degrees) and their speeds by
     *  no more than this factor. */
    const val maximumTurn: Double = 30.0
    const val maximumSpeedRatio: Float = 2.0f
    /** Shown while the subject would reach the edge from the centre within this many seconds; once shown, until it
     *  would take longer than `hideBeyond`. */
    const val showWithin: Double = 1800.0
    const val hideBeyond: Double = 2400.0
    /** Disagreeing readings in a row before a shown arrow hides. */
    const val missesToHide: Int = 2
    /** The arrow turns in these steps (degrees). */
    const val degreeStep: Int = 5
    /** Under this many seconds the time is shown in seconds, above it in minutes. */
    const val secondsShownBelow: Int = 120

    /** The eyepiece's image circle: centre as a fraction of width and height, radius as a fraction of the height. */
    data class Circle(val centreX: Double, val centreY: Double, val radius: Double)

    /** The view through the scope, in the upright photo's pixels, cut by the image circle when one is seen. */
    data class Field(val width: Double, val height: Double, val circle: Circle? = null)

    /** Why the arrow is not shown (the log says which). */
    sealed class Hidden {
        /** No drift reading: too little detail, a bump, a gap in the frames, or under 2 s of checks. */
        data object NotMeasured : Hidden()
        /** Moving, but no reading from about 5 s earlier to confirm the direction yet. */
        data class Confirming(val speed: Float) : Hidden()
        /** The reading now and the earlier ones disagree. */
        data class Unsteady(val turn: Int, val speedRatio: Float) : Hidden()
        /** Slower than minimumSpeed. */
        data class Still(val speed: Float) : Hidden()
        /** Slower than the tremor floor. */
        data class Trembling(val speed: Float, val floor: Float) : Hidden()
        /** Steady, but the subject would take longer than the limit to reach the edge. */
        data class Slow(val seconds: Int) : Hidden()

        val kind: String
            get() = when (this) {
                NotMeasured -> "not measured"
                is Confirming -> "confirming"
                is Unsteady -> "unsteady"
                is Still -> "still"
                is Trembling -> "trembling"
                is Slow -> "slow"
            }

        val logText: String
            get() = when (this) {
                NotMeasured ->
                    "not measured (too little detail, a bump or a gap in the frames, or under 2 s of picture checks)"
                is Confirming -> String.format(
                    Locale.US, "confirming the direction (%.1f photo px/s; needs a reading from 5 s earlier)",
                    speed.toDouble()
                )
                is Unsteady -> String.format(
                    Locale.US, "direction not steady (turned %d° or speed x%.1f against 5 and 11 s earlier)",
                    turn, speedRatio.toDouble()
                )
                is Still -> String.format(
                    Locale.US, "still (%.1f photo px/s, under %.1f)", speed.toDouble(), minimumSpeed.toDouble()
                )
                is Trembling -> String.format(
                    Locale.US, "trembling too much to tell (%.1f photo px/s, under the tremor floor %.1f)",
                    speed.toDouble(), floor.toDouble()
                )
                is Slow -> "too slow to show (centre to edge in $seconds s, over ${showWithin.toInt()} s)"
            }
    }

    sealed class Status {
        abstract val reading: DriftArrowReading?

        data class Shown(
            override val reading: DriftArrowReading,
            val speed: Float,
            val fromCentre: Double,
            val elapsed: Double,
        ) : Status()

        data class HiddenStatus(val why: Hidden) : Status() {
            override val reading: DriftArrowReading? get() = null
        }
    }

    /** What the badge's text says. */
    sealed class Label {
        data class Seconds(val seconds: Int) : Label()
        data class Minutes(val minutes: Int) : Label()
        data object Recentre : Label()
    }

    /** Eight directions, for the screen reader (names as on the iPhone; the log prints them). */
    @Suppress("EnumEntryName")
    enum class Compass { right, downRight, down, downLeft, left, upLeft, up, upRight }

    /** Direction of a velocity on the upright picture (x right, y down): degrees clockwise from right, 0..<360,
     *  rounded to degreeStep. */
    fun degrees(x: Float, y: Float): Int {
        var d = atan2(y.toDouble(), x.toDouble()) * 180.0 / Math.PI
        if (d < 0) d += 360.0
        val step = degreeStep.toDouble()
        return (swiftRounded(d / step) * step).toInt() % 360
    }

    /** The smaller angle between two directions (degrees, 0..180). */
    fun turn(a: Double, b: Double): Double {
        val d = abs(a - b) % 360.0
        return if (d > 180.0) 360.0 - d else d
    }

    /** Seconds for a point at the photo's centre, moving at (x, y) photo px/s, to leave the field; null when not moving. */
    fun secondsToLeave(x: Float, y: Float, field: Field): Double? {
        val reading = PictureDrift.Reading(x = x, y = y, seconds = 0.0, checks = 0)
        val rect = reading.secondsToEdge(field.width.toFloat(), field.height.toFloat())
        val c = field.circle ?: return rect
        val cx = c.centreX * field.width
        val cy = c.centreY * field.height
        val r = c.radius * field.height
        val px = field.width / 2 - cx
        val py = field.height / 2 - cy
        val c0 = px * px + py * py - r * r
        val vx = x.toDouble()
        val vy = y.toDouble()
        val a = vx * vx + vy * vy
        // The centre outside the circle, or no movement: the rectangle alone.
        if (!(c0 < 0 && a > 1e-9)) return rect
        val b = 2 * (vx * px + vy * py)
        val t = (-b + sqrt(b * b - 4 * a * c0)) / (2 * a)
        return min(rect ?: Double.POSITIVE_INFINITY, t)
    }

    /** Seconds as the badge shows them (see DriftArrowReading.leavesIn). */
    fun rounded(leavesIn: Double): Int {
        if (!(leavesIn > 0)) return 0
        if (leavesIn < secondsShownBelow.toDouble()) return ceil(leavesIn).toInt()
        return max(secondsShownBelow / 60, swiftRounded(leavesIn / 60).toInt()) * 60
    }

    /** How far the badge moves up while the loupe is on (points/dp), clear of the loupe's position box and the focus
     *  aid badge. */
    fun loupeLift(mapWidth: Double): Double = max(mapWidth * 4 / 3 + 30, 72.0)

    fun label(leavesIn: Int): Label {
        if (leavesIn <= 0) return Label.Recentre
        if (leavesIn < secondsShownBelow) return Label.Seconds(leavesIn)
        return Label.Minutes(leavesIn / 60)
    }

    fun compass(degrees: Int): Compass {
        val i = swiftRounded((((degrees % 360) + 360) % 360).toDouble() / 45).toInt() % 8
        return Compass.entries[i]
    }
}

/**
 * The picture-movement meter's drift average (ImageMotionMeter.swift PictureDrift): the time-weighted mean velocity
 * of the measurable checks in the last `window` seconds. Thread-safe (frame thread adds, any thread reads).
 */
class PictureDrift {
    data class Reading(
        /** Mean velocity, photo pixels per second, upright picture: x to the right, y down. */
        val x: Float,
        val y: Float,
        /** Seconds of measurable checks behind it (up to `window`), and how many checks. */
        val seconds: Double,
        val checks: Int,
        /** How much the checks' velocities scatter about the mean (time-weighted RMS, photo px/s): the tremor. */
        val spread: Float = 0f,
    ) {
        val speed: Float get() = sqrt(x * x + y * y)

        /** Seconds until a point at the picture's centre reaches the edge; null when not drifting. */
        fun secondsToEdge(width: Float, height: Float): Double? {
            val tx = if (abs(x) > 1e-3f) (width / 2f / abs(x)).toDouble() else Double.POSITIVE_INFINITY
            val ty = if (abs(y) > 1e-3f) (height / 2f / abs(y)).toDouble() else Double.POSITIVE_INFINITY
            val t = min(tx, ty)
            return if (t.isFinite()) t else null
        }
    }

    private class Entry(val time: Double, val x: Float, val y: Float, val dt: Double)

    private val list = ArrayList<Entry>()

    /** One picture check: its time (s), velocity (photo px/s, zero when not measurable or on a jump), whether it was
     *  measurable (enough tiles, or a jump) and whether it was a jump (a bump). */
    @Synchronized
    fun add(time: Double, vx: Float, vy: Float, measurable: Boolean, jumped: Boolean) {
        if (!measurable || jumped) {
            list.clear()
            return
        }
        val last = list.lastOrNull()
        if (last != null) {
            val dt = time - last.time
            if (!(dt > 0 && dt <= maximumGap)) {
                list.clear()
                list.add(Entry(time, 0f, 0f, 0.0))
                return
            }
            list.add(Entry(time, vx, vy, dt))
        } else {
            list.add(Entry(time, 0f, 0f, 0.0)) // the start: no interval yet
        }
        list.removeAll { time - it.time > window }
    }

    /** Forget everything (zoom changed, camera restarted). */
    @Synchronized
    fun reset() {
        list.clear()
    }

    /** The current drift, or null when there isn't enough measurement. */
    @Synchronized
    fun reading(): Reading? {
        val used = list.filter { it.dt > 0 }
        val seconds = used.fold(0.0) { acc, e -> acc + e.dt }
        if (seconds < minimumSeconds) return null
        val x = used.fold(0f) { acc, e -> acc + e.x * e.dt.toFloat() } / seconds.toFloat()
        val y = used.fold(0f) { acc, e -> acc + e.y * e.dt.toFloat() } / seconds.toFloat()
        val variance = used.fold(0f) { acc, e ->
            acc + ((e.x - x) * (e.x - x) + (e.y - y) * (e.y - y)) * e.dt.toFloat()
        } / seconds.toFloat()
        return Reading(x = x, y = y, seconds = seconds, checks = used.size, spread = sqrt(variance))
    }

    companion object {
        /** Averaging window (seconds). */
        const val window: Double = 5.0
        /** A reading needs at least this many seconds of measurable checks. */
        const val minimumSeconds: Double = 2.0
        /** A gap longer than this between measurable checks starts again (seconds). */
        const val maximumGap: Double = 1.0
    }
}

/**
 * Fed one drift reading a second, decides what the arrow shows. One instance per camera; used on one thread.
 */
class DriftArrowTracker {
    var shown: DriftArrowReading? = null
        private set

    private class Past(val time: Double, val x: Float, val y: Float)

    private val history = ArrayList<Past>()
    /** When the measurement behind the current readings started (the subject is taken to have been centred then). */
    private var startedAt: Double? = null
    private var misses = 0

    /** Forget everything (zoom changed, camera restarted). */
    fun reset() {
        shown = null
        history.clear()
        startedAt = null
        misses = 0
    }

    fun update(reading: PictureDrift.Reading?, now: Double, field: DriftArrow.Field): DriftArrow.Status {
        val r = reading
        if (r == null) {
            reset()
            return DriftArrow.Status.HiddenStatus(DriftArrow.Hidden.NotMeasured)
        }
        if (startedAt == null) startedAt = now - r.seconds
        history.add(Past(now, r.x, r.y))
        history.removeAll { now - it.time > DriftArrow.historySeconds }
        val speed = r.speed
        if (speed < DriftArrow.minimumSpeed) {
            shown = null
            misses = 0
            return DriftArrow.Status.HiddenStatus(DriftArrow.Hidden.Still(speed))
        }
        val floor = max(DriftArrow.minimumSpeed, DriftArrow.spreadShare * r.spread)
        if (speed < floor) {
            misses += 1
            keptOnce(speed, r, now, field)?.let { return it }
            shown = null
            return DriftArrow.Status.HiddenStatus(DriftArrow.Hidden.Trembling(speed, floor))
        }
        // The readings about 5 and 11 s earlier (windows that do not overlap this one's).
        val earlier = ArrayList<Past>()
        for (lag in DriftArrow.compareAfter) {
            val e = history.filter { abs(now - it.time - lag) <= DriftArrow.compareTolerance }
                .minByOrNull { abs(now - it.time - lag) }
            if (e == null) {
                return if (shown == null) {
                    DriftArrow.Status.HiddenStatus(DriftArrow.Hidden.Confirming(speed))
                } else {
                    keepShown(speed, r, now, field)
                }
            }
            earlier.add(e)
        }
        var turn = 0.0
        var ratio = 1f
        var slowest = Float.POSITIVE_INFINITY
        for (e in earlier) {
            val then = sqrt(e.x * e.x + e.y * e.y)
            slowest = min(slowest, then)
            turn = max(
                turn,
                DriftArrow.turn(
                    atan2(r.y.toDouble(), r.x.toDouble()) * 180.0 / Math.PI,
                    atan2(e.y.toDouble(), e.x.toDouble()) * 180.0 / Math.PI
                )
            )
            ratio = max(ratio, if (then > 0f) max(speed, then) / min(speed, then) else Float.POSITIVE_INFINITY)
        }
        if (!(slowest >= DriftArrow.minimumSpeed && turn <= DriftArrow.maximumTurn &&
                ratio <= DriftArrow.maximumSpeedRatio)
        ) {
            misses += 1
            keptOnce(speed, r, now, field)?.let { return it }
            shown = null
            return DriftArrow.Status.HiddenStatus(
                DriftArrow.Hidden.Unsteady(swiftRounded(turn).toInt(), if (ratio.isFinite()) ratio else 99f)
            )
        }
        misses = 0
        return keepShown(speed, r, now, field)
    }

    /** One odd reading: a shown arrow keeps what it showed; null when it hides. */
    private fun keptOnce(
        speed: Float, r: PictureDrift.Reading, now: Double, field: DriftArrow.Field,
    ): DriftArrow.Status? {
        val s = shown ?: return null
        if (misses >= DriftArrow.missesToHide) return null
        return DriftArrow.Status.Shown(
            s, speed,
            DriftArrow.secondsToLeave(r.x, r.y, field) ?: Double.POSITIVE_INFINITY,
            now - (startedAt ?: now)
        )
    }

    private fun keepShown(
        speed: Float, r: PictureDrift.Reading, now: Double, field: DriftArrow.Field,
    ): DriftArrow.Status {
        val fromCentre = DriftArrow.secondsToLeave(r.x, r.y, field) ?: Double.POSITIVE_INFINITY
        val limit = if (shown == null) DriftArrow.showWithin else DriftArrow.hideBeyond
        if (!(fromCentre <= limit)) {
            shown = null
            return DriftArrow.Status.HiddenStatus(
                DriftArrow.Hidden.Slow(if (fromCentre.isFinite()) swiftRounded(fromCentre).toInt() else Int.MAX_VALUE)
            )
        }
        val elapsed = now - (startedAt ?: now)
        val reading = DriftArrowReading(
            degrees = DriftArrow.degrees(r.x, r.y),
            leavesIn = DriftArrow.rounded(fromCentre - elapsed)
        )
        shown = reading
        return DriftArrow.Status.Shown(reading, speed, fromCentre, elapsed)
    }
}

/**
 * The always-on log lines for the arrow on the camera phone: one line when it appears, hides or the reason it is
 * hidden changes, and while shown a reading every `interval` seconds. Used on one thread.
 */
class DriftArrowLog {
    private var lastKind = ""
    private var lastReadingAt = Double.NEGATIVE_INFINITY

    fun line(status: DriftArrow.Status, now: Double): String? {
        return when (status) {
            is DriftArrow.Status.Shown -> {
                val first = lastKind != "shown"
                lastKind = "shown"
                if (!(first || now - lastReadingAt >= interval)) return null
                lastReadingAt = now
                val r = status.reading
                String.format(
                    Locale.US,
                    "drift arrow: %s heading %d° (%s), %.1f photo px/s, centre to edge %.0f s, %.0f s since the measurement started, %s",
                    if (first) "shown," else "reading:", r.degrees, DriftArrow.compass(r.degrees).name,
                    status.speed.toDouble(), status.fromCentre, status.elapsed,
                    if (r.leavesIn > 0) "leaves view in ${r.leavesIn} s" else "time run out: re-centre"
                )
            }
            is DriftArrow.Status.HiddenStatus -> {
                val why = status.why
                if (why.kind == lastKind) return null
                lastKind = why.kind
                "drift arrow: hidden – ${why.logText}"
            }
        }
    }

    companion object {
        const val interval: Double = 10.0
    }
}
