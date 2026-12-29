// File: android/app/src/main/java/com/searchingfool/justscope/LuckyImaging.kt
// Description: Lucky imaging for the Moon and planets (counterpart of the iPhone app's LuckyImaging.swift and the
//              frame bookkeeping of LuckyRunner.swift / LuckyCapture.swift): many short live frames through moving
//              air, keep the sharpest few percent, line them up, average them into one photo.
//              - measure(): finds the bright object (planet disc or Moon) in a frame and scores how sharp it is.
//                The score is the object's gradient energy divided by its signal energy, so it does not change
//                when the air makes the object brighter or dimmer, and a 3x3 smoothing first keeps sensor noise
//                from counting as detail.
//              - Selector / LuckyRun: keep only the best N frames while frames stream in, so a run of hundreds
//                of frames never holds more than N copies (wouldKeep is asked before a frame is copied).
//              - combine(): aligns the kept frames to the sharpest frame of the middle half of the run (object
//                centroid then a +/-4 px search for a planet; phase correlation inside the eyepiece circle then a
//                +/-2 px search when the object fills the frame, Registration.kt), refusing weak, edge or poorly
//                correlated matches and matches off the drift line in time (2026-12-27 B6 rework, research note);
//                average() then averages the colour frames, each moved by its shift with bilinear sampling.
//              - brightness self-check, the Record text written into the photo, the run's time limit.
//              Same tuning constants as the iPhone. Pure Kotlin (no android.*), unit-tested.
//              Coordinates: pixels from the top-left corner, y down (the iPhone works y up in Core Image; every
//              y sign has been converted). A shift (dx, dy) moves a frame onto the reference: the frame's pixel
//              at q lands at q + shift.
//              Brightness: in linear light, as on the iPhone (its grey() renders Core Image's working space, which
//              is linear, so MIN_CONTRAST 0.03, the 0.3 object threshold and the brightness self-check are on
//              linear values there). Colour frames: 0.299 R + 0.587 G + 0.114 B of the linear channels (the iPhone's
//              exact formula; LinearLight). Live NV21 frames: the Y plane's value made linear, which is the same for
//              grey and differs a little for strongly coloured objects (Y is luma of the encoded channels; the
//              iPhone has RGB); the time to convert every live frame's colour at 30 a second is not spent for it.
//              The averaging (RunningMean) is in linear light too, as the iPhone's PhotoStacker.average.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//              Target labels "Whole picture" / "Small bright object" (the enum names MOON / PLANET stay: settings, remote);
//              the photo's record says "justScope Lucky (whole picture): …", as the iPhone

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** A brightness image: [w] x [h] values 0..1 in linear light, top row first, no padding. */
class LumaImage(val w: Int, val h: Int, val v: FloatArray) {
    init { require(w > 0 && h > 0 && v.size >= w * h) { "luma image $w x $h needs ${w * h} values, has ${v.size}" } }
    operator fun get(x: Int, y: Int) = v[y * w + x]
}

/** A whole-pixel square or rectangle inside an image. */
data class PixelRect(val x: Int, val y: Int, val w: Int, val h: Int)

/** A sub-pixel offset. */
data class Shift(val dx: Double, val dy: Double) {
    val length get() = sqrt(dx * dx + dy * dy)
    companion object { val ZERO = Shift(0.0, 0.0) }
}

/** Pixel helpers shared by Lucky, long Stack and dark frames. */
object AstroPixels {
    /** Luma of an ARGB pixel's 8-bit sRGB values, 0..1 (what the Y plane holds; not for astro measuring). */
    fun luma(p: Int): Float =
        (0.299f * ((p shr 16) and 255) + 0.587f * ((p shr 8) and 255) + 0.114f * (p and 255)) / 255f

    /** Linear-light luma of an ARGB pixel, 0..1: what the astro code measures (the iPhone's grey()). */
    fun linearLuma(p: Int): Float = LinearLight.luma(p)

    /** Linear luma image of an ARGB frame ([w] x [h], top row first). */
    fun fromArgb(argb: IntArray, w: Int, h: Int): LumaImage = LumaImage(w, h, FloatArray(w * h) { linearLuma(argb[it]) })

    /** Linear luma image straight from an NV21 frame's Y plane (each Y made linear; no colour conversion). */
    fun fromNv21(nv21: ByteArray, w: Int, h: Int, rowStride: Int = w): LumaImage {
        require(nv21.size >= rowStride * (h - 1) + w) { "NV21 buffer too small for $w x $h (stride $rowStride)" }
        val out = FloatArray(w * h)
        for (y in 0 until h) {
            val r = y * rowStride
            for (x in 0 until w) out[y * w + x] = LinearLight.fromLevel(nv21[r + x].toInt() and 0xFF)
        }
        return LumaImage(w, h, out)
    }

    /** Size of a copy scaled by [scale] (whole pixels, at least 1). */
    fun scaledSize(w: Int, h: Int, scale: Double) = Pair(max(1, floor(w * scale).toInt()), max(1, floor(h * scale).toInt()))

    /** Copy scaled down by [scale] (<= 1): each small pixel is the average of the full pixels it covers. */
    fun resample(src: LumaImage, scale: Double): LumaImage {
        if (scale >= 1.0) return src
        val (sw, sh) = scaledSize(src.w, src.h, scale)
        fun bounds(n: Int, full: Int) = IntArray(n + 1) { min(full, floor(it / scale).toInt()) }
        val bx = bounds(sw, src.w); val by = bounds(sh, src.h)
        val out = FloatArray(sw * sh)
        for (y in 0 until sh) {
            val y0 = by[y]; val y1 = max(y0 + 1, by[y + 1]).coerceAtMost(src.h)
            for (x in 0 until sw) {
                val x0 = bx[x]; val x1 = max(x0 + 1, bx[x + 1]).coerceAtMost(src.w)
                var s = 0f
                for (yy in y0 until y1) { val r = yy * src.w; for (xx in x0 until x1) s += src.v[r + xx] }
                out[y * sw + x] = s / ((y1 - y0) * (x1 - x0))
            }
        }
        return LumaImage(sw, sh, out)
    }

    /** The [cw] x [ch] block whose top-left is (x0, y0); outside the image the nearest edge pixel is used. */
    fun crop(src: LumaImage, x0: Int, y0: Int, cw: Int, ch: Int): FloatArray {
        val out = FloatArray(cw * ch)
        for (y in 0 until ch) {
            val sy = (y0 + y).coerceIn(0, src.h - 1) * src.w
            for (x in 0 until cw) out[y * cw + x] = src.v[sy + (x0 + x).coerceIn(0, src.w - 1)]
        }
        return out
    }

    /** 3x3 box smoothing; the outermost rows and columns keep their values. */
    fun boxSmooth(g: FloatArray, w: Int, h: Int): FloatArray {
        if (w < 3 || h < 3) return g.copyOf()
        val t = g.copyOf(); val o = g.copyOf()
        for (y in 0 until h) for (x in 1 until w - 1) t[y * w + x] = (g[y * w + x - 1] + g[y * w + x] + g[y * w + x + 1]) / 3
        for (y in 1 until h - 1) for (x in 0 until w) o[y * w + x] = (t[(y - 1) * w + x] + t[y * w + x] + t[(y + 1) * w + x]) / 3
        return o
    }

    /** The [p] percentile (0..1) of a sample of about 4096 values (enough for a background level). */
    fun percentile(v: FloatArray, p: Double): Float {
        if (v.isEmpty()) return 0f
        val stride = max(1, v.size / 4096)
        val sample = FloatArray((v.size + stride - 1) / stride) { v[it * stride] }
        sample.sort()
        return sample[min(sample.size - 1, ((sample.size - 1) * p).toInt())]
    }

    /** Zero mean, unit spread, so brightness changes between frames do not affect a match. */
    fun normalised(g: FloatArray): FloatArray {
        if (g.isEmpty()) return g
        var m = 0.0; for (x in g) m += x; m /= g.size
        var v = 0.0; for (x in g) v += (x - m) * (x - m)
        val sd = max(1e-6, sqrt(v / g.size))
        return FloatArray(g.size) { ((g[it] - m) / sd).toFloat() }
    }

    /**
     * Bilinear sample, in linear light (0..1), of one channel ([shift] 16, 8 or 0) of an ARGB image at (fx, fy),
     * edges clamped: the four neighbours are made linear first, as Core Image samples in its linear working space.
     */
    internal fun bilinearLinear(argb: IntArray, w: Int, h: Int, fx: Double, fy: Double, shift: Int): Float {
        val cx = fx.coerceIn(0.0, (w - 1).toDouble()); val cy = fy.coerceIn(0.0, (h - 1).toDouble())
        val x0 = cx.toInt(); val y0 = cy.toInt()
        val x1 = min(x0 + 1, w - 1); val y1 = min(y0 + 1, h - 1)
        val ax = (cx - x0).toFloat(); val ay = (cy - y0).toFloat()
        fun c(x: Int, y: Int) = LinearLight.fromLevel((argb[y * w + x] shr shift) and 255)
        val top = c(x0, y0) * (1 - ax) + c(x1, y0) * ax
        val bottom = c(x0, y1) * (1 - ax) + c(x1, y1) * ax
        return top * (1 - ay) + bottom * ay
    }

    /** Mean linear luma (0..1) of an ARGB image inside [r]. */
    fun meanLuma(argb: IntArray, w: Int, r: PixelRect): Double {
        var s = 0.0
        for (y in r.y until r.y + r.h) for (x in r.x until r.x + r.w) s += linearLuma(argb[y * w + x])
        return if (r.w * r.h == 0) 0.0 else s / (r.w * r.h)
    }
}

object LuckyImaging {
    /**
     * What is being photographed: sets how many frames are taken and how many kept. [label] is the target in the
     * photo's record and setup record (English, as the iPhone's LuckyImaging.Target.recordName) and never names a
     * celestial body (E30, operator 2026-12-29); the enum names MOON / PLANET are what settings and the remote store.
     */
    enum class Target(val label: String, val keepFraction: Double, val frameCount: Int) {
        // Keep fractions from the iPhone's Mac check (2026-12-11): on noisy planet frames keeping 3-10 % beat
        // the sharpest single frame (5 % best); quiet Moon frames gain from 10 %.
        MOON("Whole picture", 0.10, 200),
        PLANET("Small bright object", 0.05, 400),
    }

    /** One frame's measurement. */
    data class Measure(
        /** Where the object is, full-resolution pixels (top-left origin, y down). */
        val centreX: Double,
        val centreY: Double,
        /** Higher = sharper. Comparable only between frames of the same run. */
        val quality: Float,
        /** Rough size of the bright object (pixels, full resolution). */
        val objectSide: Double,
        /** Object brightness above the background (0..1). */
        val contrast: Float,
        /** The object fills most of the frame (a Moon close-up): aligned by searching, not by centroid. */
        val filled: Boolean,
    )

    /** Why a frame could not be measured (logged). */
    enum class MeasureFailure(val text: String) {
        TOO_DARK("no bright object (frame too dark or empty)"),
        UNREADABLE("frame could not be read"),
    }

    /** A measurement, or why there is none. */
    class Outcome private constructor(val value: Measure?, val failure: MeasureFailure?) {
        companion object {
            fun ok(m: Measure) = Outcome(m, null)
            fun failed(f: MeasureFailure) = Outcome(null, f)
        }
    }

    /** How the kept frames were lined up. Indices are into the frames given to combine(). */
    data class Result(
        /** Index of the reference (sharpest) frame. */
        val reference: Int,
        /** Frames averaged, reference first. */
        val used: List<Int>,
        /** Frames left out because they could not be aligned or moved too far. */
        val rejected: List<Int>,
        /** Shift applied to each used frame (pixels), same order as [used]; the reference's is zero. */
        val shifts: List<Shift>,
        /** Spare frames (indices at or past the kept count) that stood in for kept ones that did not line up (plan B6). */
        val fromSpares: Int = 0,
        /** Frames lined up only with the gyroscope's prediction of where their picture was (diagnostics switch only). */
        val byMotion: Int = 0,
        /** The gyroscope model learnt from the frames that lined up, when one could be made (logged next to the shifts). */
        val motion: AlignmentFallback.MotionModel? = null,
        /** Frames found by searching around the drift line's prediction after the usual search failed. */
        val byDrift: Int = 0,
        /** Frames whose match was refused because it was off the drift line (a wrong match). */
        val offDrift: Int = 0,
        /** The straight-line drift of the shifts in time, when one could be fitted. */
        val drift: Registration.DriftModel? = null,
        /** One compact record per frame tried (Registration.note), for the log. */
        val notes: List<String> = emptyList(),
    )

    /** Long side of the small copy used to find the object. */
    const val FIND_LONG_SIDE = 384
    /** Side of the full-resolution window used for the score and the fine alignment. */
    const val WINDOW_SIDE = 256
    /** Fine alignment search range (pixels each way, full resolution). */
    const val FINE_RANGE = 4
    /** Frames whose fine alignment does not settle inside this are left out. */
    const val MAX_FINE_RESIDUAL = 3.5
    /** Search range (pixels each way) around the gyroscope's prediction of where a frame's picture is (plan B6). */
    const val MOTION_RANGE = 12
    /** An object brighter than the background by less than this is "nothing there". */
    const val MIN_CONTRAST = 0.03f
    /** Shutters longer than this blur every frame the same way, so there is little luck to pick from. */
    const val LONGEST_USEFUL_SHUTTER = 1.0 / 60
    /** Live frames a second the run is planned for. */
    const val FRAMES_PER_SECOND = 30.0
    /** Frames waiting to be scored at most; more are skipped (counted) rather than held. */
    const val MAX_PENDING = 2
    /** The stack's brightness must be within this fraction of the frames' (self-check). */
    const val BRIGHTNESS_TOLERANCE = 0.05

    /** Time limit of a run: twice the time the frames need at 30 a second, plus 10 s. */
    fun timeLimitSeconds(frames: Int) = frames / FRAMES_PER_SECOND * 2 + 10

    /** How many frames to keep of [total]: [fraction], at least [minimum], never more than total. */
    fun keepCount(total: Int, fraction: Double, minimum: Int = 3): Int {
        if (total <= 0) return 0
        return min(total, max(minimum, Math.round(total * fraction).toInt()))
    }

    // Measure

    fun measure(img: LumaImage): Outcome {
        if (img.w < 16 || img.h < 16) return Outcome.failed(MeasureFailure.UNREADABLE)
        val scale = min(1.0, FIND_LONG_SIDE.toDouble() / max(img.w, img.h))
        val small = AstroPixels.resample(img, scale)
        val sw = small.w; val sh = small.h
        val smooth = AstroPixels.boxSmooth(small.v, sw, sh)
        val background = AstroPixels.percentile(smooth, 0.2)
        val peak = smooth.maxOrNull() ?: 0f
        val contrast = peak - background
        if (contrast < MIN_CONTRAST) return Outcome.failed(MeasureFailure.TOO_DARK)
        val threshold = background + 0.3f * contrast

        var sum = 0.0; var sx = 0.0; var sy = 0.0; var count = 0
        var minX = sw; var maxX = 0; var minY = sh; var maxY = 0
        for (y in 0 until sh) for (x in 0 until sw) {
            val v = smooth[y * sw + x]
            if (v <= threshold) continue
            val wgt = (v - background).toDouble()
            sum += wgt; sx += wgt * x; sy += wgt * y; count++
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        }
        if (sum <= 0) return Outcome.failed(MeasureFailure.TOO_DARK)
        val boxW = maxX - minX + 1; val boxH = maxY - minY + 1
        val filled = count > 0.5 * sw * sh || (boxW > 0.8 * sw && boxH > 0.8 * sh)
        // Small-image pixel centre -> full-resolution point.
        val cx = (sx / sum + 0.5) / scale; val cy = (sy / sum + 0.5) / scale
        val centreX = if (filled) img.w / 2.0 else cx
        val centreY = if (filled) img.h / 2.0 else cy

        val window = windowRect(centreX, centreY, img.w, img.h)
        val full = AstroPixels.crop(img, window.x, window.y, window.w, window.h)
        val quality = sharpness(full, window.w, window.h, background)
        return Outcome.ok(Measure(centreX, centreY, quality, max(boxW, boxH) / scale, contrast, filled))
    }

    /** Gradient energy over signal energy (x 1000), after a 3x3 smoothing (noise is not detail). */
    fun sharpness(g: FloatArray, w: Int, h: Int, background: Float): Float {
        if (w < 4 || h < 4) return 0f
        val s = AstroPixels.boxSmooth(g, w, h)
        var gradient = 0.0; var signal = 0.0
        for (y in 1 until h - 1) for (x in 1 until w - 1) {
            val i = y * w + x
            val gx = (s[i + 1] - s[i - 1]).toDouble(); val gy = (s[i + w] - s[i - w]).toDouble()
            gradient += gx * gx + gy * gy
            val v = max(0f, s[i] - background).toDouble()
            signal += v * v
        }
        if (signal <= 0) return 0f
        return (gradient / signal * 1000).toFloat()
    }

    // Keeping the best while frames stream in

    /** Holds the best [capacity] items by quality, best first. Not thread-safe: use from one thread. */
    class Selector<T>(capacity: Int) {
        val capacity = max(1, capacity)
        private val items = ArrayList<Pair<Float, T>>()
        var offered = 0
            private set

        /** True if the quality would be kept (ask before making a costly copy of the frame). */
        fun wouldKeep(quality: Float) = items.size < capacity || quality > items.last().first

        /** Offers an item; returns the item pushed out (or the item itself when not kept), so it can be freed. */
        fun offer(item: T, quality: Float): T? {
            offered++
            if (!wouldKeep(quality)) return item
            val at = items.indexOfFirst { quality > it.first }.let { if (it < 0) items.size else it }
            items.add(at, Pair(quality, item))
            return if (items.size > capacity) items.removeAt(items.size - 1).second else null
        }

        val best: List<T> get() = items.map { it.second }
        val qualities: List<Float> get() = items.map { it.first }
    }

    /**
     * One run's frame bookkeeping (LuckyRunner without the threads): offer every live frame; the frame is
     * measured, and copied (by [copy], called only when the frame will be kept) into the best-N selector.
     * The caller serialises calls, counts frames skipped while busy with [skipBusy], and stops the run at
     * [timeLimitSeconds] with [finish]. [done] turns true once [frames] frames have been handled.
     */
    class Run<T>(val target: Target, val frames: Int = target.frameCount,
                 val keep: Int = keepCount(frames, target.keepFraction),
                 /** Next-sharpest frames kept as well, to stand in for kept ones that don't line up (plan B6). */
                 val spares: Int = AlignmentFallback.spareCount(keep)) {
        val timeLimitSeconds = timeLimitSeconds(frames)
        private val selector = Selector<Pair<T, Measure>>(keep + maxOf(0, spares))
        var received = 0; private set
        var measured = 0; private set
        var skippedBusy = 0; private set
        val unmeasured = LinkedHashMap<String, Int>()
        val qualities = ArrayList<Float>()
        var stopReason: String? = null; private set
        val handled get() = measured + unmeasured.values.sum()
        val done get() = stopReason != null

        fun skipBusy() { if (!done) { received++; skippedBusy++ } }

        /** Unusable frame (e.g. could not be copied or decoded). */
        fun unusable(reason: String) { if (!done) { received++; count(reason) } }

        /** Measures [frame]; returns true when the run has just completed (all frames handled). */
        fun offer(frame: LumaImage, copy: () -> T): Boolean {
            if (done) return false
            received++
            val o = measure(frame)
            val m = o.value
            if (m == null) count(o.failure!!.text) else {
                measured++
                qualities.add(m.quality)
                if (selector.wouldKeep(m.quality)) selector.offer(Pair(copy(), m), m.quality)
            }
            if (handled >= frames) { stopReason = "all frames taken"; return true }
            return false
        }

        private fun count(reason: String) {
            unmeasured[reason] = (unmeasured[reason] ?: 0) + 1
            if (handled >= frames && stopReason == null) stopReason = "all frames taken"
        }

        /** Ends the run now (time limit, or the user stopped); the frames so far are used. */
        fun finish(reason: String) { if (stopReason == null) stopReason = reason }

        /** The kept frames and their measurements, best first. */
        val kept: List<Pair<T, Measure>> get() = selector.best.take(keep)

        /** The spare frames (the next sharpest after the kept ones), best first. */
        val spareFrames: List<Pair<T, Measure>> get() = selector.best.drop(keep)
    }

    // Combine

    /**
     * frames: equal-size luma images; measures: one per frame (same order). Aligns every frame to the reference; null
     * if nothing to combine. Average the colour frames with [average].
     *
     * Reworked 2026-12-27 after RESEARCH-alignment-lucky-stacking.md (iPhone 13 outdoors 2026-12-26: "best 2 of 200",
     * 18 of the 20 sharpest failed to line up because the view moved):
     * - reference: the sharpest frame in the middle half of the run in time ([times], seconds, null where unknown), so
     *   the drift to the farthest frame is halved;
     * - a Moon close-up (the object fills the frame) is found by phase correlation inside the eyepiece [circle] (the
     *   black ring masked out), a planet disc from its centroid; both then go through the iPhone's fine step
     *   (Registration.Refiner: a full-resolution phase correlation on a 256 px window, trusted to about ±89 px, then
     *   ±[Registration.REFINE_RANGE] px), refused when a phase correlation is unsure ([Registration.MIN_PSR]) or
     *   wrapped, the search lands on its edge, or the weighted match is poor ([Registration.MIN_NCC]) (B6 review H2,
     *   2026-12-27: the coarse grid's 5 px cells were more than a bare ±2 px refine could absorb);
     * - the matched shifts must follow a straight-line drift in time (Registration.DriftModel): matches off the line
     *   are refused, and frames that failed are searched again around the line's prediction;
     * - spares: the last [spares] frames are spares, next sharpest first, tried for each kept frame still missing;
     * - [turns]: the phone's added-up gyroscope angles (MotionMonitor.turn). The gyroscope cannot see the sky drift
     *   and is tens of pixels uncertain at 60×, so it only predicts (logged next to each measured shift); it lines up
     *   frames only with [gyroAssist] (a diagnostics switch), and then through the same acceptance gates.
     */
    fun combine(frames: List<LumaImage>, measures: List<Measure>, spares: Int = 0, turns: List<FloatArray?> = emptyList(),
                times: List<Double?> = emptyList(), circle: Registration.Circle? = null, gyroAssist: Boolean = false): Result? {
        if (frames.isEmpty() || frames.size != measures.size || spares < 0 || spares >= frames.size) return null
        val wanted = frames.size - spares
        fun timeOf(i: Int) = times.getOrNull(i)
        val refIndex = Registration.middleInTime((0 until wanted).toList(), (frames.indices).map { timeOf(it) })
            .maxByOrNull { measures[it].quality }!!
        val reference = frames[refIndex]; val w = reference.w; val h = reference.h
        val refMeasure = measures[refIndex]
        // The fine window (iPhone FrameAlignment.Aligner): on a planet disc, on the disc; on a filled Moon, on the tile
        // inside the eyepiece circle with the most detail (review M1: the circle's centre may be blank sky or the dark
        // side of a crescent). Found once on a quarter-size copy of the reference. No special "the object is as big as
        // the circle" rule: the iPhone has none, and the full-resolution phase correlation below corrects a centroid
        // pulled towards the fixed ring.
        val side = Registration.pow2AtMost(min(WINDOW_SIDE, min(w, h) - 2 * (Registration.DRIFT_RANGE + 1)), WINDOW_SIDE)
        val window = if (refMeasure.filled) {
            val q = 0.25
            val small = AstroPixels.resample(reference, q)
            val (tx, ty) = Registration.bestTile(small, max(4, (side * q).toInt()), circle?.scaled(q))
            PixelRect(((tx / q).toInt()).coerceIn(0, w - side), ((ty / q).toInt()).coerceIn(0, h - side), side, side)
        } else windowRect(refMeasure.centreX, refMeasure.centreY, w, h, margin = Registration.DRIFT_RANGE + 1).let {
            PixelRect(it.x + (it.w - side) / 2, it.y + (it.h - side) / 2, side, side)
        }
        val refiner = Registration.Refiner(reference, window.x, window.y, side, circle)
        val region = Registration.region(w, h, circle)
        var refGrid: Registration.Grid? = null
        val refTurn = turns.getOrNull(refIndex)
        val notes = ArrayList<String>()

        /** The fine step from a first estimate (iPhone Aligner.refine); null shift with the reason when refused. */
        class Match(val shift: Shift?, val ncc: Double?, val why: String?, val psr: Double? = null)
        fun fine(frame: LumaImage, coarseX: Double, coarseY: Double): Match {
            val o = refiner.refine(frame, Shift(coarseX, coarseY))
            return Match(o.shift, o.ncc, o.why, o.psr)
        }

        fun turnOf(i: Int) = AlignmentFallback.turn(refTurn, turns.getOrNull(i))
        var model: AlignmentFallback.MotionModel? = null
        fun gyroGuess(i: Int) = model?.let { m -> turnOf(i)?.let { m.predict(it) } }

        /** The usual way: phase correlation for a Moon close-up, the object's centroid for a planet. */
        fun lineUp(i: Int): Shift? {
            val frame = frames[i]
            if (frame.w != w || frame.h != h) { notes += Registration.note(i, null, null, null, "size", timeOf(i), null); return null }
            val m: Match; var psr: Double? = null
            if (refMeasure.filled || measures[i].filled) {
                val rg = refGrid ?: Registration.grid(reference.v, w, h, region, circle).also { refGrid = it }
                val p = Registration.phaseShift(rg, Registration.grid(frame.v, w, h, region, circle))
                psr = p?.psr
                m = when {
                    p == null -> Match(null, null, "coarse unreadable")
                    p.beyondRange -> Match(null, null, "coarse beyond range")
                    p.psr < Registration.MIN_PSR -> Match(null, null, "psr")
                    else -> fine(frame, p.shift.dx, p.shift.dy).also { psr = it.psr ?: psr }
                }
            } else {
                // A planet disc: from the centroids' difference, then the same full-resolution step (iPhone: hint).
                m = fine(frame, refMeasure.centreX - measures[i].centreX, refMeasure.centreY - measures[i].centreY)
                psr = m.psr
            }
            notes += Registration.note(i, m.shift, psr, m.ncc, m.why, timeOf(i), gyroGuess(i), turnOf(i))
            return m.shift
        }

        val shiftOf = LinkedHashMap<Int, Shift>().apply { put(refIndex, Shift.ZERO) }
        val failed = ArrayList<Int>()
        // 1. The kept frames, the usual way.
        for (i in 0 until wanted) {
            if (i == refIndex) continue
            val s = lineUp(i)
            if (s != null) shiftOf[i] = s else failed += i
        }
        // 2. The drift line through the matched shifts (the reference at zero): matches far off it are wrong and
        //    refused; then the failed frames are searched around the line's prediction, through the same gates.
        fun driftSamples() = shiftOf.entries.mapNotNull { (i, s) -> timeOf(i)?.let { it to s } }
        var drift = Registration.DriftModel.fit(driftSamples())
        var offDrift = 0
        drift?.let { d ->
            for ((i, s) in shiftOf.entries.toList()) {
                val t = timeOf(i) ?: continue
                if (i != refIndex && d.miss(t, s) > d.tolerance) {
                    shiftOf.remove(i); failed += i; offDrift++
                    notes += Registration.note(i, s, null, null, String.format(java.util.Locale.US, "off drift by %.1f px", d.miss(t, s)), t, null)
                }
            }
            if (offDrift > 0) drift = Registration.DriftModel.fit(driftSamples()) ?: d
        }
        var byDrift = 0
        fun lineUpByDrift(i: Int): Shift? {
            val d = drift ?: return null
            val t = timeOf(i) ?: return null
            if (frames[i].w != w || frames[i].h != h) return null
            val p = d.predict(t)
            val m = fine(frames[i], p.dx, p.dy)
            notes += Registration.note(i, m.shift, m.psr, m.ncc, m.why?.let { "drift: $it" } ?: "drift", t, gyroGuess(i))
            val s = m.shift ?: return null
            if (d.miss(t, s) > d.tolerance) return null
            shiftOf[i] = s; byDrift++
            return s
        }
        // 3. The gyroscope model, from the frames that lined up: logged; used only with the diagnostics switch.
        fun gyroSamples() = shiftOf.entries.mapNotNull { (i, s) -> if (i == refIndex) null else turnOf(i)?.let { it to s } }
        model = AlignmentFallback.MotionModel.fit(gyroSamples())
        var byMotion = 0
        fun lineUpByMotion(i: Int): Shift? {
            if (!gyroAssist) return null
            val m = model ?: return null
            val a = turnOf(i) ?: return null
            if (frames[i].w != w || frames[i].h != h) return null
            val p = m.predict(a)
            val r = fine(frames[i], p.dx, p.dy)
            notes += Registration.note(i, r.shift, r.psr, r.ncc, r.why?.let { "gyro: $it" } ?: "gyro", timeOf(i), p)
            val s = r.shift ?: return null
            drift?.let { d -> timeOf(i)?.let { t -> if (d.miss(t, s) > d.tolerance) return null } }
            shiftOf[i] = s; byMotion++
            model = AlignmentFallback.MotionModel.fit(gyroSamples()) ?: model
            return s
        }
        val rejected = ArrayList<Int>()
        for (i in failed.distinct()) {
            if (lineUpByDrift(i) == null && lineUpByMotion(i) == null) rejected += i
        }
        // 4. Spares, next sharpest first, for the kept frames still missing.
        var fromSpares = 0
        val missing = wanted - shiftOf.size
        if (missing > 0 && spares > 0) {
            fromSpares = AlignmentFallback.fill((wanted until frames.size).toList(), missing) { i ->
                var s = lineUp(i)
                if (s != null) drift?.let { d -> timeOf(i)?.let { t -> if (d.miss(t, s!!) > d.tolerance) s = null } }
                if (s != null) shiftOf[i] = s!!
                s != null || lineUpByDrift(i) != null || lineUpByMotion(i) != null
            }.first.size
        }
        val used = listOf(refIndex) + shiftOf.keys.filter { it != refIndex }.sorted()
        return Result(refIndex, used, rejected.filter { it !in shiftOf }, used.map { shiftOf[it]!! }, fromSpares, byMotion, model,
            byDrift, offDrift, drift, notes)
    }

    /**
     * The average of the used colour frames (ARGB, [w] x [h], same order as the luma frames given to
     * combine()), each moved by its shift with bilinear sampling, edges clamped. Returns ARGB.
     */
    fun average(colour: List<IntArray>, w: Int, h: Int, result: Result): IntArray {
        val mean = RunningMean(w, h)
        for ((k, i) in result.used.withIndex()) mean.add(colour[i], Affine.translation(result.shifts[k].dx, result.shifts[k].dy))
        return mean.toArgb()
    }

    /**
     * Mean brightness of the stack and of the frames it used (each moved onto the reference) over the centre
     * window. Equal within a few percent unless the averaging went wrong (self-check). Null if nothing used.
     */
    fun brightnessCheck(stack: IntArray, colour: List<IntArray>, w: Int, h: Int, result: Result): Pair<Double, Double>? {
        if (result.used.size != result.shifts.size || result.used.isEmpty()) return null
        val r = windowRect(w / 2.0, h / 2.0, w, h)
        var total = 0.0
        for ((k, i) in result.used.withIndex()) {
            val f = colour[i]; val s = result.shifts[k]
            var sum = 0.0
            for (y in r.y until r.y + r.h) for (x in r.x until r.x + r.w) {
                val fx = x - s.dx; val fy = y - s.dy
                sum += 0.299 * AstroPixels.bilinearLinear(f, w, h, fx, fy, 16) + 0.587 * AstroPixels.bilinearLinear(f, w, h, fx, fy, 8) +
                    0.114 * AstroPixels.bilinearLinear(f, w, h, fx, fy, 0)
            }
            total += sum / (r.w * r.h)
        }
        return Pair(AstroPixels.meanLuma(stack, w, r), total / result.used.size)
    }

    /** The brightness self-check passes: the stack keeps the frames' brightness within 5 %. */
    fun brightnessOk(stack: Double, frames: Double) = frames > 0 && abs(stack / frames - 1) < BRIGHTNESS_TOLERANCE

    /** How a lucky photo was made, written into the photo. */
    data class Record(
        val target: Target,
        val kept: Int,
        val scored: Int,
        val exposureSeconds: Double,
        val iso: Float,
        val zoom: Double,
        /** Locked focus position; null = autofocus. */
        val lensPosition: Float?,
        /** The configuration (Setups) in use, if any. */
        val configuration: String?,
        val takenMillis: Long,
    ) {
        /** "justScope Lucky (whole picture): best 20 of 200 frames, 1/250 s, ISO 640, zoom 2.0x, focus 0.812, configuration Moon" */
        val text: String get() {
            val parts = arrayListOf(String.format(Locale.US, "best %d of %d frames", kept, scored))
            if (exposureSeconds > 0) parts.add(String.format(Locale.US, "1/%.0f s", 1 / exposureSeconds))
            parts.add(String.format(Locale.US, "ISO %.0f", iso))
            parts.add(String.format(Locale.US, "zoom %.1fx", zoom))
            parts.add(lensPosition?.let { String.format(Locale.US, "focus %.3f", it) } ?: "focus auto")
            if (configuration != null) parts.add("configuration $configuration")
            return "justScope Lucky (${target.label.lowercase(Locale.US)}): " + parts.joinToString(", ")
        }
    }

    // Pixels

    /** Full-resolution window of WINDOW_SIDE (smaller if the frame is) around a point, inside the frame by [margin] where possible. */
    fun windowRect(px: Double, py: Double, w: Int, h: Int, margin: Int = 0): PixelRect {
        val side = minOf(WINDOW_SIDE, w, h)
        fun place(p: Double, full: Int): Int {
            val lo = margin; val hi = full - margin - side
            return floor(p - side / 2.0 + 0.5).toInt().coerceIn(min(lo, hi), max(lo, hi))
        }
        return PixelRect(place(px, w), place(py, h), side, side)
    }

    /**
     * Large offsets in two steps: +/-range on a quarter-size copy, then +/-2 around that at full size of the
     * buffers given (the one-step search is too slow for a Moon close-up).
     */
    fun coarseOffset(frame: FloatArray, reference: FloatArray, w: Int, h: Int, range: Int): Shift? {
        val qw = w / 4; val qh = h / 4
        val qr = max(2, range / 4)
        if (qw <= 2 * qr + 8 || qh <= 2 * qr + 8) return bestOffset(frame, reference, w, h, range, range)
        fun quarter(g: FloatArray): FloatArray {
            val o = FloatArray(qw * qh)
            for (y in 0 until qh) for (x in 0 until qw) {
                var s = 0f
                for (j in 0 until 4) for (i in 0 until 4) s += g[(y * 4 + j) * w + x * 4 + i]
                o[y * qw + x] = s / 16
            }
            return o
        }
        val rough = bestOffset(quarter(frame), quarter(reference), qw, qh, qr, qr) ?: return null
        val cx = Math.round(rough.dx * 4).toInt(); val cy = Math.round(rough.dy * 4).toInt()
        return bestOffset(frame, reference, w, h, max(abs(cx), abs(cy)) + 2, 2, cx, cy)
    }

    /**
     * Offset d (sub-pixel) such that frame(x + d) best matches reference(x), over the buffer minus [inset] on
     * every side, searching (centre) +/- [range]. Null when the best match is on the edge of the range.
     */
    fun bestOffset(frame: FloatArray, reference: FloatArray, w: Int, h: Int, inset: Int, range: Int,
                   centreX: Int = 0, centreY: Int = 0): Shift? {
        if (w <= 2 * inset + 4 || h <= 2 * inset + 4) return null
        val side = 2 * range + 1
        val cost = DoubleArray(side * side)
        for (oy in -range..range) for (ox in -range..range) {
            val dx = centreX + ox; val dy = centreY + oy
            var s = 0.0
            for (y in inset until h - inset) {
                val fy = y + dy
                if (fy < 0 || fy >= h) continue
                val fr = fy * w; val rr = y * w
                for (x in inset until w - inset) {
                    val fx = x + dx
                    if (fx < 0 || fx >= w) continue
                    val d = (frame[fr + fx] - reference[rr + x]).toDouble()
                    s += d * d
                }
            }
            cost[(oy + range) * side + (ox + range)] = s
        }
        var best = 0
        for (i in cost.indices) if (cost[i] < cost[best]) best = i
        val bx = best % side; val by = best / side
        if (bx <= 0 || by <= 0 || bx >= side - 1 || by >= side - 1) return null
        fun vertex(a: Double, b: Double, c: Double): Double {
            val den = a - 2 * b + c
            return if (den > 0) 0.5 * (a - c) / den else 0.0
        }
        val fx = vertex(cost[best - 1], cost[best], cost[best + 1])
        val fy = vertex(cost[best - side], cost[best], cost[best + side])
        return Shift(centreX + bx - range + fx, centreY + by - range + fy)
    }
}
