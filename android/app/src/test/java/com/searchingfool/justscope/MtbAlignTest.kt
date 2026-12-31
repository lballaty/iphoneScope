// File: android/app/src/test/java/com/searchingfool/justscope/MtbAlignTest.kt
// Description: Ward's MTB alignment (MtbAlign.kt) recovers known camera shifts within 1 px across exposures of
//              -2 / 0 / +2 EV of the synthetic scene (SyntheticBracket), finds no shift between equal photos, and the
//              pyramid's level count reaches the largest shift allowed. Also the shared crop and the aligned cut-out
//              (BracketMergePlan.crop / cropShifted) for those shifts.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import com.searchingfool.justscope.SyntheticBracket.H
import com.searchingfool.justscope.SyntheticBracket.W
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class MtbAlignTest {
    private fun grey(px: IntArray) = MtbAlign.Grey(W, H, BracketMergePlan.grey(px))

    @Test fun recoversShiftsAcrossExposures() {
        val ref = grey(SyntheticBracket.photo(0.0))
        val cases = listOf(Triple(-2.0, 7, -4), Triple(2.0, -13, 9), Triple(-2.0, 0, 0), Triple(2.0, 3, 21), Triple(-2.0, -25, -2))
        for ((ev, sx, sy) in cases) {
            val r = MtbAlign.align(ref, grey(SyntheticBracket.photo(ev, sx, sy)), 40)
            println("ev %+.0f shift %d,%d -> found %d,%d (%.1f %% disagree, %d levels)".format(ev, sx, sy, r.dx, r.dy, r.errorShare * 100, r.levels))
            assertTrue("ev $ev: asked $sx,$sy found ${r.dx},${r.dy}", abs(r.dx - sx) <= 1 && abs(r.dy - sy) <= 1)
        }
    }

    @Test fun equalPhotosNoShift() {
        val g = grey(SyntheticBracket.photo(0.0))
        val r = MtbAlign.align(g, g, 40)
        assertEquals(0, r.dx); assertEquals(0, r.dy)
        assertEquals(0.0, r.errorShare, 1e-9)
    }

    @Test fun levelsReachTheLimit() {
        // A shift of 7 px needs 4 levels (reach 1, 3, 7).
        assertEquals(4, MtbAlign.levelCount(4000, 3000, 7))
        // 10 % of 1024 is 102 px, but a 768 px short side stops at 6 px after 7 levels: reach 63 px.
        assertEquals(7, MtbAlign.levelCount(1024, 768, 102))
        // A 2000 x 1500 merge: 8 levels, reach 127 px.
        assertEquals(8, MtbAlign.levelCount(2000, 1500, 200))
        assertEquals(4, MtbAlign.levelCount(64, 64, 100))
        assertEquals(1, MtbAlign.levelCount(100, 100, 0))
    }

    @Test fun cropAndCutOut() {
        val crop = BracketMergePlan.crop(listOf(0 to 0, 7 to -4, -13 to 9), W, H)
        assertEquals(BracketMergePlan.Crop(13, 4, W - 13 - 7, H - 4 - 9), crop)
        assertTrue(crop.coverage(W, H) > 0.9)
        val shifted = SyntheticBracket.photo(-2.0, 7, -4)
        val plain = SyntheticBracket.photo(-2.0)
        val cut = BracketMergePlan.cropShifted(shifted, W, crop, 7, -4)
        val cutPlain = BracketMergePlan.cropShifted(plain, W, crop, 0, 0)
        assertTrue(cut.contentEquals(cutPlain))
    }
}
