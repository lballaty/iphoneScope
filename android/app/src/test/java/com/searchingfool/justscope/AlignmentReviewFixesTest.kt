// File: android/app/src/test/java/com/searchingfool/justscope/AlignmentReviewFixesTest.kt
// Description: Unit tests for the fixes from the independent B6 review (2026-12-27), synthetic data only:
//              - H1: the memory plan refuses a run that cannot fit and cuts spares first; brightness images are made on
//                demand, at most two held;
//              - H2: a coarse estimate 5 px out (one coarse grid cell) is recovered by the full-resolution phase
//                correlation step, where the old bare ±2 px search refused it as "edge";
//              - M1: the fine window goes on the tile with the most detail, so an off-centre subject lines up;
//              - M3: Stack's drift line runs over the photos' times, so uneven gaps do not refuse good photos;
//              - L5: a phase-correlation peak beyond 0.35 of the grid (a wrapped peak) is flagged and refused;
//              - the time per frame of the fine step (JVM, printed).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, B6 review fixes)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.floor
import kotlin.math.hypot

class AlignmentReviewFixesTest {
    /** Broadband value-noise texture (as RegistrationTest's), scale [s] full-size pixels for the finest octave. */
    private class Texture(private val seed: Long) {
        private fun lattice(i: Int, j: Int, o: Int): Double {
            var h = seed * 6364136223846793005L + i * 73856093L + j * 19349663L + o * 83492791L
            h = (h xor (h ushr 33)) * -0x40a7b892e31b1a47L
            h = h xor (h ushr 29)
            return ((h ushr 11).toDouble() / (1L shl 53)) * 2 - 1
        }
        private fun smooth(v: Double) = v * v * (3 - 2 * v)
        private fun octave(x: Double, y: Double, s: Double, o: Int): Double {
            val gx = x / s; val gy = y / s
            val i = floor(gx).toInt(); val j = floor(gy).toInt()
            val fx = smooth(gx - i); val fy = smooth(gy - j)
            val a = lattice(i, j, o) * (1 - fx) + lattice(i + 1, j, o) * fx
            val b = lattice(i, j + 1, o) * (1 - fx) + lattice(i + 1, j + 1, o) * fx
            return a * (1 - fy) + b * fy
        }
        fun at(x: Double, y: Double): Double =
            0.45 + 0.05 * octave(x, y, 3.0, 0) + 0.06 * octave(x, y, 6.0, 1) + 0.07 * octave(x, y, 12.0, 2) + 0.08 * octave(x, y, 24.0, 3)
    }

    private fun image(w: Int, h: Int, seed: Long, noise: Double = 0.01, f: (Int, Int) -> Double): FloatArray {
        val r = Random(seed)
        return FloatArray(w * h) { i -> (f(i % w, i / w) + noise * r.nextGaussian()).toFloat() }
    }

    // H1 ------------------------------------------------------------------------------------------------------------

    @Test fun memoryPlanRefusesAnOversizedRunAndCutsSparesFirst() {
        val mb = 1_000_000L
        // 2016 × 1512 (3.05 Mpx), Moon: 20 kept + 20 spares wanted, ~512 MB heap → budget ~307 MB.
        val p = LuckyMemory.plan(512 * mb, 2016, 1512, 20, 20)
        assertTrue("fits: $p", p.fits)
        assertTrue("estimate within budget: $p", p.estimateBytes <= p.budgetBytes)
        // A small heap: the kept frames still fit but spares are cut.
        val tight = LuckyMemory.plan(340 * mb, 2016, 1512, 20, 20)
        assertTrue("fits: $tight", tight.fits)
        assertTrue("spares cut: $tight", tight.spares in 0 until 20)
        assertTrue(tight.estimateBytes <= tight.budgetBytes)
        // Too small even for the kept frames at this size: refused (the caller drops to the normal size).
        val refused = LuckyMemory.plan(160 * mb, 2016, 1512, 20, 20)
        assertFalse("refused: $refused", refused.fits)
        assertEquals(0, refused.spares)
        // The same heap is enough at the normal 1280 × 960.
        assertTrue(LuckyMemory.plan(160 * mb, 1280, 960, 20, 20).fits)
        // The old all-at-once conversion of 40 frames would have needed ~490 MB of floats alone.
        assertTrue(40L * 2016 * 1512 * 4 > 480 * mb)
    }

    @Test fun memoryPlanCountsTheThirdReferenceCopyAndLeavesHeadroomForTheApp() {
        val mb = 1_000_000L
        val px = 2016L * 1512
        // The reference brightness image held a third time (combine + Refiner): 4 bytes a pixel in the working set.
        val noSpares = LuckyMemory.estimate(2016, 1512, 20)
        assertEquals((px * (1.5 * 20 + 36.0)).toLong(), noSpares)
        assertTrue("about 12 MB more than the old 32 bytes a pixel", noSpares - (px * (1.5 * 20 + 32.0)).toLong() in 11 * mb..13 * mb)
        // The budget never takes more than 80% of the heap that is free when the run starts.
        assertEquals((512 * mb * 0.6).toLong(), LuckyMemory.budget(512 * mb, 0))
        assertEquals(((512 * mb - 200 * mb) * 0.8).toLong(), LuckyMemory.budget(512 * mb, 200 * mb))
        // With 200 MB already in use (pre-capture ring, preview, thumbnails) the same run keeps fewer spares.
        val idle = LuckyMemory.plan(512 * mb, 2016, 1512, 20, 20, usedBytes = 0)
        val busy = LuckyMemory.plan(512 * mb, 2016, 1512, 20, 20, usedBytes = 200 * mb)
        assertTrue("busy plan within its smaller budget: $busy", !busy.fits || busy.estimateBytes <= busy.budgetBytes)
        assertTrue("fewer spares when the heap is busy: $idle vs $busy", !busy.fits || busy.spares <= idle.spares)
        // A heap almost full refuses the larger size even for the kept frames.
        assertFalse(LuckyMemory.plan(512 * mb, 2016, 1512, 20, 20, usedBytes = 400 * mb).fits)
    }

    @Test fun brightnessImagesAreMadeOnDemandTwoAtATime() {
        var live = 0
        val made = ArrayList<Int>()
        val list = LazyLuma(6) { i -> made += i; live++; LumaImage(4, 4, FloatArray(16) { i.toFloat() }) }
        assertEquals(6, list.size)
        assertEquals(3f, list[3].v[0]); assertEquals(3f, list[3].v[0])
        assertEquals(1, list.made)                 // read twice, made once
        list[0]; list[1]; list[3]
        assertEquals(listOf(3, 0, 1, 3), made)     // 3 had left the two-image cache
    }

    // H2 ------------------------------------------------------------------------------------------------------------

    @Test fun aFivePixelCoarseErrorIsRecoveredByTheFullResolutionStep() {
        val t = Texture(61); val w = 640; val h = 480
        val ref = LumaImage(w, h, image(w, h, 1) { x, y -> t.at(x.toDouble(), y.toDouble()) })
        // The frame's content moved by (+31, −17): its shift onto the reference is (−31, +17).
        val img = LumaImage(w, h, image(w, h, 2) { x, y -> t.at(x - 31.0, y + 17.0) })
        val n = 256; val x0 = (w - n) / 2; val y0 = (h - n) / 2
        val refiner = Registration.Refiner(ref, x0, y0, n, null)
        // A coarse estimate one 5 px grid cell out on each axis (the review's case), and further.
        for (start in listOf(Shift(-26.0, 22.0), Shift(-36.0, 12.0), Shift(-31.0 + 40, 17.0 - 30))) {
            val o = refiner.refine(img, start)
            assertNotNull("from $start: ${o.why}", o.shift)
            assertEquals("dx from $start", -31.0, o.shift!!.dx, 0.6)
            assertEquals("dy from $start", 17.0, o.shift.dy, 0.6)
            assertTrue("psr ${o.psr}", o.psr!! >= Registration.MIN_PSR)
            assertTrue("ncc ${o.ncc}", o.ncc!! >= Registration.MIN_NCC)
        }
        // The old step, a bare ±2 px search around the 5 px-out estimate, lands on its edge and refuses the frame.
        val refWin = AstroPixels.normalised(AstroPixels.crop(ref, x0, y0, n, n))
        val frameWin = AstroPixels.normalised(AstroPixels.crop(img, x0 + 26, y0 - 22, n, n))
        assertNull(LuckyImaging.bestOffset(frameWin, refWin, n, n, 2, 2))
    }

    // L5 ------------------------------------------------------------------------------------------------------------

    @Test fun aPeakBeyondThirtyFivePercentOfTheGridIsFlaggedAndRefused() {
        val t = Texture(71); val n = 256
        val ref = image(n, n, 1) { x, y -> t.at(x.toDouble(), y.toDouble()) }
        val region = doubleArrayOf(0.0, 0.0, n.toDouble())
        val near = image(n, n, 2) { x, y -> t.at(x - 30.0, y.toDouble()) }
        val far = image(n, n, 3) { x, y -> t.at(x - 100.0, y.toDouble()) }   // 100 > 0.35 × 256 ≈ 90
        val rg = Registration.grid(ref, n, n, region, null)
        val pn = Registration.phaseShift(rg, Registration.grid(near, n, n, region, null))!!
        assertFalse("30 px trusted: $pn", pn.beyondRange)
        val pf = Registration.phaseShift(rg, Registration.grid(far, n, n, region, null))!!
        assertTrue("100 px flagged: $pf", pf.beyondRange || pf.psr < Registration.MIN_PSR)
        // The fine step refuses a frame whose window peak is beyond range.
        val refiner = Registration.Refiner(LumaImage(n, n, ref), 0, 0, n, null)
        assertNull(refiner.refine(LumaImage(n, n, far), Shift.ZERO).shift)
    }

    // M1 ------------------------------------------------------------------------------------------------------------

    @Test fun theFineWindowGoesWhereTheDetailIs() {
        // Detail only in the upper-left part of the circle (a crescent or a bird off centre); flat elsewhere.
        val t = Texture(81); val w = 640; val h = 480
        val c = Registration.Circle(320.0, 240.0, 220.0)
        val detail = { x: Int, y: Int -> hypot(x - 220.0, y - 150.0) < 90 }
        val img = LumaImage(w, h, image(w, h, 1) { x, y ->
            when {
                hypot(x + 0.5 - c.cx, y + 0.5 - c.cy) > c.r -> 0.0
                detail(x, y) -> t.at(x.toDouble(), y.toDouble())
                else -> 0.45
            }
        })
        val (tx, ty) = Registration.bestTile(img, 128, c)
        assertTrue("tile at $tx,$ty covers the detail", detail(tx + 64, ty + 64))
    }

    @Test fun anOffCentreSubjectLinesUpInLucky() {
        val t = Texture(91); val w = 640; val h = 480
        val c = Registration.Circle(320.0, 240.0, 220.0)
        val n = 8
        // A filled frame (bright disc inside the circle) whose texture sits off centre and drifts 3 px right, 1 down.
        val frames = (0 until n).map { k ->
            LumaImage(w, h, image(w, h, 400L + k) { x, y ->
                when {
                    hypot(x + 0.5 - c.cx, y + 0.5 - c.cy) > c.r -> 0.0
                    hypot(x - 3.0 * k - 210.0, y - 1.0 * k - 160.0) < 85 -> t.at(x - 3.0 * k, y - 1.0 * k)
                    else -> 0.45
                }
            })
        }
        val measures = frames.map { LuckyImaging.measure(it).value!!.copy(filled = true) }
        val r = LuckyImaging.combine(frames, measures, times = (0 until n).map { it.toDouble() }, circle = c)!!
        assertTrue("most lined up: ${r.used.size} ${r.notes}", r.used.size >= n - 1)
        for ((k, i) in r.used.withIndex()) {
            assertEquals("frame $i dx ${r.notes}", -3.0 * (i - r.reference), r.shifts[k].dx, 1.0)
            assertEquals("frame $i dy ${r.notes}", -1.0 * (i - r.reference), r.shifts[k].dy, 1.0)
        }
    }

    // M3 ------------------------------------------------------------------------------------------------------------

    @Test fun stackTimesAreSecondsAndPhotoNumbersOnlyWhenMissing() {
        assertEquals(listOf(0.0, 0.25, 1.75), StackTiming.seconds(listOf(1_000_000_000L, 1_250_000_000L, 2_750_000_000L)))
        assertEquals(listOf(0.0, 1.0, 2.0), StackTiming.seconds(listOf(5L, 0L, 9L)))
        assertTrue(StackTiming.timed(listOf(1L, 2L))); assertFalse(StackTiming.timed(listOf(1L, 0L)))
    }

    @Test fun unevenGapsDoNotRefuseGoodPhotos() {
        // The sky drifts 20 px a second; the photos come at uneven times (a slow save in the middle). Over the times the
        // drift is a straight line: every photo fits, with no spread. Over photo numbers it looks bent: good photos sit
        // off the line, the spread grows, and a wrong match would slip through (or, with few photos, good ones refused).
        val times = listOf(0.0, 0.3, 0.6, 0.9, 2.4, 2.7, 3.0, 3.3, 3.6)
        val samples = times.map { it to Shift(-20.0 * it, 6.0 * it) }
        val byTime = Registration.DriftModel.fit(samples)!!
        assertTrue(samples.all { byTime.miss(it.first, it.second) <= byTime.tolerance })
        assertTrue("spread over times ${byTime.spread}", byTime.spread < 0.5)
        val byNumber = Registration.DriftModel.fit(samples.mapIndexed { i, s -> i.toDouble() to s.second })!!
        val worst = samples.indices.maxOf { byNumber.miss(it.toDouble(), samples[it].second) }
        assertTrue("over photo numbers good photos sit off the line by up to $worst px", worst > 5)
        // A wrong match 25 px off: caught over the times.
        assertTrue(byTime.miss(1.5, Shift(-20.0 * 1.5 + 25, 6.0 * 1.5)) > byTime.tolerance)
    }

    // Cost ----------------------------------------------------------------------------------------------------------

    @Test fun timePerFrameOfTheFineStep() {
        val t = Texture(101); val w = 2016; val h = 1512
        val ref = LumaImage(w, h, image(w, h, 1) { x, y -> t.at(x / 2.0, y / 2.0) })
        val img = LumaImage(w, h, image(w, h, 2) { x, y -> t.at((x - 23) / 2.0, (y + 11) / 2.0) })
        val n = 256; val refiner = Registration.Refiner(ref, (w - n) / 2, (h - n) / 2, n, null)
        repeat(3) { refiner.refine(img, Shift(-20.0, 15.0)) }
        val reps = 10
        val t0 = System.nanoTime(); repeat(reps) { refiner.refine(img, Shift(-20.0, 15.0)) }
        val ms = (System.nanoTime() - t0) / 1e6 / reps
        val t1 = System.nanoTime(); repeat(reps) { AstroPixels.fromNv21(ByteArray(w * h * 3 / 2), w, h) }
        val lumaMs = (System.nanoTime() - t1) / 1e6 / reps
        println(String.format(java.util.Locale.US, "B6 review fixes (JVM, 2016x1512): fine step %.1f ms per frame; one brightness image %.1f ms", ms, lumaMs))
        val o = refiner.refine(img, Shift(-20.0, 15.0))
        assertEquals(-23.0, o.shift!!.dx, 0.6); assertEquals(11.0, o.shift.dy, 0.6)
    }
}
