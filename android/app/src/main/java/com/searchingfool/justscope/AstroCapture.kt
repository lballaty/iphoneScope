// File: android/app/src/main/java/com/searchingfool/justscope/AstroCapture.kt
// Description: The picture work of the astro shooting flows that CameraController runs (counterpart of the iPhone's
//              LuckyCapture.swift save step): pure Kotlin, so it is unit-tested with synthetic frames.
//              - LuckyCombine.run: the kept Lucky frames (NV21 live frames) are lined up (LuckyImaging.combine on
//                their brightness plane), turned into colour one at a time (Yuv.nv21ToArgb) and averaged into a
//                running mean, each moved by its shift. Memory: the kept and spare copies, at most two luma images
//                (LazyLuma), one colour frame and the mean; checked before the run starts (LuckyMemory, review H1
//                2026-12-27); never every frame in colour or as floats at once. The brightness self-check is
//                computed frame by frame on the same centre window as LuckyImaging.brightnessCheck.
//              - FrameGaps: frames the analysis stream dropped while the app was busy (Android's camera keeps only
//                the newest frame), estimated from the frames' timestamps, so the run's log can say how many
//                frames were lost, as the iPhone's "skipped while scoring" does.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import kotlin.math.hypot
import kotlin.math.roundToInt

object LuckyCombine {
    /** The combined Lucky picture (ARGB, camera layout) and how it was made. */
    class Outcome(
        val argb: IntArray,
        val w: Int,
        val h: Int,
        val result: LuckyImaging.Result,
        /** Mean brightness (0..1) over the centre window: of the stack, and of the frames it used (each moved). */
        val stackBrightness: Double,
        val framesBrightness: Double,
        /** The eyepiece circle the frames were lined up inside, or null (whole frame). */
        val circle: Registration.Circle? = null,
    ) {
        val brightnessOk get() = LuckyImaging.brightnessOk(stackBrightness, framesBrightness)
        val largestShift get() = result.shifts.maxOfOrNull { hypot(it.dx, it.dy) } ?: 0.0
    }

    /**
     * Lines up and averages the kept frames (best first, as LuckyImaging.Run.kept gives them); null if none. [spares]
     * (LuckyImaging.Run.spareFrames) stand in for kept frames that don't line up, and each frame's gyroscope turn helps
     * line up frames the picture alone can't (plan B6).
     */
    fun run(kept: List<Pair<LiveFrame, LuckyImaging.Measure>>, spares: List<Pair<LiveFrame, LuckyImaging.Measure>> = emptyList(),
            gyroAssist: Boolean = false): Outcome? {
        if (kept.isEmpty()) return null
        val w = kept[0].first.w; val h = kept[0].first.h
        val usableKept = kept.filter { it.first.w == w && it.first.h == h }
        val usableSpares = spares.filter { it.first.w == w && it.first.h == h }
        val usable = usableKept + usableSpares
        // Line up inside the eyepiece circle (the black ring masked out): found once, on the sharpest frame's brightness.
        val circle = eyepieceCircle(usable[0].first)
        // Frame times in seconds from the camera's own stamps (when the light was taken), else when the frame was copied.
        val times = usable.map { f -> if (f.first.sensorNs > 0) f.first.sensorNs / 1e9 else f.first.atMs / 1000.0 }
        // Brightness images made on demand, at most two at a time (review H1: all 40 at once was ~490 MB at 2016 x 1512).
        val luma = LazyLuma(usable.size) { AstroPixels.fromNv21(usable[it].first.nv21, w, h) }
        val result = LuckyImaging.combine(luma, usable.map { it.second },
            spares = usableSpares.size, turns = usable.map { it.first.turn }, times = times, circle = circle, gyroAssist = gyroAssist)
            ?: return null
        val mean = RunningMean(w, h)
        val window = LuckyImaging.windowRect(w / 2.0, h / 2.0, w, h)
        var framesSum = 0.0
        for ((k, i) in result.used.withIndex()) {
            val colour = Yuv.nv21ToArgb(usable[i].first.nv21, w, h)
            val s = result.shifts[k]
            mean.add(colour, Affine.translation(s.dx, s.dy))
            // The frame's brightness over the window, moved onto the reference (as brightnessCheck does).
            val one = LuckyImaging.Result(0, listOf(0), emptyList(), listOf(s))
            framesSum += LuckyImaging.brightnessCheck(colour, listOf(colour), w, h, one)?.second ?: 0.0
        }
        val stack = mean.toArgb()
        return Outcome(stack, w, h, result, AstroPixels.meanLuma(stack, w, window), framesSum / result.used.size, circle)
    }

    /** The eyepiece circle in [frame]'s pixels (EyepieceRing on its brightness plane), or null when none is seen. */
    fun eyepieceCircle(frame: LiveFrame): Registration.Circle? {
        val (small, sh) = EyepieceRing.downsample(frame.nv21, frame.w, frame.h, frame.w)
        val found = EyepieceRing.find(small, EyepieceRing.SEARCH_WIDTH, sh) as? EyepieceRing.Result.Found ?: return null
        val r = found.ring
        return Registration.Circle(r.centreX * frame.w, r.centreY * frame.h, r.radius * frame.h)
    }
}

/**
 * A list of brightness images made only when read, keeping the last [keep] (the reference and the frame being lined
 * up), so a Lucky run never holds every kept and spare frame as floats at once (review H1, 2026-12-27). Each frame is
 * converted again if read again (a few ms at 2016 × 1512; Lucky reads most frames once or twice). One thread.
 */
class LazyLuma(override val size: Int, private val keep: Int = 2, private val make: (Int) -> LumaImage) : AbstractList<LumaImage>() {
    private val recent = LinkedHashMap<Int, LumaImage>(keep + 1, 0.75f, true)
    var made = 0; private set

    override fun get(index: Int): LumaImage {
        recent[index]?.let { return it }
        val img = make(index); made++
        recent[index] = img
        if (recent.size > keep) recent.remove(recent.keys.first())
        return img
    }
}

/**
 * Memory a Lucky run needs, checked before it starts (review H1, 2026-12-27). Held during the run: the kept and spare
 * live frames (NV21, 1.5 bytes a pixel). Then while combining: two float brightness images (4 bytes a pixel each),
 * one colour frame and the result (4 each), the running mean (12), the JPEG on its way out (about 4), and the
 * reference brightness image held a third time outside the two-image cache, by combine and by the fine step's
 * Refiner (LuckyImaging.combine: 4; re-review 2026-12-27): 36 bytes a pixel. The run may use [BUDGET] of the app's
 * heap limit (Runtime.maxMemory: ~512 MB with largeHeap on the S21 FE, not measured), and never more than
 * [FREE_SHARE] of what is free when it starts (the heap already in use: the pre-capture ring, the preview, Review's
 * thumbnails), so the rest of the app keeps headroom while the run grows. Spares are cut first, then the larger frame
 * size is given up.
 */
object LuckyMemory {
    const val BUDGET = 0.6
    const val FREE_SHARE = 0.8
    const val HELD_PER_PIXEL = 1.5
    const val WORKING_PER_PIXEL = 36.0

    /** Bytes a run of [frames] held frames of [w] × [h] needs at its peak. */
    fun estimate(w: Int, h: Int, frames: Int): Long {
        val px = w.toDouble() * h
        return (px * (HELD_PER_PIXEL * frames + WORKING_PER_PIXEL)).toLong()
    }

    /** The decision: [spares] allowed (≤ the wanted number), whether the size fits at all, and the estimate. */
    data class Plan(val fits: Boolean, val spares: Int, val estimateBytes: Long, val budgetBytes: Long)

    /** [usedBytes]: heap already in use when the run starts (Runtime.totalMemory − freeMemory). */
    fun budget(maxMemory: Long, usedBytes: Long = 0): Long =
        minOf((maxMemory * BUDGET).toLong(), ((maxMemory - usedBytes).coerceAtLeast(0) * FREE_SHARE).toLong())

    fun plan(maxMemory: Long, w: Int, h: Int, keep: Int, wantedSpares: Int, usedBytes: Long = 0): Plan {
        val budget = budget(maxMemory, usedBytes)
        val px = w.toDouble() * h
        val fixed = px * (HELD_PER_PIXEL * keep + WORKING_PER_PIXEL)
        if (fixed > budget) return Plan(false, 0, fixed.toLong(), budget)
        val room = ((budget - fixed) / (px * HELD_PER_PIXEL)).toInt()
        val spares = minOf(wantedSpares, maxOf(0, room))
        return Plan(true, spares, estimate(w, h, keep + spares), budget)
    }
}

/**
 * Dark frames averaged as they arrive (one 32-bit sum per channel and pixel), so 8 full-size photos are never held at
 * once; gives the same master as DarkFrames.make. Use from one thread.
 */
class DarkAccumulator(val w: Int, val h: Int) {
    /** Sums of linear values (as the iPhone averages in linear light), one per channel and pixel. */
    private val sum = FloatArray(w * h * 3)
    var frames = 0; private set

    /** Adds one ARGB frame; false (not added) when its size differs. */
    fun add(argb: IntArray): Boolean {
        if (argb.size != w * h) return false
        for (p in 0 until w * h) {
            val v = argb[p]
            sum[p * 3] += LinearLight.fromLevel((v shr 16) and 255)
            sum[p * 3 + 1] += LinearLight.fromLevel((v shr 8) and 255)
            sum[p * 3 + 2] += LinearLight.fromLevel(v and 255)
        }
        frames++
        return true
    }

    /** The master (not yet checked: see DarkFrames.problem); null before any frame. */
    fun master(exposureSeconds: Double, iso: Float, takenMillis: Long): DarkFrames.Master? {
        if (frames == 0) return null
        val rgb = ShortArray(w * h * 3) { DarkFrames.linearToEncoded16(sum[it].toDouble() / frames).toShort() }
        val (mean, hot) = DarkFrames.measure(rgb, w, h)
        return DarkFrames.Master(DarkFrames.Info(exposureSeconds, iso, w, h, frames, mean, hot, takenMillis), rgb)
    }
}

/**
 * One Repeat series' star trail (iPhone StarTrails.swift TrailBuilder): photos lightened together (RunningMax), the
 * brightest photo remembered for the self-check (a lighten can only brighten). Use from one thread.
 */
class TrailBuilder {
    private var max: RunningMax? = null
    var w = 0; private set
    var h = 0; private set
    var added = 0; private set
    var brightestPhoto = 0.0; private set

    /** Adds one photo (ARGB); false when its size differs from the first (phone turned?). */
    fun add(argb: IntArray, width: Int, height: Int): Boolean {
        val m = max ?: RunningMax(width, height).also { max = it; w = width; h = height }
        if (width != w || height != h) return false
        m.add(argb)
        added++
        brightestPhoto = maxOf(brightestPhoto, meanLuma(argb))
        return true
    }

    /** The trail so far (ARGB), or null before the first photo. */
    fun trail(): IntArray? = max?.toArgb()

    /** The trail's brightness and the self-check: at least as bright as the brightest photo added. */
    fun check(trail: IntArray): Pair<Double, Boolean> {
        val m = meanLuma(trail)
        return Pair(m, m >= brightestPhoto - 0.002)
    }

    private fun meanLuma(argb: IntArray): Double {
        // Every 4th pixel is plenty for a mean.
        var s = 0.0; var n = 0
        var i = 0
        // Linear light, as the iPhone measures (a lighten keeps the brightest moment either way).
        while (i < argb.size) { s += AstroPixels.linearLuma(argb[i]); n++; i += 4 }
        return if (n == 0) 0.0 else s / n
    }
}

/** The master dark subtracted from a band of rows (the 12-frame Stack averages photos a band at a time). */
object DarkBands {
    /** [band]: [rows] full rows of ARGB starting at row [y0], width = the master's; changed in place, never below black. */
    fun subtract(master: DarkFrames.Master, band: IntArray, y0: Int, rows: Int) {
        val w = master.info.width
        for (r in 0 until rows) for (x in 0 until w) {
            val i = r * w + x
            val p = (y0 + r) * w + x
            val v = band[i]
            fun ch(level: Int, c: Int) = DarkFrames.subtractLevel(level, master.sample(p * 3 + c))
            band[i] = (v and (0xFF shl 24)) or (ch((v shr 16) and 255, 0) shl 16) or (ch((v shr 8) and 255, 1) shl 8) or ch(v and 255, 2)
        }
    }
}

/** Why a long stack stops before its next frame (iPhone: LongStackCapture.runLongStack's checks, in that order). */
object LongStackRules {
    enum class Stop { SHUTTER, HOT, BATTERY, STARS_LEFT, SCENE_LOST, ALL_TAKEN }

    /**
     * [taken]: frames taken so far of [total]; [battery] −1 = unknown; [batteryStop] 0 = off (Repeat's setting);
     * [skippedInARow] and [onStars] from the stack so far. Null: take the next frame.
     */
    fun next(stopAsked: Boolean, thermalCritical: Boolean, battery: Int, batteryStop: Int, skippedInARow: Int, onStars: Boolean,
             taken: Int, total: Int): Stop? = when {
        stopAsked -> Stop.SHUTTER
        thermalCritical -> Stop.HOT
        batteryStop > 0 && battery in 0..batteryStop -> Stop.BATTERY
        skippedInARow >= LongStack.MAX_SKIPPED_IN_A_ROW -> if (onStars) Stop.STARS_LEFT else Stop.SCENE_LOST
        taken >= total -> Stop.ALL_TAKEN
        else -> null
    }

    /** The long stack's own self-check: brightness kept within 5 %, with a floor for black frames (as the iPhone). */
    fun brightnessKept(result: Double, frameMeans: List<Double>): Boolean {
        val expected = if (frameMeans.isEmpty()) 0.0 else frameMeans.average()
        return kotlin.math.abs(result - expected) <= maxOf(0.05 * expected, 0.002)
    }
}

/**
 * Counts frames that never reached the app: a gap between two delivered frames' timestamps of n frame times
 * means n − 1 were dropped. The frame time is the shortest gap seen so far. Use from one thread.
 */
class FrameGaps {
    private var lastNs = -1L
    private var frameNs = Long.MAX_VALUE
    var dropped = 0; private set

    /** A frame with this sensor timestamp arrived; returns how many were dropped just before it. */
    fun arrived(timestampNs: Long): Int {
        val last = lastNs
        lastNs = timestampNs
        if (last < 0 || timestampNs <= last) return 0
        val gap = timestampNs - last
        if (gap < frameNs) frameNs = gap
        val missed = ((gap.toDouble() / frameNs).roundToInt() - 1).coerceAtLeast(0)
        dropped += missed
        return missed
    }
}
