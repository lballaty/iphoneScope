// File: android/app/src/main/java/com/searchingfool/justscope/MtbAlign.kt
// Description: Ward's Median Threshold Bitmap alignment (G. Ward, "Fast, Robust Image Registration for Compositing High
//              Dynamic Range Photographs from Hand-Held Exposures", JGT 2003; OpenCV AlignMTB), for Merge bracket
//              (build 13 E3, BracketMerge.kt): translation only and exposure-invariant. Each grey picture is thresholded
//              at its own median (the same scene parts fall on the same side at any exposure), pixels within +-4 levels
//              of the median are excluded (noise), and the shift is found from the coarsest level of a pyramid of 2 x 2
//              averages down to full size, testing +-2 px (Ward: +-1; SEARCH) around twice the previous level's shift and keeping the one
//              with the fewest disagreeing pixels (share of the pixels compared). Levels: until the short side would
//              drop below 8 px or the reach (2^levels - 1) covers the largest shift allowed (a 2000 x 1500 merge reaches
//              127 px; larger moves are not found and the photos are refused by the crop or motion checks instead). The caller gives a grey
//              copy at the merge size, so the coarse levels are the 1024 px copy the spec names and the last levels
//              refine to a whole pixel at the merge size. Pure Kotlin, JVM-tested (MtbAlignTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

object MtbAlign {
    /** Pixels within this many levels of the median are left out (Ward's exclusion bitmap). */
    const val EXCLUSION = 4
    /** Coarsest level's short side is at least this (a 1500 px short side: 8 levels, reach 127 px). */
    const val MIN_SIDE = 8
    /**
     * Search around twice the coarser level's shift: +-2 px (25 tries) rather than Ward's +-1 (9), so a coarse level that
     * was one pixel off (fine texture averaged away) is still corrected; found on the synthetic bracket (7 px found as 9).
     */
    const val SEARCH = 2
    /** Fewer usable pixels than this share at full size: too little detail to line up. */
    const val MIN_USABLE = 0.02

    /** A grey picture, 0..255 per pixel, row 0 at the top. */
    class Grey(val w: Int, val h: Int, val v: IntArray)

    /**
     * The shift: [photo] at (x + dx, y + dy) shows what [reference] shows at (x, y). [errorShare]: share of the compared
     * pixels whose bits disagree at that shift; [usable]: share of the reference's pixels outside the exclusion band.
     */
    data class Result(val dx: Int, val dy: Int, val errorShare: Double, val usable: Double, val levels: Int)

    /** 2 x 2 average (odd edge pixels dropped). */
    fun half(g: Grey): Grey {
        val w = g.w / 2; val h = g.h / 2
        val out = IntArray(w * h)
        for (y in 0 until h) {
            val r0 = 2 * y * g.w; val r1 = r0 + g.w
            for (x in 0 until w) {
                val x2 = 2 * x
                out[y * w + x] = (g.v[r0 + x2] + g.v[r0 + x2 + 1] + g.v[r1 + x2] + g.v[r1 + x2 + 1] + 2) / 4
            }
        }
        return Grey(w, h, out)
    }

    fun median(v: IntArray): Int {
        val hist = IntArray(256)
        for (x in v) hist[x.coerceIn(0, 255)]++
        var acc = 0; val half = (v.size + 1) / 2
        for (i in 0 until 256) { acc += hist[i]; if (acc >= half) return i }
        return 255
    }

    /** Threshold bitmap (1 = above the median) and exclusion bitmap (1 = usable) of one level. */
    class Bits(val w: Int, val h: Int, val tb: ByteArray, val eb: ByteArray)

    fun bits(g: Grey): Bits {
        val m = median(g.v)
        val tb = ByteArray(g.v.size); val eb = ByteArray(g.v.size)
        for (i in g.v.indices) {
            val x = g.v[i]
            if (x > m) tb[i] = 1
            if (abs(x - m) > EXCLUSION) eb[i] = 1
        }
        return Bits(g.w, g.h, tb, eb)
    }

    /** Share of the compared pixels (usable in both) that disagree with [b] shifted by (dx, dy), and their count. */
    fun error(a: Bits, b: Bits, dx: Int, dy: Int): Pair<Double, Int> {
        val x0 = max(0, -dx); val x1 = min(a.w, b.w - dx)
        val y0 = max(0, -dy); val y1 = min(a.h, b.h - dy)
        if (x1 <= x0 || y1 <= y0) return 1.0 to 0
        var bad = 0; var n = 0
        for (y in y0 until y1) {
            val ra = y * a.w; val rb = (y + dy) * b.w + dx
            for (x in x0 until x1) {
                val ia = ra + x; val ib = rb + x
                if (a.eb[ia].toInt() and b.eb[ib].toInt() != 0) {
                    n++
                    if (a.tb[ia] != b.tb[ib]) bad++
                }
            }
        }
        return (if (n == 0) 1.0 else bad.toDouble() / n) to n
    }

    /** Pyramid levels for a [w] x [h] picture reaching at least [maxShift] px (fewer when the picture is small). */
    fun levelCount(w: Int, h: Int, maxShift: Int): Int {
        var levels = 1; var s = min(w, h); var reach = 0
        while (s / 2 >= MIN_SIDE && reach < maxShift) { s /= 2; levels++; reach = (1 shl (levels - 1)) - 1 }
        return levels
    }

    /** Aligns [photo] to [reference] (same size), searching up to about [maxShift] px. */
    fun align(reference: Grey, photo: Grey, maxShift: Int): Result {
        require(reference.w == photo.w && reference.h == photo.h)
        val levels = levelCount(reference.w, reference.h, maxShift)
        val refs = ArrayList<Grey>(levels).apply { add(reference) }
        val pics = ArrayList<Grey>(levels).apply { add(photo) }
        for (l in 1 until levels) { refs.add(half(refs.last())); pics.add(half(pics.last())) }
        var sx = 0; var sy = 0
        var best = 1.0
        var usable = 0.0
        for (l in levels - 1 downTo 0) {
            val a = bits(refs[l]); val b = bits(pics[l])
            if (l == 0) usable = a.eb.count { it.toInt() != 0 }.toDouble() / a.eb.size
            val cx = sx * 2; val cy = sy * 2
            var bx = cx; var by = cy; best = Double.MAX_VALUE
            for (oy in -SEARCH..SEARCH) for (ox in -SEARCH..SEARCH) {
                val (e, n) = error(a, b, cx + ox, cy + oy)
                if (n == 0) continue
                // Ties go to the smaller move.
                val better = e < best - 1e-12 || (abs(e - best) <= 1e-12 && abs(cx + ox) + abs(cy + oy) < abs(bx) + abs(by))
                if (better) { best = e; bx = cx + ox; by = cy + oy }
            }
            sx = bx; sy = by
        }
        return Result(sx, sy, best, usable, levels)
    }
}
