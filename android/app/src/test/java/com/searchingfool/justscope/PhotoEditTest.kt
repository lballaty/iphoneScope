// File: android/app/src/test/java/com/searchingfool/justscope/PhotoEditTest.kt
// Description: Unit tests for the review photo edits: neutral edits leave the pixels untouched (and the tone pass
//              round-trips every 8-bit value), +1 EV doubles and -1 EV halves the linear value, crop picks the
//              right pixels, straighten turns anticlockwise and fills the frame, colour fringe moves red inward
//              and leaves green, white balance warms/cools and tints, noise reduction calms grain but keeps an
//              edge, sharpening overshoots an edge but leaves a flat area, haze clears a veil, the pipeline order
//              (vignette refers to the original centre, before crop), the clamped ranges, the preview size, and
//              the JSON round trip (including iPhone-style data and other formats).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.abs
import kotlin.math.sqrt

class PhotoEditTest {
    private fun rgb(r: Int, g: Int, b: Int) = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
    private fun grey(v: Int) = rgb(v, v, v)
    private fun red(p: Int) = (p shr 16) and 255
    private fun green(p: Int) = (p shr 8) and 255
    private fun blue(p: Int) = p and 255
    private fun lin(v: Int) = SrgbCurve.DECODE8[v]

    /** Non-periodic random colour picture, channel values in [lo, hi]. */
    private fun noisePicture(w: Int, h: Int, seed: Long, lo: Int = 10, hi: Int = 180): IntArray {
        val r = Random(seed)
        return IntArray(w * h) { rgb(lo + r.nextInt(hi - lo + 1), lo + r.nextInt(hi - lo + 1), lo + r.nextInt(hi - lo + 1)) }
    }

    @Test fun neutralLeavesPixelsUnchanged() {
        val src = noisePicture(31, 17, 1, 0, 255)
        val px = src.copyOf()
        val out = PhotoEditPipeline.apply(px, 31, 17, PhotoEdits())
        assertSame(px, out.px)
        assertArrayEquals(src, out.px)
        // The tone pass itself round-trips every 8-bit value through linear light.
        for (v in 0..255) assertEquals(v, SrgbCurve.encode8(SrgbCurve.DECODE8[v]))
        val px2 = src.copyOf()
        PhotoEditPipeline.toneInPlace(px2, 31, 17, PhotoEdits())
        assertArrayEquals(src, px2)
    }

    @Test fun exposureDoublesAndHalvesLinearValue() {
        val src = noisePicture(23, 19, 2, 20, 180)
        val up = PhotoEditPipeline.apply(src.copyOf(), 23, 19, PhotoEdits(exposureEV = 1.0)).px
        val down = PhotoEditPipeline.apply(src.copyOf(), 23, 19, PhotoEdits(exposureEV = -1.0)).px
        for (i in src.indices) {
            for (ch in intArrayOf(16, 8, 0)) {
                val v = (src[i] shr ch) and 255
                val u = (up[i] shr ch) and 255
                val d = (down[i] shr ch) and 255
                if (2 * lin(v) < 1f) assertEquals("+1 EV at $v -> $u", 2 * lin(v), lin(u), 0.006f * 2 * lin(v) + 0.002f)
                assertEquals("-1 EV at $v -> $d", lin(v) / 2, lin(d), 0.01f * lin(v) + 0.002f)
            }
        }
    }

    @Test fun cropPicksTheRightPixels() {
        val w = 10; val h = 8
        val src = IntArray(w * h) { (0xFF shl 24) or it }
        val out = PhotoEditPipeline.apply(src.copyOf(), w, h, PhotoEdits(crop = PhotoEdits.CropRect(0.2, 0.25, 0.5, 0.5)))
        assertEquals(5, out.w); assertEquals(4, out.h)
        for (y in 0 until 4) for (x in 0 until 5) assertEquals(src[(y + 2) * w + x + 2], out.px[y * 5 + x])
        // 0.3 x 10 is 3.0000000000000004 in floating point: still 3 pixels, not 4.
        assertArrayEquals(intArrayOf(3, 0, 10, 8), PhotoEditPipeline.cropPixels(PhotoEdits.CropRect(0.3, 0.0, 0.7, 1.0), w, h))
        // Margins as the editor's sliders, and the 5 % minimum.
        assertEquals(PhotoEdits.CropRect(0.1, 0.2, 0.7, 0.5), PhotoEdits.CropRect.fromMargins(0.1, 0.2, 0.2, 0.3))
        assertEquals(0.05, PhotoEdits.CropRect(0.99, 0.0, 0.0, 1.0).clamped().width, 1e-12)
        assertEquals(0.95, PhotoEdits.CropRect(0.99, 0.0, 0.0, 1.0).clamped().x, 1e-12)
    }

    @Test fun straightenTurnsAnticlockwiseAndFills() {
        assertEquals(Math.sqrt(2.0), PhotoEditPipeline.straightenFillScale(100, 100, 45.0), 1e-9)
        assertEquals(1.0, PhotoEditPipeline.straightenFillScale(400, 300, 0.0), 1e-12)
        val w = 121; val h = 101
        val src = IntArray(w * h) { grey(40) }
        // Bright dot 30 px right of the centre.
        val cx = w / 2; val cy = h / 2
        for (dy in -1..1) for (dx in -1..1) src[(cy + dy) * w + cx + 30 + dx] = grey(250)
        val deg = 10.0
        val out = PhotoEditPipeline.apply(src.copyOf(), w, h, PhotoEdits(straightenDegrees = deg))
        assertEquals(w, out.w); assertEquals(h, out.h)
        // Brightness-weighted centre of the dot.
        var sw = 0.0; var sx = 0.0; var sy = 0.0
        for (i in out.px.indices) {
            val wt = (green(out.px[i]) - 40).coerceAtLeast(0).toDouble()
            sw += wt; sx += wt * (i % w + 0.5); sy += wt * (i / w + 0.5)
        }
        val s = PhotoEditPipeline.straightenFillScale(w, h, deg)
        val a = Math.toRadians(deg)
        // Turned anticlockwise on screen: a point to the right of the centre moves up (smaller y).
        val dot = cx + 0.5 + 30 - w / 2.0
        val ex = w / 2.0 + s * dot * Math.cos(a); val ey = h / 2.0 + (cy + 0.5 - h / 2.0) * s - s * dot * Math.sin(a)
        assertEquals(ex, sx / sw, 0.5)
        assertEquals(ey, sy / sw, 0.5)
        assertTrue("dot moved up", sy / sw < cy - 3)
        // Fills the frame: every corner shows picture (the flat 40), nothing outside it.
        for (i in intArrayOf(0, w - 1, (h - 1) * w, w * h - 1)) assertEquals(40, green(out.px[i]))
    }

    @Test fun colourFringeMovesRedInwardKeepsGreen() {
        val w = 301; val h = 41
        val src = IntArray(w * h) { grey(30) }
        // A white column 100 px right of the centre (x = 250).
        for (y in 0 until h) src[y * w + 250] = grey(230)
        val out = PhotoEditPipeline.apply(src.copyOf(), w, h, PhotoEdits(colourFringe = 10.0)).px
        val row = 20 * w
        fun peak(ch: (Int) -> Int) = (0 until w).maxByOrNull { ch(out[row + it]) }!!
        // Red scaled by 0.99 about the centre (150.5): 250.5 -> 249.5; blue by 1.01: 250.5 -> 251.5.
        assertEquals(249, peak(::red))
        assertEquals(250, peak(::green))
        assertEquals(251, peak(::blue))
        assertEquals(230, green(out[row + 250]))
    }

    @Test fun whiteBalanceWarmsCoolsAndTints() {
        val px = IntArray(16) { grey(128) }
        val warm = PhotoEditPipeline.apply(px.copyOf(), 4, 4, PhotoEdits(temperatureShift = 2000.0)).px[5]
        val cool = PhotoEditPipeline.apply(px.copyOf(), 4, 4, PhotoEdits(temperatureShift = -2000.0)).px[5]
        val magenta = PhotoEditPipeline.apply(px.copyOf(), 4, 4, PhotoEdits(tint = 60.0)).px[5]
        assertTrue("warmer: ${red(warm)} ${blue(warm)}", red(warm) > blue(warm) + 10)
        assertTrue("cooler: ${red(cool)} ${blue(cool)}", blue(cool) > red(cool) + 10)
        assertTrue("magenta: less green", green(magenta) < red(magenta) - 5 && green(magenta) < blue(magenta) - 5)
        // Brightness of white is kept.
        val g = PhotoEditPipeline.whiteBalanceGains(2500.0, 30.0)
        assertEquals(1f, 0.2126f * g[0] + 0.7152f * g[1] + 0.0722f * g[2], 1e-5f)
    }

    private fun std(px: IntArray, w: Int, x0: Int, x1: Int, y0: Int, y1: Int): Double {
        val v = mutableListOf<Double>()
        for (y in y0 until y1) for (x in x0 until x1) v.add(green(px[y * w + x]).toDouble())
        val m = v.average()
        return sqrt(v.sumOf { (it - m) * (it - m) } / v.size)
    }

    @Test fun noiseReductionCalmsGrainKeepsEdge() {
        val w = 40; val h = 20
        val r = Random(9)
        val src = IntArray(w * h) { i -> grey((if (i % w < 20) 90 else 200) + r.nextInt(7) - 3) }
        val out = PhotoEditPipeline.apply(src.copyOf(), w, h, PhotoEdits(noiseReduction = 0.05)).px
        assertTrue("grain reduced", std(out, w, 2, 17, 2, 18) < 0.7 * std(src, w, 2, 17, 2, 18))
        for (y in 0 until h) {
            assertTrue("edge kept (dark side)", abs(green(out[y * w + 19]) - 90) <= 4)
            assertTrue("edge kept (bright side)", abs(green(out[y * w + 20]) - 200) <= 4)
        }
    }

    @Test fun sharpeningOvershootsEdgeLeavesFlat() {
        val w = 40; val h = 10
        val src = IntArray(w * h) { i -> grey(if (i % w < 20) 60 else 180) }
        val out = PhotoEditPipeline.apply(src.copyOf(), w, h, PhotoEdits(sharpening = 1.0)).px
        assertTrue("dark side darker", green(out[5 * w + 19]) < 55)
        assertTrue("bright side brighter", green(out[5 * w + 20]) > 185)
        assertEquals("flat far from the edge", 60, green(out[5 * w + 2]))
        assertEquals("flat far from the edge", 180, green(out[5 * w + 37]))
    }

    @Test fun hazeClearsVeil() {
        val w = 30; val h = 10
        val r = Random(4)
        val src = IntArray(w * h) { grey(70 + r.nextInt(120)) }
        val out = PhotoEditPipeline.apply(src.copyOf(), w, h, PhotoEdits(haze = HazeLevel.HIGH)).px
        assertTrue("darkest goes near black", out.minOf { green(it) } < 20)
    }

    @Test fun vignetteRefersToOriginalCentreBeforeCrop() {
        val w = 40; val h = 30
        val src = IntArray(w * h) { grey(64) }
        val out = PhotoEditPipeline.apply(src.copyOf(), w, h,
            PhotoEdits(vignetteCorrection = 1.0, crop = PhotoEdits.CropRect(0.0, 0.0, 0.5, 0.5)))
        assertEquals(20, out.w); assertEquals(15, out.h)
        // Top-left of the crop is the original corner: about x2 in linear light. Bottom-right is the original centre: x1.
        val corner = lin(green(out.px[0])) / lin(64)
        val centre = lin(green(out.px[out.w * out.h - 1])) / lin(64)
        assertEquals(1.94, corner.toDouble(), 0.05)
        assertEquals(1.0, centre.toDouble(), 0.02)
    }

    @Test fun rangesAreClamped() {
        val e = PhotoEdits(straightenDegrees = 90.0, exposureEV = -9.0, temperatureShift = 1e6, tint = Double.NaN,
            vignetteCorrection = 3.0, colourFringe = -40.0, sharpening = 5.0, noiseReduction = 1.0).clamped()
        assertEquals(PhotoEdits(straightenDegrees = 45.0, exposureEV = -3.0, temperatureShift = 3000.0, tint = 0.0,
            vignetteCorrection = 1.0, colourFringe = -10.0, sharpening = 2.0, noiseReduction = 0.2), e)
        assertEquals("no edits", PhotoEdits().summary)
        assertEquals("exposure 1 EV, haze Low", PhotoEdits(exposureEV = 1.0, haze = HazeLevel.LOW).summary)
        assertEquals("white balance -1.5e+03 K tint 0", PhotoEdits(temperatureShift = -1500.0).summary)
    }

    @Test fun previewIsDownscaledAndKeepsBrightness() {
        val w = 3200; val h = 1000
        val src = IntArray(w * h) { grey(100) }
        val p = PhotoEditPipeline.preview(src, w, h, PhotoEdits(exposureEV = 1.0))
        assertEquals(1600, p.w); assertEquals(500, p.h)
        assertEquals(grey(100), src[0])
        assertEquals(2 * lin(100), lin(green(p.px[1234])), 0.01f)
    }

    @Test fun jsonRoundTrip() {
        val e = PhotoEdits(PhotoEdits.CropRect(0.1, 0.15, 0.6, 0.7), -12.5, 1.25, -1500.0, 33.0, 0.4, -2.5, 1.2, 0.035, HazeLevel.HIGH)
        val json = e.toJson()
        assertEquals(e, PhotoEdits.fromJson(json))
        assertEquals(PhotoEdits.NONE, PhotoEdits.fromJson(PhotoEdits.NONE.toJson()))
        // The iPhone's adjustment data has no format fields; missing fields are neutral.
        assertEquals(PhotoEdits(exposureEV = 0.5, haze = HazeLevel.LOW), PhotoEdits.fromJson("""{"exposureEV":0.5,"haze":"Low"}"""))
        assertNull(PhotoEdits.fromJson("""{"format":"something.else","exposureEV":1}"""))
        assertNull(PhotoEdits.fromJson("""{"formatVersion":"2"}"""))
        assertNull(PhotoEdits.fromJson("not json"))
        assertEquals("IMG_0001.jpg.edit.json", PhotoEdits.sidecarName("IMG_0001.jpg"))
    }
}
