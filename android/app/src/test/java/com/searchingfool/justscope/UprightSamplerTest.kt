// File: android/app/src/test/java/com/searchingfool/justscope/UprightSamplerTest.kt
// Description: UprightSampler gives exactly CameraMath.viewToSensor's coordinates, so peaking, the stats mask and
//              thumbnail, and the trigger grid are bit-identical to the Pair-based versions they replaced (reference
//              copies kept here), on a 1280 x 960 textured frame for all four sensor orientations. Also prints the time
//              per call before and after as a JVM proxy (research item 5; not an assertion: timings vary by machine).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, androidanalysis)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import kotlin.math.abs
import kotlin.math.sin

class UprightSamplerTest {
    private val w = 1280
    private val h = 960
    private val frame = LumaFrame(ByteArray(w * h) { i ->
        val x = i % w; val y = i / w
        (128 + 90 * sin(x * 0.07) * sin(y * 0.05) + (if ((x / 37 + y / 41) % 2 == 0) 30 else -30)).toInt().coerceIn(0, 255).toByte()
    }, w, h, w)

    // ---- reference copies of the Pair-based code this replaced ----
    private fun refSample(f: LumaFrame, nx: Float, ny: Float, o: Int): Int {
        val (sx, sy) = CameraMath.viewToSensor(nx, ny, o)
        return f.at((sx * (f.w - 1)).toInt().coerceIn(0, f.w - 1), (sy * (f.h - 1)).toInt().coerceIn(0, f.h - 1))
    }

    private fun refPeaking(f: LumaFrame, o: Int, x0: Float, y0: Float, x1: Float, y1: Float, cols: Int = 120, rows: Int = 160): BooleanArray {
        val g = FloatArray(cols * rows)
        val dx = (x1 - x0) / cols; val dy = (y1 - y0) / rows
        val spanX = 1f / f.h; val spanY = 1f / f.w; val px = minOf(spanX, spanY)
        val subX = ((dx / (2 * spanX)).toInt()).coerceIn(1, 6); val subY = ((dy / (2 * spanY)).toInt()).coerceIn(1, 6)
        for (r in 0 until rows) for (c in 0 until cols) {
            var best = 0
            for (j in 0 until subY) for (i in 0 until subX) {
                val nx = x0 + (c + (i + 0.5f) / subX) * dx; val ny = y0 + (r + (j + 0.5f) / subY) * dy
                val l = refSample(f, nx - px, ny, o); val rr = refSample(f, nx + px, ny, o)
                val u = refSample(f, nx, ny - px, o); val d = refSample(f, nx, ny + px, o)
                best = maxOf(best, abs(rr - l) + abs(d - u))
            }
            g[r * cols + c] = best.toFloat()
        }
        val sorted = g.sortedArray()
        val threshold = maxOf(sorted[(sorted.size * 0.93).toInt().coerceAtMost(sorted.size - 1)], 40f)
        return BooleanArray(g.size) { g[it] >= threshold }
    }

    private fun refTriggerGrid(f: LumaFrame, o: Int): FloatArray {
        val W = 48; val H = 64; val centre = 0.7f
        val g = FloatArray(W * H)
        val x0 = (1 - centre) / 2; val y0 = (1 - centre) / 2
        for (r in 0 until H) for (c in 0 until W) {
            var sum = 0
            for (j in 0..1) for (i in 0..1) {
                val nx = x0 + centre * (c + (i + 0.5f) / 2) / W; val ny = y0 + centre * (r + (j + 0.5f) / 2) / H
                sum += refSample(f, nx, ny, o)
            }
            g[r * W + c] = sum / 4f / 255f
        }
        return g
    }

    @Test fun sameCoordinatesAsViewToSensor() {
        for (o in listOf(0, 90, 180, 270, -90, 450)) {
            val up = UprightSampler(o)
            for (k in 0..200) {
                val nx = k / 200f; val ny = ((k * 37) % 201) / 200f
                val (sx, sy) = CameraMath.viewToSensor(nx, ny, o)
                assertEquals("x o=$o", sx, up.sensorX(nx, ny), 0f)
                assertEquals("y o=$o", sy, up.sensorY(nx, ny), 0f)
            }
        }
    }

    @Test fun peakingBitIdentical() {
        for (o in listOf(0, 90, 180, 270)) {
            assertArrayEquals("full view o=$o", refPeaking(frame, o, 0f, 0f, 1f, 1f), FrameAnalyzer.peaking(frame, o, 0f, 0f, 1f, 1f).cells)
            assertArrayEquals("loupe o=$o", refPeaking(frame, o, 0.4f, 0.4f, 0.6f, 0.6f), FrameAnalyzer.peaking(frame, o, 0.4f, 0.4f, 0.6f, 0.6f).cells)
        }
    }

    @Test fun statsMaskAndThumbIdentical() {
        val circle = FrameAnalyzer.Circle(0.5, 0.5, 0.4)
        for (o in listOf(0, 90, 180, 270)) {
            val s = FrameAnalyzer.stats(frame, o, circle = circle)
            for (r in 0 until 64) for (c in 0 until 48) {
                val nx = (c + 0.5f) / 48; val ny = (r + 0.5f) / 64
                val v = refSample(frame, nx, ny, o)
                val (sx, sy) = CameraMath.viewToSensor(nx, ny, o)
                val inside = circle.contains(sx, sy, w, h)
                assertEquals(v, s.thumb[r * 48 + c])
                assertEquals(inside && v >= FrameAnalyzer.BLOWN_LEVEL, s.blownMask.get(c, r))
            }
        }
    }

    @Test fun triggerGridIdentical() {
        for (o in listOf(0, 90, 180, 270)) assertArrayEquals(refTriggerGrid(frame, o), SceneMotionDetector.grid(frame, o), 0f)
    }

    /** JVM proxy for the cost per call, before and after (printed; the device numbers come from the profiler). */
    @Test fun printCostBeforeAndAfter() {
        fun timeMs(reps: Int, block: () -> Unit): Double {
            repeat(3) { block() }   // warm up the JIT
            val t0 = System.nanoTime(); repeat(reps) { block() }
            return (System.nanoTime() - t0) / 1e6 / reps
        }
        val o = 90
        val peakOld = timeMs(5) { refPeaking(frame, o, 0f, 0f, 1f, 1f) }
        val peakNew = timeMs(5) { FrameAnalyzer.peaking(frame, o, 0f, 0f, 1f, 1f) }
        val loupeOld = timeMs(5) { refPeaking(frame, o, 0.4f, 0.4f, 0.6f, 0.6f) }
        val loupeNew = timeMs(5) { FrameAnalyzer.peaking(frame, o, 0.4f, 0.4f, 0.6f, 0.6f) }
        val trigOld = timeMs(50) { refTriggerGrid(frame, o) }
        val trigNew = timeMs(50) { SceneMotionDetector.grid(frame, o) }
        println(String.format(java.util.Locale.US,
            "ANALYSIS COST (JVM, 1280x960, ms per call) peaking full %.2f -> %.2f; peaking loupe %.2f -> %.2f; trigger grid %.3f -> %.3f",
            peakOld, peakNew, loupeOld, loupeNew, trigOld, trigNew))
    }
}
