// File: android/app/src/test/java/com/searchingfool/justscope/BracketMergePlanTest.kt
// Description: Merge bracket's pure parts (BracketMergePlan.kt): the memory guard (full size, 3000 px, 2000 px, refused),
//              the merged size, the motion mask's numbers (no motion between a photo and its brightness-matched copy,
//              the share judged), the box sums, and the texts: source names as the iPhone's, record fields, caption and
//              the [MERGE_BRACKET] lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BracketMergePlanTest {
    @Test fun memoryGuard() {
        val est = BracketMergePlan.estimateMB(4032, 3024)
        assertEquals(658.4, est, 0.5)
        assertEquals(BracketMergePlan.SizeChoice(null, false), BracketMergePlan.longSide(4032, 3024, null))
        assertEquals(BracketMergePlan.SizeChoice(null, false), BracketMergePlan.longSide(4032, 3024, 1.5 * est))
        // 3000 x 2250 needs about 364 MB x 1.5 = 547; 2000 x 1500 about 162 x 1.5 = 243.
        assertEquals(BracketMergePlan.SizeChoice(3000, false), BracketMergePlan.longSide(4032, 3024, 600.0))
        assertEquals(BracketMergePlan.SizeChoice(2000, false), BracketMergePlan.longSide(4032, 3024, 300.0))
        assertTrue(BracketMergePlan.longSide(4032, 3024, 200.0).refused)
        assertEquals(3000 to 2250, BracketMergePlan.scaledSize(4032, 3024, 3000))
        assertEquals(1500 to 2000, BracketMergePlan.scaledSize(3024, 4032, 2000))
        assertEquals(4032 to 3024, BracketMergePlan.scaledSize(4032, 3024, null))
    }

    @Test fun boxSums() {
        val v = FloatArray(25) { 1f }
        val s = BracketMergePlan.boxSums(v, 5, 5, 1)
        assertEquals(4f, s[0], 1e-6f)      // corner: 2 x 2
        assertEquals(9f, s[12], 1e-6f)     // centre: 3 x 3
        assertEquals(6f, s[2], 1e-6f)      // edge: 3 x 2
    }

    @Test fun noMotionBetweenExposures() {
        val crop = BracketMergePlan.Crop(0, 0, SyntheticBracket.W, SyntheticBracket.H)
        val ref = BracketMergePlan.workGrey(BracketMergePlan.grey(SyntheticBracket.photo(0.0)), SyntheticBracket.W, crop, 0, 0)
        for (ev in listOf(-2.0, 2.0)) {
            val p = BracketMergePlan.workGrey(BracketMergePlan.grey(SyntheticBracket.photo(ev)), SyntheticBracket.W, crop, 0, 0)
            val (_, fraction) = BracketMergePlan.motionMask(p.first, ref.first, ref.second, ref.third)
            println("still scene at %+.0f EV: moved %.2f %%".format(ev, fraction * 100))
            assertTrue("ev $ev moved $fraction", fraction < 0.03f)
        }
    }

    @Test fun workGreyShrinks() {
        val g = IntArray(2048 * 1536) { 128 }
        val (v, w, h) = BracketMergePlan.workGrey(g, 2048, BracketMergePlan.Crop(0, 0, 2048, 1536), 0, 0)
        assertEquals(1024, w); assertEquals(768, h)
        assertEquals(128 / 255f, v[w * h / 2], 1e-6f)
    }

    @Test fun texts() {
        val sources = listOf(BracketMergePlan.Source(1, 0.0, "IMG_0001"), BracketMergePlan.Source(2, -1.0, null), BracketMergePlan.Source(3, 1.0, "IMG_0003"))
        assertEquals(listOf("B1A2B3C4D #1 0 EV IMG_0001", "B1A2B3C4D #2 -1 EV", "B1A2B3C4D #3 +1 EV IMG_0003"),
            BracketMergePlan.sourceNames("B1A2B3C4D", sources))
        val crop = BracketMergePlan.Crop(3, 1, 3990, 2990)
        val f = BracketMergePlan.recordFields("B1A2B3C4D", sources, 0, listOf(0 to 0, 3 to -1, -2 to 4), crop, 4000, 3000,
            listOf(0f, 0.012f, 0.004f), 2140, 410.4, null)
        assertEquals("MergedBracket", f["mode"]); assertEquals("B1A2B3C4D", f["bracketId"]); assertEquals(3, f["bracketCount"])
        assertEquals("ExposureFusion/1", f["mergeMethod"])
        assertEquals("B1A2B3C4D #1 0 EV IMG_0001", f["mergeReference"])
        assertEquals("0,0 px; 3,-1 px; -2,4 px", f["mergeAlignment"])
        assertEquals("0.0%, 1.2%, 0.4%", f["mergeMoving"])
        assertEquals("3,1 3990x2990 of 4000x3000", f["mergeCrop"])
        assertEquals(2140L, f["mergeMillis"]); assertEquals("410", f["mergePeakMB"])
        assertNull(f["mergeLongSide"])
        assertEquals("justScope · Merged bracket of 3 (B1A2B3C4D), 0, -1, +1 EV", BracketMergePlan.caption("B1A2B3C4D", listOf(0.0, -1.0, 1.0)))
        assertEquals("merged bracket B1: 3 photos 4032x3024 -> 3990x2990 in 2140 ms (align 310, blend 1830), memory peak +410 MB, available 1200 -> 900 MB [MERGE_BRACKET]",
            BracketMergePlan.doneLine("B1", 3, 4032, 3024, 3990, 2990, 2140, 310, 1830, 410.0, 1200.0, 900.0, null))
        val r = BracketMergePlan.Refusal.FramingChanged(1, "moved 412 px")
        assertEquals("framing-changed", r.code)
        assertEquals("merged bracket B1: refused (framing-changed: photo 2: framing changed too much (moved 412 px)) after 15 ms, available 800 -> 790 MB [MERGE_BRACKET]",
            BracketMergePlan.refusedLine("B1", r, 15, 800.0, 790.0))
        val start = BracketMergePlan.startLine("B1", 3, 4032, 3024, 300.0, BracketMergePlan.SizeChoice(2000, false))
        assertTrue(start, start.endsWith("merged at 2000 px (memory) [MERGE_BRACKET]"))
        assertFalse(BracketMergePlan.startLine("B1", 3, 4032, 3024, null, BracketMergePlan.SizeChoice(null, false)).contains("merged at"))
    }
}
