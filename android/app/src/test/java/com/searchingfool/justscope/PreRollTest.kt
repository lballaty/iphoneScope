// File: android/app/src/test/java/com/searchingfool/justscope/PreRollTest.kt
// Description: JVM tests of video pre-roll and "Sharpest from before the press" (PreRoll.kt, J11): the same rules as the
//              iPhone's PreRollCheck (offered lengths, ring trim, save plan, disarm, sharpest frame, tally), the thermal
//              mapping, and EncodedRing with simulated encoder output: 60 s at 30 fps with a key frame every second keeps
//              about N seconds, a press hands over whole groups from the key frame at or before N seconds back, frames
//              before the first key frame are dropped, nothing is kept after the press, and rearm starts again.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PreRollTest {
    private fun ring(n: Int, t0: Double = 100.0, bytes: Int = 1000) = (0 until n).map { PreRollRules.Segment(t0 + it, 1.0, bytes) }

    @Test fun offeredLengths() {
        assertEquals(0, PreRollRules.CHOICES.first())
        assertTrue(PreRollRules.offered.all { it <= PreRollRules.OFFERED_MAXIMUM })
        assertEquals(10, PreRollRules.rounded(12))
        assertEquals(0, PreRollRules.rounded(-3))
        assertEquals(PreRollRules.OFFERED_MAXIMUM, PreRollRules.rounded(999))
    }

    @Test fun trimKeepsTheLengthAndAtMostOneSegmentMore() {
        val r = ring(15)
        val drop = PreRollRules.dropCount(r, 10.0, 115.0)
        assertEquals(5, drop)
        assertEquals(105.0, r[drop].start, 1e-9)
        assertEquals(0, PreRollRules.dropCount(ring(3), 10.0, 103.0))
        assertEquals(0, PreRollRules.dropCount(ring(1), 0.1, 200.0))
        val big = ring(30, bytes = 10_000_000)
        assertEquals(5, big.size - PreRollRules.dropCount(big, 30.0, 130.0, maximumBytes = 50_000_000))
    }

    @Test fun savePlan() {
        val r = ring(12)
        val p = PreRollRules.savePlan(r, 111.4, 5.0)
        assertEquals(6, p.firstSegment)
        assertEquals(106.0, p.keptStart, 1e-9)
        assertEquals(106.4, p.trimStart, 1e-9)
        assertEquals(5.0, p.preRollSeconds, 1e-9)
        // Android writes whole groups: the clip starts at the key frame, 5.4 s before the press.
        assertEquals(5.4, PreRollRules.androidPreRollSeconds(p, 111.4), 1e-9)
        assertEquals(8.0, PreRollRules.expectedSeconds(p, 114.4), 1e-9)
        val short = PreRollRules.savePlan(ring(3), 103.0, 10.0)
        assertEquals(3.0, short.preRollSeconds, 1e-9)
        val none = PreRollRules.savePlan(emptyList(), 50.0, 10.0)
        assertEquals(0.0, none.preRollSeconds, 1e-9)
    }

    @Test fun disarmRulesAndHeatScale() {
        assertNull(PreRollRules.disarmReason(80, false, PreRollRules.Heat.FAIR))
        assertEquals(PreRollRules.DisarmReason.HEAT, PreRollRules.disarmReason(80, false, PreRollRules.Heat.SERIOUS))
        assertEquals(PreRollRules.DisarmReason.BATTERY, PreRollRules.disarmReason(15, false, PreRollRules.Heat.NOMINAL))
        assertNull(PreRollRules.disarmReason(10, true, PreRollRules.Heat.NOMINAL))
        assertNull(PreRollRules.disarmReason(null, false, PreRollRules.Heat.NOMINAL))
        assertEquals(PreRollRules.Heat.NOMINAL, PreRollRules.heat(0))
        assertEquals(PreRollRules.Heat.FAIR, PreRollRules.heat(2))      // MODERATE
        assertEquals(PreRollRules.Heat.SERIOUS, PreRollRules.heat(3))   // SEVERE
        assertEquals(PreRollRules.Heat.CRITICAL, PreRollRules.heat(4))
        assertEquals(46_500_000L, PreRollRules.ringBytes(30, 12_000_000.0))
    }

    /** 30 fps, a key frame every 30 frames, 5000 bytes a frame, times from 1000 s (microseconds). */
    private fun feed(ring: EncodedRing, from: Int, to: Int) {
        for (i in from until to) ring.add(EncodedSample(ByteArray(5000), 1_000_000_000L + i * 1_000_000L / 30, i % 30 == 0, 0))
    }

    @Test fun encodedRingKeepsTheLastSecondsInWholeGroups() {
        val r = EncodedRing(10.0)
        feed(r, 0, 60 * 30)
        val (secs, bytes, groups) = r.held()
        assertTrue("held $secs s", secs in 10.0..11.05)
        assertTrue("groups $groups", groups in 10..12)
        assertEquals(groups.toLong() * 30 * 5000, bytes)
        val newestUs = 1_000_000_000L + (60 * 30 - 1) * 1_000_000L / 30
        val (plan, kept) = r.press(newestUs)
        assertTrue(kept.first().key)
        val firstS = kept.first().ptsUs / 1e6
        assertTrue("kept from ${newestUs / 1e6 - firstS} s before", newestUs / 1e6 - firstS in 10.0..11.0)
        assertEquals(10.0, plan.preRollSeconds, 1e-6)
        assertTrue(r.pressed)
        feed(r, 60 * 30, 61 * 30)
        assertEquals(0, r.held().third)          // after the press nothing is kept here (the caller writes on)
        r.rearm()
        assertFalse(r.pressed)
        feed(r, 61 * 30 + 5, 62 * 30)            // no key frame yet: dropped
        assertEquals(0, r.held().third)
        feed(r, 62 * 30, 63 * 30)
        assertEquals(1, r.held().third)
    }

    @Test fun sharpestAndTally() {
        assertNull(PreCaptureBest.sharpest(emptyList()))
        assertEquals(1, PreCaptureBest.sharpest(listOf(1.0, 5.0, 3.0)))
        assertEquals(2, PreCaptureBest.sharpest(listOf(4.0, 2.0, 4.0)))
        val t = PreCaptureBest.Tally()
        t.add(5.0, 4.0); t.add(3.0, 4.0); t.add(3.0, null)
        assertEquals(2, t.compared)
        assertEquals(1, t.beforeSharper)
        assertTrue(t.line.contains("1 of 2"))
    }

    @Test fun settingsRoundTrip() {
        val s = CameraSettings(preRollS = 20, preCaptureBest = true)
        val back = CameraSettings.fromMap(s.toMap())
        assertEquals(20, back.preRollS)
        assertTrue(back.preCaptureBest)
        assertEquals(10, CameraSettings.fromMap(s.toMap() + ("preRollS" to 12)).preRollS)
    }
}
