// File: android/app/src/test/java/com/searchingfool/justscope/CameraSettingsTest.kt
// Description: Unit tests for CameraSettings persistence: every setting survives a store/load round trip, and
//              missing, wrong-typed or out-of-range stored values fall back safely instead of crashing.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Test

class CameraSettingsTest {
    @Test fun roundTripKeepsEverySetting() {
        val s = CameraSettings(zoom = 3.5f, focusMode = FocusMode.MANUAL, focusDiopters = 0.25f,
            exposureMode = ExposureMode.MANUAL, evIndex = -2, iso = 400, exposureNs = 4_000_000L,
            wbLocked = true, timerSeconds = CameraSettings.STEADY, grid = false, tab = 3,
            tapMode = TapMode.EXPOSURE, peaking = true, exposureWarnings = true, nightMode = true,
            loupe = true, loupeX = 0.2f, loupeY = 0.8f, fullScreen = true,
            wbManual = true, wbKelvin = 4200, wbTint = -12, colourView = 1, haze = 2, detail = 4, contrast = -3,
            shadows = 6, highlights = 7, enhancedView = false,
            shootMode = ShootMode.STACK, burstShots = 20, burstKeep = 0, raw = true, videoStabilization = false,
            repeatOn = true, repeatEvery = 300, repeatShots = 0, repeatMinutes = 90, repeatBattery = 20, repeatTimelapse = true, repeatFps = 30,
            trigger = TriggerSensitivity.HIGH, armed = true, slowestNs = 1_000_000L, fastShutter = true,
            highSpeedBurst = true, preCaptureS = 1.5f, aeLocked = true, screenOff = true,
            luckyTarget = LuckyImaging.Target.PLANET, stackFrames = 200, repeatTrails = true)
        assertEquals(s, CameraSettings.fromMap(s.toMap()))
    }

    /** Lucky (build 5 on the iPhone): the fifth mode; its target is Moon unless chosen, and survives a restart. */
    @Test fun luckyModeAndTarget() {
        assertEquals(listOf(ShootMode.SINGLE, ShootMode.BURST, ShootMode.STACK, ShootMode.VIDEO, ShootMode.LUCKY), ShootMode.entries)
        assertEquals(LuckyImaging.Target.MOON, CameraSettings().luckyTarget)
        val s = CameraSettings.fromMap(mapOf("shootMode" to "LUCKY", "luckyTarget" to "PLANET"))
        assertEquals(ShootMode.LUCKY, s.shootMode); assertEquals(LuckyImaging.Target.PLANET, s.luckyTarget)
        assertEquals(LuckyImaging.Target.MOON, CameraSettings.fromMap(mapOf("luckyTarget" to "COMET")).luckyTarget)
    }

    /** Stack frames: 12 (today's Stack) by default, the iPhone's choices only. */
    @Test fun stackFrameChoices() {
        assertEquals(12, CameraSettings().stackFrames)
        assertEquals(listOf(12, 50, 100, 200, 300), LongStack.FRAME_CHOICES)
        assertEquals(300, CameraSettings.fromMap(mapOf("stackFrames" to 300)).stackFrames)
        assertEquals(12, CameraSettings.fromMap(mapOf("stackFrames" to 75)).stackFrames)
    }

    /** The iPhone app's defaults (release/build6; operator 2026-12-24: the Android app starts from the same). */
    @Test fun defaultsAreTheIphones() {
        val d = CameraSettings()
        assertEquals("Focus", CameraSettings.TABS[d.tab])
        assertEquals(listOf("Focus", "Exposure", "Colour", "Zoom", "Shoot"), CameraSettings.TABS)
        assertEquals(listOf(0, 2, 5, CameraSettings.STEADY), CameraSettings.TIMER_CHOICES)
        assertEquals(2, d.timerSeconds); assertEquals(true, d.grid); assertEquals(false, d.exposureWarnings); assertEquals(false, d.peaking)
        assertEquals(TriggerSensitivity.OFF, d.trigger); assertEquals(false, d.armed)
        assertEquals(10, d.repeatEvery); assertEquals(30, d.repeatShots); assertEquals(0, d.repeatMinutes)
        assertEquals(20, d.repeatBattery); assertEquals(true, d.repeatTimelapse); assertEquals(15, d.repeatFps)
        assertEquals(false, d.repeatTrails); assertEquals(true, d.copy(repeatTrails = true).repeatPlan.trails)
        assertEquals(10, d.burstShots); assertEquals(3, d.burstKeep); assertEquals(true, d.videoStabilization)
        assertEquals(TapMode.FOCUS_EXPOSURE, d.tapMode); assertEquals(true, d.enhancedView)
        assertEquals(false, d.aeLocked); assertEquals(false, d.screenOff)
    }

    /** A 10 s timer saved by an earlier build (no longer a choice) falls back to the default. */
    @Test fun oldTenSecondTimerFallsBack() {
        assertEquals(2, CameraSettings.fromMap(mapOf("timerSeconds" to 10)).timerSeconds)
    }

    @Test fun emptyStoreGivesDefaults() {
        assertEquals(CameraSettings(), CameraSettings.fromMap(emptyMap<String, Any>()))
    }

    @Test fun badValuesFallBack() {
        val m = mapOf("zoom" to "abc", "focusMode" to "SIDEWAYS", "timerSeconds" to 7, "tab" to 99, "iso" to -5, "zoom2" to 1)
        val s = CameraSettings.fromMap(m)
        assertEquals(1f, s.zoom, 0f)
        assertEquals(FocusMode.AUTO, s.focusMode)
        assertEquals(2, s.timerSeconds)
        assertEquals(CameraSettings.TABS.size - 1, s.tab)
        assertEquals(1, s.iso)
    }
}
