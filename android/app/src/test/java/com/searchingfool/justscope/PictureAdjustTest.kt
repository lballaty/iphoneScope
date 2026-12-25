// File: android/app/src/test/java/com/searchingfool/justscope/PictureAdjustTest.kt
// Description: Unit tests for the picture adjustments: neutral settings leave the photo untouched, Haze lifts
//              the grey veil (darkest level back to black), Shadows brightens darks more than brights, Highlights
//              darkens brights, Contrast spreads tones, Detail sharpens an edge but leaves fine grain alone.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PictureAdjustTest {
    private fun grey(v: Int) = (0xFF shl 24) or (v shl 16) or (v shl 8) or v
    private fun lum(p: Int) = (p shr 8) and 255

    /** Edge protection applied while adjusting (row by row) = adjusting, then limiting against the original. */
    @Test fun edgeProtectionWhileAdjustingMatchesWholePhoto() {
        val w = 40; val h = 23
        val r = java.util.Random(4)
        val src = IntArray(w * h) { i -> val v = if ((i % w) in 15..24) 230 else 30 + r.nextInt(20); (0xFF shl 24) or (v * 0x010101) }
        val a = Adjustments(detail = 10, contrast = 4, edge = 10)
        val streamed = src.copyOf().also { PictureAdjust.applyInPlace(it, w, h, a, 0f) }
        val plain = src.copyOf().also { PictureAdjust.applyInPlace(it, w, h, a.copy(edge = 0), 0f) }
        EdgeProtection.limitInPlace(plain, src, w, h, 10)
        assertArrayEquals(plain, streamed)
        val unprotected = src.copyOf().also { PictureAdjust.applyInPlace(it, w, h, a.copy(edge = 0), 0f) }
        assertTrue("protection changed something", !unprotected.contentEquals(streamed))
    }

    @Test fun neutralIsUntouched() {
        val src = IntArray(16) { grey(it * 15) }
        assertArrayEquals(src, PictureAdjust.apply(src, 4, 4, Adjustments(), 0.2f))
    }

    @Test fun hazeRemovesVeil() {
        // A hazy picture: nothing darker than 25 %.
        val src = intArrayOf(grey(64), grey(128), grey(200))
        val out = PictureAdjust.apply(src, 3, 1, Adjustments(haze = 2), darkLevel = 64 / 255f)
        assertTrue("darkest goes near black: ${lum(out[0])}", lum(out[0]) <= 2)
        assertTrue("mid gets darker", lum(out[1]) < 128)
    }

    @Test fun darkLevelFromHistogram() {
        val h = IntArray(64); h[16] = 50; h[40] = 50
        assertEquals(16 / 64f, PictureAdjust.darkLevel(h), 0.001f)
    }

    @Test fun shadowsAndHighlights() {
        val src = intArrayOf(grey(50), grey(220))
        val sh = PictureAdjust.apply(src, 2, 1, Adjustments(shadows = 10), 0f)
        assertTrue("dark lifted", lum(sh[0]) > 50 + 15)
        assertTrue("bright barely moves", lum(sh[1]) - 220 < 6)
        val hi = PictureAdjust.apply(src, 2, 1, Adjustments(highlights = 10), 0f)
        assertTrue("bright pulled back", lum(hi[1]) < 220 - 10)
        assertTrue("dark barely moves", 50 - lum(hi[0]) < 6)
    }

    @Test fun contrastSpreads() {
        val out = PictureAdjust.apply(intArrayOf(grey(80), grey(176)), 2, 1, Adjustments(contrast = 5), 0f)
        assertTrue(lum(out[0]) < 80 && lum(out[1]) > 176)
    }

    @Test fun detailSharpensEdgesNotGrain() {
        val w = 6; val h = 3
        val edge = IntArray(w * h) { if (it % w < 3) grey(80) else grey(160) }
        val e = PictureAdjust.apply(edge, w, h, Adjustments(detail = 10), 0f)
        assertTrue("dark side of edge darker", lum(e[1 * w + 2]) < 80)
        assertTrue("bright side of edge brighter", lum(e[1 * w + 3]) > 160)
        val grain = IntArray(w * h) { grey(if (it % 2 == 0) 128 else 130) }
        val g = PictureAdjust.apply(grain, w, h, Adjustments(detail = 10), 0f)
        assertEquals("fine grain not sharpened", lum(grain[1 * w + 2]), lum(g[1 * w + 2]))
    }
}
