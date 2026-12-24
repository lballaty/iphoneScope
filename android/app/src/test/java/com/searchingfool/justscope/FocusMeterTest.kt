// File: android/app/src/test/java/com/searchingfool/justscope/FocusMeterTest.kt
// Description: Unit tests for the focus aid measurement: a sharp, non-periodic texture (random rectangles on a
//              smooth random shading) scores far higher than the same texture blurred, and nearly the same at half
//              the brightness; a synthetic Gaussian star of known sigma gives FWHM = 2.355 sigma within 10 %, also
//              through the Y-plane path (8-bit gamma-encoded) and its 512 px downscale; a large bright patch is not
//              a star; the tracker smooths (0.4), keeps the best and restarts when the area moves or the zoom
//              changes; the rate gate allows 5 readings a second and runs the 3 s self-check.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.exp

class FocusMeterTest {
    /** Random rectangles (sharp edges) on a smooth random shading, linear 0..1, no repeating pattern. */
    private fun texture(w: Int, h: Int, seed: Long): FloatArray {
        val r = Random(seed)
        val a = r.nextDouble() * 6; val b = r.nextDouble() * 6
        val g = FloatArray(w * h) { i ->
            val x = i % w; val y = i / w
            (0.3 + 0.1 * Math.sin(x / 37.0 + a) * Math.cos(y / 53.0 + b)).toFloat()
        }
        repeat(60) {
            val x0 = r.nextInt(w); val y0 = r.nextInt(h)
            val rw = 3 + r.nextInt(w / 4); val rh = 3 + r.nextInt(h / 4)
            val d = (r.nextDouble() * 0.3 - 0.15).toFloat()
            for (y in y0 until minOf(h, y0 + rh)) for (x in x0 until minOf(w, x0 + rw)) g[y * w + x] += d
        }
        return FloatArray(w * h) { g[it].coerceIn(0.01f, 1f) }
    }

    private fun gaussianBlur(g: FloatArray, w: Int, h: Int, sigma: Double): FloatArray {
        val rad = (3 * sigma).toInt()
        val k = FloatArray(2 * rad + 1) { exp(-((it - rad) * (it - rad)) / (2 * sigma * sigma)).toFloat() }
        val s = k.sum(); for (i in k.indices) k[i] /= s
        val t = FloatArray(w * h); val o = FloatArray(w * h)
        for (y in 0 until h) for (x in 0 until w) { var v = 0f; for (j in -rad..rad) v += k[j + rad] * g[y * w + (x + j).coerceIn(0, w - 1)]; t[y * w + x] = v }
        for (y in 0 until h) for (x in 0 until w) { var v = 0f; for (j in -rad..rad) v += k[j + rad] * t[(y + j).coerceIn(0, h - 1) * w + x]; o[y * w + x] = v }
        return o
    }

    private fun star(w: Int, h: Int, cx: Double, cy: Double, sigma: Double, sky: Float = 0.05f, peak: Float = 0.6f) =
        FloatArray(w * h) { i ->
            val dx = i % w - cx; val dy = i / w - cy
            sky + peak * exp(-(dx * dx + dy * dy) / (2 * sigma * sigma)).toFloat()
        }

    @Test fun sharpTextureScoresHigherThanBlurred() {
        val w = 160; val h = 120
        val sharp = texture(w, h, 3)
        val blurred = gaussianBlur(sharp, w, h, 3.0)
        val s = FocusMeter.measureGrey(sharp, w, h)!!.score
        val b = FocusMeter.measureGrey(blurred, w, h)!!.score
        assertTrue("sharp $s vs blurred $b", s > 3 * b)
        // Brightness-proof: half the light, nearly the same number.
        val dim = FocusMeter.measureGrey(FloatArray(w * h) { sharp[it] * 0.5f }, w, h)!!
        assertEquals(s, dim.score, s * 0.1f)
        assertEquals(FocusMeter.measureGrey(sharp, w, h)!!.brightness * 0.5f, dim.brightness, 1e-4f)
    }

    @Test fun gaussianStarFwhm() {
        for (sigma in doubleArrayOf(1.5, 2.0, 3.0)) {
            val g = star(64, 64, 31.3, 30.6, sigma)
            val size = FocusMeter.measureGrey(g, 64, 64)!!.starSize
            assertNotNull("sigma $sigma: star found", size)
            assertEquals("sigma $sigma", 2.355 * sigma, size!!.toDouble(), 0.1 * 2.355 * sigma)
        }
    }

    private fun lumaFrame(g: FloatArray, w: Int, h: Int) =
        LumaFrame(ByteArray(w * h) { SrgbCurve.encode8(g[it]).toByte() }, w, h, w)

    @Test fun starThroughLumaPlaneAndDownscale() {
        // A 1280 x 960 Y plane, star at (700, 400) with sigma 2.5 px.
        val w = 1280; val h = 960
        val f = lumaFrame(star(w, h, 700.2, 400.4, 2.5), w, h)
        val small = FocusMeter.measure(f, 640, 340, 128, 128)!!
        assertEquals(2.355 * 2.5, small.starSize!!.toDouble(), 0.1 * 2.355 * 2.5)
        // A 1024-px window is averaged down to 512 px; the size comes back in frame pixels. Wider star (sigma 5) so
        // it is still several pixels across after the halving.
        val f2 = lumaFrame(star(w, h, 640.0, 480.0, 5.0), w, h)
        val big = FocusMeter.measure(f2, 128, 0, 1024, 960)!!
        assertEquals(2.355 * 5, big.starSize!!.toDouble(), 0.1 * 2.355 * 5)
        assertNull("too small an area", FocusMeter.measure(f, 0, 0, 6, 100))
    }

    @Test fun largeBrightPatchIsNotAStar() {
        val w = 100; val h = 100
        val g = FloatArray(w * h) { i -> val dx = i % w - 50; val dy = i / w - 50; if (dx * dx + dy * dy < 400) 0.8f else 0.05f }
        assertNull(FocusMeter.measureGrey(g, w, h)!!.starSize)
    }

    @Test fun trackerSmoothsKeepsBestAndRestarts() {
        val t = FocusTracker()
        assertEquals(10.0, t.update(10f, null, 0.5, 0.5, 1.0).first.score, 1e-9)
        val r = t.update(20f, 3f, 0.5, 0.5, 1.0).first
        assertEquals(14.0, r.score, 1e-9)
        assertEquals(14.0, r.best, 1e-9)
        assertEquals(3.0, r.starSize!!, 1e-9)
        val r2 = t.update(5f, null, 0.5, 0.5, 1.0).first
        assertEquals(10.4, r2.score, 1e-9)
        assertEquals(14.0, r2.best, 1e-9)
        assertFalse(r2.atBest)
        assertEquals("Focus 10 · best 14", r2.text)
        val (moved, reason) = t.update(7f, null, 0.6, 0.5, 1.0)
        assertEquals("loupe area moved", reason)
        assertEquals(7.0, moved.best, 1e-9)
        assertEquals("zoom changed", t.update(7f, null, 0.6, 0.5, 2.0).second)
        assertNull(t.update(7f, null, 0.6, 0.5, 2.01).second)
        t.reset()
        assertEquals(0.0, t.best, 0.0)
    }

    @Test fun rateGateAndSelfCheck() {
        val g = FocusRateGate()
        g.opened(1000)
        assertTrue(g.due(1000))
        assertEquals(150L, g.measured(1150))
        assertFalse("only 5 a second", g.due(1300))
        assertTrue(g.due(1350))
        assertNull("self-check reported once", g.measured(1350))
        g.opened(5000)
        assertFalse(g.firstReadingOverdue(7900))
        assertTrue(g.firstReadingOverdue(8100))
        assertFalse(g.firstReadingOverdue(8200))
    }
}
