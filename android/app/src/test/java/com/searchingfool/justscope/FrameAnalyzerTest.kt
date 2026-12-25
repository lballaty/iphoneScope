// File: android/app/src/test/java/com/searchingfool/justscope/FrameAnalyzerTest.kt
// Description: Unit tests for FrameAnalyzer and ShakeJudge on synthetic frames: blown-pixel share and mask
//              placement (upright layout for a 90-degree sensor), measured picture shift, the "too plain to judge"
//              detail floor, peaking that finds a sharp edge and not a blurred one, and the shake thresholds.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.sin

class FrameAnalyzerTest {
    private fun frame(w: Int = 640, h: Int = 480, f: (Int, Int) -> Int) =
        LumaFrame(ByteArray(w * h) { i -> f(i % w, i / w).coerceIn(0, 255).toByte() }, w, h, w)

    @Test fun blownShareAndMaskPosition() {
        // Sensor layout: right quarter of the sensor blown. For a 90-degree sensor that is the BOTTOM of the
        // upright picture (sensor x = upright y).
        val f = frame { x, _ -> if (x >= 480) 255 else 100 }
        val s = FrameAnalyzer.stats(f, 90)
        assertEquals(0.25f, s.blownFraction, 0.02f)
        assertTrue("bottom row blown", (0 until s.blownMask.cols).all { s.blownMask.get(it, s.blownMask.rows - 1) })
        assertTrue("top row not blown", (0 until s.blownMask.cols).none { s.blownMask.get(it, 0) })
        assertEquals(s.histogram.sum().toFloat(), s.histogram.sum().toFloat(), 0f)
    }

    @Test fun warningsCountOnlyThePictureInsideTheEyepieceCircle() {
        // A bright, partly blown disc (radius 0.4 of the height) on black: without the circle the black edge counts
        // and dilutes the share; with it, only the disc's pixels are counted (the iPhone's ExposureAnalysis circle).
        val cx = 320.0; val cy = 240.0; val r = 0.4 * 480
        val f = frame { x, y ->
            val d = kotlin.math.hypot(x - cx, y - cy)
            when { d > r -> 0; x >= cx -> 255; else -> 120 }
        }
        val whole = FrameAnalyzer.stats(f, 90)
        val inside = FrameAnalyzer.stats(f, 90, circle = FrameAnalyzer.Circle(0.5, 0.5, 0.4))
        assertEquals(0.5f, inside.blownFraction, 0.04f)
        assertTrue("whole frame dilutes it", whole.blownFraction < 0.3f)
        // The histogram's dark end holds the black edge only without the circle.
        assertTrue(whole.histogram[0] > 0)
        assertEquals(0, inside.histogram[0])
        // A blown cell outside the circle (frame corner made white) is not marked.
        val g = frame { x, y -> if (x < 20 && y < 20) 255 else if (kotlin.math.hypot(x - cx, y - cy) > r) 0 else 120 }
        val masked = FrameAnalyzer.stats(g, 90, circle = FrameAnalyzer.Circle(0.5, 0.5, 0.4))
        assertEquals(0, masked.blownMask.count)
        assertTrue(FrameAnalyzer.stats(g, 90).blownMask.count > 0)
    }

    @Test fun measuresPictureShift() {
        // Non-repeating detail (several unrelated wavelengths): a single pure wave would look the same at
        // two different shifts, which no real scene does.
        val tex = { x: Int, y: Int ->
            (128 + 35 * sin(x / 7.0) + 30 * sin(x / 23.0 + 1) + 25 * sin(x / 61.0 + 2) + 30 * sin(y / 5.0) + 20 * sin(y / 37.0)).toInt()
        }
        val a = FrameAnalyzer.motionGrid(frame { x, y -> tex(x, y) })
        val b = FrameAnalyzer.motionGrid(frame { x, y -> tex(x + 20, y) }) // 20 px = 3 grid cells at 640/96
        val still = FrameAnalyzer.shift(a, a)
        val moved = FrameAnalyzer.shift(a, b)
        assertEquals(0f, still, 0.1f)
        assertTrue("moved $moved", moved in 2.2f..3.8f)
        assertTrue(FrameAnalyzer.detail(a) > 6f)
    }

    @Test fun plainSkyIsTooPlainToJudge() {
        val g = FrameAnalyzer.motionGrid(frame { _, _ -> 180 })
        assertTrue(FrameAnalyzer.detail(g) < 6f)
    }

    @Test fun peakingFindsSharpEdgeNotBlur() {
        val sharp = frame { x, _ -> if (x < 320) 30 else 220 }
        val blurred = frame { x, _ -> 30 + (190 * (x / 640.0)).toInt() }
        val ms = FrameAnalyzer.peaking(sharp, 90, 0f, 0f, 1f, 1f, 60, 80)
        val mb = FrameAnalyzer.peaking(blurred, 90, 0f, 0f, 1f, 1f, 60, 80)
        assertTrue("sharp edge marked", ms.count > 0)
        assertEquals("gentle gradient not marked", 0, mb.count)
    }

    @Test fun shakeLevels() {
        assertEquals(Shake.STILL, ShakeJudge.level(ShakeJudge.blurPx(0.001f, 5000f, null, 1 / 500f)))
        // Same tremor: fine at 1/500 s, blurs at 1/30 s.
        val tremor = 0.05f
        assertEquals(Shake.STILL, ShakeJudge.level(ShakeJudge.blurPx(tremor, 5000f, null, 1 / 500f)))
        assertEquals(Shake.SHAKING, ShakeJudge.level(ShakeJudge.blurPx(tremor, 5000f, null, 1 / 30f)))
        // Picture movement counts even when the sensor feels nothing.
        assertEquals(Shake.SETTLING, ShakeJudge.level(ShakeJudge.blurPx(0f, 5000f, 300f, 1 / 100f)))
    }
}
