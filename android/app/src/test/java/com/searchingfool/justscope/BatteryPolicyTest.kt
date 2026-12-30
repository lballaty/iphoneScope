// File: android/app/src/test/java/com/searchingfool/justscope/BatteryPolicyTest.kt
// Description: The battery package's rules (BatteryPolicy.kt, PowerSaverPolicy.kt still-picture rate, FieldPowerRules
//              with Android's Battery saver, CaptureGeo's per-mode fix age): preview left out only while dark and not
//              recording; the three location modes' requests, once-per-session completion and fix ages; the browser
//              stream's rate/size/quality for each demand, capped by the saver and the heat and paused during runs;
//              the still-picture clock and 10 fps range choice; the cool-down after a run on a warm phone.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, batterypackageandroid)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BatteryPolicyTest {
    // ---- 1. Preview off while dark ----
    @Test fun previewDroppedOnlyWhileDarkAndNotRecording() {
        assertTrue(PreviewPower.rendered(screenDark = false, recording = false))
        assertFalse(PreviewPower.rendered(screenDark = true, recording = false))
        assertTrue("a recording keeps the preview", PreviewPower.rendered(screenDark = true, recording = true))
        assertTrue(PreviewPower.DARK_BRIGHTNESS > 0f && PreviewPower.DARK_BRIGHTNESS < 0.05f)
    }

    // ---- 2. Location modes ----
    @Test fun locationModeKeysRoundTripAndDefaultIsWhenMoving() {
        for (m in LocationMode.entries) assertEquals(m, LocationMode.fromKey(m.key))
        assertEquals(LocationMode.WHEN_MOVING, LocationMode.fromKey(null))
        assertEquals(LocationMode.WHEN_MOVING, LocationMode.fromKey("nonsense"))
    }

    @Test fun locationRequestsPerMode() {
        val precise = LocationPlan.request(LocationMode.ALWAYS_PRECISE, onceDone = false)!!
        assertEquals(LocationPlan.QUALITY_HIGH, precise.quality); assertEquals(2_000L, precise.intervalMs); assertEquals(0f, precise.minDistanceM)
        val moving = LocationPlan.request(LocationMode.WHEN_MOVING, onceDone = false)!!
        assertEquals(LocationPlan.QUALITY_BALANCED, moving.quality); assertEquals(30f, moving.minDistanceM)
        assertTrue(moving.minDistanceM in 25f..50f)
        assertEquals(LocationPlan.QUALITY_HIGH, LocationPlan.request(LocationMode.ONCE, onceDone = false)!!.quality)
        assertNull("once per session stops after its fix", LocationPlan.request(LocationMode.ONCE, onceDone = true))
    }

    @Test fun oncePerSessionDoneAtGoodAccuracyOrAfterAMinute() {
        assertTrue(LocationPlan.onceDone(12.0, 3_000L))
        assertTrue(LocationPlan.onceDone(20.0, 3_000L))
        assertFalse(LocationPlan.onceDone(45.0, 30_000L))
        assertTrue(LocationPlan.onceDone(45.0, 60_000L))
        assertFalse(LocationPlan.onceDone(null, 10_000L))
        assertFalse("unknown accuracy (-1) is not good", LocationPlan.onceDone(-1.0, 10_000L))
    }

    @Test fun fixAgesAndRefreshes() {
        assertEquals(CaptureGeo.MAX_POSITION_AGE_MS, LocationPlan.maxFixAgeMs(LocationMode.WHEN_MOVING))
        assertEquals(CaptureGeo.MAX_POSITION_AGE_MS, LocationPlan.maxFixAgeMs(LocationMode.ALWAYS_PRECISE))
        assertTrue(LocationPlan.maxFixAgeMs(LocationMode.ONCE) >= 3_600_000L)
        // "When I move": a still phone refreshes before the 10-minute limit.
        assertTrue(LocationPlan.REFRESH_MS < CaptureGeo.MAX_POSITION_AGE_MS)
        assertFalse(LocationPlan.refreshDue(LocationMode.WHEN_MOVING, 60_000L))
        assertTrue(LocationPlan.refreshDue(LocationMode.WHEN_MOVING, LocationPlan.REFRESH_MS))
        assertTrue(LocationPlan.refreshDue(LocationMode.WHEN_MOVING, null))
        assertFalse(LocationPlan.refreshDue(LocationMode.ONCE, null))
        assertFalse(LocationPlan.refreshDue(LocationMode.ALWAYS_PRECISE, null))
        // A precise fix at the shutter press only when the last is over a minute old, only in "When I move".
        assertFalse(LocationPlan.refixAtPhoto(LocationMode.WHEN_MOVING, 30_000L))
        assertTrue(LocationPlan.refixAtPhoto(LocationMode.WHEN_MOVING, 61_000L))
        assertTrue("review 2026-12-27: a recent but coarse fix asks too", LocationPlan.refixAtPhoto(LocationMode.WHEN_MOVING, 30_000L, 300.0))
        assertFalse(LocationPlan.refixAtPhoto(LocationMode.ALWAYS_PRECISE, 600_000L))
        assertFalse(LocationPlan.refixAtPhoto(LocationMode.ONCE, 600_000L))
    }

    @Test fun captureGeoHonoursTheModeFixAge() {
        val now = 10_000_000L
        val oldFix = GeoPosition(50.0, 14.0, 8.0, now - 30 * 60_000L, null, null)
        val normal = CaptureGeo(oldFix, null, emptyList()).validated(now)
        assertNull("30-minute-old fix dropped normally", normal.position)
        val once = CaptureGeo(oldFix, null, emptyList()).validated(now, LocationPlan.maxFixAgeMs(LocationMode.ONCE))
        assertEquals("kept for the session in Once per session", 50.0, once.position!!.latitude, 0.0)
    }

    // ---- 3. Browser stream ----
    @Test fun streamFollowsTheBrowsersDemand() {
        val active = StreamPolicy.plan(StreamDemand.ACTIVE, saverOn = false, warm = false, runActive = false)
        assertEquals(12, active.fps); assertEquals(960, active.maxLong); assertEquals(70, active.quality); assertFalse(active.paused)
        val idle = StreamPolicy.plan(StreamDemand.IDLE, false, false, false)
        assertEquals(4, idle.fps); assertEquals(720, idle.maxLong)
        val rest = StreamPolicy.plan(StreamDemand.REST, false, false, false)
        assertEquals(1, rest.fps); assertEquals(480, rest.maxLong); assertTrue(rest.quality < idle.quality)
        val legacy = StreamPolicy.plan(null, false, false, false)
        assertEquals("an older page keeps ~10/s", 10, legacy.fps); assertEquals(100L, legacy.intervalMs)
    }

    @Test fun streamCappedBySaverAndHeatAndPausedDuringRuns() {
        assertEquals(6, StreamPolicy.plan(StreamDemand.ACTIVE, saverOn = true, warm = false, runActive = false).fps)
        val warm = StreamPolicy.plan(StreamDemand.ACTIVE, saverOn = false, warm = true, runActive = false)
        assertEquals(6, warm.fps); assertEquals(720, warm.maxLong); assertTrue(warm.reason.contains("warm"))
        assertEquals("caps never raise a slower demand", 1, StreamPolicy.plan(StreamDemand.REST, true, true, false).fps)
        val run = StreamPolicy.plan(StreamDemand.ACTIVE, false, false, runActive = true)
        assertTrue(run.paused); assertEquals(Long.MAX_VALUE, run.intervalMs)
        assertEquals(StreamDemand.IDLE, StreamDemand.fromKey("idle")); assertNull(StreamDemand.fromKey(null))
    }

    // ---- 4. Still picture → 10 fps; Android Battery saver switches the saver on ----
    @Test fun stillClockNeedsTenSecondsAndResetsOnMovement() {
        val s = StillScene()
        assertFalse(s.update(0L, true))
        assertFalse(s.update(9_999L, true))
        assertTrue(s.update(10_000L, true))
        assertFalse("movement restarts the clock", s.update(10_100L, false))
        assertFalse(s.update(15_000L, true))
        s.reset()
        assertFalse(s.update(20_000L, true))
        assertTrue(s.update(30_000L, true))
    }

    @Test fun stillSampleNeedsAllThreeStill() {
        assertTrue(StillScene.stillSample(0.5, 0.02f, 0.005f))
        assertFalse(StillScene.stillSample(5.0, 0.02f, 0.005f))
        assertFalse(StillScene.stillSample(0.5, 0.5f, 0.005f))
        assertFalse(StillScene.stillSample(0.5, 0.02f, 0.2f))
        assertEquals(1.0, StillScene.meanAbsDiff(intArrayOf(10, 20), intArrayOf(11, 19)), 1e-9)
        assertEquals(Double.MAX_VALUE, StillScene.meanAbsDiff(intArrayOf(1), intArrayOf(1, 2)), 0.0)
    }

    @Test fun stillPictureRangeIsTenWhenOfferedElseFifteen() {
        val pixel = listOf(15 to 15, 7 to 15, 15 to 24, 24 to 24, 7 to 30, 30 to 30, 10 to 10, 5 to 10)
        assertEquals(5 to 10, PowerSaverPolicy.cameraFpsRange(pixel, capped = true, still = true))
        assertEquals(7 to 15, PowerSaverPolicy.cameraFpsRange(pixel, capped = true, still = false))
        val noTen = listOf(15 to 15, 7 to 15, 30 to 30)
        assertEquals("no 10 fps range: the 15 rule", 7 to 15, PowerSaverPolicy.cameraFpsRange(noTen, capped = true, still = true))
        assertNull(PowerSaverPolicy.cameraFpsRange(pixel, capped = false, still = true))
        assertEquals(100_000_000L, PowerSaverPolicy.frameDurationNs(10_000_000L, 33_333_333L, capped = true, still = true))
        assertEquals(66_666_666L, PowerSaverPolicy.frameDurationNs(10_000_000L, 33_333_333L, capped = true, still = false))
    }

    @Test fun androidBatterySaverSwitchesTheFieldSaverOn() {
        // Build 11 (feat/b11battery): Automatic only while unplugged, so Battery saver on the charger does nothing.
        assertFalse(FieldPowerRules.automatic(0, null, systemSaver = true))
        assertTrue(FieldPowerRules.automatic(0, 80, systemSaver = true))
        assertTrue(FieldPowerRules.automatic(20, 80, systemSaver = true))
        assertFalse(FieldPowerRules.automatic(0, 15, systemSaver = false))
        assertTrue(FieldPowerRules.automatic(20, 15))
    }

    // ---- 5. Cool-down between runs on a warm phone ----
    @Test fun coolDownOnlyWhenWarmAndSoonAfterARun() {
        assertEquals(0L, CoolDown.waitMs(warm = false, lastRunEndMs = 1_000L, nowMs = 2_000L))
        assertEquals(0L, CoolDown.waitMs(warm = true, lastRunEndMs = null, nowMs = 2_000L))
        assertEquals(29_000L, CoolDown.waitMs(warm = true, lastRunEndMs = 1_000L, nowMs = 2_000L))
        assertEquals(0L, CoolDown.waitMs(warm = true, lastRunEndMs = 1_000L, nowMs = 40_000L))
    }
}
