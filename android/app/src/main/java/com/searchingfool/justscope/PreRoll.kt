// File: android/app/src/main/java/com/searchingfool/justscope/PreRoll.kt
// Description: Video pre-roll ("recording just before you press", release plan J11, Design/Pre-Capture.md), counterpart of the
//              iPhone's PreRoll.swift. PreRollRules: the same choices (off, 5, 10, 20, 30 s), ring trim, save plan and
//              disarm rules as the iPhone, tested in PreRollTest. EncodedRing: the encoder's output kept in memory as
//              groups of frames, each starting with a key frame (the iPhone's 1-second segments): before the press only the
//              last N seconds, at the press the groups the plan needs are handed over for writing. PreCaptureBest: the
//              photo side ("Sharpest from before the press"). Pure JVM code.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)
// Created: 2026-12-30

package com.searchingfool.justscope

object PreRollRules {
    /** Offered lengths in seconds; 0 = off (the default). */
    val CHOICES = listOf(0, 5, 10, 20, 30)
    /** The longest length offered, set from the heat and battery measurement (Design/Pre-Capture.md, section 4). */
    const val OFFERED_MAXIMUM = 30
    /** Key frame interval (seconds): a group of frames is about this long, so the clip starts at most this early. */
    const val SEGMENT_S = 1.0
    /** Safety cap on what the ring may hold in memory (bytes). */
    const val MAXIMUM_RING_BYTES = 120 * 1_048_576
    /** Battery at or below this (not charging) disarms pre-roll until the user chooses a length again. */
    const val BATTERY_FLOOR_PERCENT = 15
    /** Bit rate of the pre-roll encoder: a 30 s ring stays near 45 MB of memory. */
    const val BIT_RATE = 12_000_000

    val offered get() = CHOICES.filter { it <= OFFERED_MAXIMUM }

    fun rounded(seconds: Int): Int {
        val c = seconds.coerceIn(0, OFFERED_MAXIMUM)
        return offered.minByOrNull { kotlin.math.abs(it - c) } ?: 0
    }

    data class Segment(val start: Double, val duration: Double, val bytes: Int) {
        val end get() = start + duration
    }

    /** Oldest segments to drop so the ring still covers [keep] seconds before [now] (at most one segment extra), and stays
     *  under [maximumBytes]. The newest segment is never dropped. Same rule as the iPhone's PreRollRules.dropCount. */
    fun dropCount(ring: List<Segment>, keep: Double, now: Double, maximumBytes: Int = MAXIMUM_RING_BYTES): Int {
        var drop = 0
        while (ring.size - drop >= 2 && now - ring[drop + 1].start >= keep) drop++
        var bytes = ring.drop(drop).sumOf { it.bytes.toLong() }
        while (ring.size - drop >= 2 && bytes > maximumBytes) { bytes -= ring[drop].bytes; drop++ }
        return drop
    }

    data class SavePlan(val firstSegment: Int, val keptStart: Double, val trimStart: Double, val preRollSeconds: Double)

    /** Which segments to keep at a press and where the clip starts (oldest first). */
    fun savePlan(ring: List<Segment>, press: Double, preRoll: Double): SavePlan {
        val oldest = ring.firstOrNull() ?: return SavePlan(0, press, press, 0.0)
        val wanted = press - preRoll
        val first = ring.indexOfLast { it.start <= wanted + 0.0005 }.coerceAtLeast(0)
        val start = maxOf(wanted, oldest.start, ring[first].start)
        return SavePlan(first, ring[first].start, start, maxOf(0.0, press - start))
    }

    /**
     * Android writes whole groups of frames (MediaMuxer has no edit list): the saved clip starts at the plan's group, up to
     * one group before the asked time. The pre-roll it actually holds.
     */
    fun androidPreRollSeconds(plan: SavePlan, press: Double): Double = maxOf(0.0, press - plan.keptStart)

    fun expectedSeconds(plan: SavePlan, lastFrame: Double): Double = maxOf(0.0, lastFrame - plan.trimStart)

    enum class Heat(val label: String) { NOMINAL("nominal"), FAIR("fair"), SERIOUS("serious"), CRITICAL("critical") }

    enum class DisarmReason { BATTERY, HEAT }

    fun disarmReason(batteryPercent: Int?, charging: Boolean, heat: Heat): DisarmReason? = when {
        heat >= Heat.SERIOUS -> DisarmReason.HEAT
        batteryPercent != null && batteryPercent <= BATTERY_FLOOR_PERCENT && !charging -> DisarmReason.BATTERY
        else -> null
    }

    /** PowerManager thermal status (0 none .. 6 shutdown) on the same scale as the iPhone's thermal states. */
    fun heat(thermalStatus: Int): Heat = when {
        thermalStatus >= 4 -> Heat.CRITICAL   // CRITICAL, EMERGENCY, SHUTDOWN
        thermalStatus >= 3 -> Heat.SERIOUS    // SEVERE
        thermalStatus >= 1 -> Heat.FAIR       // LIGHT, MODERATE
        else -> Heat.NOMINAL
    }

    fun ringBytes(seconds: Int, bitsPerSecond: Double): Long = ((seconds + SEGMENT_S) * bitsPerSecond / 8).toLong()
}

/** One encoded frame (the encoder's output buffer copied out). [ptsUs]: presentation time in microseconds. */
class EncodedSample(val data: ByteArray, val ptsUs: Long, val key: Boolean, val flags: Int)

/**
 * The encoder's output while pre-roll is armed (one thread writes, any thread reads under the lock). Groups start at key
 * frames; frames before the first key frame are dropped. After [press] nothing is kept here: the caller writes on.
 */
class EncodedRing(private val keepSeconds: Double) {
    private val groups = ArrayDeque<MutableList<EncodedSample>>()
    var pressed = false
        private set
    private var lastPtsUs = 0L

    private fun segments(): List<PreRollRules.Segment> = groups.mapIndexed { i, g ->
        val start = g.first().ptsUs / 1e6
        val end = if (i + 1 < groups.size) groups.elementAt(i + 1).first().ptsUs / 1e6 else g.last().ptsUs / 1e6 + 1.0 / 30
        PreRollRules.Segment(start, end - start, g.sumOf { it.data.size })
    }

    /** Adds a frame; returns how many groups were dropped. Ignored after the press. */
    @Synchronized fun add(s: EncodedSample): Int {
        if (pressed) return 0
        lastPtsUs = maxOf(lastPtsUs, s.ptsUs)
        if (s.key) groups.addLast(mutableListOf(s)) else groups.lastOrNull()?.add(s) ?: return 0
        val drop = PreRollRules.dropCount(segments(), keepSeconds, s.ptsUs / 1e6)
        repeat(drop) { groups.removeFirst() }
        return drop
    }

    /** Seconds and bytes held, and groups (for the log and the measurement). */
    @Synchronized fun held(): Triple<Double, Long, Int> {
        if (groups.isEmpty()) return Triple(0.0, 0, 0)
        val secs = (groups.last().last().ptsUs - groups.first().first().ptsUs) / 1e6
        return Triple(maxOf(0.0, secs), groups.sumOf { g -> g.sumOf { it.data.size.toLong() } }, groups.size)
    }

    /** The press at [pressUs] (the newest frame's time, or the camera clock): the plan and the frames to write, oldest first. */
    @Synchronized fun press(pressUs: Long = lastPtsUs): Pair<PreRollRules.SavePlan, List<EncodedSample>> {
        val plan = PreRollRules.savePlan(segments(), pressUs / 1e6, keepSeconds)
        val kept = groups.drop(plan.firstSegment).flatten()
        groups.clear()
        pressed = true
        return plan to kept
    }

    /** Back to collecting (after the clip was closed): a new ring starts at the next key frame. */
    @Synchronized fun rearm() { groups.clear(); pressed = false }
}

/** "Sharpest from before the press" (J11), as on the iPhone. */
object PreCaptureBest {
    const val WINDOW_S = 1f

    /** Index of the sharpest (ties: the latest, nearest the press), or null. */
    fun sharpest(scores: List<Double>): Int? {
        if (scores.isEmpty()) return null
        var best = 0
        for (i in scores.indices) if (scores[i] >= scores[best]) best = i
        return best
    }

    class Tally {
        var compared = 0; private set
        var beforeSharper = 0; private set
        fun add(before: Double, atPress: Double?) {
            if (atPress == null) return
            compared++
            if (before > atPress) beforeSharper++
        }
        val line get() = if (compared == 0) "no comparisons yet"
            else "before-press frame sharper in $beforeSharper of $compared presses (${Math.round(beforeSharper * 100.0 / compared)}%)"
    }
}
