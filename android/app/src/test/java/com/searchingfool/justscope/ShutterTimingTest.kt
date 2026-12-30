// File: android/app/src/test/java/com/searchingfool/justscope/ShutterTimingTest.kt
// Description: Unit tests for the shutter delay measurement (press to sensor, press to saved, clock basis when the
//              camera's timestamp source is UNKNOWN) and for the per-shot zero shutter lag decision with its reasons.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-shutter)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ShutterTimingTest {
    private val press = 5_000_000_000L   // 5 s on the elapsedRealtime clock

    @Test fun msRoundsToOneDecimal() {
        assertEquals(123.5, ShutterTiming.ms(0, 123_456_789), 1e-9)
        assertEquals(-33.3, ShutterTiming.ms(press, press - 33_333_333), 1e-9)
        assertEquals(0.0, ShutterTiming.ms(press, press), 1e-9)
    }

    @Test fun realtimeSensorTimestampIsUsedDirectly() {
        // Normal still capture: the frame is exposed 180 ms after the press.
        val r = ShutterTiming.pressToSensor(press, press + 180_000_000, sensorRealtime = true, startedCallbackNs = press + 250_000_000)
        assertEquals(180.0, r!!.first, 1e-9)
        assertEquals("sensor", r.second)
    }

    @Test fun zeroShutterLagFrameIsNegative() {
        // ZSL hands back a frame exposed 40 ms before the press.
        val r = ShutterTiming.pressToSensor(press, press - 40_000_000, sensorRealtime = true, startedCallbackNs = null)
        assertEquals(-40.0, r!!.first, 1e-9)
    }

    @Test fun unknownTimestampSourceFallsBackToCallbackTime() {
        // UNKNOWN: the sensor clock has an unrelated base (here a tiny number), so it must not be subtracted.
        val r = ShutterTiming.pressToSensor(press, 1_234_567L, sensorRealtime = false, startedCallbackNs = press + 95_000_000)
        assertEquals(95.0, r!!.first, 1e-9)
        assertEquals("callback", r.second)
        assertNull(ShutterTiming.pressToSensor(press, 1_234_567L, sensorRealtime = false, startedCallbackNs = null))
        assertNull(ShutterTiming.pressToSensor(press, null, sensorRealtime = true, startedCallbackNs = null))
    }

    @Test fun eventCarriesEveryField() {
        val e = ShutterTiming.event("volume", "SINGLE", "press", press, press + 12_000_000, ShutterTiming.SOURCE_REALTIME,
            press + 20_000_000, press + 640_000_000, zsl = true, zslOff = null, zslResult = true, exposureMode = "AUTO")
        assertEquals("volume", e["source"]); assertEquals("SINGLE", e["mode"]); assertEquals("press", e["reference"])
        assertEquals(12.0, e["pressToSensorMs"] as Double, 1e-9)
        assertEquals("sensor", e["sensorBasis"])
        assertEquals(640.0, e["pressToSavedMs"] as Double, 1e-9)
        assertEquals(true, e["zsl"]); assertNull(e["zslOff"]); assertEquals(true, e["zslResult"])
        assertEquals("REALTIME", e["timestampSource"]); assertEquals("AUTO", e["exposureMode"])
    }

    @Test fun eventCarriesAskedAndPreviewTimes() {
        val e = ShutterTiming.event("button", "SINGLE", "press", press, press - 30_000_000, ShutterTiming.SOURCE_REALTIME,
            null, press + 700_000_000, zsl = true, zslOff = null, zslResult = true, exposureMode = "AUTO",
            askedNs = press + 2_500_000, previewNs = press + 140_000_000)
        assertEquals(2.5, e["pressToAskedMs"] as Double, 1e-9)
        assertEquals(140.0, e["pressToPreviewMs"] as Double, 1e-9)
        assertEquals(-30.0, e["pressToSensorMs"] as Double, 1e-9)
        // Without them (older callers, Burst): present and null, so a report always has the same keys.
        val old = ShutterTiming.event("button", "BURST", "press", press, null, null, null, null, false, "burst", null, "AUTO")
        assertTrue(old.containsKey("pressToAskedMs") && old["pressToAskedMs"] == null)
        assertTrue(old.containsKey("pressToPreviewMs") && old["pressToPreviewMs"] == null)
    }

    @Test fun shutterSoundOnlyWhereTheRegionRequiresIt() {
        assertFalse(RegionShutterSound.plays(sdk = 34, mustPlay = false))   // silent, as the iPhone's "Shutter sound: Off"
        assertTrue(RegionShutterSound.plays(sdk = 34, mustPlay = true))     // e.g. Japan, Korea
        assertFalse(RegionShutterSound.plays(sdk = 30, mustPlay = true))    // before Android 13 the question cannot be asked
    }

    @Test fun eventWithUnknownSourceAndNoSave() {
        val e = ShutterTiming.event("button", "BURST", "shot start", press, 77L, ShutterTiming.SOURCE_UNKNOWN, null, null,
            zsl = false, zslOff = "burst", zslResult = null, exposureMode = "MANUAL")
        assertNull(e["pressToSensorMs"]); assertEquals("none", e["sensorBasis"]); assertNull(e["pressToSavedMs"])
        assertEquals("UNKNOWN", e["timestampSource"]); assertEquals("burst", e["zslOff"])
        assertEquals("not reported", ShutterTiming.sourceName(null))
    }

    // ---- zero shutter lag, per shot ----

    private fun decide(available: Boolean = true, mode: ShootMode = ShootMode.SINGLE, raw: Boolean = false,
                       manual: Boolean = false, slowest: Boolean = false) = ZslDecision.decide(available, mode, raw, manual, slowest)

    @Test fun zslOnForAPlainSingle() {
        val d = decide()
        assertTrue(d.on); assertNull(d.reason)
    }

    @Test fun zslOffWithReasons() {
        assertEquals(ZslDecision.Decision(false, "not offered by this camera"), decide(available = false))
        assertEquals(ZslDecision.Decision(false, "burst"), decide(mode = ShootMode.BURST))
        assertEquals(ZslDecision.Decision(false, "stack"), decide(mode = ShootMode.STACK))
        assertEquals(ZslDecision.Decision(false, "RAW"), decide(raw = true))
        assertEquals(ZslDecision.Decision(false, "manual exposure"), decide(manual = true))
        assertEquals(ZslDecision.Decision(false, "Slowest"), decide(slowest = true))
    }

    @Test fun unavailableWinsOverEveryOtherReason() {
        // The log names the first reason: a camera without ZSL says so, whatever the settings.
        assertEquals("not offered by this camera", decide(available = false, mode = ShootMode.BURST, raw = true, manual = true).reason)
        assertFalse(decide(mode = ShootMode.LUCKY).on)
    }
}
