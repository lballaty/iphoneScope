// File: android/app/src/test/java/com/searchingfool/justscope/SlowShutterRulesTest.kt
// Description: The slow shutter and Auto ISO rules (SlowShutterRules.kt; the iPhone's Tools/SlowShutter/SlowShutterCheck):
//              the live view never slower than 1/15 s with ISO matched, the ISO range limit and the darker stops; the
//              press's plan (live / single / Long exposure) with the frame count and per-frame ISO (averaged frames);
//              the delivered-exposure tolerance; the stop lists up to 30 s; Auto ISO (dead band, step limit, ceiling and
//              short stops, live ISO with a slow shutter); the luma offset; the ceiling and Slowest lists; Android 16's
//              priority-mode choice; the drag's note; the log lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
// Created: 2026-12-30

package com.searchingfool.justscope

import com.searchingfool.justscope.SlowShutterRules.Still
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.ln
import kotlin.math.pow

class SlowShutterRulesTest {
    private val r = SlowShutterRules
    private fun log2(x: Double) = ln(x) / ln(2.0)

    // ---- Live view ----

    @Test fun fastShutterIsTheLiveViewsOwn() {
        assertEquals(SlowShutterRules.Live(1.0 / 60, 400.0, 0.0, false), r.live(1.0 / 60, 400.0, 34.0, 3264.0))
        val at15 = r.live(1.0 / 15, 100.0, 34.0, 3264.0)
        assertFalse("1/15 s itself is not split", at15.split)
    }

    @Test fun slowShutterLiveViewAtOneFifteenthWithIsoRaised() {
        val one = r.live(1.0, 100.0, 34.0, 3264.0)
        assertTrue(one.split)
        assertEquals(1.0 / 15, one.duration, 1e-12)
        assertEquals(1500.0, one.iso, 1e-9)
        assertEquals(0.0, one.darkerStops, 0.0)
        assertEquals("brightness kept (duration × ISO)", 100.0, one.duration * one.iso, 1e-9)
        for (s in listOf(0.1, 0.25, 0.5, 1.0, 8.0, 30.0)) assertTrue(r.live(s, 50.0, 34.0, 3264.0).duration <= 1.0 / 15 + 1e-12)
    }

    @Test fun maxIsoStopsTheLiveViewDarker() {
        val dark = r.live(1.0, 800.0, 34.0, 3264.0)
        assertEquals(3264.0, dark.iso, 1e-9)
        assertEquals(log2(12000.0 / 3264), dark.darkerStops, 1e-9)
    }

    // ---- The press ----

    @Test fun stillPlans() {
        assertEquals(Still.LiveExposure, r.still(1.0 / 30, 100.0, 1.0, 34.0, 3264.0))
        assertEquals(Still.Single(0.25, 200.0), r.still(0.25, 200.0, 1.0, 34.0, 3264.0))
        assertEquals("1 s on a 1 s camera: one still", Still.Single(1.0, 100.0), r.still(1.0, 100.0, 1.0, 34.0, 3264.0))
        assertEquals("ISO clamped into the range", Still.Single(0.5, 3264.0), r.still(0.5, 6400.0, 1.0, 34.0, 3264.0))
        assertEquals("single", r.still(0.5, 100.0, 1.0, 34.0, 3264.0).name)
    }

    @Test fun longExposureFramesAndPerFrameIso() {
        // Averaged frames: each frame's ISO = photo ISO × S / deviceMax.
        assertEquals("8 s ISO 100 on a 1 s camera: 8 × 1 s at ISO 800", Still.Stack(8, 1.0, 800.0, 0.0), r.still(8.0, 100.0, 1.0, 34.0, 3264.0))
        assertEquals("2.5 s ISO 100: 3 frames at ISO 250", Still.Stack(3, 1.0, 250.0, 0.0), r.still(2.5, 100.0, 1.0, 34.0, 3264.0))
        val clamped = r.still(4.0, 800.0, 0.5, 34.0, 3264.0) as Still.Stack
        assertEquals(8, clamped.frames)
        assertEquals(0.5, clamped.frameDuration, 1e-12)
        assertEquals(3264.0, clamped.iso, 1e-9)
        assertEquals(log2(6400.0 / 3264), clamped.darkerStops, 1e-9)
        assertEquals("long exposure", clamped.name)
        assertEquals(30, r.stackFrames(30.0, 1.0))
        assertEquals("a hair over a whole number adds none", 3, r.stackFrames(3.0005, 1.0))
        assertEquals(2, r.stackFrames(1.3, 1.0))
        assertEquals(1, r.stackFrames(0.0, 1.0))
    }

    @Test fun keptTolerance() {
        assertTrue(r.kept(1.0, 0.98))
        assertTrue(r.kept(1.0, 1.025))
        assertFalse(r.kept(1.0, 1.04))
        assertFalse(r.kept(1.0, 0.5))
        assertFalse(r.kept(0.0, 0.0))
    }

    // ---- Stops ----

    @Test fun photoStopsReachThirtySeconds() {
        val base = FullScreenGestureRules.STOPS
        val photo = r.photoStops(base, 1.0 / 71_429, 1.0, longExposure = true)
        assertEquals(30.0, photo.last(), 1e-12)
        assertTrue("rising, no duplicates", photo.zipWithNext().all { (a, b) -> a < b })
        for (s in listOf(1.0 / 15, 0.25, 1.0, 1.3, 2.0, 8.0, 15.0, 25.0)) assertTrue("$s offered", photo.any { kotlin.math.abs(it - s) < 1e-9 })
        assertEquals("without Long exposure: the camera's longest", 1.0, r.photoStops(base, 1.0 / 8000, 1.0, false).last(), 1e-12)
        assertEquals("within the camera's fastest", 1.0 / 4000, r.photoStops(base, 1.0 / 4000, 1.0, true).first(), 1e-12)
        assertEquals(listOf(1.3, 1.6, 2.0, 2.5, 3.2, 4.0, 5.0, 6.0, 8.0, 10.0, 13.0, 15.0, 20.0, 25.0, 30.0), r.LONG_STOPS)
    }

    // ---- Auto ISO ----

    @Test fun autoIsoDeadBand() {
        assertNull(r.autoISO(0.1, 400.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0))
        assertNull(r.autoISO(-0.16, 400.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0))
        assertNotNull(r.autoISO(-0.17, 400.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0))
        assertNull("not finite", r.autoISO(Double.NaN, 400.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0))
    }

    @Test fun autoIsoOneStopAndStepLimit() {
        val under = r.autoISO(-1.0, 400.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0)!!
        assertEquals(800.0, under.photoISO, 1e-9); assertEquals(800.0, under.liveISO, 1e-9); assertEquals(0.0, under.shortStops, 1e-9)
        val big = r.autoISO(-4.0, 100.0, 1.0 / 1000, 1.0 / 1000, null, 34.0, 3264.0)!!
        assertEquals(1.5, big.correction, 1e-12)
        assertEquals(100 * 2.0.pow(1.5), big.photoISO, 1e-9)
        val down = r.autoISO(4.0, 3200.0, 1.0 / 1000, 1.0 / 1000, null, 34.0, 3264.0)!!
        assertEquals(-1.5, down.correction, 1e-12)
    }

    @Test fun autoIsoCeilingAndShortStops() {
        val capped = r.autoISO(-2.0, 1200.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0)!!
        assertEquals(1600.0, capped.photoISO, 1e-9)
        assertEquals(log2(1200 * 2.0.pow(1.5) / 1600), capped.shortStops, 1e-9)
        val bright = r.autoISO(3.0, 50.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0)!!
        assertEquals(34.0, bright.photoISO, 1e-9)
        assertTrue("too bright at the lowest ISO: negative short stops", bright.shortStops < 0)
        val max = r.autoISO(-2.0, 3000.0, 1.0 / 1000, 1.0 / 1000, null, 34.0, 3264.0)!!
        assertEquals("Max = the camera's highest", 3264.0, max.photoISO, 1e-9)
    }

    @Test fun autoIsoWithASlowShutter() {
        val a = r.autoISO(-1.0, 1500.0, 1.0 / 15, 1.0, 1600.0, 34.0, 3264.0)!!
        assertEquals("photo ISO for the 1 s shutter", 200.0, a.photoISO, 1e-9)
        assertEquals("live view 1/15 s at ISO 3000", 3000.0, a.liveISO, 1e-9)
    }

    @Test fun lumaOffset() {
        assertTrue("sRGB mid grey 0.46 is about 0 EV", kotlin.math.abs(r.offsetFromLuma(0.46)) < 0.1)
        assertEquals(-4.0, r.offsetFromLuma(0.0), 0.0)
        assertEquals("luma above 1 is read as 1", r.offsetFromLuma(1.0), r.offsetFromLuma(5.0), 0.0)
        assertTrue(r.offsetFromLuma(1.0) > 2)
        assertTrue("darker luma, lower offset", r.offsetFromLuma(0.2) < r.offsetFromLuma(0.4))
    }

    @Test fun ceilingAndSlowestLists() {
        assertEquals(listOf(400.0, 800.0, 1600.0, 3200.0, null), r.ISO_CEILINGS)
        assertEquals(1600.0, r.DEFAULT_CEILING)
        assertEquals(listOf(400, 800, 1600, 3200, 0), r.CEILING_SETTINGS)
        assertEquals(1600, r.DEFAULT_CEILING_SETTING)
        assertNull(r.ceilingOf(0)); assertEquals(800.0, r.ceilingOf(800))
        assertEquals("Max", r.ceilingText(null)); assertEquals("1600", r.ceilingText(1600.0))
        assertEquals(9, r.SLOWEST_CHOICES.size)
        assertNull(r.SLOWEST_CHOICES.first())
        assertEquals(1.0 / 15, r.SLOWEST_CHOICES[1]!!, 1e-12)
        assertEquals(1.0 / 2000, r.SLOWEST_CHOICES.last()!!, 1e-12)
        assertEquals(listOf(0L, 66_666_667L, 33_333_333L, 16_666_667L, 8_000_000L, 4_000_000L, 2_000_000L, 1_000_000L, 500_000L),
            r.SLOWEST_CHOICES_NS)
        // The settings keep earlier saved values (1/250, 1/500, 1/1000 s) valid.
        assertTrue(CameraSettings.SLOWEST_CHOICES.containsAll(listOf(0L, 4_000_000L, 2_000_000L, 1_000_000L)))
        assertEquals(0.5, r.AUTO_ISO_INTERVAL, 0.0)
        assertEquals(1.0 / 6, r.AUTO_ISO_DEAD_BAND, 0.0)
        assertEquals(1.5, r.AUTO_ISO_MAX_STEP, 0.0)
    }

    @Test fun androidPriorityModeChoice() {
        val offered = intArrayOf(0, 1, 2)
        assertEquals(SlowShutterRules.AutoIsoPath.PRIORITY_MODE, r.autoIsoPath(offered, 36))
        assertEquals(SlowShutterRules.AutoIsoPath.PRIORITY_MODE, r.autoIsoPath(intArrayOf(2), 37))
        assertEquals("before Android 16", SlowShutterRules.AutoIsoPath.APP_LOOP, r.autoIsoPath(offered, 35))
        assertEquals("only ISO priority offered", SlowShutterRules.AutoIsoPath.APP_LOOP, r.autoIsoPath(intArrayOf(0, 1), 36))
        assertEquals("not reported", SlowShutterRules.AutoIsoPath.APP_LOOP, r.autoIsoPath(null, 36))
        assertEquals(SlowShutterRules.AutoIsoPath.APP_LOOP, r.autoIsoPath(intArrayOf(), 36))
        assertEquals("app loop", SlowShutterRules.AutoIsoPath.APP_LOOP.text)
        assertEquals("live 1/15 s ISO 1500 stands for 1 s ISO 100", 100.0, r.priorityPhotoISO(1500.0, 1.0 / 15, 1.0), 1e-9)
        assertTrue(r.overCeiling(1700.0, 1600.0, 3264.0))
        assertFalse(r.overCeiling(1600.0, 1600.0, 3264.0))
        assertFalse("Max: the camera's highest", r.overCeiling(3264.0, null, 3264.0))
    }

    @Test fun dragNote() {
        assertEquals(SlowShutterRules.DragNote.None, r.dragNote(1.0 / 30, 1.0))
        assertEquals(SlowShutterRules.DragNote.None, r.dragNote(1.0 / 15, 1.0))
        assertEquals(SlowShutterRules.DragNote.Split(1.0, 1.0 / 15), r.dragNote(1.0, 1.0))
        assertEquals(SlowShutterRules.DragNote.LongExposure(8, 1.0), r.dragNote(8.0, 1.0))
        assertEquals(SlowShutterRules.DragNote.LongExposure(3, 1.0), r.dragNote(2.5, 1.0))
    }

    // ---- Texts and log lines ----

    @Test fun texts() {
        assertEquals("1/15", r.secondsText(1.0 / 15)); assertEquals("0.5", r.secondsText(0.5))
        assertEquals("8", r.secondsText(8.0)); assertEquals("1.3", r.secondsText(1.3)); assertEquals("–", r.secondsText(0.0))
    }

    @Test fun logLines() {
        val one = r.live(1.0, 100.0, 34.0, 3264.0)
        assertEquals("[SLOW_SHUTTER] live view 1/15 s ISO 1500 for photo 1 s ISO 100", r.liveLine(1.0, 100.0, one))
        val dark = r.live(1.0, 800.0, 34.0, 3264.0)
        assertTrue(r.liveLine(1.0, 800.0, dark).endsWith("(live view 1.9 stops darker: ISO range)"))
        val under = r.autoISO(-1.0, 400.0, 1.0 / 1000, 1.0 / 1000, 1600.0, 34.0, 3264.0)!!
        val line = r.autoISOLine(under, -1.0, 1.0 / 1000, 1.0 / 1000, 1600.0, "app loop")
        assertTrue(line, line.startsWith("[AUTO_ISO] metered -1.00 EV, step +1.00 EV: photo 1/1000 s ISO 800"))
        assertTrue(line, line.endsWith("ceiling 1600, short +0.00 stops (app loop)"))
        val press = r.pressLine(8.0, 100.0, r.still(8.0, 100.0, 1.0, 34.0, 3264.0), r.live(8.0, 100.0, 34.0, 3264.0))
        assertTrue(press, press.startsWith("[SLOW_SHUTTER] press: photo 8 s ISO 100 asked as a Long exposure of 8 × 1 s at ISO 800 each"))
        assertTrue(r.pressLine(0.5, 100.0, r.still(0.5, 100.0, 1.0, 34.0, 3264.0), r.live(0.5, 100.0, 34.0, 3264.0))
            .contains("one still request (TEMPLATE_STILL_CAPTURE, AE off) at 0.5 s ISO 100"))
        assertEquals("[SLOW_SHUTTER] delivered 1 s ISO 100 for asked 1 s ISO 100: kept", r.deliveredLine(1.0, 100.0, 0.99, 100))
        assertTrue(r.deliveredLine(1.0, 100.0, 0.5, 100).endsWith("CLAMPED"))
        assertTrue("ISO not kept", r.deliveredLine(1.0, 800.0, 1.0, 400).endsWith("CLAMPED"))
        assertTrue("nothing delivered", r.deliveredLine(1.0, 100.0, null, null).endsWith("CLAMPED"))
    }
}
