// File: android/app/src/test/java/com/searchingfool/justscope/ShotLocationPolicyTest.kt
// Description: Regression tests for two location defects found 2026-12-29 in the battery package (c0cdbb8, also on
//              build 11): (1) a cached fix about two hours old stopped "When I move" asking for a fresh fix at start, so
//              the first photo lost its position, and the status said recording; (2) the emulator's ±100 m fix was
//              logged as "location recorded" and then left out of the photo. The lead's rule (the same on the iPhone):
//              prefer 50 m or better; when none arrives in the photo's 1.5 s wait, write the best fix up to 100 m with
//              its accuracy in the photo (EXIF GPSHPositioningError); worse than 100 m is left out; the log says exactly
//              what was written.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, geofix)
// Created: 2026-12-29

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ShotLocationPolicyTest {
    private val press = 1_000_000_000L
    private val twoHours = 2 * 3_600_000L

    // ---- 1. A stale cache asks for a fresh fix at start; the status is not "recording" on it ----
    @Test fun staleCachedFixTriggersFreshRequestAtStart() {
        assertTrue("two-hour-old cached fix (the field case)", LocationPlan.startNeedsFreshFix(twoHours, 12.0))
        assertTrue("no fix at all", LocationPlan.startNeedsFreshFix(null, null))
        assertTrue("just over the 2 min limit", LocationPlan.startNeedsFreshFix(LocationPlan.SEED_MAX_AGE_MS + 1, 12.0))
        assertTrue("recent but coarse", LocationPlan.startNeedsFreshFix(30_000L, 80.0))
        assertFalse("recent and precise: no extra request", LocationPlan.startNeedsFreshFix(30_000L, 12.0))
        assertEquals("the iPhone's seedMaxAge", 120_000L, LocationPlan.SEED_MAX_AGE_MS)
    }

    @Test fun statusRecordingOnlyWithAUsableFix() {
        val m = LocationMode.WHEN_MOVING
        assertFalse("two-hour-old fix", LocationPlan.usableNow(m, twoHours, 12.0, stationary = false, sessionFix = false))
        assertTrue("fresh fix", LocationPlan.usableNow(m, 5_000L, 12.0, false, false))
        assertTrue("old but the phone has not moved away", LocationPlan.usableNow(m, 30 * 60_000L, 12.0, true, false))
        assertFalse("worse than 100 m", LocationPlan.usableNow(m, 5_000L, 150.0, false, false))
        assertFalse("no fix", LocationPlan.usableNow(m, null, null, false, false))
        // Once per session: only its own fix lasts 6 h; a last-known one from before the session gets 10 min.
        assertTrue(LocationPlan.usableNow(LocationMode.ONCE, twoHours, 12.0, false, sessionFix = true))
        assertFalse(LocationPlan.usableNow(LocationMode.ONCE, twoHours, 12.0, false, sessionFix = false))
        assertEquals(CaptureGeo.MAX_POSITION_AGE_MS, LocationPlan.maxFixAgeMs(LocationMode.ONCE, sessionFix = false))
        assertFalse(LocationPlan.usableNow(LocationMode.ALWAYS_PRECISE, twoHours, 5.0, false, false))
    }

    // ---- 2. A photo's position ----
    @Test fun fiftyMetreFixPreferred() {
        // A 40 m fix arriving 0.8 s after the press beats a 90 m press fix.
        val d = LocationPlan.decideShotFix(press, press - 10_000L, 90.0, false, press + 800L, 40.0)
        assertEquals(LocationPlan.ShotSource.LATE, d.source)
        assertEquals(40.0, d.accuracyM!!, 0.0)
        // A good press fix (30 s, 20 m) is kept over a 90 m late one.
        val k = LocationPlan.decideShotFix(press, press - 30_000L, 20.0, false, press + 500L, 90.0)
        assertEquals(LocationPlan.ShotSource.PRESS, k.source)
        // Only a 50 m fix ends the wait early; a 100 m one does not.
        assertTrue(LocationPlan.lateFixForShot(press, press + 500L, 50.0))
        assertFalse(LocationPlan.lateFixForShot(press, press + 500L, 100.0))
    }

    @Test fun upToHundredMetresOnlyOnTimeoutWithAccuracyRecorded() {
        // The emulator case: a ±100 m fix and nothing better by the end of the wait: written, accuracy in the photo.
        val d = LocationPlan.decideShotFix(press, press - 5_000L, 100.0, false, null, null)
        assertEquals(LocationPlan.ShotSource.PRESS, d.source)
        assertEquals(100.0, d.accuracyM!!, 0.0)
        assertTrue(d.log, d.log.startsWith("location recorded: best available fix ±100 m"))
        assertTrue(d.log, d.log.contains("accuracy written into the photo"))
        assertNull(d.omitted)
        // The better of a 95 m press fix and a 70 m late one.
        val b = LocationPlan.decideShotFix(press, press - 5_000L, 95.0, false, press + 1_000L, 70.0)
        assertEquals(LocationPlan.ShotSource.LATE, b.source)
        assertEquals(70.0, b.accuracyM!!, 0.0)
        // The accuracy goes into the photo's EXIF (GPS H positioning error) and is kept by validation.
        val g = CaptureGeo(GeoPosition(50.1, 14.4, 100.0, press - 5_000L)).validated(press)
        assertNotNull(g.position)
        assertEquals("10000/100", g.exifTags()["GPSHPositioningError"])
        // A press fix over a minute old is not a fallback.
        val old = LocationPlan.decideShotFix(press, press - 61_000L, 80.0, false, null, null)
        assertEquals(LocationPlan.ShotSource.NONE, old.source)
        assertEquals("location not recorded: last fix 61 s old, none within 60 s of the photo", old.log)
    }

    @Test fun worseThanHundredMetresDropped() {
        val d = LocationPlan.decideShotFix(press, null, null, false, press + 700L, 349.0)
        assertEquals(LocationPlan.ShotSource.NONE, d.source)
        assertNull(d.accuracyM)
        assertEquals("location not recorded: best fix ±349 m worse than the 100 m limit", d.log)
        assertEquals("location: best fix ±349 m worse than the 100 m limit", d.omitted)
        // Every mode: a snapshot never carries a fix worse than 100 m (the iPhone field log's ±349 m).
        val g = CaptureGeo(GeoPosition(50.1, 14.4, 349.0, press - 1_000L)).validated(press, LocationPlan.maxFixAgeMs(LocationMode.ALWAYS_PRECISE))
        assertNull(g.position)
        assertTrue(g.omitted.toString(), g.omitted.contains("location: fix ±349 m worse than the 100 m limit"))
        assertEquals(LocationPlan.PHOTO_MAX_ACCURACY_M, CaptureGeo.MAX_HORIZONTAL_ACCURACY_M, 0.0)
        assertNull(CaptureGeo(GeoPosition(50.1, 14.4, 100.5, press)).validated(press).position)
        assertNotNull(CaptureGeo(GeoPosition(50.1, 14.4, 100.0, press)).validated(press).position)
    }

    @Test fun logsAreTruthful() {
        val cases = listOf(
            LocationPlan.decideShotFix(press, press - 5_000L, 12.0, false, null, null),          // press fix good
            LocationPlan.decideShotFix(press, null, null, false, press + 900L, 8.0),              // fresh fix
            LocationPlan.decideShotFix(press, press - 5_000L, 100.0, false, null, null),          // fallback
            LocationPlan.decideShotFix(press, press - 30 * 60_000L, 12.0, true, null, null),      // stationary
            LocationPlan.decideShotFix(press, null, null, false, press + 700L, 349.0),            // too coarse
            LocationPlan.decideShotFix(press, null, null, false, null, null),                     // nothing
            LocationPlan.decideShotFix(press, null, null, false, press + 5_000L, 8.0),            // too late
        )
        for (d in cases) {
            val written = d.source != LocationPlan.ShotSource.NONE
            assertEquals(d.log, written, d.log.startsWith("location recorded"))
            assertEquals(d.log, !written, d.log.startsWith("location not recorded"))
            assertEquals(d.log, written, d.accuracyM != null)
            assertEquals(d.log, written, d.omitted == null)
            d.accuracyM?.let { assertTrue(d.log, d.log.contains("±${it.toInt()} m")) }
        }
        assertEquals("location not recorded: no fix", cases[5].log)
        assertEquals("a fix made 5 s after the press is not this photo's", "location not recorded: no fix", cases[6].log)
        assertTrue(cases[3].log, cases[3].log.contains("no movement since it was made"))
    }
}
