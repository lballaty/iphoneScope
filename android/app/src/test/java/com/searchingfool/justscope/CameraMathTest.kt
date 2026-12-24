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

    @Test fun readableText() {
        assertEquals("1/125 s", CameraMath.shutterText(8_000_000L))
        assertEquals("1.0 s", CameraMath.shutterText(1_000_000_000L))
        assertEquals("∞", CameraMath.focusText(0f))
        assertEquals("2.00 m", CameraMath.focusText(0.5f))
    }
}
