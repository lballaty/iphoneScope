// File: android/app/src/test/java/com/searchingfool/justscope/MeteringTest.kt
// Description: Unit tests for the metering choice (Metering.kt, the iPhone's Metering.swift): raw values and unknown
//              values, the Gaussian share, each mode's area brightness on synthetic frames (bright centre, bright spot,
//              eyepiece circle), the correction's clamp, Protect highlights' loop (one step a second, wait to raise,
//              undone raise doubles the wait, floor), and MeteringWatch's parts and log lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MeteringTest {
    private fun frame(w: Int, h: Int, f: (Int, Int) -> Int) = ByteArray(w * h) { i -> f(i % w, i / w).toByte() }

    @Test fun rawValues() {
        assertEquals(listOf("whole", "centre", "spot", "highlights"), MeteringMode.entries.map { it.raw })
        assertEquals(MeteringMode.WHOLE, MeteringMode.from("matrix"))
        assertEquals(MeteringMode.WHOLE, MeteringMode.from(null))
        assertEquals(MeteringMode.SPOT, MeteringMode.from("spot"))
        assertEquals("Protect highlights", MeteringMode.HIGHLIGHTS.recordName)
    }

    @Test fun gaussianShare() {
        assertEquals(0.675, Metering.gaussianShare(0.6), 0.001)
    }

    @Test fun centreWeightedSeesBrightCentre() {
        val w = 120; val h = 160
        val f = frame(w, h) { x, y -> if (kotlin.math.hypot(x - 60.0, y - 80.0) < 20) 240 else 40 }
        val whole = Metering.measure(MeteringMode.WHOLE, f, w, h, null)!!
        val centre = Metering.measure(MeteringMode.CENTRE, f, w, h, null)!!
        assertEquals(whole.frameMean, whole.areaMean, 1e-9)
        assertTrue(centre.areaMean > whole.areaMean + 40)
        assertTrue(Metering.correction(centre) < -0.5)
    }

    @Test fun spotAtPoint() {
        val w = 120; val h = 160
        val f = frame(w, h) { x, y -> if (x < 40 && y < 40) 200 else 50 }
        val r = Metering.measure(MeteringMode.SPOT, f, w, h, null, spotX = 15.0 / 120, spotY = 15.0 / 160)!!
        assertEquals(200.0, r.areaMean, 0.5)
        assertEquals(Math.PI * 12.8 * 12.8, r.counted.toDouble(), 20.0)
    }

    @Test fun circleExcludesBlackEdge() {
        val w = 120; val h = 160
        val c = Metering.Circle(0.5, 0.5, 0.3)
        val f = frame(w, h) { x, y -> if (kotlin.math.hypot(x + 0.5 - 60, y + 0.5 - 80) < 0.3 * 160) 120 else 0 }
        val whole = Metering.measure(MeteringMode.WHOLE, f, w, h, c)!!
        assertEquals(120.0, whole.areaMean, 0.01)
        assertTrue(whole.frameMean < 60)
    }

    @Test fun correctionClamp() {
        assertEquals(-3.0, Metering.correction(Metering.Reading(10.0, 200.0, 1)), 1e-9)
        assertEquals(2.0, Metering.correction(Metering.Reading(200.0, 10.0, 1)), 1e-9)
        assertEquals(-1.0, Metering.correction(Metering.Reading(50.0, 100.0, 1)), 1e-9)
        assertEquals(0.0, Metering.correction(Metering.Reading(0.5, 100.0, 1)), 1e-9)
    }

    @Test fun guardStepsDownOncePerSecond() {
        val g = HighlightGuard()
        assertEquals(HighlightGuard.Step.DOWN, g.next(0.02, 0.0))
        assertEquals(HighlightGuard.Step.NONE, g.next(0.02, 0.5))
        assertEquals(HighlightGuard.Step.DOWN, g.next(0.02, 1.0))
        assertEquals(-2.0 / 3, g.bias, 1e-9)
        // Between low and high: holds.
        assertEquals(HighlightGuard.Step.NONE, g.next(0.003, 5.0))
        // Under 0.1 % for 3 s: up.
        assertEquals(HighlightGuard.Step.NONE, g.next(0.0, 6.0))
        assertEquals(HighlightGuard.Step.NONE, g.next(0.0, 8.5))
        assertEquals(HighlightGuard.Step.UP, g.next(0.0, 9.0))
        assertEquals(-1.0 / 3, g.bias, 1e-9)
        // Undone within 2 s: the wait doubles.
        assertEquals(HighlightGuard.Step.DOWN, g.next(0.02, 10.5))
        assertEquals(6.0, g.raiseAfter, 1e-9)
    }

    @Test fun guardFloor() {
        val g = HighlightGuard()
        for (i in 0 until 20) g.next(0.5, i.toDouble())
        assertEquals(-3.0, g.bias, 1e-9)
        assertEquals(HighlightGuard.Step.NONE, g.next(0.5, 100.0))
    }

    @Test fun watchParts() {
        assertEquals(-1.2, MeteringWatch.wanted(MeteringMode.WHOLE, -1.2, 0.5, -1.0), 1e-9)
        assertEquals(0.5, MeteringWatch.wanted(MeteringMode.CENTRE, -1.2, 0.5, -1.0), 1e-9)
        assertEquals(0.0, MeteringWatch.wanted(MeteringMode.SPOT, -1.2, 0.5, -1.0), 1e-9)
        assertEquals(0.5, MeteringWatch.wanted(MeteringMode.SPOT, -1.2, 0.5, -1.0, appSpot = true), 1e-9)
        assertEquals(-2.2, MeteringWatch.wanted(MeteringMode.HIGHLIGHTS, -1.2, 0.5, -1.0), 1e-9)
        assertEquals(-3.0, MeteringWatch.wanted(MeteringMode.HIGHLIGHTS, -2.5, 0.0, -1.0), 1e-9)
    }

    @Test fun watchUpdatesAndLogs() {
        val m = MeteringWatch()
        m.setMode(MeteringMode.CENTRE)
        val out = m.update(0.0, Metering.Reading(50.0, 100.0, 10), null, true, 0.0)
        assertTrue(out.biasChanged)
        assertEquals(-1.0, m.bias, 1e-9)
        assertTrue(out.lines.single().startsWith("metering: Centre-weighted correction -1.00 EV (was +0.00"))
        assertTrue(out.lines.single().endsWith("[METERING]"))
        // A small change is not applied.
        assertFalse(m.update(0.0, Metering.Reading(52.0, 100.0, 10), null, true, 0.5).biasChanged)
        // Manual or locked exposure: back to 0.
        assertTrue(m.update(0.0, null, null, false, 1.0).biasChanged)
        assertEquals(0.0, m.bias, 1e-9)
    }

    @Test fun logLine() {
        assertEquals("metering: Whole picture → Spot in scope (asked by Remote) [METERING]",
            MeteringLog.changed(MeteringMode.WHOLE, MeteringMode.SPOT, "scope", "Remote", ""))
    }
}
