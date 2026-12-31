// File: android/app/src/test/java/com/searchingfool/justscope/StretchMathTest.kt
// Description: Stretch's maths (E8, Design/Stretch.md), the same numbers as the Mac's Tools/ReviewMeasurements/StretchCheck:
//              MTF identities and monotonicity, black/white mapping, Auto on a synthetic sky (median 0.05, noise
//              0.005) putting the stretched median at 0.25 ± 0.01, flattening removing ≥ 90 % of a linear gradient
//              while keeping a star's peak within 5 %, the table within 1/1000 of the formula, the parameter text,
//              the copy's name, the sibling TIFF names, and when Stretch is offered.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class StretchMathTest {
    @Test fun mtfIdentities() {
        for (m in listOf(0.01, 0.1, 0.25, 0.5, 0.8, 0.99)) {
            assertEquals(0.5, StretchMath.mtf(m, m), 1e-12)
            assertEquals(0.0, StretchMath.mtf(m, 0.0), 0.0)
            assertEquals(1.0, StretchMath.mtf(m, 1.0), 0.0)
            var last = -1.0
            for (i in 0..1000) {
                val v = StretchMath.mtf(m, i / 1000.0)
                assertTrue("m $m not monotonic at $i", v >= last)
                last = v
            }
        }
        for (i in 0..100) assertEquals(i / 100.0, StretchMath.mtf(0.5, i / 100.0), 1e-12)
        // A smaller midtone brightens the faint part.
        assertTrue(StretchMath.mtf(0.1, 0.05) > 0.05)
    }

    @Test fun blackAndWhitePoints() {
        val p = StretchParams(black = 0.1, mid = 0.5, white = 0.6)
        assertEquals(0.0, p.apply(0.05), 1e-12)
        assertEquals(0.0, p.apply(0.1), 1e-12)
        assertEquals(0.5, p.apply(0.35), 1e-12)
        assertEquals(1.0, p.apply(0.6), 1e-12)
        assertEquals(1.0, p.apply(0.9), 1e-12)
    }

    @Test fun clamping() {
        val c = StretchParams(black = 0.7, mid = 0.0, white = 0.2, flatten = 3.0).clamped()
        assertEquals(0.5, c.black, 0.0); assertEquals(0.001, c.mid, 0.0); assertEquals(0.51, c.white, 1e-12); assertEquals(1.0, c.flatten, 0.0)
        assertTrue(StretchParams().isNeutral)
    }

    @Test fun lutWithinAThousandth() {
        val p = StretchParams(0.031, 0.087, 1.0)
        val lut = StretchMath.lut(p)
        assertEquals(4096, lut.size)
        var worst = 0.0
        for (i in 0..10000) {
            val x = i / 10000.0
            worst = maxOf(worst, abs(StretchMath.lookup(lut, x) - p.apply(x)))
        }
        assertTrue("worst $worst", worst < 0.001)
    }

    /** A sky of median 0.05 with Gaussian noise 0.005 (seeded), a few stars. */
    private fun sky(w: Int, h: Int, gradient: Double = 0.0): FloatArray {
        val r = java.util.Random(42)
        val rgb = FloatArray(w * h * 3)
        for (y in 0 until h) for (x in 0 until w) {
            val v = (0.05 + gradient * (x / (w - 1.0) - 0.5) + 0.005 * r.nextGaussian()).toFloat()
            for (c in 0 until 3) rgb[(y * w + x) * 3 + c] = v
        }
        return rgb
    }

    @Test fun autoPutsTheSkyAtAQuarter() {
        val w = 400; val h = 300
        val rgb = sky(w, h)
        val hist = StretchMath.histogram(rgb)
        val p = StretchMath.auto(hist)
        val (med, madN) = StretchMath.medianMad(hist)
        assertEquals(0.05, med, 0.001)
        assertEquals(0.005, madN, 0.001)
        assertEquals(1.0, p.white, 0.0)
        assertEquals(0.05 - 2.8 * 0.005, p.black, 0.003)
        StretchMath.applyAll(rgb, w, h, p)
        val after = StretchMath.percentile(StretchMath.histogram(rgb), 0.5)
        assertEquals(0.25, after, 0.01)
        assertTrue(StretchMath.autoLine("#1", hist, p).startsWith("stretch auto #1: median 0.05"))
    }

    @Test fun autoOnAFlatPicture() {
        val rgb = FloatArray(100 * 3) { 0.3f }
        val p = StretchMath.auto(StretchMath.histogram(rgb))
        assertEquals(0.0, p.black, 0.0)
        assertEquals(StretchMath.mtf(0.25, 0.3), p.mid, 0.001)
    }

    @Test fun flatteningRemovesAGradientAndKeepsAStar() {
        val w = 640; val h = 480
        val rgb = sky(w, h, gradient = 0.04)
        // A star: 5 x 5 px, peak 0.8.
        val sx = 200; val sy = 240
        for (j in -2..2) for (i in -2..2) for (c in 0 until 3) rgb[((sy + j) * w + sx + i) * 3 + c] = 0.8f
        fun colMean(x0: Int, x1: Int): Double {
            var s = 0.0; var n = 0
            for (y in 0 until h) for (x in x0 until x1) { s += rgb[(y * w + x) * 3]; n++ }
            return s / n
        }
        val before = colMean(w - 40, w) - colMean(0, 40)
        StretchMath.flatten(rgb, w, h, 1.0)
        val after = colMean(w - 40, w) - colMean(0, 40)
        assertTrue("gradient $before -> $after", abs(after) <= 0.1 * abs(before))
        val peak = rgb[(sy * w + sx) * 3]
        // The star stands on the sky: its height above the sky is kept within 5 %.
        val skyHere = 0.05 + 0.04 * (sx / (w - 1.0) - 0.5)
        assertEquals(0.8 - skyHere, peak - 0.05, 0.05 * (0.8 - skyHere))
    }

    @Test fun paramsText() {
        assertEquals("b 0.031 m 0.087 w 1 flat 0.5", StretchParams(0.031, 0.087, 1.0, 0.5).text)
        assertEquals("b 0 m 0.5 w 1 flat 0", StretchParams().text)
    }

    @Test fun copyAndTiffNames() {
        assertEquals("IMG_0001-stretch.jpg", StretchMath.copyName("IMG_0001.jpg"))
        assertEquals("IMG_0001-stretch-2.jpg", StretchMath.copyName("IMG_0001.jpg") { it == "IMG_0001-stretch.jpg" })
        assertTrue(StretchMath.tiffNames("Stack_3.jpg").containsAll(listOf("Stack_3.tif", "Stack_3.tiff")))
        assertEquals("Stack_3_16bit.tif", StretchMath.tiffNames("Stack_3.jpg").first())
    }

    @Test fun offeredForStacksOnly() {
        assertTrue(StretchMath.offered(mapOf("mode" to "LongStack")))
        assertTrue(StretchMath.offered(mapOf("mode" to "StarTrails")))
        assertTrue(StretchMath.offered(mapOf("mode" to "Stack")))
        assertFalse(StretchMath.offered(mapOf("mode" to "Single")))
        assertFalse(StretchMath.offered(emptyMap()))
        assertTrue(StretchMath.offered(mapOf("setup" to """{"record":"justScope Long stack 40 of 50 frames","settings":{"shootMode":"STACK"}}""")))
        assertTrue(StretchMath.offered(mapOf("setup" to """{"record":"justScope Long exposure 8 s: 8 of 8 frames","settings":{"shootMode":"SINGLE"}}""")))
        assertTrue(StretchMath.offered(mapOf("setup" to """{"starTrails":true,"settings":{"shootMode":"SINGLE"}}""")))
        assertTrue(StretchMath.offered(mapOf("setup" to """{"settings":{"shootMode":"STACK"}}""")))
        assertFalse(StretchMath.offered(mapOf("setup" to """{"settings":{"shootMode":"SINGLE"}}""")))
    }

    @Test fun wholePictureMatchesTheFloatPath() {
        val w = 300; val h = 200
        val r = java.util.Random(7)
        val argb = IntArray(w * h) { i ->
            val v = (20 + 30 * (i % w) / w + r.nextInt(6)).coerceIn(0, 255)
            (0xFF shl 24) or (v shl 16) or ((v + 3) shl 8) or (v + 1)
        }
        val p = StretchParams(0.05, 0.1, 0.9, 0.7)
        val small = StretchMath.smallFromArgb(argb, w, h)
        val bg = StretchMath.backgroundOf(small)
        val floats = StretchMath.fromArgb(argb)
        StretchMath.applyAll(floats, w, h, p, bg)
        val expected = StretchMath.toArgb(floats)
        val got = argb.copyOf().also { StretchMath.applyArgb(it, w, h, p, bg) }
        var worst = 0
        for (i in got.indices) for (sh in intArrayOf(0, 8, 16)) worst = maxOf(worst, abs(((got[i] shr sh) and 255) - ((expected[i] shr sh) and 255)))
        assertTrue("worst $worst levels", worst <= 1)
        // The TIFF path: 16-bit samples of the same picture give the same result.
        val rgb16 = ShortArray(w * h * 3) { k -> (((argb[k / 3] shr (16 - 8 * (k % 3))) and 255) * 257).toShort() }
        val from16 = StretchMath.apply16(rgb16, w, h, p, bg)
        for (i in got.indices) assertTrue(abs((from16[i] and 255) - (got[i] and 255)) <= 1)
        assertEquals(small.second, StretchMath.smallFrom16(rgb16, w, h).second)
    }

    @Test fun xmpGetsTheStretchField() {
        val android = Captions.xmp("cap", """{"mode":"x"}""")
        val withField = StretchMath.xmpWithStretch(android, "b 0.031 m 0.087 w 1 flat 0")!!
        assertEquals("b 0.031 m 0.087 w 1 flat 0", ReviewMetadata.fields(withField)["stretch"])
        assertEquals("""{"mode":"x"}""", ReviewMetadata.fields(withField)["setup"])
        // Again on the copy: one field, the new value.
        val again = StretchMath.xmpWithStretch(withField, "b 0 m 0.5 w 1 flat 0")!!
        assertEquals(1, Regex("justscope:stretch>").findAll(again).count() / 2 + 0)
        assertEquals("b 0 m 0.5 w 1 flat 0", ReviewMetadata.fields(again)["stretch"])
        // An XMP without the justScope namespace (from elsewhere) gets it declared on the field.
        val other = "<x:xmpmeta><rdf:RDF><rdf:Description rdf:about=\"\"><dc:x>1</dc:x></rdf:Description></rdf:RDF></x:xmpmeta>"
        assertTrue(StretchMath.xmpWithStretch(other, "b 0 m 0.5 w 1 flat 0")!!.contains("<justscope:stretch xmlns:justscope="))
        assertEquals("b 0 m 0.5 w 1 flat 0", ReviewMetadata.fields(StretchMath.xmpWithStretch(null, "b 0 m 0.5 w 1 flat 0"))["stretch"])
    }

    @Test fun sixteenBitAndArgbRoundTrip() {
        val f = StretchMath.from16(shortArrayOf(0, 32768.toShort(), 65535.toShort()))
        assertEquals(0f, f[0], 0f); assertEquals(0.5f, f[1], 0.001f); assertEquals(1f, f[2], 0f)
        val argb = intArrayOf((0xFF shl 24) or (10 shl 16) or (128 shl 8) or 255)
        assertEquals(argb.toList(), StretchMath.toArgb(StretchMath.fromArgb(argb)).toList())
    }
}
