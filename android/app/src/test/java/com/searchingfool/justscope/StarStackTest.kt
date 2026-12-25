// File: android/app/src/test/java/com/searchingfool/justscope/StarStackTest.kt
// Description: Unit tests for long stacks on synthetic skies: stars at random places (no grid, which would let
//              the matcher pair the wrong stars) found to a fraction of a pixel; a turned and shifted starfield
//              lined up within 0.1 degree and 0.5 px, also chained over several frames; fewer than 8 stars
//              falls back to picture alignment (or "as taken" on a flat frame); a black noisy frame is refused
//              by the correlation check; 10 unmatched frames in a row stop the stack; running mean (in linear
//              light, as the iPhone) and lighten. Skies are built as linear light, then encoded to 8-bit sRGB as a
//              camera delivers them (LumaImage inputs are linear values directly).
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

class StarStackTest {
    private val w = 360; private val h = 280

    private data class TrueStar(val x: Double, val y: Double, val peak: Double)

    private fun sky(count: Int, seed: Long): List<TrueStar> {
        val r = Random(seed)
        return List(count) { TrueStar(20 + r.nextDouble() * (w - 40), 20 + r.nextDouble() * (h - 40), 0.25 + r.nextDouble() * 0.6) }
    }

    /** Stars (Gaussian, sigma 1.2 px) placed by [t] onto a 0.05 sky with noise. */
    private fun render(stars: List<TrueStar>, t: Affine, seed: Long, noise: Double = 0.004): FloatArray {
        val g = FloatArray(w * h) { 0.05f }
        for (s in stars) {
            val x = t.applyX(s.x, s.y); val y = t.applyY(s.x, s.y)
            for (yy in (y - 6).toInt()..(y + 6).toInt()) for (xx in (x - 6).toInt()..(x + 6).toInt()) {
                if (xx !in 0 until w || yy !in 0 until h) continue
                val dx = xx + 0.5 - x; val dy = yy + 0.5 - y
                g[yy * w + xx] += (s.peak * exp(-(dx * dx + dy * dy) / (2 * 1.2 * 1.2))).toFloat()
            }
        }
        val r = Random(seed)
        return FloatArray(w * h) { (g[it] + noise * r.nextGaussian()).toFloat().coerceIn(0f, 1f) }
    }

    /** Grey ARGB of a linear-light picture: each value encoded to its 8-bit sRGB level, as a camera delivers it. */
    private fun argb(g: FloatArray) = IntArray(g.size) {
        val v = LinearLight.toLevel(g[it])
        (0xFF shl 24) or (v shl 16) or (v shl 8) or v
    }

    /** Turn [deg] about the picture centre, then shift. */
    private fun turn(deg: Double, dx: Double, dy: Double): Affine {
        val cx = w / 2.0; val cy = h / 2.0
        return Affine.translation(-cx, -cy).then(Affine.rotation(Math.toRadians(deg))).then(Affine.translation(cx + dx, cy + dy))
    }

    @Test fun detectFindsStarsToAFractionOfAPixel() {
        val truth = sky(25, 1)
        val found = StarField.detect(LumaImage(w, h, render(truth, Affine.IDENTITY, 2)))
        assertTrue("found ${found.size}", found.size >= 22)
        var close = 0
        for (s in found) {
            val t = truth.minByOrNull { (it.x - s.x) * (it.x - s.x) + (it.y - s.y) * (it.y - s.y) }!!
            if (kotlin.math.hypot(t.x - s.x, t.y - s.y) < 0.25) close++
        }
        assertTrue("$close of ${found.size} within 0.25 px", close >= found.size - 2)
        // Brightest first, at most 40.
        assertTrue(found.zipWithNext().all { (a, b) -> a.flux >= b.flux })
        assertTrue(StarField.detect(LumaImage(w, h, render(sky(80, 3), Affine.IDENTITY, 4))).size <= StarField.MAX_STARS)
    }

    @Test fun matchRecoversTurnAndShift() {
        val truth = sky(30, 5)
        val a = StarField.detect(LumaImage(w, h, render(truth, Affine.IDENTITY, 6)))
        val move = turn(0.6, 7.3, -4.6)
        val b = StarField.detect(LumaImage(w, h, render(truth, move, 7)))
        val m = StarField.match(b, a)
        assertNotNull(m); m!!
        assertTrue(m.matched >= 15)
        // The fit takes the moved frame back onto the first: the inverse of the move.
        val back = move.inverse()
        assertEquals(back.rotationDegrees, m.transform.rotationDegrees, 0.1)
        for ((x, y) in listOf(50.0 to 40.0, 300.0 to 240.0, 180.0 to 140.0)) {
            assertEquals(back.applyX(x, y), m.transform.applyX(x, y), 0.5)
            assertEquals(back.applyY(x, y), m.transform.applyY(x, y), 0.5)
        }
        assertTrue("rms ${m.rms}", m.rms < 0.3)
    }

    @Test fun longStackChainsFrameToFrameOnStars() {
        val truth = sky(30, 9)
        val stack = LongStack()
        val moves = listOf(Affine.IDENTITY, turn(0.3, 2.0, 1.5), turn(0.6, 4.1, 2.9), turn(0.9, 6.0, 4.4))
        for ((i, mv) in moves.withIndex()) stack.add(argb(render(truth, mv, 20L + i)), w, h, i + 1)
        assertEquals(LongStack.Alignment.STARS, stack.alignment)
        assertEquals(4, stack.combined); assertEquals(0, stack.skippedInARow)
        val back = moves.last().inverse()
        assertEquals(back.rotationDegrees, stack.chain.rotationDegrees, 0.1)
        assertEquals(back.applyX(60.0, 50.0), stack.chain.applyX(60.0, 50.0), 0.5)
        assertEquals(back.applyY(60.0, 50.0), stack.chain.applyY(60.0, 50.0), 0.5)
        // Every combined frame kept the sky's brightness.
        assertEquals(4, stack.frameMeans.size)
        val (img, mean) = stack.result()!!
        assertEquals(w * h, img.size)
        assertEquals(stack.frameMeans.average(), mean, 0.01)
    }

    @Test fun unmatchedFramesStopTheStack() {
        val stack = LongStack()
        stack.add(argb(render(sky(30, 11), Affine.IDENTITY, 12)), w, h, 1)
        assertEquals(LongStack.Alignment.STARS, stack.alignment)
        val empty = argb(render(emptyList(), Affine.IDENTITY, 13))
        for (i in 2..10) { stack.add(empty, w, h, i); assertFalse(stack.shouldStop) }
        val line = stack.add(empty, w, h, 11)
        assertTrue(line, line.contains("too few matched"))
        assertTrue(stack.shouldStop)
        assertTrue(stack.stopText().startsWith("stars left the view (10 frames"))
        assertEquals(1, stack.combined)
        assertTrue(stack.add(argb(FloatArray(10)), 5, 2, 12).contains("size differs"))
    }

    /** A night scene: soft blobs at random places (not periodic), a few too few stars to align on. */
    private fun scene(sx: Double, sy: Double, seed: Long): FloatArray {
        val r = Random(99)
        val n = 500
        val bx = DoubleArray(n) { -30 + r.nextDouble() * (w + 60) }; val by = DoubleArray(n) { -30 + r.nextDouble() * (h + 60) }
        val bs = DoubleArray(n) { 2 + r.nextDouble() * 6 }; val ba = DoubleArray(n) { r.nextDouble() * 0.25 }
        val noise = Random(seed)
        return FloatArray(w * h) { i ->
            val x = i % w + 0.5 - sx; val y = i / w + 0.5 - sy
            var v = 0.1
            for (k in 0 until n) {
                val dx = x - bx[k]; val dy = y - by[k]
                if (dx * dx + dy * dy > 16 * bs[k] * bs[k]) continue
                v += ba[k] * exp(-(dx * dx + dy * dy) / (2 * bs[k] * bs[k]))
            }
            (v + 0.005 * noise.nextGaussian()).toFloat().coerceIn(0f, 1f)
        }
    }

    @Test fun fewStarsFallsBackToPicture() {
        val first = scene(0.0, 0.0, 1)
        val moved = scene(5.6, -3.2, 2)
        val shift = StarField.pictureShift(LumaImage(w, h, moved), LumaImage(w, h, first))
        assertNotNull(shift); shift!!
        assertEquals(-5.6, shift.dx, 0.5); assertEquals(3.2, shift.dy, 0.5)

        val stack = LongStack()
        stack.add(argb(first), w, h, 1)
        assertEquals(LongStack.Alignment.PICTURE, stack.alignment)
        assertTrue(stack.add(argb(moved), w, h, 2).contains("by picture"))
        assertEquals(-5.6, stack.chain.tx, 0.6); assertEquals(3.2, stack.chain.ty, 0.6)
        assertEquals(LongStack.Alignment.PICTURE, LongStack.alignmentFor(StarField.MIN_STARS_FOR_STAR_ALIGNMENT - 1, 0.05))
        assertEquals(LongStack.Alignment.STARS, LongStack.alignmentFor(StarField.MIN_STARS_FOR_STAR_ALIGNMENT, 0.0))
    }

    @Test fun blackFrameIsNotLinedUpAndFlatFrameIsTakenAsIs() {
        val r = Random(4)
        val a = FloatArray(w * h) { (0.02 + 0.01 * r.nextGaussian()).toFloat().coerceIn(0f, 1f) }
        val b = FloatArray(w * h) { (0.02 + 0.01 * r.nextGaussian()).toFloat().coerceIn(0f, 1f) }
        assertNull(StarField.pictureShift(LumaImage(w, h, b), LumaImage(w, h, a)))
        assertTrue(StarField.detail(LumaImage(w, h, a)) < StarField.MIN_DETAIL)
        val stack = LongStack()
        stack.add(argb(a), w, h, 1)
        assertEquals(LongStack.Alignment.AS_TAKEN, stack.alignment)
        assertEquals("long stack frame 2: combined as taken", stack.add(argb(b), w, h, 2))
        assertEquals(2, stack.combined)
    }

    @Test fun runningMeanAndMax() {
        val mean = RunningMean(3, 1)
        fun px(v: Int) = (0xFF shl 24) or (v shl 16) or (v shl 8) or v
        // Averaged in linear light, as the iPhone: black and white make half the light, level 188 (not 128).
        for (v in listOf(0, 255)) mean.add(intArrayOf(px(v), px(255 - v), px(77)))
        assertEquals(2, mean.count)
        assertEquals(listOf(px(188), px(188), px(77)), mean.toArgb().toList())
        assertEquals(188, LinearLight.toLevel(0.5f))
        assertEquals((1.0 + LinearLight.fromLevel(77)) / 3, mean.meanLuma(), 1e-6)
        // Three frames: the mean of their linear values, encoded back.
        val three = RunningMean(1, 1)
        val frameMeans = listOf(10, 20, 60).map { three.add(intArrayOf(px(it))) }
        assertEquals(LinearLight.fromLevel(20).toDouble(), frameMeans[1], 1e-6)
        val expected = (LinearLight.fromLevel(10) + LinearLight.fromLevel(20) + LinearLight.fromLevel(60)) / 3
        assertEquals(listOf(px(LinearLight.toLevel(expected))), three.toArgb().toList())
        assertEquals(37, LinearLight.toLevel(expected))   // 30 if averaged as 8-bit values
        // A shifted frame lands where its transform says (whole-pixel shift, edges clamped).
        val m2 = RunningMean(4, 1)
        m2.add(intArrayOf(px(0), px(100), px(200), px(250)), Affine.translation(1.0, 0.0))
        assertEquals(listOf(px(0), px(0), px(100), px(200)), m2.toArgb().toList())

        val max = RunningMax(2, 1)
        max.add(intArrayOf(0xFF102030.toInt(), 0xFF000000.toInt()))
        max.add(intArrayOf(0xFF301005.toInt(), 0xFF0000FF.toInt()))
        assertEquals(listOf(0xFF302030.toInt(), 0xFF0000FF.toInt()), max.toArgb().toList())
        assertEquals(listOf(12, 50, 100, 200, 300), LongStack.FRAME_CHOICES)
    }

    @Test fun affineThenAndInverse() {
        val t = turn(12.0, 3.0, -2.0)
        val i = t.inverse()
        val x = 17.0; val y = 91.0
        assertEquals(x, i.applyX(t.applyX(x, y), t.applyY(x, y)), 1e-9)
        assertEquals(y, i.applyY(t.applyX(x, y), t.applyY(x, y)), 1e-9)
        assertTrue(t.then(i).let { kotlin.math.abs(it.a - 1) < 1e-9 && kotlin.math.abs(it.tx) < 1e-9 && kotlin.math.abs(it.ty) < 1e-9 })
        assertEquals(12.0, t.rotationDegrees, 1e-9)
    }
}
