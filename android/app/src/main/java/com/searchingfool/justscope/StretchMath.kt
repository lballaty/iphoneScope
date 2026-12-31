// File: android/app/src/main/java/com/searchingfool/justscope/StretchMath.kt
// Description: Stretch for faint star stacks (E8, Design/Stretch.md), the maths, the same numbers as the iPhone's
//              DigiScope/Review/StretchMath.swift. Pure Kotlin, unit-tested in StretchMathTest.
//              - mtf(m, x): the midtones transfer function of astronomy software (PixInsight's screen transfer
//                function, Siril's autostretch): (m − 1) x / ((2m − 1) x − m); mtf(m, m) = 0.5, mtf(0.5, x) = x.
//              - StretchParams: black point (0…0.5), midtones (0.001…0.999, 0.5 unchanged), white point (black +
//                0.01…1), background flattening (0…1, 0 off); apply(x) = mtf(m, clamp((x − b) / (w − b))).
//              - lut(4096): the curve as a table (the screen and the saved copy use it), within 1/1000 of apply.
//              - auto(histogram): from a 4096-bin luminance histogram: median, MADn = 1.4826 × median |x − med|,
//                black = clamp(med − 2.8 MADn, 0, 0.5), white 1, mid = mtf(0.25, (med − black) / (white − black)):
//                the sky ends at 0.25, the noise floor just above black.
//              - Background: averaged down to 64 cells on the long side, 3 × 3 median twice, 5 × 5 box blur twice,
//                enlarged bilinearly; x' = max(0, x − a (bg − median(bg))) per channel, so the gradient goes and the
//                sky's level stays.
//              - Applied linked: one curve for R, G and B (star colours keep their ratios).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

data class StretchParams(val black: Double = 0.0, val mid: Double = 0.5, val white: Double = 1.0, val flatten: Double = 0.0) {
    /** Within the ranges: black 0…0.5, white black + 0.01…1, mid 0.001…0.999, flatten 0…1. */
    fun clamped(): StretchParams {
        val b = black.coerceIn(0.0, 0.5)
        return StretchParams(b, mid.coerceIn(0.001, 0.999), white.coerceIn(b + 0.01, 1.0), flatten.coerceIn(0.0, 1.0))
    }

    val isNeutral get() = clamped() == NEUTRAL

    /** The curve at [x] (0…1), after flattening. */
    fun apply(x: Double): Double {
        val c = clamped()
        val n = ((x - c.black) / (c.white - c.black)).coerceIn(0.0, 1.0)
        return StretchMath.mtf(c.mid, n)
    }

    /** "b 0.031 m 0.087 w 1 flat 0.5" (the log and the copy's setup record). */
    val text: String get() {
        val c = clamped()
        return "b ${StretchMath.num(c.black)} m ${StretchMath.num(c.mid)} w ${StretchMath.num(c.white)} flat ${StretchMath.num(c.flatten)}"
    }

    companion object { val NEUTRAL = StretchParams() }
}

object StretchMath {
    const val LUT_SIZE = 4096
    const val HISTOGRAM_BINS = 4096
    /** The copy Auto measures: at most this many pixels on the long side. */
    const val AUTO_LONG_SIDE = 1024
    const val SHADOWS_CLIP = -2.8
    const val TARGET_BACKGROUND = 0.25
    const val MAD_TO_SIGMA = 1.4826
    /** The background map's cells on the picture's long side. */
    const val GRID_LONG = 64

    /** Up to 3 decimals, trailing zeros dropped, dot decimal: 0.031, 0.5, 1. */
    fun num(v: Double): String {
        val s = String.format(Locale.US, "%.3f", v).trimEnd('0').trimEnd('.')
        return if (s == "-0") "0" else s
    }

    fun mtf(m: Double, x: Double): Double {
        if (x <= 0.0) return 0.0
        if (x >= 1.0) return 1.0
        if (x == m) return 0.5
        return (m - 1) * x / ((2 * m - 1) * x - m)
    }

    /** The curve as a table of [size] values for inputs 0…1 (entry i is input i / (size − 1)). */
    fun lut(p: StretchParams, size: Int = LUT_SIZE): FloatArray = FloatArray(size) { p.apply(it / (size - 1.0)).toFloat() }

    /** Looks [x] (0…1) up in [lut] with linear interpolation. */
    fun lookup(lut: FloatArray, x: Double): Double {
        val f = x.coerceIn(0.0, 1.0) * (lut.size - 1)
        val i = f.toInt().coerceAtMost(lut.size - 2)
        val t = f - i
        return lut[i] * (1 - t) + lut[i + 1] * t
    }

    // ---- Auto (histogram) ----

    /** Luminance 0…1 of a sample triple (the file's own values). */
    fun luminance(r: Double, g: Double, b: Double) = 0.2126 * r + 0.7152 * g + 0.0722 * b

    /** A 4096-bin histogram of the luminance of [rgb] (R G B floats 0…1 per pixel). */
    fun histogram(rgb: FloatArray): IntArray {
        val hist = IntArray(HISTOGRAM_BINS)
        var i = 0
        while (i + 2 < rgb.size) {
            val l = luminance(rgb[i].toDouble(), rgb[i + 1].toDouble(), rgb[i + 2].toDouble())
            hist[(l.coerceIn(0.0, 1.0) * (HISTOGRAM_BINS - 1)).roundToInt()]++
            i += 3
        }
        return hist
    }

    /** The value (0…1, bin centre) below which [fraction] of the histogram lies. */
    fun percentile(hist: IntArray, fraction: Double): Double {
        val total = hist.sumOf { it.toLong() }
        if (total == 0L) return 0.0
        val target = fraction * total
        var acc = 0L
        for (i in hist.indices) {
            acc += hist[i]
            if (acc >= target) return i / (hist.size - 1.0)
        }
        return 1.0
    }

    /** The histogram's median and normalised MAD (1.4826 × median |x − med|). */
    fun medianMad(hist: IntArray): Pair<Double, Double> {
        val med = percentile(hist, 0.5)
        val n = hist.size
        val dev = IntArray(n)
        for (i in hist.indices) {
            val d = abs(i / (n - 1.0) - med)
            dev[(d * (n - 1)).roundToInt().coerceIn(0, n - 1)] += hist[i]
        }
        return med to MAD_TO_SIGMA * percentile(dev, 0.5)
    }

    /** Auto from a histogram: [flatten] is kept as it is (Auto measures after flattening). */
    fun auto(hist: IntArray, flatten: Double = 0.0): StretchParams {
        val (med, madN) = medianMad(hist)
        val black = if (madN <= 0.0) 0.0 else (med + SHADOWS_CLIP * madN).coerceIn(0.0, 0.5)
        val white = 1.0
        val x = ((med - black) / (white - black)).coerceIn(0.0, 1.0)
        val mid = mtf(TARGET_BACKGROUND, x).coerceIn(0.001, 0.999)
        return StretchParams(black, mid, white, flatten).clamped()
    }

    fun autoLine(ref: String, hist: IntArray, p: StretchParams): String {
        val (med, madN) = medianMad(hist)
        return String.format(Locale.US, "stretch auto %s: median %.4f MADn %.4f -> black %s mid %s white %s",
            ref, med, madN, num(p.black), num(p.mid), num(p.white))
    }

    // ---- Background ----

    /** A background map: [gw] x [gh] cells, 3 floats (R G B) each. */
    class Background(val gw: Int, val gh: Int, val cells: FloatArray, val median: FloatArray) {
        /** The map at picture pixel ([x], [y]) of a [w] x [h] picture, channel [c] (bilinear between cell centres). */
        fun at(x: Int, y: Int, w: Int, h: Int, c: Int): Float {
            val fx = ((x + 0.5) * gw / w - 0.5).coerceIn(0.0, gw - 1.0)
            val fy = ((y + 0.5) * gh / h - 0.5).coerceIn(0.0, gh - 1.0)
            val x0 = fx.toInt(); val y0 = fy.toInt()
            val x1 = min(gw - 1, x0 + 1); val y1 = min(gh - 1, y0 + 1)
            val tx = (fx - x0).toFloat(); val ty = (fy - y0).toFloat()
            fun v(cx: Int, cy: Int) = cells[(cy * gw + cx) * 3 + c]
            val top = v(x0, y0) * (1 - tx) + v(x1, y0) * tx
            val bottom = v(x0, y1) * (1 - tx) + v(x1, y1) * tx
            return top * (1 - ty) + bottom * ty
        }
    }

    /** The background of [rgb] ([w] x [h], R G B floats 0…1): averaged to 64 cells on the long side, median, blur. */
    fun background(rgb: FloatArray, w: Int, h: Int): Background {
        val scale = GRID_LONG.toDouble() / max(w, h)
        val gw = max(1, (w * scale).roundToInt()); val gh = max(1, (h * scale).roundToInt())
        val sum = DoubleArray(gw * gh * 3); val count = IntArray(gw * gh)
        for (y in 0 until h) {
            val cy = min(gh - 1, y * gh / h)
            for (x in 0 until w) {
                val cx = min(gw - 1, x * gw / w)
                val c = cy * gw + cx; val i = (y * w + x) * 3
                sum[c * 3] += rgb[i].toDouble(); sum[c * 3 + 1] += rgb[i + 1].toDouble(); sum[c * 3 + 2] += rgb[i + 2].toDouble()
                count[c]++
            }
        }
        var cells = FloatArray(gw * gh * 3) { (sum[it] / max(1, count[it / 3])).toFloat() }
        repeat(2) { cells = median3(cells, gw, gh) }
        repeat(2) { cells = box5(cells, gw, gh) }
        val med = FloatArray(3) { c -> FloatArray(gw * gh) { cells[it * 3 + c] }.sorted()[gw * gh / 2] }
        return Background(gw, gh, cells, med)
    }

    private fun median3(a: FloatArray, w: Int, h: Int): FloatArray {
        val out = FloatArray(a.size); val win = FloatArray(9)
        for (y in 0 until h) for (x in 0 until w) for (c in 0 until 3) {
            var n = 0
            for (j in -1..1) for (i in -1..1) {
                val xx = (x + i).coerceIn(0, w - 1); val yy = (y + j).coerceIn(0, h - 1)
                win[n++] = a[(yy * w + xx) * 3 + c]
            }
            win.sort(0, n)
            out[(y * w + x) * 3 + c] = win[n / 2]
        }
        return out
    }

    private fun box5(a: FloatArray, w: Int, h: Int): FloatArray {
        val out = FloatArray(a.size)
        for (y in 0 until h) for (x in 0 until w) for (c in 0 until 3) {
            var s = 0f
            for (j in -2..2) for (i in -2..2) {
                val xx = (x + i).coerceIn(0, w - 1); val yy = (y + j).coerceIn(0, h - 1)
                s += a[(yy * w + xx) * 3 + c]
            }
            out[(y * w + x) * 3 + c] = s / 25f
        }
        return out
    }

    /** Flattening in place: x' = max(0, x − a (bg − median(bg))) per channel. */
    fun flatten(rgb: FloatArray, w: Int, h: Int, amount: Double, bg: Background = background(rgb, w, h)) {
        if (amount <= 0.0) return
        val a = amount.toFloat()
        for (y in 0 until h) for (x in 0 until w) for (c in 0 until 3) {
            val i = (y * w + x) * 3 + c
            rgb[i] = max(0f, rgb[i] - a * (bg.at(x, y, w, h, c) - bg.median[c]))
        }
    }

    /** The whole stretch in place: flattening (when on), then the curve through its table, linked across R, G, B. */
    fun applyAll(rgb: FloatArray, w: Int, h: Int, p: StretchParams, bg: Background? = null) {
        val c = p.clamped()
        if (c.flatten > 0.0) flatten(rgb, w, h, c.flatten, bg ?: background(rgb, w, h))
        val table = lut(c)
        for (i in rgb.indices) rgb[i] = lookup(table, rgb[i].toDouble()).toFloat()
    }

    /** ARGB (8-bit, the file's encoded values) to R G B floats 0…1. */
    fun fromArgb(argb: IntArray): FloatArray {
        val out = FloatArray(argb.size * 3)
        for (k in argb.indices) {
            val p = argb[k]
            out[k * 3] = ((p shr 16) and 255) / 255f; out[k * 3 + 1] = ((p shr 8) and 255) / 255f; out[k * 3 + 2] = (p and 255) / 255f
        }
        return out
    }

    /** 16-bit samples (Tiff16, R G B) to floats 0…1. */
    fun from16(rgb16: ShortArray): FloatArray = FloatArray(rgb16.size) { (rgb16[it].toInt() and 0xFFFF) / 65535f }

    /** R G B floats 0…1 to ARGB, rounded to 8 bits. */
    fun toArgb(rgb: FloatArray): IntArray = IntArray(rgb.size / 3) { k ->
        fun ch(v: Float) = (v.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
        (0xFF shl 24) or (ch(rgb[k * 3]) shl 16) or (ch(rgb[k * 3 + 1]) shl 8) or ch(rgb[k * 3 + 2])
    }

    // ---- Whole pictures without a float copy (a 12 MP photo stays one pixel array) ----

    /** A copy at most [long] px on the long side (nearest), as R G B floats: what Auto and the background map measure. */
    fun smallFromArgb(argb: IntArray, w: Int, h: Int, long: Int = AUTO_LONG_SIDE): Triple<FloatArray, Int, Int> {
        val s = min(1.0, long.toDouble() / max(w, h))
        val sw = max(1, (w * s).roundToInt()); val sh = max(1, (h * s).roundToInt())
        return Triple(fromArgb(LiveCompositeRules.sample(argb, w, h, sw, sh)), sw, sh)
    }

    fun smallFrom16(rgb16: ShortArray, w: Int, h: Int, long: Int = AUTO_LONG_SIDE): Triple<FloatArray, Int, Int> {
        val s = min(1.0, long.toDouble() / max(w, h))
        val sw = max(1, (w * s).roundToInt()); val sh = max(1, (h * s).roundToInt())
        val out = FloatArray(sw * sh * 3)
        for (y in 0 until sh) {
            val sy = min(h - 1, ((y + 0.5) * h / sh).toInt())
            for (x in 0 until sw) {
                val sx = min(w - 1, ((x + 0.5) * w / sw).toInt())
                for (c in 0 until 3) out[(y * sw + x) * 3 + c] = (rgb16[(sy * w + sx) * 3 + c].toInt() and 0xFFFF) / 65535f
            }
        }
        return Triple(out, sw, sh)
    }

    /** The background map for a picture, made from its small copy (cells and median as background(); used at any size). */
    fun backgroundOf(small: Triple<FloatArray, Int, Int>): Background = background(small.first, small.second, small.third)

    /** The stretch of one sample (0…1) at pixel ([x], [y]) of a [w] x [h] picture, channel [c]. */
    private fun one(v: Float, x: Int, y: Int, w: Int, h: Int, c: Int, a: Float, bg: Background?, table: FloatArray): Int {
        val f = if (bg != null && a > 0f) max(0f, v - a * (bg.at(x, y, w, h, c) - bg.median[c])) else v
        return (lookup(table, f.toDouble()) * 255.0 + 0.5).toInt().coerceIn(0, 255)
    }

    /** Stretches an ARGB picture in place ([bg] needed when flattening is on). Same maths as applyAll. */
    fun applyArgb(argb: IntArray, w: Int, h: Int, p: StretchParams, bg: Background?) {
        val c = p.clamped(); val table = lut(c); val a = c.flatten.toFloat()
        for (y in 0 until h) for (x in 0 until w) {
            val i = y * w + x; val q = argb[i]
            argb[i] = (q and (0xFF shl 24)) or
                (one(((q shr 16) and 255) / 255f, x, y, w, h, 0, a, bg, table) shl 16) or
                (one(((q shr 8) and 255) / 255f, x, y, w, h, 1, a, bg, table) shl 8) or
                one((q and 255) / 255f, x, y, w, h, 2, a, bg, table)
        }
    }

    /** Stretches 16-bit R G B samples (the TIFF) into a new ARGB picture. */
    fun apply16(rgb16: ShortArray, w: Int, h: Int, p: StretchParams, bg: Background?): IntArray {
        val c = p.clamped(); val table = lut(c); val a = c.flatten.toFloat()
        return IntArray(w * h) { i ->
            val x = i % w; val y = i / w
            fun s(ch: Int) = one((rgb16[i * 3 + ch].toInt() and 0xFFFF) / 65535f, x, y, w, h, ch, a, bg, table)
            (0xFF shl 24) or (s(0) shl 16) or (s(1) shl 8) or s(2)
        }
    }

    /** The justScope XMP namespace (as Captions.xmp writes it). */
    private const val NS = "https" + "://github.com/lballaty/iphoneScope/ns/1.0/"

    /** [xmp] with a justscope:stretch field = [text] (the copy's setup record); null when it cannot be added. */
    fun xmpWithStretch(xmp: String?, text: String): String? {
        val esc = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        if (xmp == null) return Captions.xmp(null, null, listOf("stretch" to text))
        val cleaned = xmp.replace(Regex("<justscope:stretch[^>]*>.*?</justscope:stretch>", RegexOption.DOT_MATCHES_ALL), "")
        val at = cleaned.indexOf("</rdf:Description>")
        if (at < 0) return null
        val ns = if (cleaned.contains("xmlns:justscope=")) "" else " xmlns:justscope=\"$NS\""
        return cleaned.substring(0, at) + "<justscope:stretch$ns>$esc</justscope:stretch>" + cleaned.substring(at)
    }

    /** The source line's key: "16-bit TIFF" or "photo 8-bit" (the log). */
    fun sourceName(tiff: Boolean) = if (tiff) "16-bit TIFF" else "photo 8-bit"

    /** The copy's name: the original's base name with "-stretch" (and a number when taken). */
    fun copyName(original: String, taken: (String) -> Boolean = { false }): String {
        val dot = original.lastIndexOf('.')
        val base = if (dot > 0) original.substring(0, dot) else original
        var name = "$base-stretch.jpg"
        var n = 2
        while (taken(name)) name = "$base-stretch-${n++}.jpg"
        return name
    }

    /** The sibling 16-bit TIFF names looked for beside [original] ("IMG_1.jpg" -> IMG_1.tif, IMG_1.tiff). */
    fun tiffNames(original: String): List<String> {
        val dot = original.lastIndexOf('.')
        val base = if (dot > 0) original.substring(0, dot) else original
        // The Stack's 16-bit TIFF (StackTiff.kt, E7) is "<stack name>_16bit.tif"; a same-name TIFF is accepted too.
        return listOf("${base}_16bit.tif", "${base}_16bit.tiff", "$base.tif", "$base.tiff", "$base.TIF", "$base.TIFF")
    }

    /**
     * Is Stretch offered for a photo, from its XMP fields (ReviewMetadata.fields)? Yes for the iPhone's mode Stack,
     * LongStack, StarTrails, and the Android setup record's long stack / Long exposure / star trails / Stack.
     */
    fun offered(fields: Map<String, String>): Boolean {
        if (fields["mode"] in setOf("Stack", "LongStack", "StarTrails")) return true
        val setup = fields["setup"] ?: return false
        val o = try { org.json.JSONObject(setup) } catch (e: Exception) { return false }
        if (o.optBoolean("starTrails", false)) return true
        val record = o.optString("record", "")
        if (record.startsWith("justScope Long stack") || record.startsWith("justScope Long exposure") || record.startsWith("justScope Star trails")) return true
        return o.optJSONObject("settings")?.optString("shootMode") == "STACK"
    }
}
