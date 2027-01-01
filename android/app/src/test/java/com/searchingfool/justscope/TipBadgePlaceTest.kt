// File: android/app/src/test/java/com/searchingfool/justscope/TipBadgePlaceTest.kt
// Description: The "!" kept clear of the level line (TipBadgePlace in Tips.kt; the iPhone's TipsCheck sweep from
//              commit 419966f): the 320 dp emulator case from the layout matrix, and every phone width, screen height,
//              histogram, lock label (English and Czech) and roll.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 tip badge vs level line)
// Created: 2027-01-01

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin

class TipBadgePlaceTest {
    private val b = TipBadgePlace

    /** The histogram's measured size with its padding (96 x 40 canvas + 4 dp round it), and with the "blown" line. */
    private val histograms = listOf(0f to 0f, 104f to 48f, 104f to 62f)
    /** The yellow lock label: none, "AE/AF LOCK" (English) and "ZÁMEK AE/AF" (Czech), 12 sp bold with its padding. */
    private val lockLabels = listOf(0f to 0f, 91f to 20f, 100f to 20f)

    /** The level line as drawn (LevelIndicator): 140 dp, a gap from 38 % to 62 %, turned about a point 12 dp above the middle. */
    private fun lineCrosses(r: TipBadgePlace.Box, w: Float, h: Float, degrees: Double): Boolean {
        val a = Math.toRadians(degrees)
        val cx = w / 2.0; val cy = h / 2.0 - 12.0
        val grown = TipBadgePlace.Box(r.left - 1.5f, r.top - 1.5f, r.right + 1.5f, r.bottom + 1.5f)
        var t = -70.0
        while (t <= 70.0) {
            if (kotlin.math.abs(t) >= 16.8) {
                val x = cx + cos(a) * t; val y = cy + sin(a) * t
                if (x >= grown.left && x <= grown.right && y >= grown.top && y <= grown.bottom) return true
            }
            t += 1.0
        }
        return false
    }

    private fun crossesAtAnyRoll(r: TipBadgePlace.Box, w: Float, h: Float) =
        (0 until 360 step 5).any { lineCrosses(r, w, h, it.toDouble()) }

    /** The level node with the tilt readings: 140 dp wide, 220 dp with the front/back tilt; 48 dp tall. */
    private fun overNode(r: TipBadgePlace.Box, w: Float, h: Float) = listOf(140f, 220f).any { nw ->
        r.intersects(TipBadgePlace.Box(w / 2 - nw / 2, h / 2 - 24, w / 2 + nw / 2, h / 2 + 24))
    }

    @Test fun reportedCase320dp() {
        // Layout matrix, 320 dp emulator, exposure warnings on: picture [270,487][1075,1560] px at 4.2 px/dp = 192 x 256 dp,
        // tip-badge centred 55.6 dp from the picture's left, histogram 96 dp canvas.
        val w = 805f / 4.2f; val h = 1073f / 4.2f
        val old = b.topRight(w, 104f)
        assertEquals(55.6f, (old.left + old.right) / 2, 0.5f)
        assertTrue("old place: the turned line crosses the ! ($old)", crossesAtAnyRoll(old, w, h))
        assertFalse(b.clearOfLevel(old, w, h))
        val p = b.place(w, h, 104f, 48f, levelShown = true)
        assertEquals("top left", p.place)
        assertFalse("new place ${p.box} clear of the line at every roll", crossesAtAnyRoll(p.box, w, h))
        assertFalse(overNode(p.box, w, h))
        assertFalse(p.box.intersects(b.histogramBox(w, 104f, 48f)))
        assertFalse(p.box.intersects(b.SHAKE_DOT))
        assertTrue(p.box.inside(w, h))
    }

    @Test fun levelOffKeepsTopRight() {
        for ((hw, hh) in histograms) {
            val p = b.place(192f, 256f, hw, hh, levelShown = false)
            assertEquals("top right", p.place)
            assertEquals(b.topRight(192f, hw), p.box)
        }
    }

    @Test fun clearOfLevelInEveryPhoneLayout() {
        // The camera screen's chrome round the picture on the 320 dp emulator: 116 dp above it, 341 dp below (tabs,
        // panel, shutter row); full screen keeps only the 116 dp. The picture is 3:4, height first, as wide as fits.
        var cases = 0; var placed = 0; var oldBad = 0
        val places = sortedMapOf<String, Int>()
        val bad = mutableListOf<String>(); val none = mutableListOf<String>()
        for (screenW in listOf(320f, 360f, 384f, 393f, 411f, 440f)) for (screenH in listOf(693f, 712f, 732f, 760f, 800f, 850f, 915f)) {
            for (chrome in listOf(457f, 116f)) {
                val h = minOf(screenH - chrome, screenW * 4f / 3f); val w = h * 0.75f
                for ((hw, hh) in histograms) for ((lw, lh) in lockLabels) {
                    cases++
                    val p = b.place(w, h, hw, hh, levelShown = true, lockLabelWidth = lw, lockLabelHeight = lh)
                    val r = p.box
                    val name = "${screenW.toInt()}x${screenH.toInt()} picture ${w.toInt()}x${h.toInt()} hist ${hw.toInt()}x${hh.toInt()} lock ${lw.toInt()}"
                    val old = b.topRight(w, hw)
                    if (!old.inside(w, h) || crossesAtAnyRoll(old, w, h) || overNode(old, w, h)) oldBad++
                    places[p.place ?: "none"] = (places[p.place ?: "none"] ?: 0) + 1
                    if (p.place == null) { none += name; continue }
                    placed++
                    val why = buildList {
                        if (!r.inside(w, h)) add("outside the picture")
                        if (crossesAtAnyRoll(r, w, h)) add("over the turned line")
                        if (overNode(r, w, h)) add("over the tilt reading")
                        if (hw > 0 && r.intersects(b.histogramBox(w, hw, hh))) add("over the histogram")
                        if (lw > 0 && r.intersects(b.lockLabelBox(w, lw, lh))) add("over the lock label")
                        if (r.intersects(b.SHAKE_DOT)) add("over the shake dot")
                    }
                    if (why.isNotEmpty()) bad += "$name: ${p.place} $r: ${why.joinToString()}"
                }
            }
        }
        println("tip badge sweep: $cases layouts, places $places; the old place was on the line or outside the picture in $oldBad")
        assertTrue("cases $cases", cases >= 450)
        // The sweep reaches the layouts the old place got wrong (the 320 dp phones' short pictures).
        assertTrue("old place wrong in some layouts: $oldBad", oldBad > 0)
        assertTrue("every placed ! clear: ${bad.take(5)}", bad.isEmpty())
        // A clear place exists for every phone picture from the 320 dp x 693 dp screen's 177 x 236 dp up.
        assertTrue("no clear place: ${none.take(5)} (${none.size})", none.isEmpty())
        assertEquals(cases, placed)
    }

    @Test fun tooSmallPictureReportsNoPlace() {
        // A picture too small for both (a 16:9 screen at 320 dp leaves about 112 dp): top right, place null (logged as an error).
        val p = b.place(84f, 112f, 104f, 48f, levelShown = true)
        assertEquals(null, p.place)
        assertEquals(b.topRight(84f, 104f), p.box)
    }
}
