// File: android/app/src/test/java/com/searchingfool/justscope/BatteryReviewFixesTest.kt
// Description: Regression tests for the independent review of the Android battery package (worker-72014b, 2026-12-27
//              16:56 UTC): "Once per session" never completed by a stale last-known fix; a photo's position bound to
//              the shot (fresh and accurate, or a late fix within 1.5 s of the press, else left out) and a 30 s old
//              coarse fix no longer skipping the fresh-fix request; "When I move" on network only without fused
//              location; location callbacks from an ended session dropped; the cool-down re-checked at the run's start
//              with a second request dropped; a hidden browser tab not counted as watching while a real disconnect still
//              wakes Screen off; a frame encoded across a stream stop never published.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, batterypackageandroid review fixes)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BatteryReviewFixesTest {
    // ---- 1. Once per session ----
    @Test fun staleLastKnownFixNeverCompletesOncePerSession() {
        // A 15 m fix from two hours ago, a moment after start: the session goes on.
        assertFalse(LocationPlan.onceDone(15.0, sinceStartMs = 100L, fixAgeMs = 2 * 3_600_000L))
        // The same accuracy, fresh: done.
        assertTrue(LocationPlan.onceDone(15.0, sinceStartMs = 100L, fixAgeMs = 5_000L))
        // Exactly at the seed limit still counts; just over does not.
        assertTrue(LocationPlan.onceDone(15.0, 100L, LocationPlan.ONCE_SEED_MAX_AGE_MS))
        assertFalse(LocationPlan.onceDone(15.0, 100L, LocationPlan.ONCE_SEED_MAX_AGE_MS + 1))
        // The 60 s deadline ends it whatever the fix (the deadline runnable calls this with no fix too).
        assertTrue(LocationPlan.onceDone(null, LocationPlan.ONCE_MAX_MS))
    }

    // ---- 2. A photo's position ----
    @Test fun aRecentCoarseFixNoLongerSkipsTheFreshFixRequest() {
        assertTrue("30 s old but 400 m: ask for a precise fix", LocationPlan.refixAtPhoto(LocationMode.WHEN_MOVING, 30_000L, 400.0))
        assertFalse("30 s old and 12 m: good for a photo", LocationPlan.refixAtPhoto(LocationMode.WHEN_MOVING, 30_000L, 12.0))
        assertTrue("unknown accuracy", LocationPlan.refixAtPhoto(LocationMode.WHEN_MOVING, 30_000L, -1.0))
        assertTrue("no fix", LocationPlan.refixAtPhoto(LocationMode.WHEN_MOVING, null, null))
        assertFalse("other modes never ask", LocationPlan.refixAtPhoto(LocationMode.ALWAYS_PRECISE, null, null))
    }

    @Test fun shotFixBoundsAndLateFixWindow() {
        assertTrue(LocationPlan.shotFixGood(60_000L, 50.0))
        assertFalse(LocationPlan.shotFixGood(60_001L, 50.0))
        assertFalse(LocationPlan.shotFixGood(10_000L, 50.1))
        val press = 1_000_000L
        assertTrue("arrives 1 s after the press", LocationPlan.lateFixForShot(press, press + 1_000L, 8.0))
        assertTrue("made just before the press", LocationPlan.lateFixForShot(press, press - 5_000L, 8.0))
        assertFalse("too late for this photo", LocationPlan.lateFixForShot(press, press + LocationPlan.SHOT_WAIT_MS + 1, 8.0))
        assertFalse("too old", LocationPlan.lateFixForShot(press, press - LocationPlan.SHOT_FIX_MAX_AGE_MS - 1, 8.0))
        assertFalse("not accurate enough", LocationPlan.lateFixForShot(press, press + 500L, 120.0))
        assertTrue("the wait never delays the shutter by more than 1.5 s of metadata", LocationPlan.SHOT_WAIT_MS <= 1_500L)
    }

    // ---- 3. Providers ----
    /** Parity with the iPhone (feat/batterypackage f2d74b2): a fix the phone has not moved away from is kept, however old. */
    @Test fun stationaryFixIsKeptWhileFilteredUpdatesRunWithoutAGap() {
        val since = 1_000_000L
        val fix = since + 5_000L
        // Made after the movement-filtered updates were registered, accurate: kept even 30 min later.
        assertTrue(LocationPlan.stationaryFixGood(fix, since, 12.0))
        assertFalse(LocationPlan.shotFixGood(30 * 60_000L, 12.0))   // the 60 s rule alone would have dropped it
        // Updates not running (stopped, or another mode): never stationary.
        assertFalse(LocationPlan.stationaryFixGood(fix, null, 12.0))
        // A last-known fix from before the registration (beyond the 1 s slack) never qualifies.
        assertFalse(LocationPlan.stationaryFixGood(since - 2_000L, since, 12.0))
        assertTrue(LocationPlan.stationaryFixGood(since - 500L, since, 12.0))
        // Too coarse for a photo, or no accuracy: not kept.
        assertFalse(LocationPlan.stationaryFixGood(fix, since, 80.0))
        assertFalse(LocationPlan.stationaryFixGood(fix, since, null))
        assertFalse(LocationPlan.stationaryFixGood(fix, since, -1.0))
    }

    @Test fun whenIMoveUsesNetworkOnlyWithoutFusedLocation() {
        assertEquals(listOf("network"), LocationPlan.continuousProviders(LocationMode.WHEN_MOVING, fused = false))
        assertEquals(listOf("fused"), LocationPlan.continuousProviders(LocationMode.WHEN_MOVING, fused = true))
        assertEquals(listOf("gps", "network"), LocationPlan.continuousProviders(LocationMode.ALWAYS_PRECISE, fused = false))
        assertEquals(listOf("gps", "network"), LocationPlan.continuousProviders(LocationMode.ONCE, fused = false))
    }

    // ---- 4. Session generations ----
    @Test fun callbacksFromAnEndedSessionAreDropped() {
        val g = LocationGeneration()
        val first = g.next()
        assertTrue(g.isCurrent(first))
        val afterOptOut = g.next()          // opt-out, stop or mode change
        assertFalse("a late single fix from the first session", g.isCurrent(first))
        assertTrue(g.isCurrent(afterOptOut))
        assertEquals(afterOptOut, g.current())
    }

    // ---- 5. Cool-down at the run's start ----
    @Test fun coolDownIsCheckedAtTheRunStartAndASecondRequestIsDropped() {
        val now = 100_000L
        assertEquals(CoolDown.Start.Now, CoolDown.atRunStart(warm = false, lastRunEndMs = now - 1_000L, nowMs = now, deferred = false))
        assertEquals(CoolDown.Start.Wait(20_000L), CoolDown.atRunStart(warm = true, lastRunEndMs = now - 10_000L, nowMs = now, deferred = false))
        assertEquals(CoolDown.Start.Now, CoolDown.atRunStart(warm = true, lastRunEndMs = now - 30_000L, nowMs = now, deferred = false))
        assertEquals("Repeat or Steady asking again while one waits",
            CoolDown.Start.AlreadyWaiting, CoolDown.atRunStart(warm = true, lastRunEndMs = now - 10_000L, nowMs = now, deferred = true))
    }

    // ---- 6. Browser watching ----
    @Test fun aHiddenTabIsNotWatchingButOnlyADisconnectWakesScreenOff() {
        assertTrue(RemoteWatch.showingPicture(connected = true, askedForFrameRecently = true))
        assertFalse("hidden tab: paired, no frame requests", RemoteWatch.showingPicture(connected = true, askedForFrameRecently = false))
        assertFalse(RemoteWatch.showingPicture(connected = false, askedForFrameRecently = true))
        assertTrue(RemoteWatch.wakeScreenOff(wasConnected = true, connected = false, screenOff = true))
        assertFalse("still connected (tab hidden): Screen off stays", RemoteWatch.wakeScreenOff(wasConnected = true, connected = true, screenOff = true))
        assertFalse(RemoteWatch.wakeScreenOff(wasConnected = false, connected = false, screenOff = true))
        assertFalse(RemoteWatch.wakeScreenOff(wasConnected = true, connected = false, screenOff = false))
    }

    // ---- 7. A frame encoded across a stop ----
    @Test fun aFrameStartedBeforeStopIsNeverPublished() {
        val frames = RemoteFrames()
        val gen = 0L
        assertTrue(frames.publishable(gen))
        frames.stop()
        assertFalse("the encode finished after the stream stopped", frames.publishable(gen))
        assertTrue(frames.publishable(1L))
    }
}
