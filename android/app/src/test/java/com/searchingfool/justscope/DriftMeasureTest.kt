// File: android/app/src/test/java/com/searchingfool/justscope/DriftMeasureTest.kt
// Description: Feeding the drift arrow on Android (DriftMeasure.kt and FrameAnalyzer.shiftVector): a picture moved on a
//              synthetic sensor-layout grid is found with its direction and edge flag; the match becomes the upright
//              photo's velocity for every sensor orientation (checked against CameraMath.viewToSensor); the view's size
//              and the eyepiece circle in upright terms; and a steady synthetic drift fed frame by frame shows the arrow
//              pointing the right way.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.math.abs

class DriftMeasureTest {
    private val w = FrameAnalyzer.MOTION_GRID_W
    private val h = FrameAnalyzer.MOTION_GRID_H

    /** A detailed grid whose content is moved by (dx, dy) cells. */
    private fun grid(dx: Int, dy: Int) = IntArray(w * h) { i ->
        val x = i % w - dx; val y = i / w - dy
        ((x * 37 + y * 91 + (x * x) % 17 * 13 + (y * y) % 11 * 7) % 200) + 20
    }

    @Test fun shiftVectorFindsTheDirection() {
        val v = FrameAnalyzer.shiftVector(grid(0, 0), grid(2, -1))
        // The content moved by (+2, −1), so the match is (−2, +1).
        assertEquals(-2f, v[0], 0.3f)
        assertEquals(1f, v[1], 0.3f)
        assertEquals(0f, v[2])
        assertEquals(kotlin.math.sqrt(5f), FrameAnalyzer.shift(grid(0, 0), grid(2, -1)), 0.4f)
        assertEquals("a move to the search's edge is a bump", 1f, FrameAnalyzer.shiftVector(grid(0, 0), grid(4, 0))[2])
    }

    @Test fun deltasAreTheInverseOfViewToSensor() {
        for (o in listOf(0, 90, 180, 270)) {
            val (s0x, s0y) = CameraMath.viewToSensor(0.5f, 0.5f, o)
            for ((ux, uy) in listOf(0.1f to 0f, 0f to 0.1f, 0.05f to -0.07f)) {
                val (sx, sy) = CameraMath.viewToSensor(0.5f + ux, 0.5f + uy, o)
                val (bx, by) = DriftMeasure.sensorToUprightDelta(sx - s0x, sy - s0y, o)
                assertEquals("$o x", ux, bx, 1e-5f); assertEquals("$o y", uy, by, 1e-5f)
                val (px, py) = DriftMeasure.sensorToUprightPoint(sx, sy, o)
                assertEquals("$o point x", 0.5f + ux, px, 1e-5f); assertEquals("$o point y", 0.5f + uy, py, 1e-5f)
            }
        }
    }

    @Test fun velocityInUprightPhotoPixels() {
        // Sensor at 90° (most phones), 4000 x 3000 photo in sensor layout: upright 3000 x 4000.
        assertEquals(3000 to 4000, DriftMeasure.uprightSize(4000, 3000, 90))
        // Content moving +1 cell along the sensor's x in 0.1 s (match −1) = upright moving down.
        val (vx, vy) = DriftMeasure.uprightVelocity(-1f, 0f, 0.1f, 90, w, h, 4000, 3000)
        assertEquals(0f, vx, 1e-3f)
        assertEquals(4000f / w * 10f, vy, 1e-2f)
        // Sensor at 0°, in-app zoom 2: a match of +1 cell down is content moving up, twice as many photo pixels.
        val (zx, zy) = DriftMeasure.uprightVelocity(0f, 1f, 1f, 0, w, h, 4000, 3000, softwareZoom = 2f)
        assertEquals(0f, zx, 1e-3f)
        assertEquals(-3000f / h * 2f, zy, 1e-2f)
        assertEquals(0f to 0f, DriftMeasure.uprightVelocity(1f, 1f, 0f, 90, w, h, 4000, 3000))
    }

    @Test fun fieldWithAndWithoutTheEyepieceCircle() {
        val plain = DriftMeasure.field(4000, 3000, 90, null)
        assertEquals(3000.0, plain.width, 1e-9); assertEquals(4000.0, plain.height, 1e-9); assertNull(plain.circle)
        val ring = EyepieceRing.Ring(0.5, 0.5, 0.4, 2.0, 0.5, 0.3, 0.2, 4.0 / 3.0)
        val c = DriftMeasure.field(4000, 3000, 90, ring).circle
        assertNotNull(c)
        assertEquals(0.5, c!!.centreX, 1e-6); assertEquals(0.5, c.centreY, 1e-6)
        // Radius 0.4 of the sensor height (3000 px) = 1200 px = 0.3 of the upright height (4000 px).
        assertEquals(0.3, c.radius, 1e-6)
    }

    @Test fun aSteadyDriftShowsTheArrowThatWay() {
        val drift = PictureDrift(); val tracker = DriftArrowTracker()
        val field = DriftMeasure.field(4000, 3000, 90, null)
        var shown: DriftArrowReading? = null
        var t = 0.0
        // 30 frames a second for 20 s: content moving along the sensor's −y = upright right, ~20 photo px/s.
        val cellsPerFrame = 20f / 30f * h / 3000f
        while (t < 20.0) {
            val (vx, vy) = DriftMeasure.uprightVelocity(0f, cellsPerFrame, 1f / 30f, 90, w, h, 4000, 3000)
            drift.add(t, vx, vy, measurable = true, jumped = false)
            if (abs(t - Math.round(t)) < 1e-6) shown = tracker.update(drift.reading(), t, field).reading
            t = Math.round((t + 1.0 / 30) * 30000) / 30000.0
        }
        assertNotNull("a steady drift shows the arrow", shown)
        assertEquals("pointing right on the upright picture", 0, shown!!.degrees)
    }
}
