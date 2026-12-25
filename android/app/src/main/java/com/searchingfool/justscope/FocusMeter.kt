// File: android/app/src/main/java/com/searchingfool/justscope/FocusMeter.kt
// Description: Focus aid measurement for justScope Android (port of the iPhone app's FocusMeter.swift and the pure
//              parts of FocusAid.swift, branch release/build6): a live sharpness number for the loupe's area, the
//              best value since the last reset, and a star's size when the area's brightest thing is a star.
//              - FocusMeter.measure*: the area's sharpness (gradient energy over the squared mean brightness, after
//                a light 3x3 smoothing and with sensor noise's share taken off: blur never changes the mean, so the
//                number falls steadily with blur in any scene and ignores brightness changes), its mean brightness
//                (so a caller can tell a change of light from a change of focus), and the star's width at half its
//                peak brightness (FWHM, frame pixels). Smaller star = better focus; higher number = better focus.
//              - FocusTracker: smooths the readings (weight 0.4), remembers the best, and starts again when asked,
//                when the loupe area moves, or when the zoom changes (numbers from different areas do not compare).
//              - FocusRateGate: 5 readings a second, and the self-check that a reading arrives within 3 s of the
//                loupe opening.
//              Input: the analysis stream's Y (luma) plane as a LumaFrame (0..255, gamma-encoded as the camera
//              delivers it); it is turned into linear light (sRGB curve) like the iPhone's linear Core Image grey,
//              and an area larger than 512 px is averaged down to at most 512 px on its long side, as on the iPhone.
//              A linear FloatArray (0..1) can be measured directly with measureGrey.
//              Pure Kotlin (no android.*), unit-tested on the JVM (FocusMeterTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** One measurement of an area: sharpness (higher = sharper), star FWHM in frame pixels (null: no star), mean linear brightness 0..1. */
data class FocusMeasurement(val score: Float, val starSize: Float?, val brightness: Float)

object FocusMeter {
    /** A star is something whose half-brightness area is no larger than this (pixels). */
    const val LARGEST_STAR_AREA = 400
    /** The star must stand out from the sky by at least this much (linear 0..1). */
    const val MIN_STAR_CONTRAST = 0.08f
    /** The area is measured at its own resolution, at most this many pixels on its long side. */
    const val MAX_SIDE = 512

    /**
     * Measures the area [left], [top], [width] x [height] (pixels of [frame], clipped to it) of a Y plane.
     * Returns null when the area is smaller than 8 x 8. Star size is in [frame] pixels.
     */
    fun measure(frame: LumaFrame, left: Int, top: Int, width: Int, height: Int): FocusMeasurement? {
        val x0 = left.coerceIn(0, frame.w); val y0 = top.coerceIn(0, frame.h)
        val x1 = (left + width).coerceIn(0, frame.w); val y1 = (top + height).coerceIn(0, frame.h)
        val ew = x1 - x0; val eh = y1 - y0
        if (ew < 8 || eh < 8) return null
        val scale = min(1.0, MAX_SIDE.toDouble() / max(ew, eh))
        val w = max(1, (ew * scale).toInt()); val h = max(1, (eh * scale).toInt())
        val lin = SrgbCurve.DECODE8
        val g = FloatArray(w * h)
        if (scale >= 1.0) {
            for (y in 0 until h) for (x in 0 until w) g[y * w + x] = lin[frame.at(x0 + x, y0 + y)]
        } else {
            // Average each output pixel's footprint (box filter).
            for (y in 0 until h) {
                val sy0 = y0 + (y / scale).toInt(); val sy1 = max(sy0 + 1, min(y1, y0 + ((y + 1) / scale).toInt()))
                for (x in 0 until w) {
                    val sx0 = x0 + (x / scale).toInt(); val sx1 = max(sx0 + 1, min(x1, x0 + ((x + 1) / scale).toInt()))
                    var sum = 0f; var n = 0
                    for (sy in sy0 until sy1) for (sx in sx0 until sx1) { sum += lin[frame.at(sx, sy)]; n++ }
                    g[y * w + x] = sum / n
                }
            }
        }
        val m = measureGrey(g, w, h) ?: return null
        return FocusMeasurement(m.score, m.starSize?.let { it / scale.toFloat() }, m.brightness)
    }

    /** The same measurement for linear grey pixels 0..1 ([w] x [h], row-major). Star size in these pixels. */
    fun measureGrey(g: FloatArray, w: Int, h: Int): FocusMeasurement? {
        if (w < 4 || h < 4 || g.size != w * h) return null
        val background = percentile(g, 0.2)
        val star = starSize(g, w, h, background)
        var sum = 0f
        for (v in g) sum += v
        return FocusMeasurement(sharpness(g, w, h), star, sum / g.size)
    }

    /** 3x3 box smoothing exactly as the iPhone's LuckyImaging.boxSmooth (edge rows/columns kept). */
    fun boxSmooth(g: FloatArray, w: Int, h: Int): FloatArray {
        if (w < 3 || h < 3) return g.copyOf()
        val t = g.copyOf(); val o = g.copyOf()
        for (y in 0 until h) for (x in 1 until w - 1) t[y * w + x] = (g[y * w + x - 1] + g[y * w + x] + g[y * w + x + 1]) / 3
        for (y in 1 until h - 1) for (x in 0 until w) o[y * w + x] = (t[(y - 1) * w + x] + t[y * w + x] + t[(y + 1) * w + x]) / 3
        return o
    }

    /** Percentile [p] (0..1) from a sample of at most about 4096 values, as the iPhone's LuckyImaging.percentile. */
    fun percentile(v: FloatArray, p: Double, count: Int = v.size): Float {
        if (count == 0) return 0f
        val stride = max(1, count / 4096)
        val sample = FloatArray((count + stride - 1) / stride)
        var i = 0; var k = 0
        while (i < count) { sample[k++] = v[i]; i += stride }
        sample.sort(0, k)
        return sample[min(k - 1, ((k - 1) * p).toInt())]
    }

    /**
     * Mean gradient energy over the squared mean brightness (x1000), after a 3x3 smoothing, with sensor noise's
     * share taken off. Noise level: the median distance to the 3x3 mean in the quietest quarter of an 8 x 8 grid of
     * tiles (sky or plain background, no detail to mistake for noise); white noise of variance v gives 24/81 v of
     * gradient energy after the 3x3 mean and the central differences.
     */
    fun sharpness(g: FloatArray, w: Int, h: Int): Float {
        if (w < 4 || h < 4) return 0f
        val s = boxSmooth(g, w, h)
        var gradient = 0.0; var sum = 0.0; var n = 0.0
        val tiles = 8
        // Per-tile residuals |g - s|: count first, then fill flat arrays (no boxing).
        val tileCount = IntArray(tiles * tiles)
        fun tileOf(x: Int, y: Int) = min(tiles - 1, y * tiles / h) * tiles + min(tiles - 1, x * tiles / w)
        for (y in 1 until h - 1) for (x in 1 until w - 1) tileCount[tileOf(x, y)]++
        val residual = Array(tiles * tiles) { FloatArray(tileCount[it]) }
        val fill = IntArray(tiles * tiles)
        for (y in 1 until h - 1) {
            for (x in 1 until w - 1) {
                val i = y * w + x
                val gx = (s[i + 1] - s[i - 1]).toDouble(); val gy = (s[i + w] - s[i - w]).toDouble()
                gradient += gx * gx + gy * gy
                sum += s[i]
                val t = tileOf(x, y)
                residual[t][fill[t]++] = abs(g[i] - s[i])
                n += 1
            }
        }
        val mean = sum / n
        if (mean <= 1e-4) return 0f
        val tileNoise = residual.filter { it.isNotEmpty() }.map { percentile(it, 0.5).toDouble() / 0.6745 }.sorted()
        val mad = if (tileNoise.isEmpty()) 0.0 else tileNoise[tileNoise.size / 4]
        val noiseVariance = mad * mad * 9 / 8
        val signal = max(0.0, gradient / n - 24.0 / 81.0 * noiseVariance)
        return (signal / (mean * mean) * 1000).toFloat()
    }

    /** Width at half brightness (FWHM) of the brightest spot, if it is a star (small, standing out, not cut by the edge). */
    fun starSize(g: FloatArray, w: Int, h: Int, background: Float): Float? {
        // The peak is found on a smoothed copy (a single hot pixel is not a star); the size on the pixels as taken.
        val smooth = boxSmooth(g, w, h)
        var peakIndex = 0
        for (i in 1 until smooth.size) if (smooth[i] > smooth[peakIndex]) peakIndex = i
        val peak = smooth[peakIndex]
        if (peak - background < MIN_STAR_CONTRAST) return null
        val half = background + (peak - background) / 2
        // Flood the half-brightness region from the peak; stop if it grows past a star's size or reaches the edge.
        val seen = HashSet<Int>(); seen.add(peakIndex)
        val stack = ArrayDeque<Int>(); stack.addLast(peakIndex)
        var count = 0
        while (stack.isNotEmpty()) {
            val i = stack.removeLast()
            count += 1
            if (count > LARGEST_STAR_AREA) return null
            val x = i % w; val y = i / w
            if (x == 0 || y == 0 || x == w - 1 || y == h - 1) return null
            for (j in intArrayOf(i - 1, i + 1, i - w, i + w)) {
                if (j !in seen && smooth[j] >= half) { seen.add(j); stack.addLast(j) }
            }
        }
        // The star's light out to 3x its rough radius, above the sky level measured in a ring just outside (signed,
        // so sky noise cancels), divided by its peak.
        val rough = max(1.5f, sqrt(count / PI.toFloat()))
        val reach = ceil(3 * rough).toInt() + 1; val ring = reach + 3
        val px = peakIndex % w; val py = peakIndex / w
        if (px - ring < 0 || py - ring < 0 || px + ring >= w || py + ring >= h) return null
        val sky = ArrayList<Float>()
        for (y in (py - ring)..(py + ring)) for (x in (px - ring)..(px + ring)) {
            val d2 = (x - px) * (x - px) + (y - py) * (y - py)
            if (d2 > reach * reach && d2 <= ring * ring) sky.add(g[y * w + x])
        }
        sky.sort()
        val level = sky[sky.size / 2].toDouble()
        var sw = 0.0
        for (y in (py - reach)..(py + reach)) for (x in (px - reach)..(px + reach)) {
            if ((x - px) * (x - px) + (y - py) * (y - py) <= reach * reach) sw += g[y * w + x] - level
        }
        if (sw <= 0) return null
        // Peak as taken, at or next to the smoothed peak.
        var top = 0f
        for (y in (py - 1)..(py + 1)) for (x in (px - 1)..(px + 1)) top = max(top, g[y * w + x])
        val amplitude = top - level
        if (amplitude <= 0) return null
        // A round star's light is 2 pi sigma^2 x its peak; width at half brightness = 2.355 sigma.
        return (2.355 * sqrt(sw / (2 * PI * amplitude))).toFloat()
    }
}

/** What both phones show in the loupe. */
data class FocusReading(
    /** Sharpness now (smoothed). Higher = sharper. */
    val score: Double,
    /** Highest smoothed sharpness since the last reset. */
    val best: Double,
    /** Star size (FWHM, frame pixels) when the area's brightest thing is a star. */
    val starSize: Double? = null,
) {
    /** Within 5 % of the best: focus is as good as it has been. */
    val atBest: Boolean get() = best > 0 && score >= best * 0.95

    /** "Focus 42 · best 45 · star 3.1 px" (one decimal under 10). */
    val text: String
        get() {
            fun n(v: Double) = if (v < 10) String.format(Locale.US, "%.1f", v) else String.format(Locale.US, "%.0f", v)
            val parts = mutableListOf("Focus ${n(score)}", "best ${n(best)}")
            starSize?.let { parts.add(String.format(Locale.US, "star %.1f px", it)) }
            return parts.joinToString(" · ")
        }
}

/** Smoothing and best-so-far for the focus aid. Not thread-safe: use from one thread. */
class FocusTracker {
    companion object {
        /** Weight of the newest reading in the smoothed value. */
        const val SMOOTHING = 0.4
        /** The loupe area (centre, 0..1) moved by more than this: the best starts again. */
        const val AREA_MOVE = 0.01
        /** The zoom changed by more than this: the best starts again. */
        const val ZOOM_CHANGE = 0.02
    }

    var smoothed: Double? = null; private set
    var smoothedStar: Double? = null; private set
    var best = 0.0; private set
    private var areaX: Double? = null
    private var areaY = 0.0
    private var zoom: Double? = null

    /**
     * Adds a reading for the loupe area centre ([areaX], [areaY], 0..1) and [zoom]. Returns the reading to show
     * and, when the best started again because the area moved or the zoom changed, the reason (for the log).
     */
    fun update(score: Float, starSize: Float?, areaX: Double, areaY: Double, zoom: Double): Pair<FocusReading, String?> {
        val ax = this.areaX
        val z = this.zoom
        val reason = when {
            ax != null && (abs(ax - areaX) > AREA_MOVE || abs(this.areaY - areaY) > AREA_MOVE) -> "loupe area moved"
            z != null && abs(z - zoom) > ZOOM_CHANGE -> "zoom changed"
            else -> null
        }
        if (reason != null) reset()
        this.areaX = areaX; this.areaY = areaY; this.zoom = zoom
        val s = score.toDouble()
        smoothed = smoothed?.let { it + SMOOTHING * (s - it) } ?: s
        smoothedStar = starSize?.toDouble()?.let { star -> smoothedStar?.let { it + SMOOTHING * (star - it) } ?: star }
        best = max(best, smoothed ?: 0.0)
        return FocusReading(smoothed ?: 0.0, best, smoothedStar) to reason
    }

    /** Forget the best (and the smoothing), e.g. when the user taps the number. */
    fun reset() {
        smoothed = null; smoothedStar = null; best = 0.0
    }
}

/**
 * When to measure: 5 readings a second while a loupe is open, and the self-check that the first reading arrives
 * within 3 s of the loupe opening (the iPhone logs "focus aid SELF-CHECK PASS/FAIL"). Times in milliseconds.
 */
class FocusRateGate {
    companion object {
        const val RATE = 5.0
        const val FIRST_READING_LIMIT_MS = 3000L
    }

    private var lastReadingMs = Long.MIN_VALUE / 2
    private var openedMs: Long? = null
    private var checked = false

    /** The loupe opened (or switched owner): the self-check starts. */
    fun opened(nowMs: Long) { openedMs = nowMs; checked = false }

    /** The loupe closed. */
    fun closed() { openedMs = null }

    /** True when this frame should be measured; call [measured] when it was. */
    fun due(nowMs: Long): Boolean = nowMs - lastReadingMs >= (1000 / RATE).toLong()

    /**
     * A reading was taken. Returns the milliseconds since the loupe opened the first time after [opened] (for the
     * "SELF-CHECK PASS" log line), else null.
     */
    fun measured(nowMs: Long): Long? {
        lastReadingMs = nowMs
        val since = openedMs ?: return null
        if (checked) return null
        checked = true
        return nowMs - since
    }

    /** True exactly once when no reading came within 3 s of the loupe opening (log "SELF-CHECK FAIL"). */
    fun firstReadingOverdue(nowMs: Long): Boolean {
        val since = openedMs ?: return false
        if (checked || nowMs - since <= FIRST_READING_LIMIT_MS) return false
        checked = true
        return true
    }
}
