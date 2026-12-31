// File: android/app/src/main/java/com/searchingfool/justscope/ExposureFusion.kt
// Description: Exposure fusion (Mertens, Kautz and Van Reeth, "Exposure Fusion", 2007), the Kotlin port of the iPhone's
//              DigiScope/Review/ExposureFusion.swift with the same numbers, for Merge bracket (build 13 E3,
//              BracketMerge.kt): each aligned photo gets a per-pixel weight (|Laplacian of luma| + 0.05) x
//              (saturation + 0.05) x well-exposedness (Gaussian around 0.5, sigma 0.2, product over R, G, B), and the
//              photos are blended in a Laplacian pyramid weighted by the Gaussian pyramid of the weights (binomial
//              1-4-6-4-1 kernel, edges clamped, halved until the short side is below 32 -> 16). One photo is resident
//              at a time: its weighted Laplacian levels are added to running sums as they are made, then it is dropped.
//              A keep mask (motion, BracketMergePlan.motionMask) scales a photo's weight, so moving areas come from the
//              reference alone. Works on the photos' encoded (gamma) values, 8 bits in and out. Pixels are packed ARGB
//              ints as Android's Bitmap.getPixels gives them. Rows in parallel bands. Pure Kotlin (no android.*), so
//              it is JVM-tested (ExposureFusionTest). Memory: about 36 bytes per pixel for the running sums and one
//              photo's pyramids (BracketMergePlan.estimateMB).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

object ExposureFusion {
    /** One channel of floats, row 0 at the top. */
    class Plane(val width: Int, val height: Int, val p: FloatArray = FloatArray(width * height))

    /** Weight constants (the iPhone's): the floors keep flat grey areas from having zero weight. */
    data class Weights(val contrastFloor: Float = 0.05f, val saturationFloor: Float = 0.05f, val sigma: Float = 0.2f)

    /** Running sums: the weighted Laplacian pyramid of each channel and the pyramid of the weights. */
    class Accumulator(val width: Int, val height: Int, val weights: Weights = Weights()) {
        val levels = levelCount(width, height)
        private val sizes: List<Pair<Int, Int>> = buildList {
            var w = width; var h = height
            repeat(levels) { add(w to h); w = (w + 1) / 2; h = (h + 1) / 2 }
        }
        private var sums: Array<Array<Plane>> = Array(3) { Array(levels) { l -> Plane(sizes[l].first, sizes[l].second) } }
        private val weightSums: Array<Plane> = Array(levels) { l -> Plane(sizes[l].first, sizes[l].second) }
        var frames = 0
            private set

        /**
         * Adds one photo ([argb], width x height, row 0 at the top). [keep] (0..1 per pixel, may be null) scales the
         * photo's weight, e.g. 0 where it moved against the reference.
         */
        fun add(argb: IntArray, keep: FloatArray? = null) {
            require(argb.size >= width * height)
            val weight = weightPlane(argb, width, height, weights, keep)
            val gw = gaussianPyramid(weight, levels)
            for (l in 0 until levels) addInto(gw[l], weightSums[l])
            for (c in 0 until 3) {
                val shift = 16 - 8 * c
                var current = Plane(width, height)
                rows(height) { y ->
                    val row = y * width
                    for (x in 0 until width) current.p[row + x] = ((argb[row + x] shr shift) and 0xFF) / 255f
                }
                // Laplacian level by level, each added at once: only two levels are held, not the whole pyramid.
                for (l in 0 until levels) {
                    if (l == levels - 1) { addProduct(current, gw[l], sums[c][l]); break }
                    val next = down(current)
                    val up = up(next, current.width, current.height)
                    addDifferenceProduct(current, up, gw[l], sums[c][l])
                    current = next
                }
            }
            frames++
        }

        /** The blended picture, packed ARGB (alpha 255), values clamped to 0..1. Normalises in place: call once. */
        fun result(): IntArray {
            val out = IntArray(width * height) { 0xFF shl 24 }
            for (c in 0 until 3) {
                for (l in 0 until levels) {
                    val s = sums[c][l].p; val w = weightSums[l].p
                    for (i in s.indices) s[i] /= max(w[i], 1e-12f)
                }
                val plane = collapse(sums[c])
                sums[c] = emptyArray()
                val shift = 16 - 8 * c
                rows(height) { y ->
                    val row = y * width
                    for (x in 0 until width) {
                        val f = min(max(plane.p[row + x], 0f), 1f)
                        out[row + x] = out[row + x] or ((f * 255 + 0.5f).toInt() shl shift)
                    }
                }
            }
            return out
        }
    }

    /** Pyramid depth: halve until the shorter side is below 32 (then one more level: about 8 levels at 12 MP). */
    fun levelCount(width: Int, height: Int): Int {
        var n = 1; var s = min(width, height)
        while (s >= 32) { s = (s + 1) / 2; n++ }
        return n
    }

    /** Luma 0..1 of a packed ARGB pixel (Rec. 709 weights, on the encoded values, as the iPhone). */
    fun luma(c: Int): Float =
        (0.2126f * ((c shr 16) and 0xFF) + 0.7152f * ((c shr 8) and 0xFF) + 0.0722f * (c and 0xFF)) / 255f

    /** Mertens weight of each pixel: (contrast + floor) x (saturation + floor) x well-exposedness, times keep. */
    fun weightPlane(argb: IntArray, width: Int, height: Int, weights: Weights, keep: FloatArray?): Plane {
        val out = Plane(width, height)
        val inv2s2 = 1f / (2 * weights.sigma * weights.sigma)
        val well = FloatArray(256) { v -> val d = v / 255f - 0.5f; exp(-d * d * inv2s2) }
        rows(height) { y ->
            val ym = max(y - 1, 0); val yp = min(y + 1, height - 1)
            for (x in 0 until width) {
                val c = argb[y * width + x]
                val ri = (c shr 16) and 0xFF; val gi = (c shr 8) and 0xFF; val bi = c and 0xFF
                val r = ri / 255f; val g = gi / 255f; val b = bi / 255f
                val centre = 0.2126f * r + 0.7152f * g + 0.0722f * b
                val lap = 4 * centre - luma(argb[y * width + max(x - 1, 0)]) - luma(argb[y * width + min(x + 1, width - 1)]) -
                    luma(argb[ym * width + x]) - luma(argb[yp * width + x])
                val mean = (r + g + b) / 3
                val sat = sqrt(((r - mean) * (r - mean) + (g - mean) * (g - mean) + (b - mean) * (b - mean)) / 3)
                val wellExposed = well[ri] * well[gi] * well[bi]
                var w = (abs(lap) + weights.contrastFloor) * (sat + weights.saturationFloor) * wellExposed + 1e-9f
                if (keep != null) w *= keep[y * width + x]
                out.p[y * width + x] = max(w, 1e-12f)
            }
        }
        return out
    }

    // ---- pyramids (binomial 1-4-6-4-1 kernel, edges clamped) ----

    fun gaussianPyramid(base: Plane, levels: Int): List<Plane> {
        val out = ArrayList<Plane>(levels); out.add(base)
        for (l in 1 until max(levels, 1)) out.add(down(out[out.size - 1]))
        return out
    }

    fun collapse(pyramid: Array<Plane>): Plane {
        var current = pyramid[pyramid.size - 1]
        for (l in pyramid.size - 2 downTo 0) {
            val next = up(current, pyramid[l].width, pyramid[l].height)
            val a = pyramid[l].p
            for (i in next.p.indices) next.p[i] += a[i]
            current = next
        }
        return current
    }

    /** Blur with 1-4-6-4-1 / 16 and keep every other pixel: ((w + 1) / 2) x ((h + 1) / 2). */
    fun down(src: Plane): Plane {
        val w = src.width; val h = src.height; val w2 = (w + 1) / 2; val h2 = (h + 1) / 2
        val s = src.p
        val mid = FloatArray(w2 * h)
        rows(h) { y ->
            val r = y * w
            for (i in 0 until w2) {
                val x = 2 * i
                val a = s[r + max(x - 2, 0)]; val b = s[r + max(x - 1, 0)]; val c = s[r + x]
                val d = s[r + min(x + 1, w - 1)]; val e = s[r + min(x + 2, w - 1)]
                mid[y * w2 + i] = (a + 4 * b + 6 * c + 4 * d + e) / 16
            }
        }
        val out = Plane(w2, h2)
        rows(h2) { j ->
            val y = 2 * j
            val ra = max(y - 2, 0) * w2; val rb = max(y - 1, 0) * w2; val rc = y * w2
            val rd = min(y + 1, h - 1) * w2; val re = min(y + 2, h - 1) * w2
            for (i in 0 until w2) {
                out.p[j * w2 + i] = (mid[ra + i] + 4 * mid[rb + i] + 6 * mid[rc + i] + 4 * mid[rd + i] + mid[re + i]) / 16
            }
        }
        return out
    }

    /** The inverse step: zeros between the pixels, blurred with 4 x the kernel, to [w] x [h]. */
    fun up(src: Plane, w: Int, h: Int): Plane {
        val sw = src.width; val sh = src.height; val s = src.p
        val mid = FloatArray(w * sh)
        rows(sh) { y ->
            val r = y * sw
            for (x in 0 until w) {
                val i = x / 2
                mid[y * w + x] = if (x % 2 == 0) (s[r + max(i - 1, 0)] + 6 * s[r + i] + s[r + min(i + 1, sw - 1)]) / 8
                    else (s[r + i] + s[r + min(i + 1, sw - 1)]) / 2
            }
        }
        val out = Plane(w, h)
        rows(h) { y ->
            val j = y / 2
            if (y % 2 == 0) {
                val ra = max(j - 1, 0) * w; val rb = j * w; val rc = min(j + 1, sh - 1) * w
                for (x in 0 until w) out.p[y * w + x] = (mid[ra + x] + 6 * mid[rb + x] + mid[rc + x]) / 8
            } else {
                val ra = j * w; val rb = min(j + 1, sh - 1) * w
                for (x in 0 until w) out.p[y * w + x] = (mid[ra + x] + mid[rb + x]) / 2
            }
        }
        return out
    }

    private fun addInto(a: Plane, sum: Plane) { val s = sum.p; val v = a.p; for (i in s.indices) s[i] += v[i] }

    private fun addProduct(a: Plane, b: Plane, sum: Plane) {
        val s = sum.p; val x = a.p; val y = b.p
        for (i in s.indices) s[i] += x[i] * y[i]
    }

    /** sum += (a - b) * w: one Laplacian level, weighted, without making the level. */
    private fun addDifferenceProduct(a: Plane, b: Plane, w: Plane, sum: Plane) {
        val s = sum.p; val x = a.p; val y = b.p; val k = w.p
        for (i in s.indices) s[i] += (x[i] - y[i]) * k[i]
    }

    /** Runs [body] for every row, in bands across the cores (one band below 64 rows). */
    fun rows(height: Int, body: (Int) -> Unit) {
        val bands = min(height, max(1, Runtime.getRuntime().availableProcessors() * 2))
        if (bands <= 1 || height < 64) { for (y in 0 until height) body(y); return }
        java.util.stream.IntStream.range(0, bands).parallel().forEach { b ->
            val start = height * b / bands; val end = height * (b + 1) / bands
            for (y in start until end) body(y)
        }
    }
}
