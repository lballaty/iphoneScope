// File: android/app/src/test/java/com/searchingfool/justscope/CameraMathTest.kt
// Description: Unit tests for CameraMath: main-lens zoom limit (Pixel 8 Pro lens set), tap-to-sensor mapping
//              for each sensor orientation, metering rectangle clamping, shutter slider round trip, text.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CameraMathTest {
    @Test fun pixel8ProStopsBelowTelephoto() {
        // Pixel 8 Pro: ultra-wide ~13 mm, main ~24 mm, telephoto ~113 mm (35 mm equivalent).
        val eqs = listOf(24f, 13f, 113f)
        val main = CameraMath.mainLensIndex(eqs)
        assertEquals(0, main)
        val limit = CameraMath.mainLensZoomLimit(eqs[main], listOf(13f, 113f), 30f)
        assertTrue("limit $limit must be under the 4.7x switch", limit < 113f / 24f)
        assertTrue("limit $limit should be close to the switch", limit > 4.5f)
    }

    @Test fun noTelephotoKeepsCameraMaximum() {
        assertEquals(8f, CameraMath.mainLensZoomLimit(25f, listOf(13f), 8f), 0.001f)
        assertEquals(8f, CameraMath.mainLensZoomLimit(25f, emptyList(), 8f), 0.001f)
    }

    @Test fun limitNeverBelowOne() {
        assertEquals(1f, CameraMath.mainLensZoomLimit(25f, listOf(40f), 0.5f), 0.001f)
    }

    @Test fun equivalentFocalOfFullFrameIsUnchanged() {
        assertEquals(50f, CameraMath.equivalentFocal(50f, 36f, 24f), 0.1f)
    }

    @Test fun tapMappingForEachOrientation() {
        // Top-left of the upright picture.
        assertEquals(Pair(0f, 1f), CameraMath.viewToSensor(0f, 0f, 90))
        assertEquals(Pair(1f, 0f), CameraMath.viewToSensor(0f, 0f, 270))
        assertEquals(Pair(1f, 1f), CameraMath.viewToSensor(0f, 0f, 180))
        assertEquals(Pair(0f, 0f), CameraMath.viewToSensor(0f, 0f, 0))
        // Centre stays the centre.
        assertEquals(Pair(0.5f, 0.5f), CameraMath.viewToSensor(0.5f, 0.5f, 90))
    }

    @Test fun meteringRectIsClampedInsideSensor() {
        val r = CameraMath.meteringRect(0f, 0f, 4000, 3000)
        assertArrayEquals(intArrayOf(0, 0, 300, 300), r)
        val c = CameraMath.meteringRect(0.5f, 0.5f, 4000, 3000)
        assertArrayEquals(intArrayOf(1850, 1350, 2150, 1650), c)
    }

    @Test fun shutterSliderRoundTrip() {
        val lo = 10_000L; val hi = 1_000_000_000L
        assertEquals(lo, CameraMath.shutterFromSlider(0f, lo, hi))
        assertEquals(hi, CameraMath.shutterFromSlider(1f, lo, hi))
        val ns = 8_000_000L
        val back = CameraMath.shutterFromSlider(CameraMath.sliderFromShutter(ns, lo, hi), lo, hi)
        assertTrue(kotlin.math.abs(back - ns) < ns / 100)
    }

    @Test fun slowestShutterRaisesIso() {
        // Auto chose 1/60 s at ISO 100; limit 1/1000 s → ISO ~1667, same brightness.
        assertEquals(Pair(1_000_000L, 1667), CameraMath.slowestLimit(16_666_667L, 100, 1_000_000L, 50, 6400))
        // Capped at the maximum ISO (photo darker), as on the iPhone.
        assertEquals(Pair(1_000_000L, 3200), CameraMath.slowestLimit(33_333_333L, 400, 1_000_000L, 50, 3200))
        assertEquals(null, CameraMath.slowestLimit(500_000L, 100, 1_000_000L, 50, 6400))   // already faster
        assertEquals(null, CameraMath.slowestLimit(16_666_667L, 100, 0L, 50, 6400))        // Any
    }

    @Test fun readableText() {
        assertEquals("1/125 s", CameraMath.shutterText(8_000_000L))
        assertEquals("1.0 s", CameraMath.shutterText(1_000_000_000L))
        assertEquals("∞", CameraMath.focusText(0f))
        assertEquals("2.00 m", CameraMath.focusText(0.5f))
    }

    @Test fun luckyTakesTheLargestFourByThreeAtThirtyFrames() {
        val s = { w: Int, h: Int, fps: Int -> CameraMath.StreamSize(w, h, 1_000_000_000L / fps) }
        val offered = listOf(s(4032, 3024, 15), s(2016, 1512, 30), s(1920, 1080, 60), s(1600, 1200, 30), s(1280, 960, 30), s(640, 480, 30))
        assertEquals(CameraMath.StreamSize(2016, 1512, 1_000_000_000L / 30), CameraMath.luckyStreamSize(offered, 1280 to 960))
    }

    @Test fun luckySkipsSizesTooSlowOrTooBig() {
        val s = { w: Int, h: Int, ns: Long -> CameraMath.StreamSize(w, h, ns) }
        // 2016 x 1512 only at 20 frames a second, 4032 x 3024 too big: 1600 x 1200 is the one.
        val offered = listOf(s(2016, 1512, 50_000_000L), s(4032, 3024, 33_333_333L), s(1600, 1200, 33_333_333L), s(1280, 960, 33_333_333L))
        assertEquals(1600, CameraMath.luckyStreamSize(offered, 1280 to 960)?.width)
        // An unknown frame time is not trusted.
        assertEquals(null, CameraMath.luckyStreamSize(listOf(s(1600, 1200, 0L)), 1280 to 960))
    }

    @Test fun luckyKeepsTheNormalSizeWhenNothingIsLarger() {
        val offered = listOf(CameraMath.StreamSize(1280, 960, 33_333_333L), CameraMath.StreamSize(640, 480, 16_666_666L))
        assertEquals(null, CameraMath.luckyStreamSize(offered, 1280 to 960))
    }
}
