// File: android/app/src/main/java/com/searchingfool/justscope/EdgeProtection.kt
// Description: Edge protection for justScope Android (port of the iPhone app's EdgeProtection.swift and the
//              edgeProtection field of PictureFilter.swift, branch release/build6). Sharpening and other local
//              adjustments overshoot at strong edges and leave bright or dark halos. This limits each adjusted
//              pixel's brightness to the darkest and brightest ORIGINAL brightness within a small radius around it
//              (radius = long side / 1600 pixels, at least 1: 3 px on a 12 MP photo), with a tolerance of ±0.004.
//              The correction fades in over 0..0.016 of overshoot (smoothstep), so small, legitimate changes are
//              left alone; the colour differences of the adjusted pixel are kept (the same amount is added to R, G
//              and B). Strength 0..10 as the slider (0 = off, 10 = full limit), mapped to 0..1 as on the iPhone.
//              Brightness is Rec. 709 luma of the gamma-encoded (sRGB) values, as the iPhone's perceptual kernel.
//              Memory: works row by row. RowLimiter keeps (2r+1) rows of the reference's running minimum/maximum
//              for each disc row half-width, (2r+1) x (r+1) x 2 float rows: about 0.9 MB for a 4032-wide photo
//              (r = 3), so it fits the in-place 3-row-ring style of PictureAdjust.applyInPlace without a second
//              copy of the photo. limitInPlace (whole arrays) is a convenience that needs the original as a
//              separate array, i.e. one extra photo-sized IntArray (48 MB at 12 MP) held by the caller.
//              Pure Kotlin (no android.*), unit-tested on the JVM (EdgeProtectionTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object EdgeProtection {
    /** Radius = long side / this, rounded, at least 1 pixel. */
    const val PIXELS_PER_RADIUS = 1600f
    /** Overshoot allowed beyond the local original range (0..1 brightness). */
    const val TOLERANCE = 0.004f
    /** The correction reaches full weight at this much overshoot (smoothstep from 0). */
    const val FADE = 0.016f
    /** Slider range 0..10 (0 = off). */
    const val STRENGTH_MAX = 10

    private const val WR = 0.2126f
    private const val WG = 0.7152f
    private const val WB = 0.0722f

    fun radius(w: Int, h: Int): Int = max(1, (max(w, h) / PIXELS_PER_RADIUS).roundToInt())

    /** Rec. 709 luma of an ARGB pixel's gamma-encoded RGB, 0..1. */
    fun luma(p: Int): Float =
        (WR * ((p shr 16) and 255) + WG * ((p shr 8) and 255) + WB * (p and 255)) / 255f

    /** Half-width of the disc's row at vertical offset [dy] (disc of radius about r + 0.5). */
    internal fun halfWidth(r: Int, dy: Int): Int {
        var hw = 0
        while ((hw + 1) * (hw + 1) + dy * dy <= r * r + r) hw++
        return hw
    }

    /**
     * Limits one adjusted ARGB pixel to the local original range [low]..[high] (0..1 luma), [strength] 0..1.
     * Alpha is kept.
     */
    fun limitPixel(adjusted: Int, low: Float, high: Float, strength: Float): Int {
        val l = luma(adjusted)
        val limited = l.coerceIn(low - TOLERANCE, high + TOLERANCE)
        val change = limited - l
        if (change == 0f) return adjusted
        val t = (abs(change) / FADE).coerceIn(0f, 1f)
        val add = strength * t * t * (3 - 2 * t) * change * 255f
        if (abs(add) < 0.5f) return adjusted
        val r = (((adjusted shr 16) and 255) + add).roundToInt().coerceIn(0, 255)
        val g = (((adjusted shr 8) and 255) + add).roundToInt().coerceIn(0, 255)
        val b = ((adjusted and 255) + add).roundToInt().coerceIn(0, 255)
        return (adjusted and 0xFF000000.toInt()) or (r shl 16) or (g shl 8) or b
    }

    /**
     * Whole-image convenience: limits [adjusted] (ARGB, [w] x [h], changed in place) to the local range of
     * [reference] (the picture before the adjustment, same size). [strength] 0..10. Needs both arrays in memory.
     */
    fun limitInPlace(adjusted: IntArray, reference: IntArray, w: Int, h: Int, strength: Int) {
        if (strength <= 0) return
        val limiter = RowLimiter(w, h, strength)
        var pushed = 0
        for (y in 0 until h) {
            while (pushed < h && pushed <= y + limiter.radius) { limiter.pushReference(reference, pushed * w); pushed++ }
            limiter.limitRow(y, adjusted, y * w)
        }
    }

    /**
     * Streaming limiter for photos processed a row at a time.
     *
     * Use: push the ORIGINAL rows in order with [pushReference]; once rows up to min(h - 1, y + radius) are pushed,
     * call [limitRow] for adjusted row y, before pushing row y + radius + 1 (the ring holds 2 x radius + 1 rows).
     * In an in-place pass like PictureAdjust.applyInPlace, rows below y are still original while row y is being
     * written, so the caller can push them from the same array just before writing row y.
     */
    class RowLimiter(private val w: Int, private val h: Int, strength: Int) {
        val radius = radius(w, h)
        private val strength01 = strength.coerceIn(0, STRENGTH_MAX) / STRENGTH_MAX.toFloat()
        private val slots = 2 * radius + 1
        /** For each disc row offset |dy| (0..r), its half-width. */
        private val hw = IntArray(radius + 1) { halfWidth(radius, it) }
        /** Distinct half-widths, and for each |dy| the index of its half-width. */
        private val widths = hw.distinct().sorted().toIntArray()
        private val widthIndex = IntArray(radius + 1) { widths.indexOf(hw[it]) }
        /** ring[slot][k] = running minimum / maximum of a reference row over half-width widths[k]. */
        private val ringMin = Array(slots) { Array(widths.size) { FloatArray(w) } }
        private val ringMax = Array(slots) { Array(widths.size) { FloatArray(w) } }
        private val lumaRow = FloatArray(w)
        /** Rows pushed so far. */
        var pushed = 0; private set

        /** Pushes the next original row (ARGB, [w] pixels from [offset] in [row]). */
        fun pushReference(row: IntArray, offset: Int) {
            check(pushed < h) { "all $h reference rows already pushed" }
            for (x in 0 until w) lumaRow[x] = luma(row[offset + x])
            val slot = pushed % slots
            for (k in widths.indices) {
                val half = widths[k]
                val mn = ringMin[slot][k]; val mx = ringMax[slot][k]
                for (x in 0 until w) {
                    var lo = lumaRow[x]; var hi = lo
                    val a = max(0, x - half); val b = min(w - 1, x + half)
                    for (i in a..b) { val v = lumaRow[i]; if (v < lo) lo = v; if (v > hi) hi = v }
                    mn[x] = lo; mx[x] = hi
                }
            }
            pushed++
        }

        /** True when [limitRow] may be called for row [y]. */
        fun ready(y: Int) = pushed > min(h - 1, y + radius) && pushed - 1 - (y - radius).coerceAtLeast(0) < slots

        /** Limits adjusted row [y] ([w] pixels from [offset] in [row]) in place. */
        fun limitRow(y: Int, row: IntArray, offset: Int) {
            if (strength01 <= 0f) return
            check(ready(y)) { "row $y: reference rows not ready (pushed $pushed, radius $radius)" }
            val y0 = max(0, y - radius); val y1 = min(h - 1, y + radius)
            for (x in 0 until w) {
                var lo = Float.MAX_VALUE; var hi = -Float.MAX_VALUE
                for (yy in y0..y1) {
                    val k = widthIndex[abs(yy - y)]
                    val slot = yy % slots
                    val a = ringMin[slot][k][x]; val b = ringMax[slot][k][x]
                    if (a < lo) lo = a
                    if (b > hi) hi = b
                }
                row[offset + x] = limitPixel(row[offset + x], lo, hi, strength01)
            }
        }
    }
}
