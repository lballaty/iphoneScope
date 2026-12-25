// File: android/app/src/main/java/com/searchingfool/justscope/PhotoEdit.kt
// Description: Non-destructive photo edits for justScope Android's review screen (port of the iPhone app's
//              Review/PhotoEditPipeline.swift, with ReviewEditView.swift and ReviewRenderer.swift for the meaning
//              of each control, branch release/build6).
//              - PhotoEdits: one photo's edit settings (crop, straighten ±45°, exposure ±3 EV, temperature shift
//                ±3000 K, tint ±100, scope vignette 0..1, colour fringe ±10 ‰, sharpening 0..2, noise reduction
//                0..0.2, haze Off/Low/High), with JSON in the iPhone's field names. The JSON is meant to be stored
//                next to the original (sidecarName) so an edit can be reopened from the original or reverted by
//                deleting it; a different format identifier or version is not reopened.
//              - PhotoEditPipeline: the pixels, in the iPhone's order: colour fringe → vignette → noise reduction →
//                exposure → white balance → haze → straighten → crop → sharpening. Optical corrections first (they
//                refer to the lens centre), then tone and colour, then geometry, then sharpening at the output size.
//                Works on ARGB IntArrays (gamma-encoded sRGB, as Bitmap.getPixels gives). Light maths (fringe,
//                vignette, exposure, white balance, straighten, sharpening) is done in linear light, like Core
//                Image's linear working space; haze reuses PictureAdjust (the Android camera's own haze filter, as
//                the iPhone reuses its camera HazeFilter) on gamma-encoded values.
//              Memory (12 MP photo = 48 MB ARGB): fringe, tone and sharpening are in place with small row rings
//              (under 2 MB). Straighten and crop make a new array of the output size, so the peak while that runs
//              is the photo plus the cropped output (up to 2 x 48 MB). Each step stores 8-bit results (4 stores at
//              most), where Core Image keeps float between steps; values beyond white are clipped between steps.
//              The preview path downscales first (at most 1600 px on the long side, as the iPhone's editor).
//              Pure Kotlin (no android.*; JSON via org.json, which is part of Android), unit-tested on the JVM
//              (PhotoEditTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.json.JSONException
import org.json.JSONObject
import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

/** sRGB transfer curve: 8-bit gamma-encoded values to linear light and back (fast tables). */
object SrgbCurve {
    fun toLinear(v: Float): Float = if (v <= 0.04045f) v / 12.92f else ((v + 0.055f) / 1.055f).toDouble().pow(2.4).toFloat()
    fun toEncoded(l: Float): Float =
        if (l <= 0.0031308f) l * 12.92f else (1.055 * l.toDouble().pow(1 / 2.4) - 0.055).toFloat()

    /** Linear value 0..1 of each 8-bit encoded value. */
    val DECODE8 = FloatArray(256) { toLinear(it / 255f) }

    private const val ENC_STEPS = 16383
    private val ENCODE8 = IntArray(ENC_STEPS + 1) { (toEncoded(it / ENC_STEPS.toFloat()) * 255f).roundToInt().coerceIn(0, 255) }
    private val ENCODE_F = FloatArray(ENC_STEPS + 1) { toEncoded(it / ENC_STEPS.toFloat()) }

    /** Linear 0..1 (clipped) to the nearest 8-bit encoded value. */
    fun encode8(l: Float): Int = if (l <= 0f) 0 else if (l >= 1f) 255 else ENCODE8[(l * ENC_STEPS + 0.5f).toInt()]

    /** Linear 0..1 (clipped) to encoded 0..1 (table, about 1/16000 resolution in linear light). */
    fun encodeF(l: Float): Float = if (l <= 0f) 0f else if (l >= 1f) 1f else ENCODE_F[(l * ENC_STEPS + 0.5f).toInt()]
}

/** Haze, as the camera's own haze filter (JSON names as on the iPhone). */
enum class HazeLevel(val json: String, val pictureAdjustLevel: Int) {
    OFF("Off", 0), LOW("Low", 1), HIGH("High", 2);

    companion object {
        fun fromJson(s: String?): HazeLevel = entries.firstOrNull { it.json == s } ?: OFF
    }
}

/** One photo's edits. Every field's neutral value leaves the photo unchanged. */
data class PhotoEdits(
    /** Crop in the straightened picture, as fractions of its width and height, origin top left. */
    val crop: CropRect = CropRect.FULL,
    /** Straighten, degrees, -45..45; positive turns the picture anticlockwise. Fills the frame (no empty corners). */
    val straightenDegrees: Double = 0.0,
    /** Exposure, EV, -3..3. */
    val exposureEV: Double = 0.0,
    /** White balance shift in kelvin, -3000..3000 (positive = warmer). */
    val temperatureShift: Double = 0.0,
    /** Tint, -100..100 (positive = more magenta). */
    val tint: Double = 0.0,
    /** Scope vignette correction, 0..1: corners brightened by 1 + amount, centre unchanged, rising with r². */
    val vignetteCorrection: Double = 0.0,
    /** Lateral colour fringe, per mille of the half-diagonal, -10..10: red scaled by (1 - f), blue by (1 + f). */
    val colourFringe: Double = 0.0,
    /** Sharpening, 0..2 (unsharp mask intensity, radius 2 px). */
    val sharpening: Double = 0.0,
    /** Noise reduction, 0..0.2 (noise level: brightness steps below it are smoothed, edges above it kept). */
    val noiseReduction: Double = 0.0,
    val haze: HazeLevel = HazeLevel.OFF,
) {
    data class CropRect(val x: Double = 0.0, val y: Double = 0.0, val width: Double = 1.0, val height: Double = 1.0) {
        val isFull: Boolean get() = this == FULL

        /** Clamped into 0..1 with at least 5 % per side. */
        fun clamped(): CropRect {
            val w = fin(width, 1.0).coerceIn(MIN_SIDE, 1.0); val h = fin(height, 1.0).coerceIn(MIN_SIDE, 1.0)
            return CropRect(fin(x, 0.0).coerceIn(0.0, 1 - w), fin(y, 0.0).coerceIn(0.0, 1 - h), w, h)
        }

        companion object {
            const val MIN_SIDE = 0.05
            val FULL = CropRect()

            /** From the editor's four margins (each 0..0.45 of the side), as the iPhone's crop sliders. */
            fun fromMargins(left: Double, right: Double, top: Double, bottom: Double) =
                CropRect(left, top, max(MIN_SIDE, 1 - left - right), max(MIN_SIDE, 1 - top - bottom)).clamped()
        }
    }

    val isNeutral: Boolean get() = this == NONE

    /** Values clamped to the editor's ranges (non-numbers become neutral). */
    fun clamped() = PhotoEdits(
        crop.clamped(),
        fin(straightenDegrees).coerceIn(-45.0, 45.0),
        fin(exposureEV).coerceIn(-3.0, 3.0),
        fin(temperatureShift).coerceIn(-3000.0, 3000.0),
        fin(tint).coerceIn(-100.0, 100.0),
        fin(vignetteCorrection).coerceIn(0.0, 1.0),
        fin(colourFringe).coerceIn(-10.0, 10.0),
        fin(sharpening).coerceIn(0.0, 2.0),
        fin(noiseReduction).coerceIn(0.0, 0.2),
        haze,
    )

    /** Short text for the log: only the fields that differ from neutral, with their values. */
    val summary: String
        get() {
            // C's "%.3g" as on the iPhone: 3 significant digits, trailing zeros dropped (Java's %g keeps them).
            fun f(v: Double): String {
                val s = String.format(Locale.US, "%.3g", v)
                val e = s.indexOf('e')
                val mantissa = if (e < 0) s else s.substring(0, e)
                val trimmed = if ('.' in mantissa) mantissa.trimEnd('0').trimEnd('.') else mantissa
                return if (e < 0) trimmed else trimmed + s.substring(e)
            }
            val parts = mutableListOf<String>()
            if (!crop.isFull) parts.add("crop ${f(crop.x)},${f(crop.y)} ${f(crop.width)}x${f(crop.height)}")
            if (straightenDegrees != 0.0) parts.add("straighten ${f(straightenDegrees)}°")
            if (exposureEV != 0.0) parts.add("exposure ${f(exposureEV)} EV")
            if (temperatureShift != 0.0 || tint != 0.0) parts.add("white balance ${f(temperatureShift)} K tint ${f(tint)}")
            if (vignetteCorrection != 0.0) parts.add("vignette ${f(vignetteCorrection)}")
            if (colourFringe != 0.0) parts.add("fringe ${f(colourFringe)}‰")
            if (sharpening != 0.0) parts.add("sharpen ${f(sharpening)}")
            if (noiseReduction != 0.0) parts.add("noise ${f(noiseReduction)}")
            if (haze != HazeLevel.OFF) parts.add("haze ${haze.json}")
            return if (parts.isEmpty()) "no edits" else parts.joinToString(", ")
        }

    /** JSON with the iPhone's field names, plus the format identifier and version. */
    fun toJson(): String = JSONObject().apply {
        put("format", FORMAT_IDENTIFIER)
        put("formatVersion", FORMAT_VERSION)
        put("crop", JSONObject().put("x", crop.x).put("y", crop.y).put("width", crop.width).put("height", crop.height))
        put("straightenDegrees", straightenDegrees)
        put("exposureEV", exposureEV)
        put("temperatureShift", temperatureShift)
        put("tint", tint)
        put("vignetteCorrection", vignetteCorrection)
        put("colourFringe", colourFringe)
        put("sharpening", sharpening)
        put("noiseReduction", noiseReduction)
        put("haze", haze.json)
    }.toString()

    companion object {
        /** Same identifier and version as the iPhone's PhotoKit adjustment data. */
        const val FORMAT_IDENTIFIER = "com.liborballaty.digiscope.review-edit"
        const val FORMAT_VERSION = "1"
        /** Suggested sidecar suffix: "IMG_0001.jpg" -> "IMG_0001.jpg.edit.json" next to the original. */
        const val SIDECAR_SUFFIX = ".edit.json"
        val NONE = PhotoEdits()

        fun sidecarName(originalFileName: String) = originalFileName + SIDECAR_SUFFIX

        /**
         * Reads edits written by [toJson] (or the iPhone's adjustment data, which has no format fields). Returns
         * null when the text is not JSON, or names a different format or version. Missing fields are neutral.
         */
        fun fromJson(text: String): PhotoEdits? = try {
            val o = JSONObject(text)
            val format = o.optString("format", FORMAT_IDENTIFIER)
            val version = o.optString("formatVersion", FORMAT_VERSION)
            if (format != FORMAT_IDENTIFIER || version != FORMAT_VERSION) null else {
                val c = o.optJSONObject("crop")
                PhotoEdits(
                    crop = if (c == null) CropRect.FULL else CropRect(
                        c.optDouble("x", 0.0), c.optDouble("y", 0.0), c.optDouble("width", 1.0), c.optDouble("height", 1.0)),
                    straightenDegrees = o.optDouble("straightenDegrees", 0.0),
                    exposureEV = o.optDouble("exposureEV", 0.0),
                    temperatureShift = o.optDouble("temperatureShift", 0.0),
                    tint = o.optDouble("tint", 0.0),
                    vignetteCorrection = o.optDouble("vignetteCorrection", 0.0),
                    colourFringe = o.optDouble("colourFringe", 0.0),
                    sharpening = o.optDouble("sharpening", 0.0),
                    noiseReduction = o.optDouble("noiseReduction", 0.0),
                    haze = HazeLevel.fromJson(o.optString("haze", "Off")),
                )
            }
        } catch (e: JSONException) {
            null
        }
    }
}

private fun fin(v: Double, neutral: Double = 0.0) = if (v.isFinite()) v else neutral

/** An ARGB picture. [px] may be longer than [w] x [h] only if documented by the producer; here it is exactly w x h. */
class EditedImage(val px: IntArray, val w: Int, val h: Int)

object PhotoEditPipeline {
    /** Unsharp mask radius (Gaussian sigma), pixels of the output, as the iPhone's CIUnsharpMask radius 2. */
    const val SHARPEN_SIGMA = 2.0
    /** The editor's preview is at most this many pixels on its long side. */
    const val PREVIEW_LONG_SIDE = 1600
    /** Neutral white for the temperature shift, kelvin. */
    const val NEUTRAL_KELVIN = 6500.0
    /** Green gain change at tint ±100 (an approximation of Core Image's tint scale, see whiteBalanceGains). */
    const val TINT_GREEN_AT_100 = 0.15

    /**
     * Applies [edits] (clamped to their ranges first) to an upright ARGB photo [px] ([w] x [h]).
     * [px] IS CHANGED IN PLACE (pass a copy to keep the original). Returns the result: the same array when there is
     * no straighten or crop, else a new array of the cropped size.
     */
    fun apply(px: IntArray, w: Int, h: Int, edits: PhotoEdits): EditedImage {
        require(px.size >= w * h && w > 0 && h > 0) { "picture ${w}x$h does not fit ${px.size} pixels" }
        val e = edits.clamped()
        if (e.isNeutral) return EditedImage(px, w, h)
        if (e.colourFringe != 0.0) correctFringeInPlace(px, w, h, e.colourFringe)
        if (e.vignetteCorrection != 0.0 || e.noiseReduction > 0 || e.exposureEV != 0.0 ||
            e.temperatureShift != 0.0 || e.tint != 0.0 || e.haze != HazeLevel.OFF) {
            toneInPlace(px, w, h, e)
        }
        var out = EditedImage(px, w, h)
        if (e.straightenDegrees != 0.0 || !e.crop.isFull) out = straightenAndCrop(px, w, h, e.straightenDegrees, e.crop)
        if (e.sharpening > 0) sharpenInPlace(out.px, out.w, out.h, e.sharpening)
        return out
    }

    /** Preview: downscales [src] (not changed) to at most [maxLongSide] px, then applies [edits]. */
    fun preview(src: IntArray, w: Int, h: Int, edits: PhotoEdits, maxLongSide: Int = PREVIEW_LONG_SIDE): EditedImage {
        val small = downscale(src, w, h, maxLongSide)
        val px = if (small.px === src) src.copyOf(w * h) else small.px
        return apply(px, small.w, small.h, edits)
    }

    /** Area-average downscale in linear light to at most [maxLongSide] on the long side. Returns [src] itself if small enough. */
    fun downscale(src: IntArray, w: Int, h: Int, maxLongSide: Int): EditedImage {
        val scale = min(1.0, maxLongSide.toDouble() / max(w, h))
        if (scale >= 1.0) return EditedImage(src, w, h)
        val ow = max(1, (w * scale).roundToInt()); val oh = max(1, (h * scale).roundToInt())
        val lin = SrgbCurve.DECODE8
        val out = IntArray(ow * oh)
        for (oy in 0 until oh) {
            val y0 = oy * h / oh; val y1 = max(y0 + 1, (oy + 1) * h / oh)
            for (ox in 0 until ow) {
                val x0 = ox * w / ow; val x1 = max(x0 + 1, (ox + 1) * w / ow)
                var r = 0f; var g = 0f; var b = 0f; var a = 0
                for (y in y0 until y1) for (x in x0 until x1) {
                    val p = src[y * w + x]
                    r += lin[(p shr 16) and 255]; g += lin[(p shr 8) and 255]; b += lin[p and 255]; a += (p ushr 24)
                }
                val n = (y1 - y0) * (x1 - x0)
                out[oy * ow + ox] = ((a / n) shl 24) or (SrgbCurve.encode8(r / n) shl 16) or
                    (SrgbCurve.encode8(g / n) shl 8) or SrgbCurve.encode8(b / n)
            }
        }
        return EditedImage(out, ow, oh)
    }

    // ---- Colour fringe ----------------------------------------------------------------------------------------

    /**
     * Scales red by (1 - f) and blue by (1 + f) about the picture centre (f = [perMille] / 1000); green stays.
     * In place: output row y reads original rows within ±d of y, so the last d + 2 original rows are kept in a ring.
     */
    fun correctFringeInPlace(px: IntArray, w: Int, h: Int, perMille: Double) {
        val f = perMille / 1000
        val sRed = 1 - f; val sBlue = 1 + f
        val cx = w / 2.0; val cy = h / 2.0
        val d = ceil(max(abs(1 / sRed - 1), abs(1 / sBlue - 1)) * max(w, h) / 2.0).toInt() + 2
        val slots = d + 2
        val ring = Array(slots) { IntArray(w) }
        val lin = SrgbCurve.DECODE8
        val outRow = IntArray(w)
        // Original pixel (x, r) while row y is being written (rows above y are only in the ring).
        fun orig(x: Int, r: Int, y: Int): Int = if (r > y) px[r * w + x] else ring[r % slots][x]
        fun sample(u: Double, v: Double, y: Int, shift: Int): Float {
            val fx = u - 0.5; val fy = v - 0.5
            val x0 = floor(fx).toInt(); val y0 = floor(fy).toInt()
            val ax = (fx - x0).toFloat(); val ay = (fy - y0).toFloat()
            val xa = x0.coerceIn(0, w - 1); val xb = (x0 + 1).coerceIn(0, w - 1)
            val ya = y0.coerceIn(0, h - 1); val yb = (y0 + 1).coerceIn(0, h - 1)
            fun c(x: Int, r: Int) = lin[(orig(x, r, y) shr shift) and 255]
            val top = c(xa, ya) + (c(xb, ya) - c(xa, ya)) * ax
            val bottom = c(xa, yb) + (c(xb, yb) - c(xa, yb)) * ax
            return top + (bottom - top) * ay
        }
        for (y in 0 until h) {
            System.arraycopy(px, y * w, ring[y % slots], 0, w)
            val py = y + 0.5
            for (x in 0 until w) {
                val pxc = x + 0.5
                val red = sample(cx + (pxc - cx) / sRed, cy + (py - cy) / sRed, y, 16)
                val blue = sample(cx + (pxc - cx) / sBlue, cy + (py - cy) / sBlue, y, 0)
                val p = ring[y % slots][x]
                outRow[x] = (p and 0xFF00FF00.toInt()) or (SrgbCurve.encode8(red) shl 16) or SrgbCurve.encode8(blue)
            }
            System.arraycopy(outRow, 0, px, y * w, w)
        }
    }

    // ---- Vignette, noise reduction, exposure, white balance, haze (one pass) -----------------------------------

    /**
     * Linear gains (R, G, B) that move what looked neutral at 6500 K to 6500 - [shift] K (positive = warmer
     * picture) and add [tint] (positive = more magenta). Colours from WhiteBalance.lightColour (Tanner Helland's
     * black-body fit). Normalised to keep the brightness (Rec. 709 luminance) of white. Core Image's
     * CITemperatureAndTint uses its own chromaticity model; this matches its direction and order of magnitude,
     * not its exact numbers.
     */
    fun whiteBalanceGains(shift: Double, tint: Double): FloatArray {
        val c1 = WhiteBalance.lightColour(NEUTRAL_KELVIN.toFloat())
        val c2 = WhiteBalance.lightColour(max(1000.0, NEUTRAL_KELVIN - shift).toFloat())
        val g = FloatArray(3) { SrgbCurve.toLinear(c2[it]) / SrgbCurve.toLinear(c1[it]) }
        g[1] *= (1 - TINT_GREEN_AT_100 * tint / 100).toFloat()
        val n = 0.2126f * g[0] + 0.7152f * g[1] + 0.0722f * g[2]
        for (i in 0..2) g[i] /= n
        return g
    }

    /** Vignette, noise reduction, exposure, white balance and haze, in that order, in place. */
    fun toneInPlace(px: IntArray, w: Int, h: Int, e: PhotoEdits) {
        val lin = SrgbCurve.DECODE8
        val cx = w / 2.0; val cy = h / 2.0
        val r2 = (hypot(w.toDouble(), h.toDouble()) / 2).let { it * it }
        val vig = e.vignetteCorrection.toFloat()
        val exposure = 2.0.pow(e.exposureEV).toFloat()
        val wb = if (e.temperatureShift != 0.0 || e.tint != 0.0) whiteBalanceGains(e.temperatureShift, e.tint) else floatArrayOf(1f, 1f, 1f)
        val gr = wb[0] * exposure; val gg = wb[1] * exposure; val gb = wb[2] * exposure
        // Vignette gain for each row and column: 1 + a ((dx² + dy²) / R²).
        val colTerm = FloatArray(w) { ((it + 0.5 - cx).let { d -> d * d } / r2).toFloat() }
        fun rowTerm(y: Int) = ((y + 0.5 - cy).let { d -> d * d } / r2).toFloat()

        val hazeAdj = Adjustments(haze = e.haze.pictureAdjustLevel)
        val hazeOff = if (e.haze == HazeLevel.OFF) 0f else PictureAdjust.hazeOffset(hazeAdj, darkLevelBeforeHaze(px, w, h, e, colTerm, ::rowTerm, gr, gg, gb))
        val t = FloatArray(3)

        fun finish(r: Float, g: Float, b: Float, a: Int): Int {
            val lr = r * gr; val lg = g * gg; val lb = b * gb
            if (e.haze == HazeLevel.OFF) {
                return a or (SrgbCurve.encode8(lr) shl 16) or (SrgbCurve.encode8(lg) shl 8) or SrgbCurve.encode8(lb)
            }
            PictureAdjust.tone(SrgbCurve.encodeF(lr), SrgbCurve.encodeF(lg), SrgbCurve.encodeF(lb), hazeAdj, hazeOff, t)
            return a or ((t[0] * 255f + 0.5f).toInt() shl 16) or ((t[1] * 255f + 0.5f).toInt() shl 8) or (t[2] * 255f + 0.5f).toInt()
        }

        if (e.noiseReduction <= 0) {
            for (y in 0 until h) {
                val ry = rowTerm(y)
                for (x in 0 until w) {
                    val i = y * w + x; val p = px[i]
                    val v = 1 + vig * (ry + colTerm[x])
                    px[i] = finish(lin[(p shr 16) and 255] * v, lin[(p shr 8) and 255] * v, lin[p and 255] * v, p and 0xFF000000.toInt())
                }
            }
            return
        }

        // Noise reduction needs the rows above and below: a ring of 3 vignetted linear rows (r, g, b, key), where the
        // key is the encoded Rec. 709 brightness that the noise level is compared with.
        val level = e.noiseReduction.toFloat()
        val ring = Array(3) { FloatArray(w * 4) }
        fun prepare(y: Int, dst: FloatArray) {
            val ry = rowTerm(y)
            for (x in 0 until w) {
                val p = px[y * w + x]
                val v = 1 + vig * (ry + colTerm[x])
                val r = lin[(p shr 16) and 255] * v; val g = lin[(p shr 8) and 255] * v; val b = lin[p and 255] * v
                dst[x * 4] = r; dst[x * 4 + 1] = g; dst[x * 4 + 2] = b
                dst[x * 4 + 3] = SrgbCurve.encodeF(0.2126f * r + 0.7152f * g + 0.0722f * b)
            }
        }
        prepare(0, ring[0])
        if (h > 1) prepare(1, ring[1])
        for (y in 0 until h) {
            // Row y+1 is prepared before row y is written (it reads px row y+1, still original).
            if (y >= 1 && y + 1 < h) prepare(y + 1, ring[(y + 1) % 3])
            val cur = ring[y % 3]
            for (x in 0 until w) {
                val key = cur[x * 4 + 3]
                var sr = 0f; var sg = 0f; var sb = 0f; var n = 0
                for (dy in -1..1) {
                    val yy = y + dy
                    if (yy < 0 || yy >= h) continue
                    val row = ring[yy % 3]
                    for (dx in -1..1) {
                        val xx = x + dx
                        if (xx < 0 || xx >= w) continue
                        val k = xx * 4
                        if (abs(row[k + 3] - key) < level) { sr += row[k]; sg += row[k + 1]; sb += row[k + 2]; n++ }
                    }
                }
                // n >= 1: the pixel itself always counts.
                px[y * w + x] = finish(sr / n, sg / n, sb / n, px[y * w + x] and 0xFF000000.toInt())
            }
        }
    }

    /**
     * The picture's dark level (for haze) as the haze step will see it: vignette, exposure and white balance applied,
     * from a sample of about 240 x 240 pixels (noise reduction left out of the estimate). 64-bin histogram of the
     * encoded Rec. 601 brightness, as the camera's FrameAnalyzer, read by PictureAdjust.darkLevel.
     */
    private fun darkLevelBeforeHaze(px: IntArray, w: Int, h: Int, e: PhotoEdits, colTerm: FloatArray,
                                    rowTerm: (Int) -> Float, gr: Float, gg: Float, gb: Float): Float {
        val lin = SrgbCurve.DECODE8
        val vig = e.vignetteCorrection.toFloat()
        val hist = IntArray(64)
        val step = max(1, min(w, h) / 240)
        var y = 0
        while (y < h) {
            val ry = rowTerm(y)
            var x = 0
            while (x < w) {
                val p = px[y * w + x]
                val v = 1 + vig * (ry + colTerm[x])
                val r = SrgbCurve.encodeF(lin[(p shr 16) and 255] * v * gr)
                val g = SrgbCurve.encodeF(lin[(p shr 8) and 255] * v * gg)
                val b = SrgbCurve.encodeF(lin[p and 255] * v * gb)
                hist[((0.299f * r + 0.587f * g + 0.114f * b) * 255f).toInt().coerceIn(0, 255) shr 2]++
                x += step
            }
            y += step
        }
        return PictureAdjust.darkLevel(hist)
    }

    // ---- Straighten and crop ------------------------------------------------------------------------------------

    /** Scale that makes a [w] x [h] picture turned by [degrees] fill its own frame (no empty corners). */
    fun straightenFillScale(w: Int, h: Int, degrees: Double): Double {
        val a = degrees * PI / 180
        val c = abs(cos(a)); val s = abs(sin(a))
        return max((w * c + h * s) / w, (w * s + h * c) / h)
    }

    /** Crop rectangle in pixels [x0, y0, x1, y1) of a [w] x [h] picture (outward to whole pixels, as CGRect.integral). */
    fun cropPixels(crop: PhotoEdits.CropRect, w: Int, h: Int): IntArray {
        val c = crop.clamped()
        fun lo(v: Double) = floor(v + 1e-6).toInt()
        fun hi(v: Double) = ceil(v - 1e-6).toInt()
        val x0 = lo(c.x * w).coerceIn(0, w - 1); val y0 = lo(c.y * h).coerceIn(0, h - 1)
        val x1 = hi((c.x + c.width) * w).coerceIn(x0 + 1, w); val y1 = hi((c.y + c.height) * h).coerceIn(y0 + 1, h)
        return intArrayOf(x0, y0, x1, y1)
    }

    /**
     * Straightens by [degrees] (positive = picture turned anticlockwise, scaled to fill the frame) and crops to
     * [crop] (fractions of the straightened picture, origin top left). One resampling (bilinear, linear light,
     * edges clamped). Returns a new array of the cropped size; [src] is not changed.
     */
    fun straightenAndCrop(src: IntArray, w: Int, h: Int, degrees: Double, crop: PhotoEdits.CropRect): EditedImage {
        val (x0, y0, x1, y1) = cropPixels(crop, w, h).let { listOf(it[0], it[1], it[2], it[3]) }
        val ow = x1 - x0; val oh = y1 - y0
        val out = IntArray(ow * oh)
        if (degrees == 0.0) {
            for (y in 0 until oh) System.arraycopy(src, (y0 + y) * w + x0, out, y * ow, ow)
            return EditedImage(out, ow, oh)
        }
        val a = degrees * PI / 180
        val scale = straightenFillScale(w, h, degrees)
        val c = cos(a) / scale; val s = sin(a) / scale
        val cx = w / 2.0; val cy = h / 2.0
        val lin = SrgbCurve.DECODE8
        for (oy in 0 until oh) {
            val dy = y0 + oy + 0.5 - cy
            for (ox in 0 until ow) {
                val dx = x0 + ox + 0.5 - cx
                // Picture turned anticlockwise on screen (y down): source = centre + R(angle) (dest - centre) / scale.
                val u = cx + c * dx - s * dy - 0.5
                val v = cy + s * dx + c * dy - 0.5
                val xa = floor(u).toInt(); val ya = floor(v).toInt()
                val fx = (u - xa).toFloat(); val fy = (v - ya).toFloat()
                val xl = xa.coerceIn(0, w - 1); val xr = (xa + 1).coerceIn(0, w - 1)
                val yt = ya.coerceIn(0, h - 1); val yb = (ya + 1).coerceIn(0, h - 1)
                val p00 = src[yt * w + xl]; val p10 = src[yt * w + xr]; val p01 = src[yb * w + xl]; val p11 = src[yb * w + xr]
                var res = 0
                for (shift in intArrayOf(16, 8, 0)) {
                    val v00 = lin[(p00 shr shift) and 255]; val v10 = lin[(p10 shr shift) and 255]
                    val v01 = lin[(p01 shr shift) and 255]; val v11 = lin[(p11 shr shift) and 255]
                    val top = v00 + (v10 - v00) * fx; val bottom = v01 + (v11 - v01) * fx
                    res = res or (SrgbCurve.encode8(top + (bottom - top) * fy) shl shift)
                }
                val alpha = ((p00 ushr 24) + (p10 ushr 24) + (p01 ushr 24) + (p11 ushr 24) + 2) / 4
                out[oy * ow + ox] = (alpha shl 24) or res
            }
        }
        return EditedImage(out, ow, oh)
    }

    // ---- Sharpening -------------------------------------------------------------------------------------------

    /**
     * Unsharp mask in place: out = v + [amount] (v - gaussian(v)), Gaussian sigma 2 px, in linear light, edges
     * clamped. Keeps a ring of 13 horizontally blurred rows (about 0.6 MB for a 4032-wide photo).
     */
    fun sharpenInPlace(px: IntArray, w: Int, h: Int, amount: Double) {
        val rad = ceil(3 * SHARPEN_SIGMA).toInt()
        val kernel = FloatArray(2 * rad + 1) { exp(-((it - rad) * (it - rad)) / (2 * SHARPEN_SIGMA * SHARPEN_SIGMA)).toFloat() }
        val ks = kernel.sum(); for (i in kernel.indices) kernel[i] /= ks
        val lin = SrgbCurve.DECODE8
        val slots = 2 * rad + 1
        val ring = Array(slots) { FloatArray(w * 3) }
        fun blurRow(y: Int) {
            val dst = ring[y % slots]
            val base = y * w
            for (x in 0 until w) {
                var r = 0f; var g = 0f; var b = 0f
                for (k in -rad..rad) {
                    val p = px[base + (x + k).coerceIn(0, w - 1)]
                    val wt = kernel[k + rad]
                    r += wt * lin[(p shr 16) and 255]; g += wt * lin[(p shr 8) and 255]; b += wt * lin[p and 255]
                }
                dst[x * 3] = r; dst[x * 3 + 1] = g; dst[x * 3 + 2] = b
            }
        }
        for (y in 0..min(h - 1, rad)) blurRow(y)
        val k = amount.toFloat()
        // Row index for a vertical tap: clamped to the picture; rows above y-rad are never needed again.
        for (y in 0 until h) {
            if (y + rad < h && y + rad > rad) blurRow(y + rad)
            val base = y * w
            for (x in 0 until w) {
                var r = 0f; var g = 0f; var b = 0f
                for (t in -rad..rad) {
                    val yy = (y + t).coerceIn(0, h - 1)
                    val row = ring[yy % slots]
                    val wt = kernel[t + rad]
                    r += wt * row[x * 3]; g += wt * row[x * 3 + 1]; b += wt * row[x * 3 + 2]
                }
                val p = px[base + x]
                val vr = lin[(p shr 16) and 255]; val vg = lin[(p shr 8) and 255]; val vb = lin[p and 255]
                px[base + x] = (p and 0xFF000000.toInt()) or (SrgbCurve.encode8(vr + k * (vr - r)) shl 16) or
                    (SrgbCurve.encode8(vg + k * (vg - g)) shl 8) or SrgbCurve.encode8(vb + k * (vb - b))
            }
        }
    }
}
