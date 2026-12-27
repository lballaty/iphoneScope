// File: android/app/src/test/java/com/searchingfool/justscope/AlignmentFallbackTest.kt
// Description: Unit tests for plan B6 on Android (AlignmentFallback.kt, LuckyImaging.combine with spares and turns): the
//              gyroscope model fitted from lined-up frames and refused when it can't be trusted, failed frames replaced
//              by the next ones, Lucky's kept frames that moved too far replaced by spares, and Moon close-up frames
//              turned beyond the picture search lined up by the gyroscope's prediction. Synthetic frames only.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, alignfallback)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.exp
import kotlin.math.hypot

class AlignmentFallbackTest {
    private val g = doubleArrayOf(820.0, 35.0, -25.0, 910.0)
    private fun shiftFor(a: DoubleArray) = Shift(g[0] * a[0] + g[1] * a[1], g[2] * a[0] + g[3] * a[1])

    @Test fun turnIsTheDifferenceOfTwoReadings() {
        val t = AlignmentFallback.turn(floatArrayOf(0.1f, -0.2f), floatArrayOf(0.13f, -0.25f))!!
        assertEquals(0.03, t[0], 1e-6); assertEquals(-0.05, t[1], 1e-6)
        assertNull(AlignmentFallback.turn(null, floatArrayOf(0f, 0f)))
        assertNull(AlignmentFallback.turn(floatArrayOf(0f), floatArrayOf(0f, 0f)))
    }

    @Test fun modelPredictsFromLinedUpFrames() {
        val r = Random(5)
        val samples = (0 until 8).map {
            val a = doubleArrayOf(0.05 * r.nextGaussian(), 0.05 * r.nextGaussian())
            val s = shiftFor(a)
            a to Shift(s.dx + 0.5 * r.nextGaussian(), s.dy + 0.5 * r.nextGaussian())
        }
        val m = AlignmentFallback.MotionModel.fit(samples)
        assertNotNull(m)
        val probe = doubleArrayOf(0.2, -0.15)
        val p = m!!.predict(probe); val want = shiftFor(probe)
        assertTrue("missed by ${hypot(p.dx - want.dx, p.dy - want.dy)}", hypot(p.dx - want.dx, p.dy - want.dy) < 3)
        assertNull("2 frames", AlignmentFallback.MotionModel.fit(samples.take(2)))
        assertNull("one axis", AlignmentFallback.MotionModel.fit(samples.map { doubleArrayOf(it.first[0], 0.0) to it.second }))
        assertNull("no turn", AlignmentFallback.MotionModel.fit(samples.map { doubleArrayOf(0.0, 0.0) to it.second }))
    }

    @Test fun fillReplacesFailedFrames() {
        val (kept, tried) = AlignmentFallback.fill(listOf(4, 7, 1, 9, 2, 5), 3) { it != 7 && it != 1 }
        assertEquals(listOf(4, 9, 2), kept); assertEquals(5, tried)
        assertEquals(5.0, AlignmentFallback.medianShift(listOf(3 to 4, 0 to 1, 6 to 8)), 1e-9)
        assertEquals(0.0, AlignmentFallback.medianShift(emptyList()), 1e-9)
        assertEquals(20, AlignmentFallback.spareCount(20)); assertEquals(30, AlignmentFallback.spareCount(60))
    }

    // Moon close-up frames: blob texture filling the frame (as LuckyImagingTest.filledFrameIsAlignedBySearch), painted
    // once on a larger canvas and cropped at whole-pixel offsets.
    private val w = 640; private val h = 480; private val margin = 200
    private val cw = w + 2 * margin; private val ch = h + 2 * margin
    private val canvas: FloatArray by lazy {
        val c = FloatArray(cw * ch) { 0.45f }
        val r = Random(77)
        repeat(9000) {
            val x0 = r.nextDouble() * cw; val y0 = r.nextDouble() * ch
            val s = 1.5 + r.nextDouble() * 4.5; val a = (r.nextDouble() - 0.5) * 0.3
            val lim = (4 * s).toInt() + 1
            for (y in maxOf(0, (y0 - lim).toInt()) until minOf(ch, (y0 + lim).toInt())) {
                for (x in maxOf(0, (x0 - lim).toInt()) until minOf(cw, (x0 + lim).toInt())) {
                    val dx = x + 0.5 - x0; val dy = y + 0.5 - y0
                    c[y * cw + x] += (a * exp(-(dx * dx + dy * dy) / (2 * s * s))).toFloat()
                }
            }
        }
        c
    }
    /** The picture moved by (sx, sy) whole pixels (content at x in the canvas appears at x + sx). */
    private fun frame(sx: Int, sy: Int, seed: Long): LumaImage {
        val r = Random(seed)
        return LumaImage(w, h, FloatArray(w * h) { i ->
            val x = i % w - sx + margin; val y = i / w - sy + margin
            (canvas[y * cw + x] + 0.01 * r.nextGaussian()).toFloat()
        })
    }

    @Test fun sparesStandInForFramesThatMovedTooFar() {
        // 6 kept frames: 2 line up, 4 moved ~150 px (beyond the ±80 px search); 4 spares that line up.
        val offsets = listOf(0 to 0, 3 to -2, 150 to 140, -145 to 150, 155 to -140, -150 to -145, 2 to 2, -3 to 1, 1 to -3, -2 to -2)
        val frames = offsets.mapIndexed { i, (x, y) -> frame(x, y, 500L + i) }
        val measures = frames.map { LuckyImaging.measure(it).value!! }.mapIndexed { i, m -> if (i == 0) m.copy(quality = 1e6f) else m }
        val without = LuckyImaging.combine(frames.take(6), measures.take(6))!!
        // (A frame moved that far can still be matched wrongly by the picture search: reported, not tested here.)
        assertTrue("without spares: used ${without.used}", without.used.size < 6)
        val with = LuckyImaging.combine(frames, measures, spares = 4)!!
        assertEquals("with spares", 6, with.used.size)
        assertEquals(6 - without.used.size, with.fromSpares)
    }

    @Test fun gyroscopeLinesUpFramesTurnedBeyondTheSearch() {
        val turns = listOf(doubleArrayOf(0.0, 0.0), doubleArrayOf(0.006, -0.004), doubleArrayOf(-0.007, 0.003), doubleArrayOf(0.004, 0.007),
            doubleArrayOf(-0.003, -0.008), doubleArrayOf(0.14, 0.01), doubleArrayOf(-0.02, 0.135), doubleArrayOf(0.12, -0.11))
        // Whole-pixel moves: the shift that lines a frame up is the opposite of its move.
        val moves = turns.map { shiftFor(it).let { s -> Math.round(-s.dx).toInt() to Math.round(-s.dy).toInt() } }
        val offsets = moves.map { Shift(-it.first.toDouble(), -it.second.toDouble()) }
        val frames = moves.mapIndexed { i, (x, y) -> frame(x, y, 700L + i) }
        val measures = frames.map { LuckyImaging.measure(it).value!! }.mapIndexed { i, m -> if (i == 0) m.copy(quality = 1e6f) else m }
        val without = LuckyImaging.combine(frames, measures)!!
        assertTrue("without the gyroscope ${without.used.size} of 8", without.used.size < 8)
        val with = LuckyImaging.combine(frames, measures, turns = turns.map { floatArrayOf(it[0].toFloat(), it[1].toFloat()) })!!
        assertEquals("with the gyroscope: used ${with.used} shifts ${with.shifts} model ${with.motion?.g?.toList()} without ${without.used}", 8, with.used.size)
        assertTrue(with.byMotion >= 1)
        for ((k, i) in with.used.withIndex()) {
            assertEquals("frame $i dx", offsets[i].dx, with.shifts[k].dx, 1.0)
            assertEquals("frame $i dy", offsets[i].dy, with.shifts[k].dy, 1.0)
        }
    }
}
