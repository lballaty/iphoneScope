// File: android/app/src/test/java/com/searchingfool/justscope/CaptureGeoTest.kt
// Description: "Record location and direction" (CaptureGeo, GeoPositionCache): validation limits (stale, vague,
//              invalid, no altitude accuracy, camera far from level, uncalibrated compass, old attitude), the camera
//              axis from Android's rotation matrix, EXIF GPS values, XMP fields, the log line never carrying
//              coordinates, and the fix never outliving its permission. Mirrors the iPhone app's CaptureGeoCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin

class CaptureGeoTest {
    private val now = 1_766_570_400_000L   // 2025-12-24 10:00:00 UTC
    private val fix = GeoPosition(50.0755, 14.4378, 5.0, now - 5_000, 245.3, 8.0)
    private val aim = GeoAim(12.34, 232.0, "T", "high", now - 200)

    @Test fun keepsGoodInputs() {
        val g = CaptureGeo(fix, aim).validated(now)
        assertEquals(fix, g.position)
        assertEquals(232.0, g.aim!!.headingDeg!!, 1e-9)
        assertTrue(g.omitted.isEmpty())
    }

    @Test fun dropsStaleVagueAndInvalidPositions() {
        assertNull(CaptureGeo(fix.copy(timeMs = now - 601_000)).validated(now).position)
        assertNull(CaptureGeo(fix.copy(horizontalAccuracyM = 1500.0)).validated(now).position)
        assertNull(CaptureGeo(fix.copy(horizontalAccuracyM = -1.0)).validated(now).position)
        assertNull(CaptureGeo(fix.copy(latitude = 91.0)).validated(now).position)
        assertNull(CaptureGeo(fix.copy(longitude = Double.NaN)).validated(now).position)
        val g = CaptureGeo(fix.copy(timeMs = now - 601_000)).validated(now)
        assertTrue(g.omitted.single().startsWith("location: fix 601 s old"))
    }

    @Test fun altitudeNeedsVerticalAccuracy() {
        val g = CaptureGeo(fix.copy(verticalAccuracyM = null)).validated(now)
        assertNotNull(g.position); assertNull(g.position!!.altitudeM)
        assertTrue(g.omitted.contains("GPS altitude: no valid vertical accuracy"))
        assertNull(CaptureGeo(fix.copy(verticalAccuracyM = 250.0)).validated(now).position!!.altitudeM)
    }

    @Test fun directionLeftOutWhenMeaninglessOrUncalibrated() {
        val up = CaptureGeo(aim = aim.copy(elevationDeg = 80.0)).validated(now)
        assertNull(up.aim!!.headingDeg); assertNull(up.aim!!.headingReference); assertEquals(80.0, up.aim!!.elevationDeg, 0.0)
        assertNull(CaptureGeo(aim = aim.copy(headingCalibration = "uncalibrated")).validated(now).aim!!.headingDeg)
        assertNull(CaptureGeo(aim = aim.copy(timeMs = now - 1_500)).validated(now).aim)
        assertEquals(10.0, CaptureGeo(aim = aim.copy(headingDeg = 370.0)).validated(now).aim!!.headingDeg!!, 1e-9)
    }

    /** Rotation matrix (device → world east/north/up) for a phone upright in portrait, camera pointing [heading] and tilted [tilt] up. */
    private fun matrix(headingDeg: Double, tiltDeg: Double): DoubleArray {
        val h = Math.toRadians(headingDeg); val t = Math.toRadians(tiltDeg)
        // Camera axis (−z of the phone) in world coordinates.
        val cam = doubleArrayOf(sin(h) * cos(t), cos(h) * cos(t), sin(t))
        return doubleArrayOf(-cam[0], -cam[1], -cam[2])   // third column = +z = −camera axis
    }

    @Test fun cameraAxisFromRotationMatrix() {
        for ((h, t) in listOf(0.0 to 0.0, 90.0 to 0.0, 232.0 to 12.0, 315.0 to -20.0, 180.0 to 45.0)) {
            val z = matrix(h, t)
            val (elev, heading) = CaptureGeo.cameraAxis(z[0], z[1], z[2])
            assertEquals("elevation $h/$t", t, elev, 1e-6)
            assertEquals("heading $h/$t", h, heading, 1e-6)
        }
        // Phone flat on its back (screen up): camera points straight down.
        assertEquals(-90.0, CaptureGeo.cameraAxis(0.0, 0.0, 1.0).first, 1e-9)
    }

    @Test fun exifGpsTags() {
        val t = CaptureGeo(fix.copy(latitude = -33.5, longitude = -70.25), aim).validated(now).exifTags()
        assertEquals("33/1,30/1,0/1000", t["GPSLatitude"]); assertEquals("S", t["GPSLatitudeRef"])
        assertEquals("70/1,15/1,0/1000", t["GPSLongitude"]); assertEquals("W", t["GPSLongitudeRef"])
        assertEquals("24530/100", t["GPSAltitude"]); assertEquals("0", t["GPSAltitudeRef"])
        assertEquals("500/100", t["GPSHPositioningError"])
        assertEquals("23200/100", t["GPSImgDirection"]); assertEquals("T", t["GPSImgDirectionRef"])
        assertEquals("2025:12:24", t["GPSDateStamp"]); assertEquals("09:59:55", t["GPSTimeStamp"])
        assertFalse(t.containsKey("GPSTrack")); assertFalse(t.containsKey("GPSSpeed"))
        assertEquals("50/1,4/1,31800/1000", CaptureGeo.dms(50.0755))
        assertEquals("1", CaptureGeo(fix.copy(altitudeM = -12.0)).validated(now).exifTags()["GPSAltitudeRef"])
        assertTrue(CaptureGeo().exifTags().isEmpty())
    }

    @Test fun xmpFieldsAndLogWithoutCoordinates() {
        val g = CaptureGeo(fix, aim).validated(now)
        val f = g.fields().toMap()
        assertEquals("5", f["gpsHorizontalAccuracyM"]); assertEquals("245.3", f["gpsAltitudeM"])
        assertEquals("12.3", f["aimElevationDeg"]); assertEquals("232", f["aimHeadingDeg"]); assertEquals("true", f["aimHeadingReference"])
        assertEquals("high", f["aimHeadingCalibration"])
        val xmp = Captions.xmp(null, null, g.fields())
        assertTrue(xmp.contains("<justscope:aimHeadingDeg>232</justscope:aimHeadingDeg>"))
        assertFalse(xmp.contains("dc:description"))
        assertFalse(g.logText.contains("50.07")); assertFalse(g.logText.contains("14.43"))
        assertTrue(g.logText, g.logText.contains("location recorded (±5 m, GPS altitude ±8 m, coordinates not logged)"))
        assertTrue(g.logText.contains("direction 232° true (high calibration)"))
        assertEquals("nothing recorded, left out: location: not allowed", CaptureGeo(omitted = listOf("location: not allowed")).logText)
    }

    /** Regression (emulator, 2026-12-24): GPS time 6 h off the phone's clock made every fix "stale". */
    @Test fun fixAgeComesFromTheMonotonicClock() {
        val elapsedNow = 9_000_000_000_000L
        val t = CaptureGeo.fixTimeMs(now, elapsedNow, elapsedNow - 2_000_000_000L)   // made 2 s ago
        assertEquals(now - 2_000, t)
        val p = fix.copy(timeMs = t)
        assertTrue(CaptureGeo.isFresh(p, now))
        assertNotNull(CaptureGeo(p).validated(now).position)
        // Its own GPS time, 6 h behind, would have dropped it.
        assertNull(CaptureGeo(p.copy(timeMs = now - 21_600_000)).validated(now).position)
        assertFalse(CaptureGeo.isFresh(p.copy(timeMs = now - 601_000), now))
    }

    @Test fun fixNeverOutlivesItsPermission() {
        assertEquals(emptyList<String>(), GeoPositionCache.checkSequence(fix))
        val c = GeoPositionCache(GeoPositionCache.Permission.NotAsked)
        assertFalse(c.offer(fix))
        assertEquals("location: permission not asked yet", c.current().second)
        c.setPermission(GeoPositionCache.Permission.Allowed(true))
        assertTrue(c.offer(fix))
        // A much vaguer fix soon after is ignored; the good one stays.
        assertFalse(c.offer(fix.copy(horizontalAccuracyM = 50.0, timeMs = fix.timeMs + 5_000)))
        assertEquals(fix, c.current().first)
        c.clear(); assertEquals("location: no fix yet", c.current().second)
    }
}
