// File: android/app/src/main/java/com/searchingfool/justscope/Stacker.kt
// Description: Stack mode (counterpart of the iPhone app's PhotoStacker.swift): 12 photos with focus, exposure
//              and colour held, the 3 blurriest dropped, the rest lined up on the sharpest and averaged, so grain
//              falls (about a quarter for 9 frames) while detail stays. Frames that moved too far are left out.
//              - align(): whole-picture shift between two grey images, coarse on a small copy then refined
//                (sub-pixel), the same block-matching idea as the shake meter;
//              - StackAccumulator: adds shifted frames into 16-bit sums of linear light (as the iPhone averages)
//                with a per-pixel count (12 frames of white fit in 16 bits), so a 12-megapixel stack needs ~90 MB, not a float copy per frame; frames can be
//                added in horizontal bands so a whole decoded photo never has to be held as an int array.
//              Pure Kotlin, unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Lucky and Stack say so when fewer than half of the frames they meant to combine lined up (the iPhone's
 * FewFramesLinedUp, PhotoStacker.swift): only judged when at least 4 were meant to be. Added 2026-12-26 by
 * Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2).
 */
object FewFramesLinedUp {
    fun isFew(used: Int, intended: Int): Boolean = intended >= 4 && used * 2 < intended
}

object Stacker {
    const val FRAMES = 12
    const val DROP = 3

    /** Grey value of an ARGB pixel. */
    fun grey(p: Int) = (((p shr 16) and 255) * 77 + ((p shr 8) and 255) * 150 + (p and 255) * 29) shr 8

    private fun sad(a: IntArray, b: IntArray, w: Int, h: Int, dx: Int, dy: Int, margin: Int): Double {
        var s = 0L; var n = 0
        var y = margin
        while (y < h - margin) {
            var x = margin
            while (x < w - margin) {
                s += abs(a[y * w + x] - b[(y + dy) * w + (x + dx)]); n++
                x += 1
            }
            y += 1
        }
        return if (n == 0) Double.MAX_VALUE else s.toDouble() / n
    }

    /**
     * Shift (dx, dy) such that img(x + dx, y + dy) matches ref(x, y), searched within ±[range] pixels, with
     * parabolic sub-pixel refinement. Both images w x h grey. Null when the best match is on the edge of the search:
     * the true shift is probably outside it, and an edge minimum is not a match (B6 research note: a ~150 px move was
     * matched wrongly this way). Stack itself now lines up with StackAlign; this stays for small searches.
     */
    fun align(ref: IntArray, img: IntArray, w: Int, h: Int, range: Int): Pair<Float, Float>? {
        var best = Double.MAX_VALUE; var bx = 0; var by = 0
        for (dy in -range..range) for (dx in -range..range) {
            val s = sad(ref, img, w, h, dx, dy, range + 1)
            if (s < best) { best = s; bx = dx; by = dy }
        }
        if (abs(bx) >= range || abs(by) >= range) return null
        fun refine(m: Double, c: Double, p: Double): Double {
            val d = m - 2 * c + p
            return if (d <= 0) 0.0 else ((m - p) / (2 * d)).coerceIn(-0.5, 0.5)
        }
        val fx = if (abs(bx) < range) bx + refine(sad(ref, img, w, h, bx - 1, by, range + 1), best, sad(ref, img, w, h, bx + 1, by, range + 1)) else bx.toDouble()
        val fy = if (abs(by) < range) by + refine(sad(ref, img, w, h, bx, by - 1, range + 1), best, sad(ref, img, w, h, bx, by + 1, range + 1)) else by.toDouble()
        return Pair(fx.toFloat(), fy.toFloat())
    }

    /** Mean absolute difference between ref and img shifted by (dx, dy), away from the edges. */
    fun matchError(ref: IntArray, img: IntArray, w: Int, h: Int, dx: Int, dy: Int): Double =
        sad(ref, img, w, h, dx, dy, maxOf(abs(dx), abs(dy)) + 1)

    /** Which frames to stack: drops the [DROP] least sharp (never below 2 frames). Returns kept indices. */
    fun keep(sharpness: List<Double>): List<Int> {
        val drop = minOf(DROP, maxOf(0, sharpness.size - 2))
        return sharpness.indices.sortedByDescending { sharpness[it] }.take(sharpness.size - drop).sorted()
    }

    /** A frame whose shift is over 5 % of the picture width moved too far to line up well. */
    fun tooFar(dx: Float, dy: Float, w: Int) = maxOf(abs(dx), abs(dy)) > w * 0.05f
}

/**
 * Sums of shifted frames. Add frames (or bands of rows of a frame), then read the average. Averaged in linear light
 * as the iPhone (Core Image's working space): each 8-bit level is added as its linear value scaled to [SCALE], so
 * up to [Stacker.FRAMES] frames still fit the 16-bit sums.
 */
class StackAccumulator(val w: Int, val h: Int) {
    companion object {
        /** Linear 1.0 in the sums: 12 frames of white fit in 16 bits. */
        const val SCALE = 65535 / Stacker.FRAMES
        private val LIN = IntArray(256) { (LinearLight.fromLevel(it) * SCALE).roundToInt() }
    }
    private val sum = ShortArray(w * h * 3)
    private val count = ByteArray(w * h)
    var frames = 0
        private set

    /**
     * Adds rows [y0, y0 + rows) of a frame (ARGB [band], [rows] x w) placed with integer shift (dx, dy): the
     * frame pixel at (x, y) lands on (x - dx, y - dy) of the reference.
     */
    fun addBand(band: IntArray, y0: Int, rows: Int, dx: Int, dy: Int) {
        for (r in 0 until rows) {
            val ty = y0 + r - dy
            if (ty < 0 || ty >= h) continue
            for (x in 0 until w) {
                val tx = x - dx
                if (tx < 0 || tx >= w) continue
                val p = band[r * w + x]
                val i = ty * w + tx
                sum[i * 3] = (sum[i * 3] + LIN[(p shr 16) and 255]).toShort()
                sum[i * 3 + 1] = (sum[i * 3 + 1] + LIN[(p shr 8) and 255]).toShort()
                sum[i * 3 + 2] = (sum[i * 3 + 2] + LIN[p and 255]).toShort()
                count[i]++
            }
        }
    }

    fun frameDone() { frames++ }

    /** Linear-light average of sample [i] (pixel i / 3, channel i % 3, R G B), 0..1, for Stack's 16-bit TIFF (J15). */
    fun linearSample(i: Int): Double =
        (sum[i].toInt() and 0xFFFF) / (count[i / 3].toInt().coerceAtLeast(1) * SCALE.toDouble())

    /** Averaged rows [y0, y0 + rows) as ARGB into [out]. */
    fun averageBand(out: IntArray, y0: Int, rows: Int) {
        for (r in 0 until rows) for (x in 0 until w) {
            val i = (y0 + r) * w + x
            val d = count[i].toInt().coerceAtLeast(1) * SCALE.toFloat()
            val rr = LinearLight.toLevel((sum[i * 3].toInt() and 0xFFFF) / d)
            val g = LinearLight.toLevel((sum[i * 3 + 1].toInt() and 0xFFFF) / d)
            val b = LinearLight.toLevel((sum[i * 3 + 2].toInt() and 0xFFFF) / d)
            out[r * w + x] = (0xFF shl 24) or (rr shl 16) or (g shl 8) or b
        }
    }
}
