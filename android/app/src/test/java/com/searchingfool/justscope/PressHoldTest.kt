// File: android/app/src/test/java/com/searchingfool/justscope/PressHoldTest.kt
// Description: Tests the press-and-hold rules (PressHold.kt, Design/Press-And-Hold.md): hold versus tap timing (0.5 s,
//              movement and a second finger cancel), the one-time hint bookkeeping (once per hold, kept between
//              launches, unknown names dropped), what each tab and each slider is set back to (automatic, defaults,
//              the configuration's adjustment values), what a hold on the picture locks with manual focus or exposure,
//              and the lock label.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): Hold.PRESETS

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PressHoldTest {
    private val slop = 18f
    private fun outcome(ms: Long, up: Boolean = false, moved: Float = 0f, fingers: Int = 1) =
        HoldTiming.outcome(ms, up, moved, slop, fingers)

    // ---- timing ----

    @Test fun holdIsHalfASecond() {
        assertEquals(500L, HoldTiming.HOLD_MS)
        assertEquals(HoldTiming.Outcome.PENDING, outcome(499))
        assertEquals(HoldTiming.Outcome.HOLD, outcome(500))
        assertEquals(HoldTiming.Outcome.HOLD, outcome(800))
    }

    @Test fun releaseBeforeHalfASecondIsTheNormalTap() {
        assertEquals(HoldTiming.Outcome.TAP, outcome(120, up = true))
        assertEquals(HoldTiming.Outcome.TAP, outcome(499, up = true))
        // Held the full time and lifted in the same instant: still the hold, never also a tap.
        assertEquals(HoldTiming.Outcome.HOLD, outcome(500, up = true))
    }

    @Test fun movingOrASecondFingerCancels() {
        assertEquals(HoldTiming.Outcome.PENDING, outcome(300, moved = slop))       // within the slop: still a press
        assertEquals(HoldTiming.Outcome.CANCELLED, outcome(300, moved = slop + 1)) // a drag (loupe, slider, pager)
        assertEquals(HoldTiming.Outcome.CANCELLED, outcome(800, moved = 40f))
        assertEquals(HoldTiming.Outcome.CANCELLED, outcome(600, fingers = 2))     // a pinch is never a hold
        assertEquals(HoldTiming.Outcome.CANCELLED, outcome(100, up = true, fingers = 3))
    }

    // ---- hints ----

    @Test fun eachHintShowsOnceInOrder() {
        val h = HoldHints(emptySet())
        assertEquals(Hold.PICTURE, h.next(setOf(Hold.TAB, Hold.PICTURE)))
        assertTrue(h.markShown(Hold.PICTURE))
        assertFalse(h.markShown(Hold.PICTURE))
        assertEquals(Hold.TAB, h.next(setOf(Hold.TAB, Hold.PICTURE)))
        assertTrue(h.markShown(Hold.TAB))
        assertNull(h.next(setOf(Hold.TAB, Hold.PICTURE)))
        // Only holds possible on screen now are offered.
        assertNull(h.next(emptySet()))
        assertEquals(Hold.SLIDER, h.next(setOf(Hold.SLIDER)))
    }

    @Test fun hintsAreKeptBetweenLaunches() {
        val h = HoldHints(emptySet())
        h.markShown(Hold.THUMBNAIL); h.markShown(Hold.MORE)
        val saved = HoldHints.encode(h.seen)
        assertEquals("more,thumbnail", saved)
        val again = HoldHints(HoldHints.decode(saved))
        assertTrue(again.wasShown(Hold.THUMBNAIL))
        assertFalse(again.markShown(Hold.MORE))
        assertEquals(Hold.PICTURE, again.next(Hold.entries.toSet()))
        // Nothing saved, garbage, or a hold a later version removed: dropped.
        assertEquals(emptySet<String>(), HoldHints.decode(null))
        assertEquals(setOf("tab"), HoldHints.decode("tab, gone_hold,,"))
    }

    @Test fun holdNamesAreTheLogNames() {
        assertEquals("hold.picture", Hold.PICTURE.event)
        assertEquals("hold.zoom_1x", Hold.ZOOM_1X.event)
        // The shutter's hold opens the presets (operator 2026-12-26); its hint comes last.
        assertEquals("hold.presets", Hold.PRESETS.event)
        assertEquals(Hold.PRESETS, Hold.entries.last())
        assertEquals(Hold.entries.size, Hold.entries.map { it.logName }.toSet().size)
        Hold.entries.forEach { assertEquals(it, Hold.byLogName(it.logName)) }
    }

    // ---- tab resets ----

    private val busy = CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = 3f, exposureMode = ExposureMode.MANUAL, evIndex = 4,
        slowestNs = 1_000_000L, aeLocked = true, wbLocked = true, wbManual = true, wbKelvin = 3200, wbTint = 9, haze = 2, detail = 7,
        contrast = -3, shadows = 4, highlights = 6, edgeProtection = 5, zoom = 3f, peaking = true)
    private val defaults = CameraSettings()

    @Test fun tabsWithAHold() {
        assertEquals(ResetTab.FOCUS, HoldResets.tabFor("Focus"))
        assertEquals(ResetTab.EXPOSURE, HoldResets.tabFor("Exposure"))
        assertEquals(ResetTab.COLOUR, HoldResets.tabFor("Colour"))
        assertNull(HoldResets.tabFor("Zoom"))
        assertNull(HoldResets.tabFor("Shoot"))
        // Every tab name the screen uses is known (no hold silently missing after a rename).
        assertEquals(3, CameraSettings.TABS.count { HoldResets.tabFor(it) != null })
    }

    @Test fun focusTabBackToAutoFocusOnly() {
        val r = HoldResets.tab(ResetTab.FOCUS, busy, defaults)
        assertEquals(FocusMode.AUTO, r.focusMode)
        assertEquals(listOf("focusMode"), HoldResets.changedKeys(busy, r))
    }

    @Test fun exposureTabBackToAuto() {
        val r = HoldResets.tab(ResetTab.EXPOSURE, busy, defaults)
        assertEquals(ExposureMode.AUTO, r.exposureMode)
        assertEquals(0, r.evIndex)
        assertEquals(0L, r.slowestNs)
        assertFalse(r.aeLocked)
        assertEquals(listOf("aeLocked", "evIndex", "exposureMode", "slowestNs"), HoldResets.changedKeys(busy, r))
    }

    @Test fun colourTabBackToAutoWhiteBalanceAndTheConfigurationsAdjustments() {
        val r = HoldResets.tab(ResetTab.COLOUR, busy, defaults)
        assertFalse(r.wbLocked); assertFalse(r.wbManual)
        assertEquals(0, r.haze); assertEquals(0, r.detail); assertEquals(0, r.contrast)
        assertEquals(0, r.shadows); assertEquals(0, r.highlights); assertEquals(0, r.edgeProtection)
        // The manual temperature is remembered for the next Manual; zoom and focus are not this tab's.
        assertEquals(3200, r.wbKelvin); assertEquals(3f, r.zoom); assertEquals(FocusMode.MANUAL, r.focusMode)
        // With a configuration in use, its adjustments are the target.
        val config = defaults.copy(haze = 1, detail = 3, contrast = 1, shadows = 2, highlights = 0, edgeProtection = 4)
        val c = HoldResets.tab(ResetTab.COLOUR, busy, config)
        assertEquals(listOf(1, 3, 1, 2, 0, 4), listOf(c.haze, c.detail, c.contrast, c.shadows, c.highlights, c.edgeProtection))
    }

    // ---- slider resets ----

    @Test fun everySliderHasItsDefault() {
        fun r(c: ResetControl) = HoldResets.control(c, busy, defaults)
        assertEquals(0, r(ResetControl.EV).evIndex)
        assertEquals(ExposureMode.AUTO, r(ResetControl.ISO).exposureMode)
        assertEquals(ExposureMode.AUTO, r(ResetControl.SHUTTER).exposureMode)
        assertEquals(FocusMode.AUTO, r(ResetControl.FOCUS).focusMode)
        r(ResetControl.TEMP).let { assertFalse(it.wbManual); assertFalse(it.wbLocked) }
        r(ResetControl.TINT).let { assertFalse(it.wbManual); assertFalse(it.wbLocked) }
        assertEquals(0, r(ResetControl.DETAIL).detail)
        assertEquals(0, r(ResetControl.EDGE).edgeProtection)
        assertEquals(0, r(ResetControl.CONTRAST).contrast)
        assertEquals(0, r(ResetControl.SHADOWS).shadows)
        assertEquals(0, r(ResetControl.HIGHLIGHTS).highlights)
        // Each changes only its own setting(s).
        assertEquals(listOf("evIndex"), HoldResets.changedKeys(busy, r(ResetControl.EV)))
        assertEquals(listOf("detail"), HoldResets.changedKeys(busy, r(ResetControl.DETAIL)))
        assertEquals(listOf("wbLocked", "wbManual"), HoldResets.changedKeys(busy, r(ResetControl.TINT)))
    }

    @Test fun adjustmentSlidersGoToTheConfigurationsValue() {
        val config = defaults.copy(detail = 3, contrast = -1, edgeProtection = 2)
        assertEquals(3, HoldResets.control(ResetControl.DETAIL, busy, config).detail)
        assertEquals(-1, HoldResets.control(ResetControl.CONTRAST, busy, config).contrast)
        assertEquals(3, HoldResets.adjustmentDefault(ResetControl.DETAIL, config))
        assertEquals(2, HoldResets.adjustmentDefault(ResetControl.EDGE, config))
        assertNull(HoldResets.adjustmentDefault(ResetControl.EV, config))
    }

    @Test fun sliderTagsMatchTheScreenAndTheRemote() {
        listOf("ev", "iso", "shutter", "focus", "temp", "tint", "detail", "edge", "contrast", "shadows", "highlights").forEach {
            assertEquals(it, ResetControl.byTag(it)?.tag)
        }
        assertNull(ResetControl.byTag("zoom"))   // Zoom has no default to go back to
    }

    // ---- hold on the picture ----

    @Test fun pictureLocksOnlyTheAutomaticOnes() {
        HoldLock.plan(focusManual = false, exposureManual = false, aeLockAvailable = true).let {
            assertTrue(it.focus); assertTrue(it.exposure); assertEquals(HoldLock.Kept.NONE, it.kept); assertEquals(TapMode.FOCUS_EXPOSURE, it.tapMode)
        }
        HoldLock.plan(focusManual = true, exposureManual = false, aeLockAvailable = true).let {
            assertFalse(it.focus); assertTrue(it.exposure); assertEquals(HoldLock.Kept.MANUAL_FOCUS, it.kept); assertEquals(TapMode.EXPOSURE, it.tapMode)
        }
        HoldLock.plan(focusManual = false, exposureManual = true, aeLockAvailable = true).let {
            assertTrue(it.focus); assertFalse(it.exposure); assertEquals(HoldLock.Kept.MANUAL_EXPOSURE, it.kept); assertEquals(TapMode.FOCUS, it.tapMode)
        }
        HoldLock.plan(focusManual = false, exposureManual = false, aeLockAvailable = false).let {
            assertTrue(it.focus); assertFalse(it.exposure); assertEquals(HoldLock.Kept.NO_AE_LOCK, it.kept)
        }
        HoldLock.plan(focusManual = true, exposureManual = true, aeLockAvailable = true).let {
            assertFalse(it.focus); assertFalse(it.exposure); assertEquals(HoldLock.Kept.NOTHING_TO_LOCK, it.kept); assertNull(it.tapMode)
        }
    }

    @Test fun lockLabelFollowsWhatIsLocked() {
        assertEquals(HoldLock.Label.BOTH, HoldLock.label(holdLock = true, afLocked = true, aeLocked = true))
        assertEquals(HoldLock.Label.AF, HoldLock.label(holdLock = true, afLocked = true, aeLocked = false))
        assertEquals(HoldLock.Label.AE, HoldLock.label(holdLock = true, afLocked = false, aeLocked = true))
        // Not yet locked (focus still settling), or locked by a plain tap: no label.
        assertNull(HoldLock.label(holdLock = true, afLocked = false, aeLocked = false))
        assertNull(HoldLock.label(holdLock = false, afLocked = true, aeLocked = true))
    }
}
