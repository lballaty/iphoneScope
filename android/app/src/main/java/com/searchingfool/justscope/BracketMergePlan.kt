// File: android/app/src/main/java/com/searchingfool/justscope/BracketMergePlan.kt
// Description: Merge bracket (build 13 E3; Design/Merge-Exposures.md), the pure parts that BracketMerge.kt runs on the
//              save thread: the memory guard (merge at a smaller long side, 3000 then 2000 px, when the free heap is
//              below 1.5 x the estimate), the shared crop of the aligned photos (refused below 60 %), the motion mask
//              ported from the iPhone's ExposureMerge.motionMask / boxSums with the same numbers (histogram match onto
//              the reference over pixels usable in both, 0.04 < v < 0.94; windowed correlation, radius max(3, w / 128);
//              judged where at least 97 % of the window is usable; moving where the correlation ramps from 0.7 to 0.5,
//              or in flat windows where the brightness differs by 0.15 to 0.25, or texture is in one photo only; grown by
//              the window; refused above 30 %), the refusal reasons (the iPhone's codes), and the texts: source names,
//              the setup record's merge fields, the caption and the [MERGE_BRACKET] log lines. Pure Kotlin, JVM-tested
//              (BracketMergePlanTest, ExposureFusionTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

object BracketMergePlan {
    const val METHOD = "ExposureFusion/1"
    /** Long side of the grey copies the motion is found on (the iPhone's workLongSide). */
    const val WORK_LONG_SIDE = 1024
    const val MAX_SHIFT_FRACTION = 0.1
    const val MIN_COVERAGE = 0.6
    const val MAX_MOVING_FRACTION = 0.3
    /**
     * Heap per megapixel merged, MB: the fusion's running sums (3 channels + weights, 4/3 for the pyramid, floats: 21 B
     * per pixel), one photo's weight pyramid and Laplacian work planes (about 17 B), its decoded pixels, the result and
     * the grey copies for alignment (about 16 B): about 54 B per pixel.
     */
    const val MB_PER_MEGAPIXEL = 54.0
    /** Long sides tried when memory is short (the full photo first). */
    val SMALLER_SIDES = listOf(3000, 2000)

    fun estimateMB(w: Int, h: Int): Double = w.toDouble() * h / 1_000_000 * MB_PER_MEGAPIXEL

    /** What the guard chose: merge at full size (longSide null), at a smaller long side, or not at all (refused). */
    data class SizeChoice(val longSide: Int?, val refused: Boolean)

    /** Full size when the free memory is unknown or at least 1.5 x the estimate, else the first smaller side that fits. */
    fun longSide(w: Int, h: Int, availableMB: Double?): SizeChoice {
        if (availableMB == null || availableMB >= 1.5 * estimateMB(w, h)) return SizeChoice(null, false)
        val long = max(w, h)
        for (side in SMALLER_SIDES) if (side < long) {
            val k = side.toDouble() / long
            if (availableMB >= 1.5 * estimateMB((w * k).toInt(), (h * k).toInt())) return SizeChoice(side, false)
        }
        return SizeChoice(null, true)
    }

    /** Merged size of a [w] x [h] photo at [longSide] (null = as it is). */
    fun scaledSize(w: Int, h: Int, longSide: Int?): Pair<Int, Int> {
        if (longSide == null || longSide >= max(w, h)) return w to h
        val k = longSide.toDouble() / max(w, h)
        return max((w * k).toInt(), 1) to max((h * k).toInt(), 1)
    }

    /** Why a merge was refused (the iPhone's ExposureMerge.Refusal codes, plus memory). */
    sealed class Refusal(val code: String, val logText: String) {
        class Count(n: Int) : Refusal("count", "$n photo(s); 2-5 can be merged")
        class DifferentShapes(what: String) : Refusal("different-shapes", "the photos have different shapes ($what)")
        class NotEnoughDetail(photo: Int) : Refusal("not-enough-detail", "photo ${photo + 1} has too little detail to line up")
        class FramingChanged(photo: Int, what: String) : Refusal("framing-changed", "photo ${photo + 1}: framing changed too much ($what)")
        class SmallOverlap(percent: Int) : Refusal("small-overlap", "the photos share only $percent % of the frame")
        class TooMuchMotion(photo: Int, percent: Int) : Refusal("too-much-motion", "$percent % of photo ${photo + 1} moved against the reference")
        class Memory(needMB: Int, freeMB: Int) : Refusal("memory", "too little memory even at 2000 px (needs about $needMB MB x 1.5, $freeMB MB free)")
    }

    /** A rectangle of whole pixels in the reference's coordinates. */
    data class Crop(val x: Int, val y: Int, val w: Int, val h: Int) {
        fun coverage(fullW: Int, fullH: Int): Double = w.toDouble() * h / (fullW.toDouble() * fullH)
        val text get() = "$x,$y ${w}x$h"
    }

    /**
     * The area every photo covers: photo i at (x + dx_i, y + dy_i) shows reference (x, y), so the reference x runs from
     * max(0, -dx) to min(w, w - dx) for each photo.
     */
    fun crop(shifts: List<Pair<Int, Int>>, w: Int, h: Int): Crop {
        var x0 = 0; var y0 = 0; var x1 = w; var y1 = h
        for ((dx, dy) in shifts) {
            x0 = max(x0, -dx); x1 = min(x1, w - dx)
            y0 = max(y0, -dy); y1 = min(y1, h - dy)
        }
        return Crop(x0, y0, max(0, x1 - x0), max(0, y1 - y0))
    }

    /** A photo's pixels ([argb], [w] x [h]) cut to [crop] after its shift (dx, dy): the aligned crop, row 0 at the top. */
    fun cropShifted(argb: IntArray, w: Int, crop: Crop, dx: Int, dy: Int): IntArray {
        val out = IntArray(crop.w * crop.h)
        for (y in 0 until crop.h) System.arraycopy(argb, (crop.y + y + dy) * w + crop.x + dx, out, y * crop.w, crop.w)
        return out
    }

    /** Grey 0..255 of packed ARGB pixels (Rec. 709 luma, as the fusion's). */
    fun grey(argb: IntArray): IntArray = IntArray(argb.size) { (ExposureFusion.luma(argb[it]) * 255 + 0.5f).toInt().coerceIn(0, 255) }

    /** A grey 0..255 picture cut to [crop] after its shift, averaged down to a long side of at most [longSide], as 0..1. */
    fun workGrey(g: IntArray, w: Int, crop: Crop, dx: Int, dy: Int, longSide: Int = WORK_LONG_SIDE): Triple<FloatArray, Int, Int> {
        val k = min(1.0, longSide.toDouble() / max(crop.w, crop.h))
        val ow = max((crop.w * k).roundToInt(), 1); val oh = max((crop.h * k).roundToInt(), 1)
        val sum = FloatArray(ow * oh); val n = IntArray(ow * oh)
        for (y in 0 until crop.h) {
            val oy = min(oh - 1, (y * k).toInt())
            val row = (crop.y + y + dy) * w + crop.x + dx
            for (x in 0 until crop.w) {
                val o = oy * ow + min(ow - 1, (x * k).toInt())
                sum[o] += g[row + x]; n[o]++
            }
        }
        return Triple(FloatArray(ow * oh) { if (n[it] > 0) sum[it] / n[it] / 255f else 0f }, ow, oh)
    }

    /** Where a photo moved against the reference: 0..1 per cell of a grid over the crop (row 0 at the top). */
    class MotionMask(val width: Int, val height: Int, val values: FloatArray) {
        /** Bilinear value at (u, v), each 0..1 across the crop from the top left. */
        fun value(u: Float, v: Float): Float {
            val x = min(max(u * width - 0.5f, 0f), (width - 1).toFloat())
            val y = min(max(v * height - 0.5f, 0f), (height - 1).toFloat())
            val x0 = x.toInt(); val y0 = y.toInt(); val x1 = min(x0 + 1, width - 1); val y1 = min(y0 + 1, height - 1)
            val fx = x - x0; val fy = y - y0
            val a = values[y0 * width + x0]; val b = values[y0 * width + x1]
            val c = values[y1 * width + x0]; val d = values[y1 * width + x1]
            return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
        }

        /** The photo's keep plane at [w] x [h]: 1 - mask (0 where it moved). */
        fun keep(w: Int, h: Int): FloatArray {
            val out = FloatArray(w * h)
            for (y in 0 until h) {
                val v = (y + 0.5f) / h
                for (x in 0 until w) out[y * w + x] = 1 - value((x + 0.5f) / w, v)
            }
            return out
        }
    }

    /**
     * The iPhone's ExposureMerge.motionMask: windowed comparison of a photo with the reference after matching its
     * brightness to the reference's. Returns the mask and the share of the judged pixels that moved.
     */
    fun motionMask(photo: FloatArray, reference: FloatArray, w: Int, h: Int): Pair<MotionMask, Float> {
        val n = w * h
        fun level(v: Float) = min(max((v * 255 + 0.5f).toInt(), 0), 255)
        fun usable(v: Float) = v > 0.04f && v < 0.94f
        val hp = DoubleArray(256); val hr = DoubleArray(256)
        for (i in 0 until n) if (usable(photo[i]) && usable(reference[i])) { hp[level(photo[i])] += 1.0; hr[level(reference[i])] += 1.0 }
        val lut = FloatArray(256) { it / 255f }
        val tp = hp.sum(); val tr = hr.sum()
        if (tp > 100 && tr > 100) {
            var cp = 0.0; var cr = 0.0; var u = 0
            val cdfR = DoubleArray(256)
            for (v in 0 until 256) { cr += hr[v] / tr; cdfR[v] = cr }
            for (v in 0 until 256) {
                cp += hp[v] / tp
                while (u < 255 && cdfR[u] < cp) u++
                lut[v] = u / 255f
            }
        }
        val x = FloatArray(n) { lut[level(photo[it])] }
        val valid = FloatArray(n) { if (usable(photo[it]) && usable(reference[it])) 1f else 0f }
        val radius = max(3, w / 128)
        val sv = boxSums(valid, w, h, radius)
        val sx = boxSums(FloatArray(n) { x[it] * valid[it] }, w, h, radius)
        val sy = boxSums(FloatArray(n) { reference[it] * valid[it] }, w, h, radius)
        val sxx = boxSums(FloatArray(n) { x[it] * x[it] * valid[it] }, w, h, radius)
        val syy = boxSums(FloatArray(n) { reference[it] * reference[it] * valid[it] }, w, h, radius)
        val sxy = boxSums(FloatArray(n) { x[it] * reference[it] * valid[it] }, w, h, radius)
        val area = ((2 * radius + 1) * (2 * radius + 1)).toFloat()
        val raw = FloatArray(n)
        var judged = 0; var moved = 0f
        for (i in 0 until n) {
            val c = sv[i]
            // Nearly all usable: at a clipping edge the unclipped rest of the texture correlates poorly by itself.
            if (c < 0.97f * area) continue
            judged++
            val mx = sx[i] / c; val my = sy[i] / c
            val vx = max(sxx[i] / c - mx * mx, 0f); val vy = max(syy[i] / c - my * my, 0f)
            val dx = sqrt(vx); val dy = sqrt(vy)
            var m: Float
            if (max(dx, dy) < 0.02f) {
                m = min(max((abs(mx - my) - 0.15f) / 0.1f, 0f), 1f)
            } else {
                val ncc = (sxy[i] / c - mx * my) / max(dx * dy, 1e-6f)
                m = min(max((0.7f - ncc) / 0.2f, 0f), 1f)
                if (min(dx, dy) < 0.25f * max(dx, dy)) m = max(m, 1f)
            }
            raw[i] = m
            moved += m
        }
        // Grown a little, so the edges of a moving thing are left out too.
        val grown = boxSums(raw, w, h, radius).let { s -> FloatArray(n) { min(1f, 2 * s[it] / area) } }
        return MotionMask(w, h, grown) to (if (judged > 0) moved / judged else 0f)
    }

    /** Sum of each (2r+1)² window (clamped at the edges), from an integral image. */
    fun boxSums(v: FloatArray, w: Int, h: Int, r: Int): FloatArray {
        val integral = DoubleArray((w + 1) * (h + 1))
        for (y in 0 until h) {
            var row = 0.0
            for (x in 0 until w) {
                row += v[y * w + x]
                integral[(y + 1) * (w + 1) + x + 1] = integral[y * (w + 1) + x + 1] + row
            }
        }
        val out = FloatArray(w * h)
        for (y in 0 until h) {
            val y0 = max(y - r, 0); val y1 = min(y + r + 1, h)
            for (x in 0 until w) {
                val x0 = max(x - r, 0); val x1 = min(x + r + 1, w)
                out[y * w + x] = (integral[y1 * (w + 1) + x1] - integral[y0 * (w + 1) + x1] - integral[y1 * (w + 1) + x0] + integral[y0 * (w + 1) + x0]).toFloat()
            }
        }
        return out
    }

    // ---- texts: record, caption, log ----

    /** One photo of the bracket as merged: its place (1-based), EV and name when it has one. */
    data class Source(val index: Int, val ev: Double, val name: String?)

    /** "B1A2B3C4D #1 0 EV IMG_0001" (the iPhone's BracketMerge.sourceNames). */
    fun sourceNames(id: String, sources: List<Source>): List<String> =
        sources.map { s -> "$id #${s.index} ${Bracketing.evText(s.ev)} EV" + (s.name?.let { " $it" } ?: "") }

    fun alignmentText(dx: Int, dy: Int): String = "$dx,$dy px"

    fun movingText(moving: List<Float>): String = moving.joinToString(", ") { String.format(Locale.US, "%.1f%%", it * 100) }

    /** The merged photo's setup record fields (the iPhone's names; mergeReference is the reference's source name). */
    fun recordFields(id: String, sources: List<Source>, referenceIndex: Int, shifts: List<Pair<Int, Int>>, crop: Crop, fullW: Int, fullH: Int,
                     moving: List<Float>, millis: Long, peakMB: Double, longSide: Int?): Map<String, Any> {
        val names = sourceNames(id, sources)
        return buildMap {
            put("mode", "MergedBracket"); put("bracketId", id); put("bracketCount", sources.size)
            put("mergeMethod", METHOD); put("mergeSourceCount", sources.size)
            put("mergeSources", names.joinToString(", ")); put("mergeReference", names[referenceIndex])
            put("mergeAlignment", shifts.joinToString("; ") { alignmentText(it.first, it.second) })
            put("mergeCrop", "${crop.text} of ${fullW}x$fullH"); put("mergeMoving", movingText(moving))
            put("mergeMillis", millis); put("mergePeakMB", String.format(Locale.US, "%.0f", peakMB))
            longSide?.let { put("mergeLongSide", it) }
        }
    }

    /** "justScope · Merged bracket of 3 (B1A2B3C4D), 0, -1, +1 EV": the caption's start (the setup caption follows). */
    fun caption(id: String, evs: List<Double>): String =
        "justScope · Merged bracket of ${evs.size} ($id), " + evs.joinToString(", ") { Bracketing.evText(it) } + " EV"

    fun mb(v: Double?): String = v?.let { String.format(Locale.US, "%.0f", it) } ?: "unknown"

    fun startLine(id: String, photos: Int, w: Int, h: Int, availableMB: Double?, choice: SizeChoice): String =
        "merged bracket $id start: $photos photos ${w}x$h, estimate ${mb(estimateMB(w, h))} MB, available ${mb(availableMB)} MB" +
            (if (choice.refused) ", too little memory even at 2000 px" else choice.longSide?.let { ", merged at $it px (memory)" } ?: "") + " [MERGE_BRACKET]"

    fun alignLine(id: String, photo: Int, r: MtbAlign.Result): String = String.format(Locale.US,
        "merged bracket %s: align photo %d to 1: shift %d,%d px, %.1f %% bits disagree, %.0f %% usable, %d levels [MERGE_BRACKET]",
        id, photo, r.dx, r.dy, r.errorShare * 100, r.usable * 100, r.levels)

    fun motionLine(id: String, moving: List<Float>, crop: Crop, fullW: Int, fullH: Int, ms: Long): String = String.format(Locale.US,
        "merged bracket %s: shared crop %s of %dx%d (%.1f %%); motion %s, %d ms [MERGE_BRACKET]", id, crop.text, fullW, fullH,
        crop.coverage(fullW, fullH) * 100, moving.mapIndexed { i, m -> "photo ${i + 1} " + String.format(Locale.US, "%.1f %%", m * 100) }.joinToString(", "), ms)

    fun doneLine(id: String, photos: Int, fullW: Int, fullH: Int, outW: Int, outH: Int, totalMs: Long, alignMs: Long, blendMs: Long,
                 peakMB: Double, beforeMB: Double?, afterMB: Double?, longSide: Int?): String = String.format(Locale.US,
        "merged bracket %s: %d photos %dx%d -> %dx%d%s in %d ms (align %d, blend %d), memory peak +%.0f MB, available %s -> %s MB [MERGE_BRACKET]",
        id, photos, fullW, fullH, outW, outH, longSide?.let { " (at $it px for memory)" } ?: "", totalMs, alignMs, blendMs, peakMB, mb(beforeMB), mb(afterMB))

    fun refusedLine(id: String, r: Refusal, totalMs: Long, beforeMB: Double?, afterMB: Double?): String =
        "merged bracket $id: refused (${r.code}: ${r.logText}) after $totalMs ms, available ${mb(beforeMB)} -> ${mb(afterMB)} MB [MERGE_BRACKET]"

    fun failedLine(id: String, why: String, beforeMB: Double?, afterMB: Double?): String =
        "merged bracket $id: FAILED ($why), available ${mb(beforeMB)} -> ${mb(afterMB)} MB [MERGE_BRACKET]"
}
