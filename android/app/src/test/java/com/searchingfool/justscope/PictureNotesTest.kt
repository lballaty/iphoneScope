// File: android/app/src/test/java/com/searchingfool/justscope/PictureNotesTest.kt
// Description: Unit tests for the live-picture notes (PictureNotes.kt) with the iPhone's thresholds: very dark after
//              2 s below 6 % and clear after 1 s above 10 %; slow live picture after 2 s below 5 fps; long shutter at
//              1/4 s; the dark cause names EV, manual exposure or the lock; manual exposure far below the picture's
//              need warns after 2 s past 3 stops (estimated from brightness) and clears above 2. Also the Repeat custom
//              steps, More…'s hidden-change list (yellow dot) and the new settings kept between launches.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-integration)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PictureNotesTest {
    @Test fun darkAfterTwoSecondsClearsAfterOne() {
        val w = DarkPictureWatch()
        assertNull(w.update(0.03, 0.0))
        assertNull(w.update(0.03, 1.5))
        assertEquals(true, w.update(0.03, 2.0))
        assertNull("between the thresholds: stays dark", w.update(0.08, 3.0))
        assertNull(w.update(0.2, 4.0))
        assertEquals(false, w.update(0.2, 5.0))
        // A brief dip does not count.
        assertNull(w.update(0.03, 6.0)); assertNull(w.update(0.2, 7.0)); assertNull(w.update(0.03, 8.5))
        assertFalse(w.isDark)
    }

    @Test fun slowLivePictureAfterTwoSeconds() {
        val r = FrameRateWatch()
        var t = 0.0
        var changed: Boolean? = null
        // 3 fps for 3 seconds
        repeat(10) { r.frame(t)?.second?.let { changed = it }; t += 1.0 / 3 }
        assertEquals(true, changed)
        assertTrue(r.isSlow)
        changed = null
        repeat(40) { r.frame(t)?.second?.let { changed = it }; t += 1.0 / 30 }
        assertEquals(false, changed)
    }

    @Test fun longShutterAndDarkCause() {
        assertTrue(LongShutter.isLong(250_000_000L))
        assertFalse(LongShutter.isLong(125_000_000L))
        assertEquals(emptyList<String>(), PictureChecks.darkCause(0f, false, false, 10_000_000, 100))
        assertEquals(listOf("EV −2.0", "exposure locked"), PictureChecks.darkCause(-2f, true, false, 10_000_000, 100))
        assertEquals(listOf("manual 1/1000 s ISO 50"), PictureChecks.darkCause(0f, true, true, 1_000_000, 50))
    }

    @Test fun meanLumaOfAGrid() {
        val w = 32; val h = 24
        val y = ByteArray(w * h) { 128.toByte() }
        assertEquals(128 / 255.0, PictureChecks.meanLuma(y, w, h, w)!!, 1e-9)
        assertNull(PictureChecks.meanLuma(y, 0, h, w))
    }

    @Test fun meterEstimateWarnsAfterTwoSeconds() {
        // Mid-grey reads 0 stops; a much darker picture reads well below −3.
        assertEquals(0.0, PictureChecks.estimatedOffsetStops(LinearLight.toEncoded(0.18)), 0.01)
        val dark = PictureChecks.estimatedOffsetStops(0.05)
        assertTrue("$dark", dark < -3)
        val m = MeterWatch()
        assertTrue(m.update(true, -5.0, 0.0).started)
        assertNull(m.update(true, -5.0, 1.0).warnStops)
        assertEquals(5, m.update(true, -5.0, 2.0).warnStops)
        assertEquals("between: keeps warning", 5, m.warnStops)
        m.update(true, -2.5, 3.0); assertEquals(5, m.warnStops)
        assertTrue(m.update(true, -1.0, 4.0).cleared)
        assertNull(m.warnStops)
        assertFalse("auto exposure never warns", m.update(false, -6.0, 5.0).started)
    }

    @Test fun repeatCustomStepsAsTheIphone() {
        assertEquals(46, RepeatPlan.step(45, up = true))
        assertEquals(59, RepeatPlan.step(60, up = false))
        assertEquals(70, RepeatPlan.step(60, up = true))
        assertEquals(590, RepeatPlan.step(600, up = false))
        assertEquals(660, RepeatPlan.step(600, up = true))
        assertEquals(1, RepeatPlan.step(1, up = false))
        assertEquals(3600, RepeatPlan.step(3600, up = true))
        assertEquals(110, RepeatPlan.countStep(100, up = true))
        assertEquals(99, RepeatPlan.countStep(100, up = false))
        assertEquals(2, RepeatPlan.countStep(2, up = false))
        assertEquals(70, RepeatPlan.minutesStep(60, up = true))
        assertEquals("2 min 30 s", RepeatPlan.durationText(150))
        assertEquals("15 min", RepeatPlan.durationText(900))
        assertEquals("1 h", RepeatPlan.durationText(3600))
        // A custom interval is kept and used.
        assertEquals(45, CameraSettings(repeatEvery = 45).repeatPlan.everySeconds)
        assertEquals(45, CameraSettings.fromMap(CameraSettings(repeatEvery = 45, repeatShots = 77).toMap()).repeatEvery)
        assertEquals(77, CameraSettings.fromMap(CameraSettings(repeatShots = 77).toMap()).repeatShots)
    }

    @Test fun moreDotListsHiddenChanges() {
        val d = CameraSettings()
        assertEquals(emptyList<String>(), d.hiddenChanges("Shoot", false))
        assertEquals(emptyList<String>(), d.hiddenChanges("Colour", false))
        assertEquals(listOf("dark frames kept"), d.hiddenChanges("Shoot", true))
        assertEquals(listOf("RAW on", "stack frames 100"), d.copy(raw = true, stackFrames = 100).hiddenChanges("Shoot", false))
        assertEquals(listOf("picture adjustments"), d.copy(edgeProtection = 3).hiddenChanges("Colour", false))
        assertEquals("haze is on the panel, not hidden", emptyList<String>(), d.copy(haze = 2).hiddenChanges("Colour", false))
    }

    @Test fun brightViewAndEdgeProtectionKept() {
        val s = CameraSettings.fromMap(CameraSettings(brightView = 3, edgeProtection = 6).toMap())
        assertEquals(3, s.brightView)
        assertEquals(6, s.edgeProtection)
        assertEquals(6, s.adjustments.edge)
        assertEquals(CameraSettings.BRIGHT_MAX, CameraSettings.fromMap(mapOf("brightView" to 9)).brightView)
        assertEquals("Bright view belongs to the phone, not to a configuration", false, "brightView" in SetupsModel.configOf(s))
        assertTrue("edge protection is part of a configuration", "edgeProtection" in SetupsModel.configOf(s))
    }
}
