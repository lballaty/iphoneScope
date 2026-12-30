// File: android/app/src/test/java/com/searchingfool/justscope/FullScreenGesturesTest.kt
// Description: The full-screen drag rules (FullScreenGestures.kt; the iPhone's FullScreenGestureCheck): the axis locks
//              after 12 dp; where a drag may start; EV in the camera's steps, up = brighter, within ±3 EV and the camera's
//              range; ISO by stops in manual exposure; the shutter stops, right = faster, clamped, Video no slower than
//              1/30; ISO following; the manual-exposure fallback rule; the throttle (15 a second, the last value always);
//              the drag tracker (axis kept, a second finger ends it, a refused start, the two-finger tap).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fsdragfix): the tracker keeps the travel through the end (the lift sent the start value back), 12 dp
//               shutter steps, the 1/15 s cap, manual up/down going on with the shutter
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a): slow shutter J3, the drag goes past 1/15 s to 30 s (Video still 1/30),
//               manual up/down to the camera's longest; ISO Auto's up/down sets the compensation

package com.searchingfool.justscope

import com.searchingfool.justscope.FullScreenGestureRules.Axis
import com.searchingfool.justscope.FullScreenGestureRules.ShutterPath
import com.searchingfool.justscope.FullScreenGestureRules.VerticalPath
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FullScreenGesturesTest {
    private val r = FullScreenGestureRules

    @Test fun axisLocksAfterTwelveDp() {
        assertNull(r.axis(8f, 8f))
        assertEquals(Axis.VERTICAL, r.axis(3f, -12f))
        assertEquals(Axis.HORIZONTAL, r.axis(12f, 4f))
        assertEquals("a diagonal tie goes to exposure", Axis.VERTICAL, r.axis(9f, 9f))
        assertEquals(Axis.HORIZONTAL, r.axis(-14f, 2f))
    }

    @Test fun startRefusals() {
        assertNull(r.startRefusal(200f, 400f, 411f, 891f, loupeOn = false))
        assertNotNull("left edge: system back gesture", r.startRefusal(10f, 400f, 411f, 891f, false))
        assertNotNull("right edge", r.startRefusal(400f, 400f, 411f, 891f, false))
        assertNotNull("bottom edge: home gesture", r.startRefusal(200f, 880f, 411f, 891f, false))
        assertTrue(r.startRefusal(200f, 400f, 411f, 891f, loupeOn = true)!!.contains("loupe"))
    }

    @Test fun evInCameraStepsUpIsBrighter() {
        // A third-stop camera (-6..6 = ±2 EV).
        assertEquals("60 dp up = +1 EV = 3 steps", 3, r.evIndex(0, -60.0, 1f / 3, -6, 6))
        assertEquals("20 dp down = one step darker", -1, r.evIndex(0, 20.0, 1f / 3, -6, 6))
        assertEquals("clamped to the camera's +2 EV", 6, r.evIndex(0, -600.0, 1f / 3, -6, 6))
        // A sixth-stop camera with ±4 EV: clamped to ±3 EV (the EV slider), 18 steps.
        assertEquals(18, r.evIndex(0, -900.0, 1f / 6, -24, 24))
        assertEquals(-18, r.evIndex(0, 900.0, 1f / 6, -24, 24))
        assertEquals("no compensation on this camera: unchanged", 0, r.evIndex(0, -60.0, 0f, 0, 0))
        assertEquals("from the current value", 4, r.evIndex(3, -20.0, 1f / 3, -6, 6))
    }

    @Test fun manualIsoByStops() {
        assertEquals(VerticalPath.BIAS, r.verticalPath(false))
        assertEquals(VerticalPath.ISO, r.verticalPath(true))
        assertEquals(1.0, r.evDelta(-60.0), 1e-9)
        assertEquals(-1.0 / 3, r.evDelta(20.0), 1e-9)
        assertEquals(3.0, r.evDelta(-1000.0), 1e-9)
        assertEquals(400, r.iso(200.0, 1.0, 50, 3200))
        assertEquals(3200, r.iso(2000.0, 2.0, 50, 3200))
        assertEquals(50, r.iso(60.0, -2.0, 50, 3200))
    }

    @Test fun shutterStops() {
        val all = r.allowedStops(100_000L, 1_000_000_000L, video = false)
        assertEquals(r.STOPS.size, all.size)
        assertTrue(r.STOPS.zipWithNext().all { (a, b) -> a < b })
        val video = r.allowedStops(100_000L, 1_000_000_000L, video = true)
        assertEquals(1.0 / 30, video.last(), 1e-12)
        val short = r.allowedStops(250_000L, 333_000_000L, video = false)
        assertEquals(1.0 / 4000, short.first(), 1e-12)
        assertTrue(short.last() <= 0.333)
        val i500 = r.nearestIndex(1.0 / 500, all)
        assertEquals(1.0 / 125, all[r.nearestIndex(1.0 / 120, all)], 1e-12)
        assertEquals("12 dp right = one step faster", 1.0 / 640, all[r.shutterIndex(i500, 12.0, all.size)], 1e-12)
        assertEquals("36 dp left = one full stop slower", 1.0 / 250, all[r.shutterIndex(i500, -36.0, all.size)], 1e-12)
        assertEquals(0, r.shutterIndex(3, 5000.0, all.size))
        assertEquals(all.size - 1, r.shutterIndex(3, -5000.0, all.size))
    }

    @Test fun isoFollowsToKeepBrightness() {
        assertEquals(1600, r.isoFollowing(1.0 / 500, 400.0 / 125, 50, 3200))
        assertEquals(3200, r.isoFollowing(1.0 / 8000, 400.0 / 125, 50, 3200))
        assertEquals(50, r.isoFollowing(1.0, 400.0 / 125, 50, 3200))
    }

    @Test fun neverManualExposureOnACameraWithout() {
        assertEquals(ShutterPath.MANUAL, r.shutterPath(true, false))
        assertEquals(ShutterPath.MANUAL, r.shutterPath(null, false))
        assertEquals(ShutterPath.SHUTTER_LIMIT, r.shutterPath(false, true))
        assertEquals("Android: no manual exposure, nothing set", ShutterPath.UNAVAILABLE, r.shutterPath(false, false))
    }

    @Test fun texts() {
        assertEquals("+0.7", r.evText(2.0 / 3))
        assertEquals("0.0", r.evText(0.0))
        assertEquals("−1.3", r.evText(-4.0 / 3))
        assertEquals("0.0", r.evText(-0.01))
        assertEquals(2_000_000L, r.ns(1.0 / 500))
    }

    @Test fun throttleFifteenASecondLastAlways() {
        val t = GestureThrottle<Int>(15.0)
        assertEquals(1, t.offer(1, 10_000))
        assertNull(t.offer(2, 10_030))
        assertEquals(2, t.pending)
        assertEquals(10_066L, t.dueAtMs)
        assertNull(t.due(10_050))
        assertEquals(2, t.due(10_070))
        assertNull("the same value is not sent again", t.offer(2, 11_000))
        val t2 = GestureThrottle<Int>(15.0)
        var sent = 0
        for (i in 0 until 120) if (t2.offer(i, 20_000L + i * 1000L / 120) != null) sent++
        assertTrue("at most 15 a second (16 with the first): $sent", sent <= 16)
        assertEquals(119, t2.finish(21_000))
        assertNull(t2.finish(21_100))
    }

    private fun fingers(vararg p: Pair<Long, Pair<Float, Float>>) = mapOf(*p)
    private val ok: (Float, Float) -> String? = { _, _ -> null }

    @Test fun trackerKeepsTheAxisAndEnds() {
        val t = FullScreenDragTracker(density = 2f)
        assertEquals(FullScreenDragTracker.Event.NONE, t.update(fingers(1L to (500f to 800f)), 0, ok))
        assertEquals("10 px = 5 dp: not yet", FullScreenDragTracker.Event.NONE, t.update(fingers(1L to (500f to 790f)), 10, ok))
        assertEquals(FullScreenDragTracker.Event.BEGAN, t.update(fingers(1L to (502f to 770f)), 20, ok))
        assertEquals(Axis.VERTICAL, t.axis)
        assertEquals("then sideways: still up/down", FullScreenDragTracker.Event.CHANGED, t.update(fingers(1L to (700f to 760f)), 30, ok))
        assertEquals(Axis.VERTICAL, t.axis)
        assertEquals(-20f, t.dyDp, 1e-3f)
        assertEquals(FullScreenDragTracker.Event.ENDED, t.update(emptyMap(), 40, ok))
        // fsdragfix: the end's apply reads the travel at the lift; zeroed, every lift sent the drag's start value back.
        assertEquals("travel kept through the end", -20f, t.dyDp, 1e-3f)
        val l = FullScreenDragTracker(density = 2f)
        l.update(fingers(1L to (500f to 800f)), 0, ok)
        l.update(fingers(1L to (500f to 770f)), 10, ok)
        l.lift(fingers(1L to (500f to 760f)))
        assertEquals("the lift's own position is the final travel", -20f, l.dyDp, 1e-3f)
        assertEquals(FullScreenDragTracker.Event.ENDED, l.update(emptyMap(), 20, ok))
        assertEquals(-20f, l.dyDp, 1e-3f)
        assertEquals(4, t.moves)
        t.update(fingers(2L to (100f to 100f)), 100, ok)
        assertEquals("the next finger starts from zero", 0f, t.dyDp, 1e-3f)
    }

    @Test fun dragGoesPastOneFifteenthToThirtySeconds() {
        // Slow shutter J3: the 1/15 s cap is lifted; the live view stays at 1/15 s, a Long exposure beyond the camera's longest.
        val stops = r.dragStops(14_000L, 1_000_000_000L, video = false)
        assertEquals(30.0, stops.last(), 1e-12)
        assertEquals(1.0 / 8000, stops.first(), 1e-12)
        assertTrue("1 s and 8 s offered", stops.any { kotlin.math.abs(it - 1.0) < 1e-9 } && stops.any { kotlin.math.abs(it - 8.0) < 1e-9 })
        assertTrue("rising", stops.zipWithNext().all { (a, b) -> a < b })
        assertEquals("a 1/2 s camera still offers 30 s (Long exposure)", 30.0, r.dragStops(14_000L, 500_000_000L, false).last(), 1e-12)
        assertEquals("Video still stops at 1/30 s", 1.0 / 30, r.dragStops(125_000L, 1_000_000_000L, video = true).last(), 1e-12)
        assertEquals(30_000_000_000L, r.longestNs(1_000_000_000L, video = false))
        assertEquals(1_000_000_000L, r.longestNs(1_000_000_000L, video = true))
    }

    @Test fun isoAutoUpDownSetsTheCompensation() {
        assertEquals(VerticalPath.BIAS, r.verticalPath(manualExposure = true, isoAuto = true))
        assertEquals(VerticalPath.ISO, r.verticalPath(manualExposure = true, isoAuto = false))
        assertEquals(VerticalPath.BIAS, r.verticalPath(manualExposure = false, isoAuto = true))
    }

    @Test fun manualUpDownGoesOnWithTheShutter() {
        val m1 = r.manualBrightness(200.0, 1.0 / 125, 1.0, 34, 7616, 1.0 / 71_429, 1.0)
        assertEquals(400, m1.iso); assertEquals(1.0 / 125, m1.seconds, 1e-12); assertNull(m1.limit)
        val m3 = r.manualBrightness(34.0, 1.0 / 15, -2.0, 34, 7616, 1.0 / 71_429, 1.0)
        assertEquals("at ISO 34 going darker still changes", 1.0 / 60, m3.seconds, 1e-9)
        // J3: past 1/15 s, up to the camera's own longest (1 s here), never into a Long exposure by itself.
        val m4 = r.manualBrightness(4000.0, 1.0 / 60, 3.0, 34, 7616, 1.0 / 71_429, 1.0)
        assertEquals(7616, m4.iso); assertEquals(4000.0 / 60 * 8 / 7616, m4.seconds, 1e-9); assertNull(m4.limit)
        val m5 = r.manualBrightness(4000.0, 1.0 / 60, 10.0, 34, 7616, 1.0 / 71_429, 1.0)
        assertEquals("stops at the camera's longest", 1.0, m5.seconds, 1e-12); assertEquals("brightest", m5.limit)
        val m6 = r.manualBrightness(100.0, 8.0, 1.0, 34, 7616, 1.0 / 71_429, 1.0)
        assertEquals("already a Long exposure: kept, ISO moves", 8.0, m6.seconds, 1e-12); assertEquals(200, m6.iso)
        assertEquals("darkest", r.manualBrightness(34.0, 1.0 / 71_429, -1.0, 34, 7616, 1.0 / 71_429, 1.0).limit)
        assertEquals(16.0, r.manualEvDelta(-5000.0), 1e-9)
        // Device run 2026-12-30 20:48 (iPhone): 480 down stopped at −3 stops (ISO 7616 → 952); the drag's stops reach −8.
        assertEquals(-8.0, r.manualEvDelta(480.0), 1e-9)
        val down = r.manualBrightness(7616.0, 1.0 / 82, r.manualEvDelta(480.0), 34, 7616, 1.0 / 71_429, 1.0)
        assertEquals(34, down.iso)
        assertTrue("then a faster shutter", down.seconds < 1.0 / 82 * 0.9)
        val up = r.manualBrightness(7616.0, 1.0 / 82, 1.0, 34, 7616, 1.0 / 71_429, 1.0)
        assertEquals("at ISO's ceiling, up goes on into a longer shutter", 2.0 / 82, up.seconds, 1e-9)
    }

    @Test fun aSecondFingerEndsTheDragAndNeverStartsOne() {
        val t = FullScreenDragTracker(density = 1f)
        t.update(fingers(1L to (100f to 100f)), 0, ok)
        assertEquals(FullScreenDragTracker.Event.BEGAN, t.update(fingers(1L to (130f to 100f)), 10, ok))
        assertEquals(FullScreenDragTracker.Event.ENDED, t.update(fingers(1L to (140f to 100f), 2L to (300f to 300f)), 20, ok))
        assertEquals("the pinch has it now", FullScreenDragTracker.Event.NONE, t.update(fingers(1L to (160f to 100f), 2L to (330f to 330f)), 30, ok))
        assertEquals(FullScreenDragTracker.Event.NONE, t.update(fingers(1L to (200f to 100f)), 40, ok))
        assertEquals(FullScreenDragTracker.Event.NONE, t.update(emptyMap(), 50, ok))
    }

    @Test fun aRefusedStartDoesNothing() {
        val t = FullScreenDragTracker(density = 1f)
        val edge: (Float, Float) -> String? = { _, _ -> "edge" }
        t.update(fingers(1L to (5f to 100f)), 0, edge)
        assertEquals(FullScreenDragTracker.Event.NONE, t.update(fingers(1L to (100f to 100f)), 10, edge))
        assertEquals(FullScreenDragTracker.Event.NONE, t.update(emptyMap(), 20, edge))
    }

    @Test fun twoFingerTap() {
        val t = FullScreenDragTracker(density = 1f)
        t.update(fingers(1L to (100f to 100f)), 0, ok)
        t.update(fingers(1L to (100f to 100f), 2L to (200f to 200f)), 30, ok)
        t.update(fingers(2L to (201f to 200f)), 150, ok)
        assertEquals(FullScreenDragTracker.Event.TWO_FINGER_TAP, t.update(emptyMap(), 200, ok))
        // Too slow, or moved (a pinch): not a tap.
        t.update(fingers(1L to (100f to 100f), 2L to (200f to 200f)), 1_000, ok)
        assertEquals(FullScreenDragTracker.Event.NONE, t.update(emptyMap(), 1_600, ok))
        t.update(fingers(1L to (100f to 100f), 2L to (200f to 200f)), 2_000, ok)
        t.update(fingers(1L to (80f to 80f), 2L to (230f to 230f)), 2_050, ok)
        assertEquals(FullScreenDragTracker.Event.NONE, t.update(emptyMap(), 2_100, ok))
    }
}
