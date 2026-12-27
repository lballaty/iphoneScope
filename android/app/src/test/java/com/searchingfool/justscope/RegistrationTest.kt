// File: android/app/src/test/java/com/searchingfool/justscope/RegistrationTest.kt
// Description: Unit tests for the B6 alignment rework (Registration.kt, StackAlign, LuckyImaging.combine's gates and
//              drift line), synthetic frames only:
//              - the FFT round trip, and phase correlation finding a shift through brightness change and noise;
//              - a subject drifting inside a fixed black eyepiece ring lined up correctly (the ring masked out);
//              - a ~150 px move in Stack found exactly or refused, never accepted at the wrong place;
//              - low-detail frames refused rather than guessed; a match on the edge of the search refused;
//              - the drift line ignoring wrong matches and flagging them; the reference from the middle of the run;
//              - the time per frame of the old search and the new one (JVM, a stand-in for the phone; printed).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, B6 alignment rework)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max

class RegistrationTest {
    /**
     * A broadband, non-repeating texture (value noise over four octaves, 3–24 px), like real detail; a sum of a few
     * sines would not do: phase correlation whitens the spectrum, and a few sines give many equal peaks.
     */
    private class Texture(private val seed: Long, @Suppress("unused") val parts: Int = 0) {
        private fun lattice(i: Int, j: Int, o: Int): Double {
            var h = seed * 6364136223846793005L + i * 73856093L + j * 19349663L + o * 83492791L
            h = (h xor (h ushr 33)) * -0x40a7b892e31b1a47L
            h = h xor (h ushr 29)
            return ((h ushr 11).toDouble() / (1L shl 53)) * 2 - 1
        }
        private fun smooth(v: Double) = v * v * (3 - 2 * v)
        private fun octave(x: Double, y: Double, s: Double, o: Int): Double {
            val gx = x / s; val gy = y / s
            val i = kotlin.math.floor(gx).toInt(); val j = kotlin.math.floor(gy).toInt()
            val fx = smooth(gx - i); val fy = smooth(gy - j)
            val a = lattice(i, j, o) * (1 - fx) + lattice(i + 1, j, o) * fx
            val b = lattice(i, j + 1, o) * (1 - fx) + lattice(i + 1, j + 1, o) * fx
            return a * (1 - fy) + b * fy
        }
        fun at(x: Double, y: Double): Double =
            0.45 + 0.05 * octave(x, y, 3.0, 0) + 0.06 * octave(x, y, 6.0, 1) + 0.07 * octave(x, y, 12.0, 2) + 0.08 * octave(x, y, 24.0, 3)
    }

    private fun image(w: Int, h: Int, seed: Long, noise: Double = 0.01, gain: Double = 1.0, f: (Int, Int) -> Double): FloatArray {
        val r = Random(seed)
        return FloatArray(w * h) { i -> (gain * f(i % w, i / w) + noise * r.nextGaussian()).toFloat() }
    }

    @Test fun fftRoundTrip() {
        val n = 64; val r = Random(3)
        val re = FloatArray(n * n) { r.nextFloat() }; val im = FloatArray(n * n)
        val orig = re.copyOf()
        Fft.forward2d(re, im, n); Fft.inverse2d(re, im, n)
        for (i in re.indices) assertEquals(orig[i], re[i], 1e-4f)
    }

    @Test fun phaseCorrelationFindsShiftThroughBrightnessAndNoise() {
        val t = Texture(11); val w = 400; val h = 300
        val ref = image(w, h, 1) { x, y -> t.at(x.toDouble(), y.toDouble()) }
        // The frame's content moved by (+37, -23): its shift onto the reference is (-37, +23). Brighter by half, noisier.
        val img = image(w, h, 2, noise = 0.02, gain = 1.5) { x, y -> t.at(x - 37.0, y + 23.0) }
        val region = Registration.region(w, h, null)
        val p = Registration.phaseShift(Registration.grid(ref, w, h, region, null), Registration.grid(img, w, h, region, null))!!
        assertEquals("dx ${p.shift}", -37.0, p.shift.dx, 1.0)
        assertEquals("dy ${p.shift}", 23.0, p.shift.dy, 1.0)
        assertTrue("psr ${p.psr}", p.psr >= Registration.MIN_PSR)
    }

    @Test fun lowDetailIsRefusedNotGuessed() {
        val w = 400; val h = 300
        val a = image(w, h, 5, noise = 0.01) { _, _ -> 0.45 }
        val b = image(w, h, 6, noise = 0.01) { _, _ -> 0.45 }
        val region = Registration.region(w, h, null)
        val p = Registration.phaseShift(Registration.grid(a, w, h, region, null), Registration.grid(b, w, h, region, null))!!
        assertTrue("noise alone gives no clear peak: psr ${p.psr}", p.psr < Registration.MIN_PSR)
        // Lucky with such frames: only the reference is used.
        val frames = (0 until 4).map { LumaImage(w, h, image(w, h, 40L + it, noise = 0.01) { _, _ -> 0.45 }) }
        val m = LuckyImaging.Measure(w / 2.0, h / 2.0, 1f, w.toDouble(), 0.1f, true)
        val r = LuckyImaging.combine(frames, listOf(m.copy(quality = 9f), m, m, m))!!
        assertEquals("used ${r.used} ${r.notes}", listOf(0), r.used)
    }

    @Test fun edgeOfTheSearchIsNotAMatch() {
        val t = Texture(21); val w = 96; val h = 96
        val ref = image(w, h, 1, noise = 0.0) { x, y -> t.at(x.toDouble(), y.toDouble()) }
        val img = image(w, h, 2, noise = 0.0) { x, y -> t.at(x - 7.0, y.toDouble()) }
        assertNull(LuckyImaging.bestOffset(AstroPixels.normalised(img), AstroPixels.normalised(ref), w, h, 3, 3))
        assertNotNull(LuckyImaging.bestOffset(AstroPixels.normalised(img), AstroPixels.normalised(ref), w, h, 9, 9))
    }

    @Test fun subjectDriftingInsideAFixedRingIsLinedUp() {
        // A Moon close-up seen through the eyepiece: the textured subject drifts 4 px right and 2 px down per frame
        // (an untracked scope), the black ring around it stays put.
        val t = Texture(31); val w = 640; val h = 480
        val c = Registration.Circle(320.0, 240.0, 200.0)
        val n = 10
        val frames = (0 until n).map { k ->
            LumaImage(w, h, image(w, h, 100L + k) { x, y ->
                if (hypot(x + 0.5 - c.cx, y + 0.5 - c.cy) > c.r) 0.0 else t.at(x - 4.0 * k, y - 2.0 * k)
            })
        }
        val measures = frames.map { LuckyImaging.measure(it).value!! }
        val times = (0 until n).map { it.toDouble() }
        val r = LuckyImaging.combine(frames, measures, times = times, circle = c)!!
        assertTrue("reference from the middle half of the run: ${r.reference}", r.reference in 2..7)
        assertEquals("all lined up: ${r.notes}", n, r.used.size)
        for ((k, i) in r.used.withIndex()) {
            assertEquals("frame $i dx ${r.notes}", -4.0 * (i - r.reference), r.shifts[k].dx, 1.0)
            assertEquals("frame $i dy ${r.notes}", -2.0 * (i - r.reference), r.shifts[k].dy, 1.0)
        }
        assertNotNull(r.drift)
        assertEquals(-4.0, r.drift!!.vx, 0.5); assertEquals(-2.0, r.drift!!.vy, 0.5)
    }

    /** Stack frames of a full-size photo described by [f], made at 1/8 (small) and as a half-size patch at the centre. */
    private fun stackFrame(f: (Double, Double) -> Double, seed: Long, time: Double): StackAlign.Frame {
        val fw = 4000; val fh = 3000
        val sw = fw / 8; val sh = fh / 8
        val r = Random(seed)
        val small = FloatArray(sw * sh) { i -> (f((i % sw) * 8.0 + 4, (i / sw) * 8.0 + 4) + 0.005 * r.nextGaussian()).toFloat() }
        val ps = StackRegion.PATCH; val left = fw / 2 - ps; val top = fh / 2 - ps
        val patch = FloatArray(ps * ps) { i -> (f(left + (i % ps) * 2.0 + 1, top + (i / ps) * 2.0 + 1) + 0.005 * r.nextGaussian()).toFloat() }
        return StackAlign.Frame(small, sw, sh, 1.0 / 8, patch, ps, ps, 0.5, left, top, time)
    }

    @Test fun stackFindsA150PixelMoveOrRefusesItNeverWrong() {
        val t = Texture(41, parts = 18)
        // Coarse-scale texture so the 1/8 copy holds detail: wavelengths of tens to hundreds of full-size pixels.
        fun scene(dx: Double, dy: Double): (Double, Double) -> Double = { x, y -> t.at((x - dx) / 6, (y - dy) / 6) }
        val moves = listOf(0.0 to 0.0, 150.0 to 140.0, -145.0 to 150.0, 10.0 to -6.0, 155.0 to -140.0, -4.0 to 8.0)
        val frames = moves.mapIndexed { i, (x, y) -> stackFrame(scene(x, y), 200L + i, i.toDouble()) }
        val out = StackAlign.align(frames, 0, (1 until frames.size).toList(), frames.size - 1, null, 4000)
        for ((i, s) in out.shifts) {
            assertEquals("photo $i dx ${out.notes}", -moves[i].first, s.dx, 2.0)
            assertEquals("photo $i dy ${out.notes}", -moves[i].second, s.dy, 2.0)
        }
        assertTrue("the small moves are found: ${out.notes}", 3 in out.shifts && 5 in out.shifts)
    }

    @Test fun stackRefusesFlatPhotos() {
        val frames = (0 until 5).map { k -> stackFrame({ _, _ -> 0.45 }, 300L + k, k.toDouble()) }
        val out = StackAlign.align(frames, 0, (1 until 5).toList(), 4, null, 4000)
        assertEquals("only the reference: ${out.notes}", setOf(0), out.shifts.keys)
    }

    @Test fun driftLineIgnoresAndFlagsWrongMatches() {
        val samples = (0 until 10).map { k -> k.toDouble() to Shift(3.0 * k + 1, -1.5 * k) }.toMutableList()
        samples[3] = 3.0 to Shift(80.0, -40.0); samples[7] = 7.0 to Shift(-60.0, 25.0)
        val d = Registration.DriftModel.fit(samples)!!
        assertEquals(3.0, d.vx, 0.2); assertEquals(-1.5, d.vy, 0.2)
        assertTrue(d.miss(3.0, samples[3].second) > d.tolerance)
        assertTrue(d.miss(7.0, samples[7].second) > d.tolerance)
        assertTrue(d.miss(5.0, samples[5].second) <= d.tolerance)
        assertNull(Registration.DriftModel.fit(samples.take(3)))
    }

    @Test fun referenceComesFromTheMiddleOfTheRun() {
        val times = listOf(0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0)
        assertEquals((2..6).toList(), Registration.middleInTime(times.indices.toList(), times))
        assertEquals(listOf(0, 1, 2), Registration.middleInTime(listOf(0, 1, 2), listOf(null, null, null)))
    }

    @Test fun timePerFrameOldSearchAgainstNew() {
        // A Moon close-up frame of the Android Lucky size (1280 × 960): the old coarse search (two-step SSD on the
        // 384 px copy) plus the ±4 refine, against the phase correlation (256 grid) plus the ±2 refine.
        val t = Texture(51); val w = 1280; val h = 960
        val ref = LumaImage(w, h, image(w, h, 1) { x, y -> t.at(x / 2.0, y / 2.0) })
        val img = LumaImage(w, h, image(w, h, 2) { x, y -> t.at((x - 23) / 2.0, (y + 11) / 2.0) })
        val scale = LuckyImaging.FIND_LONG_SIDE.toDouble() / max(w, h)
        fun small(i: LumaImage) = AstroPixels.resample(i, scale).let { LumaImage(it.w, it.h, AstroPixels.normalised(it.v)) }
        val win = LuckyImaging.windowRect(w / 2.0, h / 2.0, w, h, 9)
        val refWin = AstroPixels.normalised(AstroPixels.crop(ref, win.x, win.y, win.w, win.h))
        val rs = small(ref)
        val region = Registration.region(w, h, null)
        val rg = Registration.grid(ref.v, w, h, region, null)
        fun old() {
            val s = small(img)
            val d = LuckyImaging.coarseOffset(s.v, rs.v, s.w, s.h, max(8, minOf(s.w, s.h) / 6))!!
            val cx = Math.round(-d.dx / scale).toInt(); val cy = Math.round(-d.dy / scale).toInt()
            LuckyImaging.bestOffset(AstroPixels.normalised(AstroPixels.crop(img, win.x - cx, win.y - cy, win.w, win.h)), refWin, win.w, win.h, 4, 4)
        }
        fun new(): Shift {
            val p = Registration.phaseShift(rg, Registration.grid(img.v, w, h, region, null))!!
            val cx = Math.round(p.shift.dx).toInt(); val cy = Math.round(p.shift.dy).toInt()
            LuckyImaging.bestOffset(AstroPixels.normalised(AstroPixels.crop(img, win.x - cx, win.y - cy, win.w, win.h)), refWin, win.w, win.h, 2, 2)
            return p.shift
        }
        repeat(3) { old(); new() }   // warm-up (JIT)
        val reps = 5
        var t0 = System.nanoTime(); repeat(reps) { old() }; val oldMs = (System.nanoTime() - t0) / 1e6 / reps
        t0 = System.nanoTime(); repeat(reps) { new() }; val newMs = (System.nanoTime() - t0) / 1e6 / reps
        println(String.format(java.util.Locale.US, "B6 alignment per frame (JVM, 1280x960): old %.1f ms, new %.1f ms", oldMs, newMs))
        val s = new()
        assertEquals(-23.0, s.dx, 1.0); assertEquals(11.0, s.dy, 1.0)
        assertTrue("new $newMs ms", newMs < 500)
        assertTrue(abs(oldMs) >= 0)
    }
}
