// File: android/app/src/test/java/com/searchingfool/justscope/EdgeProtectionTest.kt
// Description: Unit tests for edge protection: the overshoot halo that Detail sharpening (PictureAdjust) leaves at
//              a step edge is pulled back to the original's local range, while a smooth, non-periodic shaded area
//              away from the edge is left exactly as adjusted; strength 0 changes nothing; a change inside the
//              ±0.004 tolerance is kept; the radius follows the long side / 1600; the streaming limiter gives the
//              same result as the whole-image call when fed row by row from one in-place array.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random

class EdgeProtectionTest {
    private fun grey(v: Int) = (0xFF shl 24) or (v shl 16) or (v shl 8) or v
    private fun lum(p: Int) = (p shr 8) and 255

    /** A vertical step edge at x = 30 (dark 60 / bright 180), with a gentle non-periodic shading. */
    private fun edgePicture(w: Int, h: Int): IntArray {
        val r = Random(11)
        val shade = IntArray(h) { r.nextInt(3) }
        return IntArray(w * h) { i ->
            val x = i % w; val y = i / w
            grey((if (x < 30) 60 else 180) + shade[y] + (x * 7 / w))
        }
    }

    @Test fun removesHaloAtStepEdgeKeepsFlatAreas() {
        val w = 60; val h = 12
        val original = edgePicture(w, h)
        val sharpened = PictureAdjust.apply(original, w, h, Adjustments(detail = 10), 0f)
        // The halo is there before protection.
        assertTrue("dark halo before", lum(sharpened[5 * w + 29]) < 55)
        assertTrue("bright halo before", lum(sharpened[5 * w + 30]) > 190)
        val protectedPx = sharpened.copyOf()
        EdgeProtection.limitInPlace(protectedPx, original, w, h, 10)
        for (y in 0 until h) for (x in 0 until w) {
            val i = y * w + x
            // Local original range (radius 1) plus 0.004 tolerance, rounding: within one level.
            var lo = 255; var hi = 0
            for (yy in maxOf(0, y - 1)..minOf(h - 1, y + 1)) for (xx in maxOf(0, x - 1)..minOf(w - 1, x + 1)) {
                lo = minOf(lo, lum(original[yy * w + xx])); hi = maxOf(hi, lum(original[yy * w + xx]))
            }
            assertTrue("($x,$y) ${lum(protectedPx[i])} in $lo..$hi", lum(protectedPx[i]) in (lo - 2)..(hi + 2))
            if (x < 27 || x > 33) assertEquals("flat area untouched at ($x,$y)", sharpened[i], protectedPx[i])
        }
    }

    @Test fun strengthZeroAndSmallChangesUnchanged() {
        val w = 40; val h = 6
        val original = edgePicture(w, h)
        val adjusted = PictureAdjust.apply(original, w, h, Adjustments(detail = 10), 0f)
        val copy = adjusted.copyOf()
        EdgeProtection.limitInPlace(copy, original, w, h, 0)
        assertArrayEquals(adjusted, copy)
        // +1 level (0.0039) everywhere is inside the tolerance.
        val lifted = IntArray(w * h) { grey(lum(original[it]) + 1) }
        val l2 = lifted.copyOf()
        EdgeProtection.limitInPlace(l2, original, w, h, 10)
        assertArrayEquals(lifted, l2)
    }

    @Test fun partialStrengthHalvesTheCorrection() {
        // One overshooting pixel on a flat 100 field: 160 -> limited to ~101 at full strength, ~half way at 5.
        val w = 9; val h = 9
        val original = IntArray(w * h) { grey(100) }
        val full = original.copyOf().also { it[40] = grey(160) }
        val half = full.copyOf()
        EdgeProtection.limitInPlace(full, original, w, h, 10)
        EdgeProtection.limitInPlace(half, original, w, h, 5)
        assertEquals(101.0, lum(full[40]).toDouble(), 1.0)
        assertEquals(130.0, lum(half[40]).toDouble(), 1.5)
    }

    @Test fun radiusFromLongSide() {
        assertEquals(3, EdgeProtection.radius(4032, 3024))
        assertEquals(1, EdgeProtection.radius(1600, 1200))
        assertEquals(1, EdgeProtection.radius(100, 80))
        assertEquals(2, EdgeProtection.halfWidth(2, 1))
        assertEquals(1, EdgeProtection.halfWidth(3, 3))
    }

    @Test fun streamingInPlaceMatchesWholeImage() {
        // 3300 px wide -> radius 2. Adjust rows in place while pushing the still-original rows ahead.
        val w = 3300; val h = 9
        val r = Random(5)
        val original = IntArray(w * h) { i -> grey(if ((i % w) / 97 % 2 == 0) 40 + r.nextInt(4) else 200 + r.nextInt(4)) }
        val adjusted = PictureAdjust.apply(original, w, h, Adjustments(detail = 10), 0f)
        val whole = adjusted.copyOf()
        EdgeProtection.limitInPlace(whole, original, w, h, 10)

        val px = original.copyOf()
        val limiter = EdgeProtection.RowLimiter(w, h, 10)
        assertEquals(2, limiter.radius)
        for (y in 0 until h) {
            while (limiter.pushed < h && limiter.pushed <= y + limiter.radius) limiter.pushReference(px, limiter.pushed * w)
            System.arraycopy(adjusted, y * w, px, y * w, w)     // "adjust" row y in place
            limiter.limitRow(y, px, y * w)
        }
        assertArrayEquals(whole, px)
    }
}
