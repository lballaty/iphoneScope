// File: android/app/src/test/java/com/searchingfool/justscope/LuckyImagingTest.kt
// Description: Unit tests for Lucky imaging on synthetic frames: a banded "planet" disc whose detail is random
//              soft blobs (not a repeating pattern, which would alias in the alignment search), blurred by
//              different amounts, with noise and random sub-pixel shifts. Checks that the score ranks sharp above
//              blurred, that combining recovers each frame's shift within 0.5 px (centroid path and the
//              Moon-close-up search path), that the average has less noise than one frame and keeps the
//              brightness, plus the selector, keep counts, run bookkeeping, time limit and record text.
//              Brightness is linear light (as the iPhone measures): the luma frames are built as linear values,
//              their colour copies encoded to 8-bit sRGB as a camera delivers them, and compared after decoding.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//              record text "Lucky (whole picture)"; no Lucky text, record or target label names a celestial body

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.exp
import kotlin.math.roundToInt
import kotlin.math.sqrt

class LuckyImagingTest {
    /** Soft blobs at random places: a non-periodic texture. */
    private class Blobs(seed: Long, count: Int, val xMin: Double, val xMax: Double, val yMin: Double, val yMax: Double) {
        private val bx: DoubleArray; private val by: DoubleArray; private val bs: DoubleArray; private val ba: DoubleArray
        init {
            val r = Random(seed)
            bx = DoubleArray(count) { xMin + r.nextDouble() * (xMax - xMin) }
            by = DoubleArray(count) { yMin + r.nextDouble() * (yMax - yMin) }
            bs = DoubleArray(count) { 1.5 + r.nextDouble() * 4.5 }
            ba = DoubleArray(count) { (r.nextDouble() - 0.5) * 0.3 }
        }
        fun at(x: Double, y: Double): Double {
            var s = 0.0
            for (i in bx.indices) {
                val dx = x - bx[i]; val dy = y - by[i]; val lim = 4 * bs[i]
                if (dx > lim || dx < -lim || dy > lim || dy < -lim) continue
                s += ba[i] * exp(-(dx * dx + dy * dy) / (2 * bs[i] * bs[i]))
            }
            return s
        }
    }

    private val size = 240
    private val radius = 50.0
    private val planetTexture = Blobs(11, 60, -radius, radius, -radius, radius)

    /** The planet centred at (size/2 + sx, size/2 + sy): soft-edged disc 0.55 bright with blob detail on 0.05 sky. */
    private fun planet(sx: Double, sy: Double): FloatArray {
        val c = size / 2.0
        return FloatArray(size * size) { i ->
            val x = i % size + 0.5 - c - sx; val y = i / size + 0.5 - c - sy
            val d = sqrt(x * x + y * y)
            val inside = ((radius + 1 - d) / 2).coerceIn(0.0, 1.0)
            (0.05 + inside * (0.5 + planetTexture.at(x, y))).toFloat()
        }
    }

    private fun boxBlur(g: FloatArray, w: Int, h: Int, r: Int): FloatArray {
        if (r <= 0) return g
        val t = FloatArray(w * h); val o = FloatArray(w * h)
        for (y in 0 until h) for (x in 0 until w) {
            var s = 0f; var n = 0
            for (k in -r..r) { val xx = x + k; if (xx in 0 until w) { s += g[y * w + xx]; n++ } }
            t[y * w + x] = s / n
        }
        for (y in 0 until h) for (x in 0 until w) {
            var s = 0f; var n = 0
            for (k in -r..r) { val yy = y + k; if (yy in 0 until h) { s += t[yy * w + x]; n++ } }
            o[y * w + x] = s / n
        }
        return o
    }

    private fun noisy(g: FloatArray, sigma: Double, seed: Long): FloatArray {
        val r = Random(seed)
        return FloatArray(g.size) { (g[it] + sigma * r.nextGaussian()).toFloat().coerceIn(0f, 1f) }
    }

    /** Grey ARGB of a linear-light picture: each value encoded to its 8-bit sRGB level, as a camera delivers it. */
    private fun argb(g: FloatArray) = IntArray(g.size) {
        val v = LinearLight.toLevel(g[it])
        (0xFF shl 24) or (v shl 16) or (v shl 8) or v
    }

    @Test fun measureRanksSharpAboveBlurred() {
        val clean = planet(0.0, 0.0)
        val q = listOf(0, 2, 4).map { b ->
            val m = LuckyImaging.measure(LumaImage(size, size, noisy(boxBlur(clean, size, size, b), 0.01, 5L + b))).value
            assertNotNull(m); m!!
        }
        assertTrue("sharp ${q[0].quality} > blur 2 ${q[1].quality}", q[0].quality > q[1].quality)
        assertTrue("blur 2 ${q[1].quality} > blur 4 ${q[2].quality}", q[1].quality > q[2].quality)
        assertEquals(size / 2.0, q[0].centreX, 1.0); assertEquals(size / 2.0, q[0].centreY, 1.0)
        assertFalse(q[0].filled)
        assertEquals(2 * radius, q[0].objectSide, 8.0)
    }

    @Test fun emptyFrameIsTooDark() {
        val o = LuckyImaging.measure(LumaImage(size, size, noisy(FloatArray(size * size) { 0.02f }, 0.003, 3)))
        assertNull(o.value); assertEquals(LuckyImaging.MeasureFailure.TOO_DARK, o.failure)
        assertEquals(LuckyImaging.MeasureFailure.UNREADABLE, LuckyImaging.measure(LumaImage(8, 8, FloatArray(64))).failure)
    }

    @Test fun combineRecoversShiftsAndAveragingLowersNoise() {
        val r = Random(21)
        val n = 8
        val sx = DoubleArray(n) { if (it == 0) 0.0 else (r.nextDouble() - 0.5) * 12 }
        val sy = DoubleArray(n) { if (it == 0) 0.0 else (r.nextDouble() - 0.5) * 12 }
        val blur = IntArray(n) { if (it == 0) 0 else 1 }
        val luma = (0 until n).map { LumaImage(size, size, noisy(boxBlur(planet(sx[it], sy[it]), size, size, blur[it]), 0.03, 100L + it)) }
        val measures = luma.map { LuckyImaging.measure(it).value!! }
        val result = LuckyImaging.combine(luma, measures)!!
        assertEquals(0, result.reference)
        assertEquals(n, result.used.size); assertTrue(result.rejected.isEmpty())
        for ((k, i) in result.used.withIndex()) {
            // Frame i's content sits at +s_i; moving it by s_ref - s_i puts it on the reference.
            assertEquals("frame $i dx", sx[0] - sx[i], result.shifts[k].dx, 0.5)
            assertEquals("frame $i dy", sy[0] - sy[i], result.shifts[k].dy, 0.5)
        }
        // Average of the colour frames: closer to the clean (slightly blurred) planet than one frame is.
        val colour = luma.map { argb(it.v) }
        val stack = LuckyImaging.average(colour, size, size, result)
        val clean = boxBlur(planet(0.0, 0.0), size, size, 1)
        fun rms(img: IntArray): Double {
            var s = 0.0; var c = 0
            for (y in 70 until 170) for (x in 70 until 170) { val d = LinearLight.fromLevel(img[y * size + x] and 255) - clean[y * size + x]; s += d * d; c++ }
            return sqrt(s / c)
        }
        val single = rms(colour[1].let { f -> IntArray(f.size) { i -> val x = i % size; val y = i / size
            // frame 1 sampled where the reference content is (nearest pixel) for a fair single-frame error
            f[(y - (sy[0] - sy[1]).roundToInt()).coerceIn(0, size - 1) * size + (x - (sx[0] - sx[1]).roundToInt()).coerceIn(0, size - 1)] } })
        val stacked = rms(stack)
        assertTrue("stack rms $stacked < half of single $single", stacked < single * 0.6)
        val (b, f) = LuckyImaging.brightnessCheck(stack, colour, size, size, result)!!
        assertTrue("brightness stack $b frames $f", LuckyImaging.brightnessOk(b, f))
    }

    @Test fun filledFrameIsAlignedBySearch() {
        val w = 300; val h = 260
        val moon = Blobs(77, 900, -40.0, w + 40.0, -40.0, h + 40.0)
        fun frame(sx: Double, sy: Double, seed: Long) = LumaImage(w, h, noisy(FloatArray(w * h) { i ->
            (0.45 + moon.at(i % w + 0.5 - sx, i / w + 0.5 - sy)).toFloat() }, 0.01, seed))
        val shifts = listOf(0.0 to 0.0, 9.4 to -6.2, -11.7 to 3.3, 2.6 to 10.8)
        val frames = shifts.mapIndexed { i, (x, y) -> frame(x, y, 300L + i) }
        val measures = frames.map { LuckyImaging.measure(it).value!! }
        assertTrue(measures.all { it.filled })
        // Make frame 0 the reference whatever the noise says.
        val m = measures.mapIndexed { i, mm -> if (i == 0) mm.copy(quality = 1e6f) else mm }
        val result = LuckyImaging.combine(frames, m)!!
        assertEquals(4, result.used.size)
        for ((k, i) in result.used.withIndex()) {
            assertEquals("frame $i dx", shifts[0].first - shifts[i].first, result.shifts[k].dx, 0.5)
            assertEquals("frame $i dy", shifts[0].second - shifts[i].second, result.shifts[k].dy, 0.5)
        }
    }

    @Test fun selectorKeepsBestWhileStreaming() {
        val s = LuckyImaging.Selector<String>(3)
        assertNull(s.offer("a", 1f)); assertNull(s.offer("b", 5f)); assertNull(s.offer("c", 3f))
        assertFalse(s.wouldKeep(0.5f)); assertTrue(s.wouldKeep(2f))
        assertEquals("d", s.offer("d", 0.5f))      // not kept: handed back
        assertEquals("a", s.offer("e", 4f))        // pushes out the worst
        assertEquals(listOf("b", "e", "c"), s.best); assertEquals(listOf(5f, 4f, 3f), s.qualities)
        assertEquals(5, s.offered)
    }

    @Test fun keepCountsAndLimits() {
        assertEquals(20, LuckyImaging.keepCount(200, LuckyImaging.Target.MOON.keepFraction))
        assertEquals(20, LuckyImaging.keepCount(400, LuckyImaging.Target.PLANET.keepFraction))
        assertEquals(3, LuckyImaging.keepCount(20, 0.05)); assertEquals(2, LuckyImaging.keepCount(2, 0.05))
        assertEquals(0, LuckyImaging.keepCount(0, 0.1))
        assertEquals(200 / 30.0 * 2 + 10, LuckyImaging.timeLimitSeconds(200), 1e-9)
        assertEquals(400 / 30.0 * 2 + 10, LuckyImaging.timeLimitSeconds(400), 1e-9)
    }

    @Test fun runCopiesOnlyKeptFramesAndStops() {
        val run = LuckyImaging.Run<Int>(LuckyImaging.Target.PLANET, frames = 6, keep = 2)
        val dark = LumaImage(64, 64, FloatArray(64 * 64) { 0.01f })
        var copies = 0
        val blurs = listOf(3, 0, 2, 1, 4)
        val small = 120
        fun disc(b: Int): LumaImage {
            val c = small / 2.0
            val g = FloatArray(small * small) { i -> val x = i % small + 0.5 - c; val y = i / small + 0.5 - c
                val inside = ((25 - sqrt(x * x + y * y)) / 2).coerceIn(0.0, 1.0)
                (0.05 + inside * (0.5 + planetTexture.at(x * 2, y * 2))).toFloat() }
            return LumaImage(small, small, boxBlur(g, small, small, b))
        }
        for ((i, b) in blurs.withIndex()) assertFalse(run.offer(disc(b)) { copies++; i })
        assertTrue(copies < blurs.size)                    // later, worse frames were not copied
        assertTrue(run.offer(dark) { copies++; -1 })       // 6th frame: run complete
        assertEquals("all frames taken", run.stopReason)
        assertEquals(listOf(1, 3), run.kept.map { it.first })  // the two sharpest
        assertEquals(5, run.measured); assertEquals(1, run.unmeasured[LuckyImaging.MeasureFailure.TOO_DARK.text])
        assertFalse(run.offer(disc(0)) { -2 })             // after the end nothing changes
        assertEquals(6, run.received)
    }

    @Test fun recordText() {
        val r = LuckyImaging.Record(LuckyImaging.Target.MOON, 20, 200, 1.0 / 250, 640f, 2.0, 0.8123f, "Moon", 0)
        assertEquals("justScope Lucky (whole picture): best 20 of 200 frames, 1/250 s, ISO 640, zoom 2.0x, focus 0.812, configuration Moon", r.text)
        assertEquals("justScope Lucky (small bright object): best 20 of 400 frames, ISO 50, zoom 1.0x, focus auto",
            r.copy(target = LuckyImaging.Target.PLANET, scored = 400, exposureSeconds = 0.0, iso = 50f, zoom = 1.0,
                lensPosition = null, configuration = null).text)
    }

    /**
     * E30 (operator 2026-12-29, "I didn't shoot the moon though"): the photo's record, the setup record's target and
     * every Lucky text shown (target names, notes, saved messages) name no celestial body, in English and Czech; the
     * target names are Whole picture / Small bright object (Celý obraz / Malý jasný objekt). The hints say what each is
     * for and may name the Moon and a planet as examples.
     */
    @Test fun luckyTextsNameNoCelestialBody() {
        val body = Regex("moon|planet|měsíc|planet[ay]", RegexOption.IGNORE_CASE)
        for (t in LuckyImaging.Target.entries) {
            val text = LuckyImaging.Record(t, 20, 200, 1.0 / 250, 640f, 2.0, null, null, 0).text
            assertFalse("record: $text", body.containsMatchIn(text))
            assertFalse("setup record target: ${t.label}", body.containsMatchIn(t.label))
        }
        fun strings(path: String): Map<String, String> {
            val doc = javax.xml.parsers.DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(java.io.File(path))
            val nodes = doc.getElementsByTagName("string")
            return (0 until nodes.length).associate { nodes.item(it).attributes.getNamedItem("name").nodeValue to nodes.item(it).textContent }
        }
        for (lang in listOf("values", "values-cs")) {
            val all = strings("src/main/res/$lang/strings.xml") + strings("src/main/res/$lang/strings_camera_extras.xml")
            val lucky = all.filterKeys { it.startsWith("lucky_") && !it.startsWith("lucky_hint_") }
            assertTrue("$lang: Lucky texts found", lucky.size >= 8)
            lucky.forEach { (k, v) -> assertFalse("$lang $k names a celestial body: $v", body.containsMatchIn(v)) }
        }
        assertEquals("Whole picture", strings("src/main/res/values/strings.xml")["lucky_moon"])
        assertEquals("Small bright object", strings("src/main/res/values/strings.xml")["lucky_planet"])
        assertEquals("Celý obraz", strings("src/main/res/values-cs/strings.xml")["lucky_moon"])
        assertEquals("Malý jasný objekt", strings("src/main/res/values-cs/strings.xml")["lucky_planet"])
    }

    @Test fun nv21LumaAndWindow() {
        val w = 4; val h = 2; val stride = 6
        val nv = ByteArray(stride * h + w * h / 2) { (it * 40).toByte() }
        val l = AstroPixels.fromNv21(nv, w, h, stride)
        // Each Y value made linear (row 1 starts at the stride: 6 x 40 = 240).
        assertEquals(0f, l[0, 0], 0f); assertEquals(LinearLight.fromLevel(240), l[0, 1], 1e-6f)
        assertEquals(LinearLight.toLinear(80 / 255.0).toFloat(), l[2, 0], 1e-6f)
        val r = LuckyImaging.windowRect(10.0, 990.0, 1000, 1000)
        assertEquals(PixelRect(0, 1000 - 256, 256, 256), r)
        assertEquals(PixelRect(372, 372, 256, 256), LuckyImaging.windowRect(500.0, 500.0, 1000, 1000, margin = 5))
        assertEquals(PixelRect(5, 5, 256, 256), LuckyImaging.windowRect(0.0, 0.0, 1000, 1000, margin = 5))
        assertEquals(PixelRect(0, 0, 100, 100), LuckyImaging.windowRect(50.0, 50.0, 100, 120).copy(y = 0))
    }
}
