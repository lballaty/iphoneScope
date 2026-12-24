// File: android/app/src/test/java/com/searchingfool/justscope/AstroCaptureTest.kt
// Description: Unit tests for the astro flows' picture work (AstroCapture.kt): Lucky's save step lines up and
//              averages kept NV21 live frames (a textured "planet" at known whole-pixel offsets) back onto the
//              sharpest, keeps the brightness (self-check passes) and the colour; the dropped-frame count from
//              frame timestamps.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.sqrt

class AstroCaptureTest {
    private val w = 200
    private val h = 160

    /** NV21 frame: a bright disc with a non-repeating texture at (cx + sx, cy + sy), a little orange (V > 128). */
    private fun planetFrame(sx: Int, sy: Int, seed: Long = 5): LiveFrame {
        val tex = Random(seed).let { r -> FloatArray(64) { r.nextFloat() } }
        val nv21 = ByteArray(w * h * 3 / 2)
        val cx = w / 2.0 + sx; val cy = h / 2.0 + sy
        for (y in 0 until h) for (x in 0 until w) {
            val dx = x + 0.5 - cx; val dy = y + 0.5 - cy
            val d = sqrt(dx * dx + dy * dy)
            val inside = ((31 - d) / 2).coerceIn(0.0, 1.0)
            val t = tex[((dx + 40).toInt() / 10 * 8 + (dy + 40).toInt() / 10).coerceIn(0, 63)]
            nv21[y * w + x] = (12 + inside * (150 + 60 * t)).toInt().toByte()
        }
        for (i in w * h until nv21.size step 2) { nv21[i] = 150.toByte(); nv21[i + 1] = 110.toByte() }   // V, U
        return LiveFrame(nv21, w, h, 0L, 0f)
    }

    @Test fun luckyAveragesKeptFramesOntoTheSharpest() {
        val offsets = listOf(0 to 0, 3 to -2, -4 to 1, 2 to 5, -1 to -3)
        val kept = offsets.mapIndexed { i, (sx, sy) ->
            val f = planetFrame(sx, sy)
            val m = LuckyImaging.measure(AstroPixels.fromNv21(f.nv21, w, h)).value
            assertNotNull("frame $i measured", m)
            f to m!!
        }
        val out = LuckyCombine.run(kept)
        assertNotNull(out)
        out!!
        assertEquals("all frames used: rejected ${out.result.rejected}", offsets.size, out.result.used.size)
        // Each shift moves the frame back onto the reference: shift = reference offset − frame offset.
        val ref = offsets[out.result.reference]
        out.result.used.forEachIndexed { k, i ->
            val s = out.result.shifts[k]
            assertEquals("dx of frame $i", (ref.first - offsets[i].first).toDouble(), s.dx, 0.6)
            assertEquals("dy of frame $i", (ref.second - offsets[i].second).toDouble(), s.dy, 0.6)
        }
        assertTrue("brightness kept: ${out.stackBrightness} vs ${out.framesBrightness}", out.brightnessOk)
        // Colour survives: the sky is orange-ish (red above blue).
        val p = out.argb[5 * w + 5]
        assertTrue("red above blue", ((p shr 16) and 255) > (p and 255))
        assertTrue(out.largestShift > 3)
    }

    @Test fun luckyWithNothingKept() {
        assertNull(LuckyCombine.run(emptyList()))
    }

    @Test fun darkAccumulatorMatchesDarkFramesMake() {
        val r = Random(3)
        val frames = List(8) { IntArray(6 * 4) { (0xFF shl 24) or (r.nextInt(20) shl 16) or (r.nextInt(20) shl 8) or r.nextInt(20) } }
        frames[2][7] = (0xFF shl 24) or (250 shl 16) or (250 shl 8) or 250   // a hot pixel in one frame
        val acc = DarkAccumulator(6, 4)
        frames.forEach { assertTrue(acc.add(it)) }
        assertTrue("wrong size refused", !acc.add(IntArray(5)))
        val a = acc.master(0.25, 800f, 1000L)!!
        val b = DarkFrames.make(frames, 6, 4, 0.25, 800f, 1000L)!!
        assertTrue(a.rgb16.contentEquals(b.rgb16))
        assertEquals(b.info, a.info)
        assertNull(DarkFrames.problem(a.info.mean))
        assertNull(DarkAccumulator(2, 2).master(1.0, 100f, 0L))
    }

    /** Star trails: each pixel keeps its brightest moment, so a moving star draws a line; the self-check passes. */
    @Test fun trailKeepsEachSpotsBrightestMoment() {
        val w = 8; val h = 3
        val t = TrailBuilder()
        val sky = (0xFF shl 24) or 0x101010
        for (x in 0 until w) {
            val photo = IntArray(w * h) { sky }
            photo[w + x] = (0xFF shl 24) or 0xF0F0F0   // the star moves along row 1
            assertTrue(t.add(photo, w, h))
        }
        assertTrue("size differs: refused", !t.add(IntArray(4), 2, 2))
        assertEquals(w, t.added)
        val trail = t.trail()!!
        for (x in 0 until w) assertEquals("trail at $x", 0xF0F0F0, trail[w + x] and 0xFFFFFF)
        assertEquals(0x101010, trail[0] and 0xFFFFFF)
        val (mean, ok) = t.check(trail)
        assertTrue("trail $mean brighter than any photo ${t.brightestPhoto}", ok && mean > t.brightestPhoto)
        assertNull(TrailBuilder().trail())
    }

    @Test fun darkBandsMatchWholeFrameSubtraction() {
        val r = Random(9)
        val master = DarkAccumulator(5, 6).also { a -> repeat(3) { a.add(IntArray(30) { (0xFF shl 24) or (r.nextInt(30) * 0x010101) }) } }
            .master(0.5, 400f, 0L)!!
        val frame = IntArray(30) { (0xFF shl 24) or (r.nextInt(256) shl 16) or (r.nextInt(256) shl 8) or r.nextInt(256) }
        val whole = DarkFrames.subtract(master, frame)
        val band = frame.copyOfRange(2 * 5, 5 * 5)   // rows 2..4
        DarkBands.subtract(master, band, 2, 3)
        assertTrue(band.contentEquals(whole.copyOfRange(10, 25)))
    }

    @Test fun longStackStopsInTheIphonesOrder() {
        fun next(stop: Boolean = false, hot: Boolean = false, battery: Int = 80, batteryStop: Int = 20, row: Int = 0, stars: Boolean = true,
                 taken: Int = 5, total: Int = 50) = LongStackRules.next(stop, hot, battery, batteryStop, row, stars, taken, total)
        assertNull(next())
        assertEquals(LongStackRules.Stop.SHUTTER, next(stop = true, hot = true))
        assertEquals(LongStackRules.Stop.HOT, next(hot = true, battery = 5))
        assertEquals(LongStackRules.Stop.BATTERY, next(battery = 20))
        assertNull("battery stop off", next(battery = 5, batteryStop = 0))
        assertNull("battery unknown", next(battery = -1))
        assertEquals(LongStackRules.Stop.STARS_LEFT, next(row = 10))
        assertEquals(LongStackRules.Stop.SCENE_LOST, next(row = 10, stars = false))
        assertNull(next(row = 9))
        assertEquals(LongStackRules.Stop.ALL_TAKEN, next(taken = 50))
        assertTrue(LongStackRules.brightnessKept(0.101, listOf(0.1, 0.1)))
        assertTrue("black frames", LongStackRules.brightnessKept(0.001, listOf(0.0)))
        assertTrue(!LongStackRules.brightnessKept(0.2, listOf(0.1)))
    }

    @Test fun droppedFramesFromTimestamps() {
        val g = FrameGaps()
        val t = 33_333_333L
        assertEquals(0, g.arrived(0))
        assertEquals(0, g.arrived(t))
        assertEquals(2, g.arrived(4 * t))      // two frames never arrived
        assertEquals(0, g.arrived(5 * t + 1_000_000))   // a little jitter is not a drop
        assertEquals(0, g.arrived(5 * t))      // out of order: ignored
        assertEquals(2, g.dropped)
    }
}
