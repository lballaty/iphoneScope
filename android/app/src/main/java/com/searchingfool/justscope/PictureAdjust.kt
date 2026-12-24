// File: android/app/src/main/java/com/searchingfool/justscope/PictureAdjust.kt
// Description: Picture adjustments for justScope Android (counterpart of the iPhone app's HazeFilter.swift and
//              PictureFilter.swift): Haze (Off/Low/High), Detail 0–10, Contrast −5..+5, Shadows 0–10,
//              Highlights 0–10, applied to every saved photo; the live "Enhanced" view uses the identical maths
//              as a GPU shader (AdjustShader.kt). Order: haze → shadows/highlights → contrast → detail.
//              - Haze removes the grey veil: subtracts the picture's darkest level (its "black point", measured
//                from the picture) scaled by strength, then stretches back, with a little more colour.
//              - Shadows lifts dark tones, Highlights pulls bright tones back, both by luminance so colours keep.
//              - Detail sharpens (3x3 unsharp mask) with a matching noise threshold so grain is not sharpened.
//              Pure Kotlin on ARGB IntArrays: unit-tested without a phone.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.sign

data class Adjustments(
    val haze: Int = 0,        // 0 off, 1 low, 2 high
    val detail: Int = 0,      // 0..10
    val contrast: Int = 0,    // -5..5
    val shadows: Int = 0,     // 0..10
    val highlights: Int = 0,  // 0..10
    /** Edge protection 0..10 (0 = off): keeps the adjustments from drawing halos at strong edges (EdgeProtection). */
    val edge: Int = 0,
) {
    val isNeutral get() = haze == 0 && detail == 0 && contrast == 0 && shadows == 0 && highlights == 0
}

object PictureAdjust {
    val HAZE_STRENGTH = floatArrayOf(0f, 0.6f, 1f)

    /** Haze offset from the picture's dark level (0..1, e.g. its 1st-percentile brightness). */
    fun hazeOffset(a: Adjustments, darkLevel: Float): Float =
        HAZE_STRENGTH[a.haze.coerceIn(0, 2)] * darkLevel.coerceIn(0f, 0.4f)

    /** Dark level from a 64-bin brightness histogram: the level below which 1 % of pixels lie. */
    fun darkLevel(histogram: IntArray): Float {
        val total = histogram.sum()
        if (total == 0) return 0f
        var acc = 0
        for (i in histogram.indices) {
            acc += histogram[i]
            if (acc >= total / 100) return i / 64f
        }
        return 0f
    }

    /** Tone part (everything except Detail) for one pixel, channels 0..1. Returns r, g, b in [out]. */
    fun tone(r0: Float, g0: Float, b0: Float, a: Adjustments, hazeOffset: Float, out: FloatArray) {
        var r = r0; var g = g0; var b = b0
        if (hazeOffset > 0f) {
            val k = 1f / (1f - hazeOffset)
            r = (r - hazeOffset) * k; g = (g - hazeOffset) * k; b = (b - hazeOffset) * k
            val sat = 1f + 0.1f * a.haze
            val l = 0.299f * r + 0.587f * g + 0.114f * b
            r = l + (r - l) * sat; g = l + (g - l) * sat; b = l + (b - l) * sat
        }
        if (a.shadows != 0 || a.highlights != 0) {
            val l = (0.299f * r + 0.587f * g + 0.114f * b).coerceIn(0f, 1f)
            // l(1-l)^3 peaks in the darks and l^3(1-l) in the brights, so each control leaves the other end alone.
            val d = 1 - l
            val lifted = l + a.shadows / 10f * 1.6f * l * d * d * d - a.highlights / 10f * 1.6f * l * l * l * d
            val gain = if (l > 1e-4f) lifted / l else 1f
            r *= gain; g *= gain; b *= gain
        }
        if (a.contrast != 0) {
            val c = 1f + 0.08f * a.contrast
            r = 0.5f + (r - 0.5f) * c; g = 0.5f + (g - 0.5f) * c; b = 0.5f + (b - 0.5f) * c
        }
        out[0] = r.coerceIn(0f, 1f); out[1] = g.coerceIn(0f, 1f); out[2] = b.coerceIn(0f, 1f)
    }

    fun detailAmount(a: Adjustments) = a.detail * 0.15f
    fun detailThreshold(a: Adjustments) = 0.01f + a.detail * 0.002f

    /** Applies all adjustments to an ARGB image (w x h). Returns a new array; [src] is not changed. */
    fun apply(src: IntArray, w: Int, h: Int, a: Adjustments, darkLevel: Float): IntArray =
        src.copyOf().also { applyInPlace(it, w, h, a, darkLevel) }

    /**
     * Applies all adjustments to [px] in place. Works three rows at a time (the sharpening needs the rows above
     * and below), so a 12-megapixel photo needs only a few extra rows of memory, not another copy of the photo.
     */
    fun applyInPlace(px: IntArray, w: Int, h: Int, a: Adjustments, darkLevel: Float) {
        if (a.isNeutral) return
        val off = hazeOffset(a, darkLevel)
        val amount = detailAmount(a); val thr = detailThreshold(a)
        val t = FloatArray(3)
        // Toned rows y-1, y, y+1 (ring of 3), computed from px before row y is overwritten.
        val ring = Array(3) { FloatArray(w * 3) }
        fun toneRow(y: Int, dst: FloatArray) {
            val base = y * w
            for (x in 0 until w) {
                val p = px[base + x]
                tone(((p shr 16) and 255) / 255f, ((p shr 8) and 255) / 255f, (p and 255) / 255f, a, off, t)
                dst[x * 3] = t[0]; dst[x * 3 + 1] = t[1]; dst[x * 3 + 2] = t[2]
            }
        }
        toneRow(0, ring[0])
        if (h > 1) toneRow(1, ring[1])
        // Edge protection: the original rows are fed to the limiter before they are overwritten (rows below y are
        // still original while row y is written), and each adjusted row is limited right after it is written.
        val limiter = if (a.edge > 0) EdgeProtection.RowLimiter(w, h, a.edge) else null
        for (y in 0 until h) {
            if (limiter != null) while (limiter.pushed <= minOf(h - 1, y + limiter.radius)) limiter.pushReference(px, limiter.pushed * w)
            val prev = ring[(y + 2) % 3]; val cur = ring[y % 3]; val next = ring[(y + 1) % 3]
            // Row y+1 must be toned before row y is written (it reads px row y+1, still original).
            if (y + 1 < h && y >= 1) toneRow(y + 1, next)
            val base = y * w
            for (x in 0 until w) {
                var r = 0; var g = 0; var b = 0
                for (ch in 0..2) {
                    var v = cur[x * 3 + ch]
                    if (amount > 0f && x > 0 && y > 0 && x < w - 1 && y < h - 1) {
                        var sum = 0f
                        for (dx in -1..1) {
                            val k = (x + dx) * 3 + ch
                            sum += prev[k] + cur[k] + next[k]
                        }
                        val d = v - sum / 9f
                        v = (v + amount * sign(d) * maxOf(abs(d) - thr, 0f)).coerceIn(0f, 1f)
                    }
                    val q = (v * 255f + 0.5f).toInt()
                    when (ch) { 0 -> r = q; 1 -> g = q; else -> b = q }
                }
                px[base + x] = (px[base + x] and 0xFF000000.toInt()) or (r shl 16) or (g shl 8) or b
            }
            limiter?.limitRow(y, px, base)
        }
    }
}
