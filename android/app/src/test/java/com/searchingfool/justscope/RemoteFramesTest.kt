// File: android/app/src/test/java/com/searchingfool/justscope/RemoteFramesTest.kt
// Description: Tests the browser remote's frame conversion (UprightFrame.convert): the sensor frame is turned upright
//              exactly as tap focus maps the picture (CameraMath.viewToSensor), so a click on the remote's picture
//              focuses on what was clicked; the whole picture is scaled to at most 960 px on its long side with even
//              sides; the loupe area is cut out at the frame's own resolution; colour (V/U) follows its pixels.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Test

class RemoteFramesTest {
    /** An NV21 frame whose brightness encodes the pixel position (x + 10 y) and whose V/U encode the 2x2 block. */
    private fun frame(w: Int, h: Int): ByteArray {
        val f = ByteArray(w * h * 3 / 2)
        for (y in 0 until h) for (x in 0 until w) f[y * w + x] = (x + 10 * y).toByte()
        for (by in 0 until h / 2) for (bx in 0 until w / 2) {
            val i = w * h + by * w + bx * 2
            f[i] = (100 + bx).toByte(); f[i + 1] = (200 + by).toByte()
        }
        return f
    }

    private fun y(r: UprightFrame.Result, x: Int, yy: Int) = r.nv21[yy * r.w + x].toInt() and 0xFF

    @Test fun orientation0KeepsTheFrame() {
        val r = UprightFrame.convert(frame(4, 2), 4, 2, 0, FrameRegion.FULL, 960)
        assertEquals(4, r.w); assertEquals(2, r.h)
        assertEquals(listOf(0, 1, 2, 3, 10, 11, 12, 13), (0 until 8).map { y(r, it % 4, it / 4) })
    }

    @Test fun orientation90TurnsUprightLikeTapFocus() {
        // Sensor 4 x 2 (landscape) → upright 2 x 4 (portrait).
        val r = UprightFrame.convert(frame(4, 2), 4, 2, 90, FrameRegion.FULL, 960)
        assertEquals(2, r.w); assertEquals(4, r.h)
        for (oy in 0 until 4) for (ox in 0 until 2) {
            val (sx, sy) = CameraMath.viewToSensor((ox + 0.5f) / 2, (oy + 0.5f) / 4, 90)
            val expected = (sx * 4).toInt() + 10 * (sy * 2).toInt()
            assertEquals("pixel $ox,$oy", expected, y(r, ox, oy))
        }
        // The upright top-left is the sensor's bottom-left for a back camera mounted at 90°.
        assertEquals(10, y(r, 0, 0))
    }

    @Test fun orientations180And270MatchTapFocus() {
        for (o in listOf(180, 270)) {
            val r = UprightFrame.convert(frame(8, 4), 8, 4, o, FrameRegion.FULL, 960)
            for (oy in 0 until r.h) for (ox in 0 until r.w) {
                val (sx, sy) = CameraMath.viewToSensor((ox + 0.5f) / r.w, (oy + 0.5f) / r.h, o)
                assertEquals("o=$o pixel $ox,$oy", (sx * 8).toInt() + 10 * (sy * 4).toInt(), y(r, ox, oy))
            }
        }
    }

    @Test fun wholePictureIsScaledToAtMost960WithEvenSides() {
        val r = UprightFrame.convert(ByteArray(1280 * 960 * 3 / 2), 1280, 960, 90, FrameRegion.FULL, 960)
        assertEquals(720, r.w); assertEquals(960, r.h)
        val odd = UprightFrame.convert(ByteArray(642 * 482 * 3 / 2), 642, 482, 90, FrameRegion.FULL, 961)
        assertEquals(0, odd.w % 2); assertEquals(0, odd.h % 2)
        // Never enlarged.
        val small = UprightFrame.convert(ByteArray(640 * 480 * 3 / 2), 640, 480, 90, FrameRegion.FULL, 960)
        assertEquals(480, small.w); assertEquals(640, small.h)
    }

    @Test fun loupeAreaIsCutAtFullResolution() {
        val region = RemoteGeometry.frameRegion(1f, true, 0.5f, 0.5f)
        val r = UprightFrame.convert(ByteArray(1280 * 960 * 3 / 2), 1280, 960, 90, region, Int.MAX_VALUE)
        assertEquals(240, r.w); assertEquals(320, r.h)
    }

    @Test fun loupeShowsTheRightPixels() {
        // Orientation 0, region = the top-left quarter of a 8 x 8 frame.
        val r = UprightFrame.convert(frame(8, 8), 8, 8, 0, FrameRegion(0f, 0f, 0.5f, 0.5f), Int.MAX_VALUE)
        assertEquals(4, r.w); assertEquals(4, r.h)
        assertEquals(0, y(r, 0, 0)); assertEquals(3, y(r, 3, 0)); assertEquals(33, y(r, 3, 3))
    }

    @Test fun colourFollowsItsPixels() {
        val r = UprightFrame.convert(frame(4, 4), 4, 4, 0, FrameRegion.FULL, 960)
        val uv = r.w * r.h
        // Block (1, 1): V = 100 + 1, U = 200 + 1.
        assertEquals(101, r.nv21[uv + 1 * r.w + 2].toInt() and 0xFF)
        assertEquals(201, r.nv21[uv + 1 * r.w + 3].toInt() and 0xFF)
    }
}
