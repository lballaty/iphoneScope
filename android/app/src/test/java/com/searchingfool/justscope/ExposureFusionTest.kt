// File: android/app/src/test/java/com/searchingfool/justscope/ExposureFusionTest.kt
// Description: Merge bracket's blend (ExposureFusion.kt, the iPhone's ExposureFusion.swift numbers) on a synthetic
//              -2 / 0 / +2 EV bracket (SyntheticBracket): the merged photo has far fewer clipped pixels in the bright
//              disc than the metered reference, more shadow detail in the dark patch, and no halo (mean luma in a ring
//              8-24 px outside the disc against a ring 64-128 px out differs from the reference's by under 6 levels).
//              The motion mask (BracketMergePlan.motionMask) keeps a moving blob out: where it is in the other photos,
//              the merge differs from a merge without it by under 8 levels. Also the pyramid's level count and
//              that equal photos fuse to themselves.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import com.searchingfool.justscope.SyntheticBracket.H
import com.searchingfool.justscope.SyntheticBracket.W
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.sqrt

class ExposureFusionTest {
    private fun fuse(photos: List<IntArray>, keeps: List<FloatArray?> = photos.map { null }): IntArray {
        val acc = ExposureFusion.Accumulator(W, H)
        photos.forEachIndexed { i, p -> acc.add(p, keeps[i]) }
        return acc.result()
    }

    private fun clippedInDisc(px: IntArray): Double {
        val (cx, cy, r) = SyntheticBracket.DISC
        var n = 0; var c = 0
        // As the iPhone's Mac check: 12 px in from the disc's edge, a channel at 254 or more is clipped.
        for (y in 0 until H) for (x in 0 until W) if (hypot(x - cx, y - cy) <= r - 12) {
            n++
            val p = px[y * W + x]
            if (((p shr 16) and 0xFF) >= 254 || ((p shr 8) and 0xFF) >= 254 || (p and 0xFF) >= 254) c++
        }
        return c.toDouble() / n
    }

    private fun patchStd(px: IntArray): Double {
        val (x0, y0, x1, y1) = SyntheticBracket.PATCH.toList()
        val v = ArrayList<Double>()
        for (y in y0 + 3 until y1 - 3) for (x in x0 + 3 until x1 - 3) v += SyntheticBracket.luma255(px[y * W + x])
        val m = v.average()
        return sqrt(v.sumOf { (it - m) * (it - m) } / v.size)
    }

    @Test fun levels() {
        assertEquals(1, ExposureFusion.levelCount(20, 30))
        assertEquals(2, ExposureFusion.levelCount(32, 40))
        // 12 MP: 3024 -> 1512 -> 756 -> 378 -> 189 -> 95 -> 48 -> 24: 8 levels (the iPhone's comment).
        assertEquals(8, ExposureFusion.levelCount(4032, 3024))
    }

    @Test fun equalPhotosFuseToThemselves() {
        val p = SyntheticBracket.photo(0.0)
        val out = fuse(listOf(p, p, p))
        var worst = 0
        for (i in p.indices) for (s in intArrayOf(0, 8, 16)) worst = maxOf(worst, abs(((p[i] shr s) and 0xFF) - ((out[i] shr s) and 0xFF)))
        assertTrue("worst channel difference $worst", worst <= 1)
    }

    @Test fun mergedBracketKeepsHighlightsAndShadowsWithoutHalo() {
        val ref = SyntheticBracket.photo(0.0)
        val merged = fuse(listOf(ref, SyntheticBracket.photo(-2.0), SyntheticBracket.photo(2.0)))
        val clipRef = clippedInDisc(ref); val clipMerged = clippedInDisc(merged)
        println("clipped in the disc: reference %.3f, merged %.3f".format(clipRef, clipMerged))
        assertTrue("the reference must clip the disc for this test: $clipRef", clipRef > 0.9)
        assertTrue("merged clipped $clipMerged vs reference $clipRef", clipMerged < 0.1 * clipRef)
        val stdRef = patchStd(ref); val stdMerged = patchStd(merged)
        println("shadow detail std: reference %.2f, merged %.2f levels".format(stdRef, stdMerged))
        assertTrue("merged shadow std $stdMerged vs reference $stdRef", stdMerged > 1.3 * stdRef)
        // Halo (the iPhone's Mac check measure): the near ring's brightness beyond what the reference's near / far ratio
        // gives at the merged far ring's brightness.
        val rn = SyntheticBracket.ringMean(ref, 8.0, 24.0); val rf = SyntheticBracket.ringMean(ref, 64.0, 128.0)
        val mn = SyntheticBracket.ringMean(merged, 8.0, 24.0); val mf = SyntheticBracket.ringMean(merged, 64.0, 128.0)
        val halo = mn - mf * (rn / maxOf(rf, 1.0))
        println("rings near / far: reference %.1f / %.1f, merged %.1f / %.1f: halo %+.2f levels".format(rn, rf, mn, mf, halo))
        assertTrue("halo $halo levels", abs(halo) < 6)
    }

    @Test fun movingBlobComesFromTheReference() {
        val a = 160.0 to 440.0; val b = 450.0 to 160.0
        val inB = { x: Int, y: Int -> hypot(x - b.first, y - b.second) <= SyntheticBracket.BLOB_R * 0.9 }
        // The blob is at A in the reference and at B in the other two photos.
        val ref = SyntheticBracket.photo(0.0, blob = a)
        val others = listOf(SyntheticBracket.photo(-2.0, blob = b), SyntheticBracket.photo(2.0, blob = b))
        val crop = BracketMergePlan.Crop(0, 0, W, H)
        val refWork = BracketMergePlan.workGrey(BracketMergePlan.grey(ref), W, crop, 0, 0)
        val keeps = listOf<FloatArray?>(null) + others.map { p ->
            val work = BracketMergePlan.workGrey(BracketMergePlan.grey(p), W, crop, 0, 0)
            val (mask, fraction) = BracketMergePlan.motionMask(work.first, refWork.first, refWork.second, refWork.third)
            println("moved: %.1f %%".format(fraction * 100))
            assertTrue("moved share $fraction", fraction in 0.001f..0.3f)
            mask.keep(W, H)
        }
        val merged = fuse(listOf(ref) + others, keeps)
        // What the merge should be: the same photos with the blob only at A (as in the reference).
        val clean = fuse(listOf(ref, SyntheticBracket.photo(-2.0, blob = a), SyntheticBracket.photo(2.0, blob = a)))
        // Mean luma difference from the still merge where the blob is only in the other photos (B).
        fun ghostOf(px: IntArray): Double {
            var s = 0.0; var n = 0
            for (y in 0 until H) for (x in 0 until W) if (inB(x, y)) {
                s += abs(SyntheticBracket.luma255(px[y * W + x]) - SyntheticBracket.luma255(clean[y * W + x])); n++
            }
            return s / n
        }
        val ghost = ghostOf(merged)
        // Without the mask the blob shows at B.
        val without = ghostOf(fuse(listOf(ref) + others))
        println("ghost at B: with the mask %.2f, without %.2f levels; keep of photo 2 at B %.2f".format(ghost, without,
            keeps[1]!![b.second.toInt() * W + b.first.toInt()]))
        assertTrue("ghost $ghost levels", ghost < 8)
        assertTrue("the test needs a visible ghost without the mask: $without", without > 2 * ghost && without > 12)
    }
}
