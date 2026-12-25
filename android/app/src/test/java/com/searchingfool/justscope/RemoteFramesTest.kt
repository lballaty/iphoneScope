// File: android/app/src/test/java/com/searchingfool/justscope/RemoteFramesTest.kt
// Description: Tests the browser remote's frame conversion (UprightFrame.convert): the sensor frame is turned upright
//              exactly as tap focus maps the picture (CameraMath.viewToSensor), so a click on the remote's picture
//              focuses on what was clicked; the whole picture is scaled to at most 960 px on its long side with even
//              sides; the loupe area is cut out at the frame's own resolution; colour (V/U) follows its pixels.
//              The Enhanced look (FrameLook): colour round trip, neutral = untouched, identical to PictureAdjust on the
//              same pixels, Haze's dark level from the frame, and its cost at 720 x 960 (printed).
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

    // ---- Enhanced look (FrameLook) ----

    /** A smooth colour gradient as NV21, made through FrameLook.toNv21 from known ARGB. */
    private fun gradient(w: Int, h: Int): Pair<IntArray, ByteArray> {
        val px = IntArray(w * h) { i ->
            val x = i % w; val y = i / w
            (0xFF shl 24) or ((30 + 200 * x / w) shl 16) or ((40 + 180 * y / h) shl 8) or (60 + 120 * (x + y) / (w + h))
        }
        val nv = ByteArray(w * h * 3 / 2)
        FrameLook.toNv21(px, w, h, nv)
        return px to nv
    }

    @Test fun lookColourRoundTripIsClose() {
        val (px, nv) = gradient(64, 48)
        val back = IntArray(px.size)
        FrameLook.toArgb(nv, 64, 48, back)
        var worst = 0
        for (i in px.indices) for (sh in listOf(16, 8, 0)) worst = maxOf(worst, kotlin.math.abs(((px[i] shr sh) and 255) - ((back[i] shr sh) and 255)))
        // Shared 2x2 colour on a smooth gradient: a few levels at most.
        assert(worst <= 6) { "round trip off by $worst levels" }
        // Pure grey stays grey with neutral colour (V = U = 128).
        val grey = IntArray(4) { 0xFF808080.toInt() }
        val g = ByteArray(6); FrameLook.toNv21(grey, 2, 2, g)
        assertEquals(128, g[0].toInt() and 0xFF); assertEquals(128, g[4].toInt() and 0xFF); assertEquals(128, g[5].toInt() and 0xFF)
    }

    @Test fun neutralLookLeavesTheFrameAlone() {
        val (_, nv) = gradient(32, 32)
        val before = nv.copyOf()
        FrameLook.apply(nv, 32, 32, Adjustments(edge = 5))   // edge protection alone changes nothing
        assert(before.contentEquals(nv))
    }

    @Test fun lookMatchesPictureAdjustOnTheSamePixels() {
        val w = 32; val h = 24
        val (_, nv) = gradient(w, h)
        val a = Adjustments(shadows = 8, contrast = 3)
        // Expected: the same NV21 decoded, adjusted by PictureAdjust, encoded again.
        val px = IntArray(w * h); FrameLook.toArgb(nv, w, h, px)
        PictureAdjust.applyInPlace(px, w, h, a, 0f)
        val expected = ByteArray(nv.size); FrameLook.toNv21(px, w, h, expected)
        val got = nv.copyOf(); FrameLook.apply(got, w, h, a)
        assert(expected.contentEquals(got))
        // And shadows really lift the dark end.
        assert((got[0].toInt() and 0xFF) > (nv[0].toInt() and 0xFF))
    }

    @Test fun hazeDarkLevelComesFromTheFrame() {
        val w = 64; val h = 64   // sampled every 4th pixel: 256 samples (the 1 % level needs at least 100)
        val nv = ByteArray(w * h * 3 / 2) { 128.toByte() }
        for (i in 0 until w * h) nv[i] = 80.toByte()   // a grey veil: nothing darker than 80
        assertEquals(80 / 4 / 64f, FrameLook.darkLevel(nv, w, h), 1e-6f)
    }

    /**
     * Cost of the look at the remote's whole-picture size (720 x 960) with every adjustment on, on this computer's
     * JVM. Printed for the record; the phone logs its own cost (remote.frame_adjusted) and steps down in size when
     * it is over budget. The bound here only catches a gross slowdown.
     */
    @Test fun lookCostAt960() {
        val w = 720; val h = 960
        val (_, nv) = gradient(w, h)
        val a = Adjustments(haze = 2, detail = 6, contrast = 2, shadows = 4, highlights = 3, edge = 5)
        repeat(3) { FrameLook.apply(nv.copyOf(), w, h, a) }   // warm up the JIT
        val runs = 8
        val t0 = System.nanoTime()
        repeat(runs) { FrameLook.apply(nv.copyOf(), w, h, a) }
        val ms = (System.nanoTime() - t0) / 1e6 / runs
        val noEdge = run {
            val b = a.copy(edge = 0)
            val t1 = System.nanoTime(); repeat(runs) { FrameLook.apply(nv.copyOf(), w, h, b) }; (System.nanoTime() - t1) / 1e6 / runs
        }
        println("FrameLook 720x960: %.1f ms per frame with edge protection, %.1f ms without".format(ms, noEdge))
        assert(ms < 1000) { "look took $ms ms" }
    }

    @Test fun colourFollowsItsPixels() {
        val r = UprightFrame.convert(frame(4, 4), 4, 4, 0, FrameRegion.FULL, 960)
        val uv = r.w * r.h
        // Block (1, 1): V = 100 + 1, U = 200 + 1.
        assertEquals(101, r.nv21[uv + 1 * r.w + 2].toInt() and 0xFF)
        assertEquals(201, r.nv21[uv + 1 * r.w + 3].toInt() and 0xFF)
    }
}
