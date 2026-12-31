// File: android/app/src/test/java/com/searchingfool/justscope/SyntheticBracket.kt
// Description: Test helper for the Merge bracket tests (ExposureFusionTest, MtbAlignTest, BracketMergePlanTest): a
//              deterministic scene in linear light (textured background, a bright disc that clips at 0 EV, a dark patch
//              with faint texture, optionally a moving blob) and its photos at any EV and pixel shift, encoded as 8-bit
//              gamma 1/2.2 packed ARGB like a camera JPEG decoded by Android.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.pow

object SyntheticBracket {
    const val W = 600
    const val H = 600
    val DISC = Triple(300.0, 300.0, 80.0)            // centre x, y and radius
    val PATCH = intArrayOf(4, 516, 84, 596)          // dark patch x0, y0, x1, y1 (outside the 128 px ring around the disc)
    /** Radius of the moving blob. */
    const val BLOB_R = 18.0

    /** Smooth value noise 0..1 with cells of [cell] px (bilinear between random grid values). */
    fun noise(seed: Int, cell: Int, x: Double, y: Double): Double {
        fun r(i: Int, j: Int): Double {
            var h = i * 374761393 + j * 668265263 + seed * 1442695041
            h = (h xor (h ushr 13)) * 1274126177
            return ((h xor (h ushr 16)) and 0xFFFF) / 65535.0
        }
        val fx = x / cell; val fy = y / cell
        val i = floor(fx).toInt(); val j = floor(fy).toInt()
        val u = fx - i; val v = fy - j
        val a = r(i, j); val b = r(i + 1, j); val c = r(i, j + 1); val d = r(i + 1, j + 1)
        return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v
    }

    /** Linear radiance (R, G, B) of the scene at (x, y). [blob]: centre of a moving checkered orange blob (BLOB_R), or null. */
    fun radiance(x: Double, y: Double, blob: Pair<Double, Double>? = null): DoubleArray {
        val tex = 0.6 + 0.4 * noise(1, 24, x, y) + 0.25 * (noise(2, 6, x, y) - 0.5)
        var l = 0.16 * tex
        var tint = doubleArrayOf(1.05, 1.0, 0.85)
        val (cx, cy, rad) = DISC
        if (hypot(x - cx, y - cy) <= rad) { l = 2.6 * (0.8 + 0.3 * noise(3, 5, x, y)); tint = doubleArrayOf(1.0, 0.95, 0.75) }
        if (x >= PATCH[0] && x < PATCH[2] && y >= PATCH[1] && y < PATCH[3]) l = 0.012 * (0.6 + 0.8 * noise(4, 4, x, y))
        if (blob != null && hypot(x - blob.first, y - blob.second) <= BLOB_R) {
            val checker = ((floor(x / 4).toInt() + floor(y / 4).toInt()) and 1) == 0
            // Not clipped in the +2 EV photo's grey (the motion mask, as the iPhone's, judges only unclipped windows).
            l = if (checker) 0.2 else 0.02; tint = doubleArrayOf(1.2, 0.7, 0.3)
        }
        return doubleArrayOf(l * tint[0], l * tint[1], l * tint[2])
    }

    /**
     * The photo at [ev] (exposure x 2^ev), the camera moved so the photo at (x + dx, y + dy) shows the scene's (x, y),
     * [blob] where the moving blob is in this photo. Packed ARGB, gamma 1/2.2, clipped at 255.
     */
    fun photo(ev: Double, dx: Int = 0, dy: Int = 0, blob: Pair<Double, Double>? = null, w: Int = W, h: Int = H): IntArray {
        val k = 2.0.pow(ev)
        return IntArray(w * h) { i ->
            val x = (i % w - dx).toDouble(); val y = (i / w - dy).toDouble()
            val r = radiance(x, y, blob)
            fun enc(v: Double) = ((v * k).coerceIn(0.0, 1.0).pow(1 / 2.2) * 255 + 0.5).toInt().coerceIn(0, 255)
            (0xFF shl 24) or (enc(r[0]) shl 16) or (enc(r[1]) shl 8) or enc(r[2])
        }
    }

    fun luma255(c: Int): Double = ExposureFusion.luma(c) * 255.0

    /** Mean luma (0..255) of the pixels whose distance from the disc's edge is in [from, to) px. */
    fun ringMean(px: IntArray, from: Double, to: Double, w: Int = W, h: Int = H): Double {
        val (cx, cy, rad) = DISC
        var s = 0.0; var n = 0
        for (y in 0 until h) for (x in 0 until w) {
            val d = hypot(x - cx, y - cy) - rad
            if (d >= from && d < to) { s += luma255(px[y * w + x]); n++ }
        }
        return s / n
    }
}
