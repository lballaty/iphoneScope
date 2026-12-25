// File: android/app/src/main/java/com/searchingfool/justscope/EyepieceRing.kt
// Description: Finds the eyepiece's image circle (the round picture inside the dark ring) in a live frame, the port of
//              the iPhone's DigiScope/EyepieceRing.swift (feat/photonaming bf8babc), with the same steps, thresholds and
//              log wording:
//                1. dark and bright are split by the frame's own histogram (Otsu), never a fixed level;
//                2. the rays start from the middle of the bright area, wherever it is, not from the frame's centre;
//                3. along each of 72 rays the edge is where the picture turns dark for good (3 px); a circle is fitted
//                   to the edges (Kåsa least squares, outliers dropped, refitted);
//                4. a ring counts only when it is large (radius ≥ 0.2 of the height), holds the bright area, the
//                   corners are dark and a zoom of at most ×8 crops it.
//              From the circle: the zoom factor that just crops the ring away (4% margin; digital zoom crops around
//              the frame's centre, so an off-centre circle needs more), the offset from the centre, and the mean
//              brightness inside the circle for metering on the image only.
//              Works on a 120 px wide grey copy of the analysis stream's brightness plane, in the sensor's own landscape
//              layout, which is what the iPhone analyses too. RingWatch holds the iPhone's ringMeasured logic (publish on
//              a real change, metering correction with hysteresis, log on a change) so it is unit-tested.
//              Pure Kotlin, no Android classes.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-ring)
// Created: 2026-12-25

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

object EyepieceRing {
    /**
     * A ring seen in the frame (sensor layout, as analysed). [centreX]/[centreY]: circle centre as a fraction of the
     * frame (x right, y down); [radius]: fraction of the frame's height; [fitFactor]: how much more zoom crops the ring
     * away (1 = none); [insideMean]/[frameMean]: mean brightness inside the circle / of the whole frame (0..255);
     * [darkShare]: share of the frame outside the circle; [aspect]: width / height.
     */
    data class Ring(val centreX: Double, val centreY: Double, val radius: Double, val fitFactor: Double,
                    val insideMean: Double, val frameMean: Double, val darkShare: Double, val aspect: Double) {
        /** Circle centre's offset from the frame's centre, fraction of the frame's height (x right, y down). */
        val offsetX get() = (centreX - 0.5) * aspect
        val offsetY get() = centreY - 0.5
    }

    sealed class Result {
        data class Found(val ring: Ring) : Result()
        data class None(val why: String) : Result()
    }

    /** Margin kept inside the circle when fitting the zoom (its edge is soft). */
    const val EDGE_MARGIN = 0.04
    /** The smallest image circle taken for an eyepiece's (fraction of the frame's height), and the most zoom a fit may ask. */
    const val MIN_RADIUS = 0.2
    const val MAX_FIT = 8.0
    /** Width of the grey copy searched (the iPhone's 120 px). */
    const val SEARCH_WIDTH = 120
    /** How often the ring is looked for (the iPhone: twice a second). */
    const val CHECK_EVERY_MS = 500L
    /** Exposure warnings count pixels inside this share of the radius (the iPhone's 0.97). */
    const val WARNING_RADIUS_SHARE = 0.97

    private fun f(fmt: String, vararg a: Any?) = String.format(Locale.US, fmt, *a)

    /** [luma]: [w] × [h], rows top first, 0..255 (as unsigned bytes). */
    fun find(luma: ByteArray, w: Int, h: Int): Result {
        if (w < 16 || h < 16 || luma.size < w * h) return Result.None("frame too small")
        fun at(x: Int, y: Int): Double = (luma[y * w + x].toInt() and 0xFF).toDouble()
        // 1. Dark / bright split from the frame's own histogram (Otsu).
        val hist = IntArray(256)
        var sum = 0L
        for (i in 0 until w * h) { val v = luma[i].toInt() and 0xFF; hist[v]++; sum += v }
        val total = w * h
        val frameMean = sum.toDouble() / total
        var bestT = 0; var bestVar = -1.0; var wB = 0L; var sumB = 0L
        for (t in 0 until 256) {
            wB += hist[t]; sumB += t.toLong() * hist[t]
            val wF = total - wB
            if (wB == 0L || wF == 0L) continue
            val mB = sumB.toDouble() / wB; val mF = (sum - sumB).toDouble() / wF
            val v = wB.toDouble() * wF.toDouble() * (mB - mF) * (mB - mF)
            if (v > bestVar) { bestVar = v; bestT = t }
        }
        // Too little contrast between dark and bright: no ring to find (a plain picture, or too dark to tell).
        var darkMean = 0.0; var brightMean = 0.0; var nD = 0; var nB = 0
        for (t in 0 until 256) {
            if (hist[t] == 0) continue
            if (t <= bestT) { darkMean += (t * hist[t]).toDouble(); nD += hist[t] } else { brightMean += (t * hist[t]).toDouble(); nB += hist[t] }
        }
        if (nD == 0 || nB == 0) return Result.None("one brightness only")
        darkMean /= nD; brightMean /= nB
        if (!(brightMean >= 20 && brightMean - darkMean >= 15 && darkMean < 0.5 * brightMean)) {
            return Result.None(f("no dark edge (dark %.0f, bright %.0f)", darkMean, brightMean))
        }
        val threshold = (darkMean + brightMean) / 2

        // 2. Start from the middle of the bright area.
        var cx = 0.0; var cy = 0.0; var n = 0.0
        for (y in 0 until h) for (x in 0 until w) if (at(x, y) > threshold) { cx += x; cy += y; n += 1 }
        // A circle of the smallest accepted radius (a fifth of the height) covers about 9% of a 4:3 frame.
        if (n <= total * 0.07) return Result.None("bright area too small")
        cx /= n; cy /= n

        // 3. Rays: the edge is where the picture turns dark and stays dark for 3 px.
        val edges = ArrayList<DoubleArray>()
        val rays = 72
        for (k in 0 until rays) {
            val a = k * 2 * PI / rays
            val dx = cos(a); val dy = sin(a)
            var r = 1.0
            var edge: DoubleArray? = null
            var darkRun = 0
            while (true) {
                val x = swiftRound(cx + dx * r); val y = swiftRound(cy + dy * r)
                if (x < 0 || y < 0 || x >= w || y >= h) break
                if (at(x, y) <= threshold) {
                    darkRun += 1
                    if (darkRun == 3) { edge = doubleArrayOf(cx + dx * (r - 2.5), cy + dy * (r - 2.5)); break }
                } else darkRun = 0
                r += 1
            }
            if (edge != null) edges += edge
        }
        if (edges.size < 12) return Result.None("edge found on ${edges.size} of $rays rays")

        var c = fit(edges) ?: return Result.None("no circle fits the edges")
        val kept = edges.filter { abs(hypot(it[0] - c[0], it[1] - c[1]) - c[2]) < maxOf(2.0, c[2] * 0.06) }
        val refit = if (kept.size >= 12) fit(kept) else null
        if (refit == null) return Result.None("edges do not lie on a circle")
        c = refit
        val spread = kept.sumOf { abs(hypot(it[0] - c[0], it[1] - c[1]) - c[2]) } / kept.size
        if (spread >= maxOf(1.5, c[2] * 0.04)) return Result.None(f("edges spread %.1f px from a circle", spread))

        // A real eyepiece circle is large, holds most of the bright area, and can be cropped by a sensible zoom
        // (iPhone 12 indoors without a scope, 2026-12-19: a dark room gave "circles" of 1% of the height, fit ×64).
        val radiusShare = c[2] / h
        if (radiusShare < MIN_RADIUS) return Result.None(f("circle too small (%.2f of the height)", radiusShare))
        val circlePixels = PI * c[2] * c[2]
        if (!(n >= 0.5 * minOf(circlePixels, total.toDouble()) && n <= 1.6 * circlePixels)) {
            return Result.None(f("bright area (%.0f px) is not the circle (%.0f px)", n, circlePixels))
        }

        // 4. The corners must be dark (below the threshold).
        val patch = maxOf(2, minOf(w, h) / 12)
        var cornersDark = 0
        for ((x0, y0) in listOf(0 to 0, (w - patch) to 0, 0 to (h - patch), (w - patch) to (h - patch))) {
            var s = 0.0
            for (y in y0 until y0 + patch) for (x in x0 until x0 + patch) s += at(x, y)
            if (s / (patch * patch) <= threshold) cornersDark++
        }
        if (cornersDark < 2) return Result.None("corners not dark ($cornersDark of 4)")

        // Brightness inside the circle only, and the share outside it.
        var inSum = 0.0; var inN = 0.0
        val r2 = (c[2] * 0.95) * (c[2] * 0.95)
        for (y in 0 until h) {
            val ddy = y - c[1]
            for (x in 0 until w) {
                val ddx = x - c[0]
                if (ddx * ddx + ddy * ddy <= r2) { inSum += at(x, y); inN += 1 }
            }
        }
        val insideMean = if (inN > 0) inSum / inN else frameMean
        val darkShare = (1 - minOf(circlePixels, total.toDouble()) / total).coerceIn(0.0, 1.0)
        val factor = fitFactor(c[0], c[1], c[2], w.toDouble(), h.toDouble())
        if (factor > MAX_FIT) return Result.None(f("no sensible zoom crops it (×%.1f)", factor))
        return Result.Found(Ring(c[0] / w, c[1] / h, c[2] / h, factor, insideMean, frameMean, darkShare, w.toDouble() / h))
    }

    /** Swift's `rounded()`: half away from zero. */
    private fun swiftRound(v: Double): Int = if (v >= 0) floor(v + 0.5).toInt() else -floor(-v + 0.5).toInt()

    /** Circle fit (Kåsa least squares): centre x, y and radius, or null when the points do not define one. */
    private fun fit(p: List<DoubleArray>): DoubleArray? {
        var sx = 0.0; var sy = 0.0; var sxx = 0.0; var syy = 0.0; var sxy = 0.0; var sxz = 0.0; var syz = 0.0; var sz = 0.0
        val m = p.size.toDouble()
        for (q in p) {
            val x = q[0]; val y = q[1]; val z = x * x + y * y
            sx += x; sy += y; sxx += x * x; syy += y * y; sxy += x * y; sxz += x * z; syz += y * z; sz += z
        }
        // Solve [sxx sxy sx; sxy syy sy; sx sy m] [A B C] = [sxz syz sz]; centre (A/2, B/2).
        val a = arrayOf(doubleArrayOf(sxx, sxy, sx), doubleArrayOf(sxy, syy, sy), doubleArrayOf(sx, sy, m))
        val b = doubleArrayOf(sxz, syz, sz)
        fun det(q: Array<DoubleArray>) = q[0][0] * (q[1][1] * q[2][2] - q[1][2] * q[2][1]) -
            q[0][1] * (q[1][0] * q[2][2] - q[1][2] * q[2][0]) + q[0][2] * (q[1][0] * q[2][1] - q[1][1] * q[2][0])
        val d = det(a)
        if (abs(d) <= 1e-9) return null
        val sol = DoubleArray(3) { i ->
            val q = Array(3) { r -> a[r].copyOf() }
            for (r in 0 until 3) q[r][i] = b[r]
            det(q) / d
        }
        val ccx = sol[0] / 2; val ccy = sol[1] / 2
        val rr = sol[2] + ccx * ccx + ccy * ccy
        if (rr <= 0) return null
        return doubleArrayOf(ccx, ccy, sqrt(rr))
    }

    /**
     * The smallest zoom factor ≥ 1 after which the frame (cropped around its centre) lies inside the circle, less a
     * margin. Pixels; the frame's centre is (width/2, height/2).
     */
    fun fitFactor(centreX: Double, centreY: Double, radius: Double, width: Double, height: Double): Double {
        val r = radius * (1 - EDGE_MARGIN)
        fun fits(z: Double): Boolean {
            val hw = width / (2 * z); val hh = height / (2 * z)
            for (sx in doubleArrayOf(-1.0, 1.0)) for (sy in doubleArrayOf(-1.0, 1.0)) {
                if (hypot(width / 2 + sx * hw - centreX, height / 2 + sy * hh - centreY) > r) return false
            }
            return true
        }
        if (fits(1.0)) return 1.0
        var lo = 1.0; var hi = 64.0
        if (!fits(hi)) return hi   // the frame's centre lies outside the circle: no zoom helps
        repeat(40) {
            val mid = (lo + hi) / 2
            if (fits(mid)) hi = mid else lo = mid
        }
        return hi
    }

    /**
     * The exposure correction (EV) that brings the image inside the circle to what the phone's metering aims for on
     * the whole frame: the black edge made it brighten everything. Negative = darker. Clamped to −3…+1.
     */
    fun meteringCorrection(insideMean: Double, frameMean: Double): Double {
        if (insideMean <= 1 || frameMean <= 1) return 0.0
        return (ln(frameMean / insideMean) / ln(2.0)).coerceIn(-3.0, 1.0)
    }

    /**
     * A [outW] px wide grey copy of a brightness plane ([w] × [h], row [stride]), each output pixel the mean of its
     * block, sampled every second source pixel (cheap: about a quarter of the plane is read, twice a second).
     * Returns the copy and its height.
     */
    fun downsample(y: ByteArray, w: Int, h: Int, stride: Int, outW: Int = SEARCH_WIDTH): Pair<ByteArray, Int> {
        val outH = maxOf(1, (h.toDouble() * outW / w).roundToInt())
        val out = ByteArray(outW * outH)
        for (oy in 0 until outH) {
            val y0 = oy * h / outH; val y1 = maxOf(y0 + 1, (oy + 1) * h / outH)
            for (ox in 0 until outW) {
                val x0 = ox * w / outW; val x1 = maxOf(x0 + 1, (ox + 1) * w / outW)
                var s = 0; var n = 0
                var yy = y0
                while (yy < y1) {
                    var xx = x0
                    val row = yy * stride
                    while (xx < x1) { s += y[row + xx].toInt() and 0xFF; n++; xx += 2 }
                    yy += 2
                }
                out[oy * outW + ox] = (if (n == 0) 0 else s / n).toByte()
            }
        }
        return out to outH
    }

    /**
     * The circle's offset as the person sees it on the upright (portrait) screen, in fractions of the picture's short
     * side (x right, y down): the sensor-layout offset turned by the sensor's orientation.
     */
    fun uprightOffset(ring: Ring, sensorOrientation: Int): Pair<Double, Double> {
        val x = ring.offsetX; val y = ring.offsetY
        return when (((sensorOrientation % 360) + 360) % 360) {
            90 -> Pair(-y, x)
            180 -> Pair(-x, -y)
            270 -> Pair(y, -x)
            else -> Pair(x, y)
        }
    }

    /** Which side the circle sits on when it is off-centre enough to cost zoom (over 5% of the short side), else null. */
    enum class Side { RIGHT, LEFT, LOW, HIGH }

    fun side(offsetX: Double, offsetY: Double): Side? {
        if (maxOf(abs(offsetX), abs(offsetY)) <= 0.05) return null
        return if (abs(offsetX) >= abs(offsetY)) (if (offsetX > 0) Side.RIGHT else Side.LEFT)
        else (if (offsetY > 0) Side.LOW else Side.HIGH)
    }

    /** What the Zoom tab and the remote show: the zoom Fit sets, the on-screen offset, and the correction in use. */
    data class Info(val fitZoom: Double, val offsetX: Double, val offsetY: Double, val meteringCorrection: Double) {
        val side get() = side(offsetX, offsetY)
    }

    /** The zoom after Fit: on cameras that zoom in the app the analysed frames are not zoomed, so the factor is absolute. */
    fun targetZoom(zoom: Double, maxZoom: Double, fitFactor: Double, framesZoomed: Boolean): Double =
        minOf(maxZoom, if (framesZoomed) zoom * fitFactor else maxOf(1.0, fitFactor))

    /** Swift's `(x * 10).rounded() / 10`. */
    fun tenth(v: Double): Double = swiftRound(v * 10).toDouble() / 10
}

/**
 * The iPhone's CameraModel.ringMeasured, without the camera: given each finding, decides what is published (only on a
 * real change), the metering correction (auto exposure, not locked, ring seen; changed only by ≥ 0.15 EV, or back to 0)
 * and which log lines to write (the ring when it appears, goes or its fit changes; the correction when it changes).
 * Not thread-safe: called on one thread (the analysis thread).
 */
class RingWatch {
    /** The ring as published (screen, remote, Fit), or null. */
    var published: EyepieceRing.Ring? = null
        private set
    /** The metering correction in use (EV, 0 = none). */
    var bias: Double = 0.0
        private set
    private var lastLog = ""

    class Outcome(val publishedChanged: Boolean, val biasChanged: Boolean, val lines: List<String>)

    /** [autoExposure]: auto exposure and not locked (the only case the correction applies, as on the iPhone). */
    fun measured(result: EyepieceRing.Result, autoExposure: Boolean, zoom: Double, maxZoom: Double, framesZoomed: Boolean): Outcome {
        val ring = (result as? EyepieceRing.Result.Found)?.ring
        val lines = ArrayList<String>()
        val a = published
        val changed = when {
            a == null && ring == null -> false
            a != null && ring != null -> abs(a.fitFactor - ring.fitFactor) > 0.04 * a.fitFactor ||
                abs(a.centreX - ring.centreX) > 0.02 || abs(a.centreY - ring.centreY) > 0.02
            else -> true
        }
        if (changed) published = ring
        var wanted = 0.0
        if (ring != null && autoExposure) wanted = EyepieceRing.tenth(EyepieceRing.meteringCorrection(ring.insideMean, ring.frameMean))
        var biasChanged = false
        if (abs(wanted - bias) >= 0.15 || (wanted == 0.0 && bias != 0.0)) {
            val was = bias
            bias = wanted
            biasChanged = true
            lines += String.format(Locale.US, "eyepiece ring: metering on the image only, correction %+.1f EV (was %+.1f)%s", wanted, was,
                if (ring != null) String.format(Locale.US, "; image %.0f, whole frame %.0f of 255", ring.insideMean, ring.frameMean) else "; no ring")
        }
        val text = if (ring != null) String.format(Locale.US,
            "seen: circle centre %.2f,%.2f, radius %.2f of the frame height, off-centre %+.2f,%+.2f; zoom ×%.2f crops it (%.1f → %.1f); %.0f%% of the frame dark",
            ring.centreX, ring.centreY, ring.radius, ring.offsetX, ring.offsetY, ring.fitFactor, zoom,
            EyepieceRing.targetZoom(zoom, maxZoom, ring.fitFactor, framesZoomed), ring.darkShare * 100)
        else "none (${(result as EyepieceRing.Result.None).why})"
        val key = if (ring == null) "none" else String.format(Locale.US, "%.1f %.2f %.2f", ring.fitFactor, ring.centreX, ring.centreY)
        if (key != lastLog && (ring != null || lastLog != "none")) {
            lastLog = key
            lines += "eyepiece ring: $text"
        }
        return Outcome(changed, biasChanged, lines)
    }
}
