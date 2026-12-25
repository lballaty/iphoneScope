// File: android/app/src/test/java/com/searchingfool/justscope/PinchMappingTest.kt
// Description: Pinch on the live picture (PinchGestures.kt): the iPhone's PinchMappingCheck ported (two fingers zoom,
//              three focus, limits, start threshold, spread), Android's lens scale, the finger tracker (a resting hand
//              does nothing, a lifted finger ends a focus pinch and never turns into a zoom, a third finger switches a
//              zoom to focus with a new baseline) and the session (throttle, ignored while the assistant holds the lens,
//              one log line per pinch).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-screens)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PinchMappingTest {
    private val e = 1e-9

    @Test fun fingersChooseTheKind() {
        assertNull(PinchMapping.kind(1))
        assertEquals(PinchMapping.Kind.ZOOM, PinchMapping.kind(2))
        assertEquals(PinchMapping.Kind.FOCUS, PinchMapping.kind(3))
        assertEquals(PinchMapping.Kind.FOCUS, PinchMapping.kind(4))
    }

    @Test fun zoomFollowsTheSpread() {
        assertEquals(4.0, PinchMapping.zoom(2.0, 2.0, 10.0), e)
        assertEquals(2.0, PinchMapping.zoom(4.0, 0.5, 10.0), e)
        assertEquals("stops at the maximum", 10.0, PinchMapping.zoom(6.0, 3.0, 10.0), e)
        assertEquals("stops at 1x", 1.0, PinchMapping.zoom(1.5, 0.2, 10.0), e)
        assertEquals(3.0, PinchMapping.zoom(3.0, Double.NaN, 10.0), e)
        assertEquals(3.0, PinchMapping.zoom(3.0, 0.0, 10.0), e)
    }

    @Test fun lensMovesAFixedSharePerDoubling() {
        assertEquals(0.5 + PinchMapping.LENS_PER_DOUBLING, PinchMapping.lens(0.5, 2.0), e)
        assertEquals(0.5 - PinchMapping.LENS_PER_DOUBLING, PinchMapping.lens(0.5, 0.5), e)
        assertEquals("stops at infinity", 1.0, PinchMapping.lens(0.98, 8.0), e)
        assertEquals("stops at the near end", 0.0, PinchMapping.lens(0.02, 0.1), e)
        assertTrue("a fine pinch is a fine step", PinchMapping.lens(0.5, 1.1) - 0.5 < 0.04)
        assertTrue("a full spread (3x) reaches a third of the range", PinchMapping.lens(0.3, 3.0) - 0.3 > 0.33)
    }

    @Test fun startThresholdAndSpread() {
        assertFalse(PinchMapping.started(1.03)); assertFalse(PinchMapping.started(0.97))
        assertTrue(PinchMapping.started(1.1)); assertTrue(PinchMapping.started(0.9))
        assertEquals(50.0, PinchMapping.spread(listOf(0f to 0f, 100f to 0f)), e)
        val tri = PinchMapping.spread(listOf(0f to 0f, 60f to 0f, 30f to 30f))
        assertTrue(tri > 0 && tri < 40)
        assertEquals(0.0, PinchMapping.spread(listOf(5f to 5f)), e)
    }

    @Test fun androidLensScaleIsTheFocusSlidersSquareRoot() {
        // Infinity (0 diopters) is lens 1; the nearest distance is lens 0; the slider's middle (¼ of the diopters) is 0.5.
        assertEquals(1.0, PinchMapping.lensFromDiopters(0f, 10f), e)
        assertEquals(0.0, PinchMapping.lensFromDiopters(10f, 10f), e)
        assertEquals(0.5, PinchMapping.lensFromDiopters(2.5f, 10f), 1e-6)
        assertEquals(2.5f, PinchMapping.dioptersFromLens(0.5, 10f), 1e-6f)
        assertEquals(0f, PinchMapping.dioptersFromLens(1.0, 10f), 0f)
        // Spreading focuses farther: fewer diopters.
        val start = PinchMapping.lensFromDiopters(4f, 10f)
        assertTrue(PinchMapping.dioptersFromLens(PinchMapping.lens(start, 2.0), 10f) < 4f)
    }

    private fun fingers(vararg p: Pair<Long, Pair<Float, Float>>) = mapOf(*p)

    @Test fun restingHandDoesNothingThenTwoFingersZoom() {
        val t = PinchTracker()
        assertEquals(PinchTracker.Event.NONE, t.update(fingers(1L to (100f to 100f))))
        assertEquals(PinchTracker.Event.NONE, t.update(fingers(1L to (100f to 100f), 2L to (200f to 100f))))
        assertEquals("3 % wider is a resting hand", PinchTracker.Event.NONE, t.update(fingers(1L to (98.5f to 100f), 2L to (201.5f to 100f))))
        assertFalse(t.active)
        assertEquals(PinchTracker.Event.BEGAN, t.update(fingers(1L to (75f to 100f), 2L to (225f to 100f))))
        assertEquals(PinchMapping.Kind.ZOOM, t.kind)
        assertEquals(1.5, t.scale, 1e-6)
        assertEquals(PinchTracker.Event.CHANGED, t.update(fingers(1L to (50f to 100f), 2L to (250f to 100f))))
        assertEquals(2.0, t.scale, 1e-6)
        assertEquals(PinchTracker.Event.ENDED, t.update(fingers(1L to (50f to 100f))))
        assertEquals("one finger left does nothing", PinchTracker.Event.NONE, t.update(fingers(1L to (10f to 100f))))
        assertEquals(PinchTracker.Event.NONE, t.update(emptyMap()))
    }

    @Test fun liftingAFingerEndsAFocusPinchWithoutAZoom() {
        val t = PinchTracker()
        t.update(fingers(1L to (0f to 0f)))
        t.update(fingers(1L to (0f to 0f), 2L to (100f to 0f)))
        t.update(fingers(1L to (0f to 0f), 2L to (100f to 0f), 3L to (50f to 80f)))
        assertEquals(PinchMapping.Kind.FOCUS, t.kind)
        assertEquals(PinchTracker.Event.BEGAN, t.update(fingers(1L to (-20f to -10f), 2L to (120f to -10f), 3L to (50f to 110f))))
        assertEquals(PinchTracker.Event.ENDED, t.update(fingers(1L to (-20f to -10f), 2L to (120f to -10f))))
        // The two fingers left move apart: no zoom until every finger was up.
        assertEquals(PinchTracker.Event.NONE, t.update(fingers(1L to (-80f to -10f), 2L to (180f to -10f))))
        assertFalse(t.active)
        t.update(emptyMap())
        t.update(fingers(1L to (0f to 0f), 2L to (100f to 0f)))
        assertEquals("after all fingers were up a new pinch works", PinchTracker.Event.BEGAN, t.update(fingers(1L to (-20f to 0f), 2L to (120f to 0f))))
    }

    @Test fun thirdFingerSwitchesAZoomToFocusFromANewBaseline() {
        val t = PinchTracker()
        t.update(fingers(1L to (0f to 0f), 2L to (100f to 0f)))
        assertEquals(PinchTracker.Event.BEGAN, t.update(fingers(1L to (-20f to 0f), 2L to (120f to 0f))))
        val zoomSegment = t.segment
        assertEquals("the zoom ends", PinchTracker.Event.ENDED, t.update(fingers(1L to (-20f to 0f), 2L to (120f to 0f), 3L to (50f to 90f))))
        assertEquals(PinchMapping.Kind.FOCUS, t.kind)
        assertTrue(t.segment != zoomSegment)
        assertEquals(1.0, t.scale, 0.0)
    }

    @Test fun sessionThrottlesAndLogsOneLine() {
        val s = PinchSession("camera phone")
        s.begin(PinchMapping.Kind.ZOOM, 1, zoom = 1.0, maxZoom = 8.0, lens = 0.5, ignoredWhy = null)
        assertEquals(PinchSession.Out.Zoom(1.5), s.apply(1.5, 1000, final = false))
        assertNull("within 1/30 s", s.apply(1.6, 1010, final = false))
        assertEquals("the last value always goes out", PinchSession.Out.Zoom(2.0), s.apply(2.0, 1015, final = true))
        val (event, d) = s.finish()!!
        assertEquals("touch.pinch", event)
        assertEquals("1.00", d["from"]); assertEquals("2.00", d["to"]); assertEquals("camera phone", d["phone"])
        assertNull("finished", s.finish())
    }

    @Test fun focusIgnoredWhileTheAssistantHoldsTheLens() {
        val s = PinchSession("camera phone")
        s.begin(PinchMapping.Kind.FOCUS, 2, 1.0, 8.0, 0.5, ignoredWhy = "the scope focus assistant holds the lens")
        assertNull(s.apply(2.0, 0, final = true))
        val (event, d) = s.finish()!!
        assertEquals("touch.pinch_ignored", event)
        assertEquals("the scope focus assistant holds the lens", d["why"])
    }

    @Test fun focusSessionMovesTheLens() {
        val s = PinchSession("camera phone")
        s.begin(PinchMapping.Kind.FOCUS, 3, 1.0, 8.0, 0.5, null)
        val out = s.apply(2.0, 0, final = false) as PinchSession.Out.Lens
        assertEquals(0.75, out.value, e)
        assertEquals("0.750", s.finish()!!.second["lensTo"])
    }
}
