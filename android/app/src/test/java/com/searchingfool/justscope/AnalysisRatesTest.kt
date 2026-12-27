// File: android/app/src/test/java/com/searchingfool/justscope/AnalysisRatesTest.kt
// Description: The analysis-rate rules (research items 2 and 4): movement 10 a second (was every frame), halved with
//              peaking when the phone is hot or forecast hot, histogram rate kept; NaN headroom ignored; the reused
//              brightness buffer allocates only when the frame size changes. Prints the per-frame allocation and the
//              motion-grid work per second before and after as a JVM proxy.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, androidanalysis)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class AnalysisRatesTest {
    @Test fun coolRatesMatchTheIphone() {
        val r = AnalysisRates.forHeat(false)
        assertEquals(100L, r.motionMs)   // 10 a second
        assertEquals(160L, r.statsMs)
        assertEquals(160L, r.peakingMs)
        assertFalse(r.warm)
    }

    @Test fun hotHalvesMovementAndPeakingOnly() {
        val r = AnalysisRates.forHeat(true)
        assertEquals(200L, r.motionMs)
        assertEquals(320L, r.peakingMs)
        assertEquals(AnalysisRates.STATS_MS, r.statsMs)   // Haze's dark level and the histogram keep their rate
        assertTrue(r.warm)
    }

    @Test fun warmFromStatusOrForecast() {
        assertFalse(AnalysisRates.isWarm(0, 0.3f))
        assertFalse(AnalysisRates.isWarm(2, 0.5f))            // MODERATE alone: not yet
        assertTrue(AnalysisRates.isWarm(3, 0.2f))             // SEVERE
        assertTrue(AnalysisRates.isWarm(1, 0.9f))             // forecast above 0.85
        assertFalse(AnalysisRates.isWarm(1, Float.NaN))       // unknown forecast ignored
        assertFalse(AnalysisRates.isWarm(0, null))
    }

    @Test fun due() {
        assertTrue(AnalysisRates.due(1000, 900, 100))
        assertFalse(AnalysisRates.due(1000, 950, 100))
    }

    @Test fun lumaBufferReusedUntilTheSizeChanges() {
        val b = LumaBuffer()
        val a1 = b.fill(1000) { it.fill(1) }
        val a2 = b.fill(1000) { it.fill(2) }
        assertSame(a1, a2)
        assertEquals(1, b.allocations)
        assertEquals(2, a2[999].toInt())
        val a3 = b.fill(2000) { }
        assertEquals(2000, a3.size)
        assertEquals(2, b.allocations)
    }

    /** JVM proxy: allocation per second at 30 fps, and motion-grid work per second at 30/s vs 10/s. */
    @Test fun printCostBeforeAndAfter() {
        val w = 1280; val h = 960
        val frame = LumaFrame(ByteArray(w * h) { ((it * 31) % 251).toByte() }, w, h, w)
        repeat(5) { FrameAnalyzer.motionGrid(frame) }
        val t0 = System.nanoTime(); repeat(30) { FrameAnalyzer.motionGrid(frame) }
        val gridMs = (System.nanoTime() - t0) / 1e6 / 30
        var prev = FrameAnalyzer.motionGrid(frame)
        val t1 = System.nanoTime(); repeat(30) { FrameAnalyzer.shiftVector(prev, prev) }
        val shiftMs = (System.nanoTime() - t1) / 1e6 / 30
        val perSecondOld = 30 * (gridMs + shiftMs); val perSecondNew = 10 * (gridMs + shiftMs)
        println(String.format(java.util.Locale.US,
            "ANALYSIS COST (JVM) movement per measure %.2f ms: %.1f -> %.1f ms CPU per second (30/s -> 10/s); " +
                "luma allocation %.1f MB/s -> 0 (one %d-byte array reused)",
            gridMs + shiftMs, perSecondOld, perSecondNew, 30.0 * w * h / 1e6, w * h))
        prev = IntArray(0)
    }
}
