// File: android/app/src/main/java/com/searchingfool/justscope/Registration.kt
// Description: How Lucky and Stack find where a frame's picture moved to (plan B6, reworked after the research note
//              RESEARCH-alignment-lucky-stacking.md, 2026-12-27). The methods and why:
//              - Phase correlation (Foroosh et al. 2002; Guizar-Sicairos et al. 2008): the frame and the reference are
//                each turned into a windowed 2^k × 2^k grid of the region inside the eyepiece circle, Fourier
//                transformed, and the normalised cross-power spectrum's peak gives the shift. One pass finds a shift
//                of up to half the grid, so there is no coarse-to-fine hand-off to fall off (the old ±4 px refine
//                rejected frames whose coarse step was a few pixels out). It is close to blind to brightness and
//                contrast changes (scintillation, thin cloud). The peak-to-sidelobe ratio (PSR) is the confidence
//                value: a low PSR means "no clear match" and the frame is refused, not guessed.
//              - The eyepiece ring is masked out (cosine taper inside the circle's edge): the black ring stays where it
//                is while the subject drifts on an untracked mount, and left in the match it "votes" for no shift.
//              - Refine: a ±2 px search at full resolution around the phase-correlation shift (LuckyImaging.bestOffset,
//                normalised windows, parabolic sub-pixel), refused when the best match is on the edge of the search.
//              - Acceptance: the normalised correlation (NCC) at the final shift must be at least MIN_NCC (0.5, the
//                gate the long Stack's picture search already used); the measured shifts must also agree with a
//                straight-line drift in time (DriftModel), which is what an untracked scope's sky does.
//              Cost (JVM measurement in RegistrationTest, a stand-in for the phone): one 256 × 256 FFT pair and its
//              inverse per frame plus the grid resampling, a few milliseconds; the refine is 25 window comparisons
//              instead of the old 81. Work is done on a downscaled brightness copy of the circle only, once per frame,
//              after capture (no per-live-frame cost), so the battery cost is a fraction of a second per photo.
//              Pure Kotlin (no android.*), unit-tested (RegistrationTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, B6 alignment rework)
// Created: 2026-12-27

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

object Registration {
    /** Largest phase-correlation grid side (a power of two). */
    const val GRID = 256
    /** Below this peak-to-sidelobe ratio there is no clear match (random noise peaks at about 4–5). */
    const val MIN_PSR = 7.0
    /** Least normalised correlation at the final shift for a frame to be used. */
    const val MIN_NCC = 0.5
    /** Pixels searched each way around the phase-correlation shift at full resolution. */
    const val REFINE_RANGE = 2
    /** Margin kept around windows (pixels) so a nearby shift stays inside the frame. */
    const val DRIFT_RANGE = 8
    /** Phase correlation is trusted up to this fraction of its grid each way (beyond it the peak wraps). iPhone: same. */
    const val RELIABLE_FRACTION = 0.35
    /** Tukey window α (iPhone FrameAlignment.weights: 0.25). */
    const val TUKEY_ALPHA = 0.25
    /** Circle taper: full weight inside 86 % of the radius, zero from 96 % (iPhone: 4 % margin, 10 % taper). */
    const val TAPER_INNER = 0.86
    const val TAPER_OUTER = 0.96
    /** Pixels counted by the weighted correlation (iPhone: weight ≥ 0.5). */
    const val NCC_WEIGHT = 0.5f

    /** The eyepiece's image circle in a frame's pixels. */
    data class Circle(val cx: Double, val cy: Double, val r: Double) {
        fun scaled(k: Double) = Circle(cx * k, cy * k, r * k)
    }

    /**
     * A frame region made ready for phase correlation: [n] × [n] values, weighted (window × circle mask) and zero
     * mean. Grid pixel (u, v) covers frame pixels from (x0 + u / scale, y0 + v / scale).
     */
    class Grid(val n: Int, val v: FloatArray, val scale: Double, val x0: Double, val y0: Double) {
        /** The grid's Fourier transform, made once (the reference is compared with every frame). */
        val spectrum: Pair<FloatArray, FloatArray> by lazy {
            val re = v.copyOf(); val im = FloatArray(n * n)
            Fft.forward2d(re, im, n)
            re to im
        }
    }

    /** The region used: the circle's bounding square (inside the frame), or the frame's centred square. */
    fun region(w: Int, h: Int, circle: Circle?): DoubleArray {
        if (circle == null) {
            val s = min(w, h).toDouble()
            return doubleArrayOf((w - s) / 2, (h - s) / 2, s)
        }
        val s = min(2 * circle.r, min(w, h).toDouble())
        val x0 = (circle.cx - s / 2).coerceIn(0.0, w - s); val y0 = (circle.cy - s / 2).coerceIn(0.0, h - s)
        return doubleArrayOf(x0, y0, s)
    }

    /** Grid side for a region of [side] pixels: the largest power of two up to [GRID] that the region holds. */
    fun gridSide(side: Double): Int {
        var n = GRID
        while (n > 16 && n > side) n /= 2
        return n
    }

    /**
     * The grid of [img] ([w] × [h] values, top row first) over [region] (x0, y0, side). Weight: a Tukey window on the
     * square times, with a [circle], a cosine taper from 90 % of the radius to the edge, so neither the square's edges
     * nor the black ring take part in the match.
     */
    fun grid(img: FloatArray, w: Int, h: Int, region: DoubleArray, circle: Circle?): Grid {
        val (x0, y0, side) = Triple(region[0], region[1], region[2])
        val n = gridSide(side)
        val scale = n / side
        val raw = FloatArray(n * n); val weight = FloatArray(n * n)
        // Boxes of 2.5 px or more are read every second pixel each way (a quarter of the reads; the mean barely changes).
        val step = if (scale <= 0.4) 2 else 1
        for (v in 0 until n) {
            val sy0 = floor(y0 + v / scale).toInt().coerceIn(0, h - 1)
            val sy1 = max(sy0 + 1, floor(y0 + (v + 1) / scale).toInt()).coerceAtMost(h)
            for (u in 0 until n) {
                val sx0 = floor(x0 + u / scale).toInt().coerceIn(0, w - 1)
                val sx1 = max(sx0 + 1, floor(x0 + (u + 1) / scale).toInt()).coerceAtMost(w)
                var s = 0f; var c = 0
                var yy = sy0
                while (yy < sy1) {
                    val r = yy * w
                    var xx = sx0
                    while (xx < sx1) { s += img[r + xx]; c++; xx += step }
                    yy += step
                }
                raw[v * n + u] = s / c
                var wt = tukey(u, n) * tukey(v, n)
                if (circle != null) {
                    val px = x0 + (u + 0.5) / scale; val py = y0 + (v + 0.5) / scale
                    wt *= circleTaper(hypot(px - circle.cx, py - circle.cy), circle.r)
                }
                weight[v * n + u] = wt.toFloat()
            }
        }
        var sw = 0.0; var sv = 0.0
        for (i in raw.indices) { sw += weight[i]; sv += weight[i] * raw[i] }
        val mean = if (sw > 0) (sv / sw).toFloat() else 0f
        return Grid(n, FloatArray(n * n) { (raw[it] - mean) * weight[it] }, scale, x0, y0)
    }

    /** Tukey window, α = 0.25 (half cosine over the outer 12.5 % at each end), as the iPhone's FrameAlignment. */
    internal fun tukey(i: Int, n: Int): Double {
        val a = TUKEY_ALPHA
        val x = (i + 0.5) / n
        return when {
            x < a / 2 -> 0.5 * (1 - cos(2 * PI * x / a))
            x > 1 - a / 2 -> 0.5 * (1 - cos(2 * PI * (1 - x) / a))
            else -> 1.0
        }
    }

    /**
     * 1 inside 86 % of the radius, falling as a cosine to 0 at 96 % (the iPhone's 4 % margin and 10 % taper): the
     * circle's soft edge and the black ring are left out.
     */
    internal fun circleTaper(d: Double, r: Double): Double {
        val inner = TAPER_INNER * r; val outer = TAPER_OUTER * r
        return when {
            d <= inner -> 1.0
            d >= outer -> 0.0
            else -> 0.5 * (1 + cos(PI * (d - inner) / (outer - inner)))
        }
    }

    /** Weight of grid pixel (u, v) of an [n]-side grid at 1:1 whose top-left is frame pixel (x0, y0). */
    fun weights(n: Int, x0: Double, y0: Double, circle: Circle?): FloatArray = FloatArray(n * n) { i ->
        val u = i % n; val v = i / n
        var wt = tukey(u, n) * tukey(v, n)
        if (circle != null) wt *= circleTaper(hypot(x0 + u + 0.5 - circle.cx, y0 + v + 0.5 - circle.cy), circle.r)
        wt.toFloat()
    }

    /**
     * Result of a phase correlation: the shift onto the reference in frame pixels, how sure it is, and whether the
     * peak lies beyond [RELIABLE_FRACTION] of the grid each way (a wrapped peak: not trusted, as on the iPhone).
     */
    data class Phase(val shift: Shift, val psr: Double, val beyondRange: Boolean = false)

    /**
     * Shift that moves [frame]'s content onto [reference]'s (both grids of the same region and size): the frame's
     * pixel at q belongs at q + shift. Null when the grids differ.
     */
    fun phaseShift(reference: Grid, frame: Grid): Phase? {
        val n = reference.n
        if (frame.n != n) return null
        val (ar, ai) = reference.spectrum
        val br = frame.v.copyOf(); val bi = FloatArray(n * n)
        Fft.forward2d(br, bi, n)
        // Cross-power spectrum frame · conj(reference), normalised: its inverse peaks where the frame's content moved.
        for (i in 0 until n * n) {
            val re = br[i] * ar[i] + bi[i] * ai[i]
            val im = bi[i] * ar[i] - br[i] * ai[i]
            val m = sqrt(re * re + im * im)
            if (m > 1e-12f) { br[i] = re / m; bi[i] = im / m } else { br[i] = 0f; bi[i] = 0f }
        }
        Fft.inverse2d(br, bi, n)
        var best = 0
        for (i in 1 until n * n) if (br[i] > br[best]) best = i
        val bx = best % n; val by = best / n
        fun at(x: Int, y: Int) = br[((y + n) % n) * n + (x + n) % n].toDouble()
        fun vertex(a: Double, b: Double, c: Double): Double {
            val d = a - 2 * b + c
            return if (d < 0) (0.5 * (a - c) / d).coerceIn(-0.5, 0.5) else 0.0
        }
        val px = bx + vertex(at(bx - 1, by), at(bx, by), at(bx + 1, by))
        val py = by + vertex(at(bx, by - 1), at(bx, by), at(bx, by + 1))
        // Peak-to-sidelobe ratio: the peak against the plane outside an 11 × 11 square around it.
        var s = 0.0; var s2 = 0.0; var c = 0
        for (y in 0 until n) for (x in 0 until n) {
            val ddx = min(abs(x - bx), n - abs(x - bx)); val ddy = min(abs(y - by), n - abs(y - by))
            if (ddx <= 5 && ddy <= 5) continue
            val v = br[y * n + x].toDouble(); s += v; s2 += v * v; c++
        }
        val mean = s / c; val sd = sqrt(max(1e-18, s2 / c - mean * mean))
        val psr = (br[best] - mean) / sd
        val mx = if (px > n / 2.0) px - n else px; val my = if (py > n / 2.0) py - n else py
        val limit = n * RELIABLE_FRACTION
        // The frame's content moved by +m grid pixels; the shift onto the reference is the opposite, in frame pixels.
        return Phase(Shift(-mx / reference.scale, -my / reference.scale), psr, abs(mx) > limit || abs(my) > limit)
    }

    /**
     * Normalised correlation of two equal-size normalised windows (zero mean, unit spread, as AstroPixels.normalised
     * makes them): 1 identical, 0 unrelated.
     */
    fun ncc(a: FloatArray, b: FloatArray): Double {
        if (a.isEmpty() || a.size != b.size) return 0.0
        var s = 0.0
        for (i in a.indices) s += a[i].toDouble() * b[i]
        return s / a.size
    }

    /**
     * Correlation of frame(x + dx, y + dy) with reference(x, y), both [w] × [h] (top row first), over the buffer minus
     * [inset], counting only pixels whose [weights] are at least [NCC_WEIGHT] (the iPhone's FrameAlignment.ncc): the
     * ring and the window's edges do not take part. 0 when too few pixels or no spread.
     */
    fun nccWeighted(frame: FloatArray, reference: FloatArray, w: Int, h: Int, inset: Int, dx: Int, dy: Int,
                    weights: FloatArray?, frameWeights: FloatArray? = null): Double {
        var n = 0.0; var sf = 0.0; var sr = 0.0; var sff = 0.0; var srr = 0.0; var sfr = 0.0
        for (y in inset until h - inset) {
            val fy = y + dy
            if (fy < 0 || fy >= h) continue
            for (x in inset until w - inset) {
                val fx = x + dx
                if (fx < 0 || fx >= w) continue
                if (weights != null && weights[y * w + x] < NCC_WEIGHT) continue
                if (frameWeights != null && frameWeights[fy * w + fx] < NCC_WEIGHT) continue
                val a = frame[fy * w + fx].toDouble(); val b = reference[y * w + x].toDouble()
                n++; sf += a; sr += b; sff += a * a; srr += b * b; sfr += a * b
            }
        }
        if (n <= 16) return 0.0
        val cov = sfr - sf * sr / n; val vf = sff - sf * sf / n; val vr = srr - sr * sr / n
        if (vf <= 0 || vr <= 0) return 0.0
        return cov / sqrt(vf * vr)
    }

    /** Zero mean, unit spread measured over the pixels whose [wt] is at least [NCC_WEIGHT] (the ring left out). */
    fun normalisedWeighted(g: FloatArray, wt: FloatArray): FloatArray {
        var n = 0; var m = 0.0
        for (i in g.indices) if (wt[i] >= NCC_WEIGHT) { m += g[i]; n++ }
        if (n < 16) return AstroPixels.normalised(g)
        m /= n
        var v = 0.0
        for (i in g.indices) if (wt[i] >= NCC_WEIGHT) v += (g[i] - m) * (g[i] - m)
        val sd = max(1e-6, sqrt(v / n))
        return FloatArray(g.size) { ((g[it] - m) / sd).toFloat() }
    }

    /**
     * The ±[range] search around ([cx], [cy]) of [LuckyImaging.bestOffset], weighted: each pixel's squared difference
     * counts by the reference's weight times the frame's weight at the matched place, so neither window's eyepiece
     * ring (fixed in the frame while the subject drifts) votes for "no shift" (found by the off-centre test: the ring
     * in the window pulled every frame onto the search's edge). Null when the best match is on the edge of the search
     * or too few pixels count.
     */
    fun bestOffsetWeighted(frame: FloatArray, reference: FloatArray, frameWeights: FloatArray, referenceWeights: FloatArray,
                           w: Int, h: Int, inset: Int, range: Int, cx: Int, cy: Int): Shift? {
        if (w <= 2 * inset + 4 || h <= 2 * inset + 4) return null
        val side = 2 * range + 1
        val cost = DoubleArray(side * side) { Double.MAX_VALUE }
        for (oy in -range..range) for (ox in -range..range) {
            val dx = cx + ox; val dy = cy + oy
            var s = 0.0; var ws = 0.0
            for (y in inset until h - inset) {
                val fy = y + dy
                if (fy < 0 || fy >= h) continue
                for (x in inset until w - inset) {
                    val fx = x + dx
                    if (fx < 0 || fx >= w) continue
                    val wt = referenceWeights[y * w + x] * frameWeights[fy * w + fx]
                    if (wt <= 0f) continue
                    val d = (frame[fy * w + fx] - reference[y * w + x]).toDouble()
                    s += wt * d * d; ws += wt
                }
            }
            if (ws > 16) cost[(oy + range) * side + (ox + range)] = s / ws
        }
        var best = 0
        for (i in cost.indices) if (cost[i] < cost[best]) best = i
        if (cost[best] == Double.MAX_VALUE) return null
        val bx = best % side; val by = best / side
        if (bx <= 0 || by <= 0 || bx >= side - 1 || by >= side - 1) return null
        fun vertex(a: Double, b: Double, c: Double): Double {
            val den = a - 2 * b + c
            return if (den > 0) (0.5 * (a - c) / den).coerceIn(-0.5, 0.5) else 0.0
        }
        val fx = vertex(cost[best - 1], cost[best], cost[best + 1])
        val fy = vertex(cost[best - side], cost[best], cost[best + side])
        return Shift(cx + bx - range + fx, cy + by - range + fy)
    }

    /** Largest power of two up to [cap] that is at most [side] (at least 16). */
    fun pow2AtMost(side: Int, cap: Int = GRID): Int {
        var n = cap
        while (n > 16 && n > side) n /= 2
        return n
    }

    /**
     * The fine step, the iPhone's FrameAlignment.Aligner.refine: from a starting shift (the coarse phase correlation,
     * a planet's centroid difference, or the drift line's prediction), a phase correlation on an [n] × [n] window at
     * full resolution of the image it is given (trusted to ±[RELIABLE_FRACTION]·n, about ±89 px for n = 256), then a
     * ±[REFINE_RANGE] px search with a sub-pixel fit, accepted only when the phase correlation is clear
     * ([MIN_PSR]), not wrapped, the search's best match is not on its edge, and the weighted correlation at the result
     * reaches [MIN_NCC]. This removes the coarse-to-fine hand-off failure: a coarse grid pixel of the circle is about
     * 5 full-resolution pixels, more than a ±2 px search can absorb (B6 review H2, 2026-12-27).
     * The window's weights are made in frame coordinates for each frame, so the fixed eyepiece ring stays masked
     * whatever the shift (review L1 on the iPhone).
     * Cost: one n² FFT pair and inverse plus 25 window comparisons per frame (n = 256: a few ms on the JVM).
     */
    class Refiner(val reference: LumaImage, val x0: Int, val y0: Int, val n: Int, val circle: Circle?) {
        private val refGrid = grid(reference.v, reference.w, reference.h, doubleArrayOf(x0.toDouble(), y0.toDouble(), n.toDouble()), circle)
        private val refWeights = weights(n, x0.toDouble(), y0.toDouble(), circle)
        private val refWindow = normalisedWeighted(AstroPixels.crop(reference, x0, y0, n, n), refWeights)

        /** Outcome of one refine: the shift onto the reference (null when refused), its scores, and why refused. */
        class Out(val shift: Shift?, val psr: Double?, val ncc: Double?, val why: String?, val edge: Boolean = false)

        fun refine(frame: LumaImage, start: Shift): Out {
            val w = reference.w; val h = reference.h
            if (frame.w != w || frame.h != h) return Out(null, null, null, "size")
            val cx = Math.round(start.dx).toInt(); val cy = Math.round(start.dy).toInt()
            if (abs(cx) >= w / 2 || abs(cy) >= h / 2) return Out(null, null, null, "start outside the frame", true)
            val fx0 = x0 - cx; val fy0 = y0 - cy
            val fg = grid(frame.v, w, h, doubleArrayOf(fx0.toDouble(), fy0.toDouble(), n.toDouble()), circle)
            val p = phaseShift(refGrid, fg) ?: return Out(null, null, null, "fine unreadable")
            if (p.beyondRange) return Out(null, p.psr, null, "fine beyond range", true)
            if (p.psr < MIN_PSR) return Out(null, p.psr, null, "fine psr")
            // In the window, the frame's content at q belongs at q + s; the search's offset d (frame(x + d) ~ ref(x))
            // is therefore −s, and the whole shift is the start minus d.
            val ccx = Math.round(-p.shift.dx).toInt(); val ccy = Math.round(-p.shift.dy).toInt()
            // The frame window's weights in frame coordinates: the ring is where it is in the frame, whatever the shift.
            val frameWeights = weights(n, fx0.toDouble(), fy0.toDouble(), circle)
            val frameWindow = normalisedWeighted(AstroPixels.crop(frame, fx0, fy0, n, n), frameWeights)
            val inset = max(abs(ccx), abs(ccy)) + REFINE_RANGE + 1
            if (n <= 2 * inset + 4) return Out(null, p.psr, null, "fine beyond range", true)
            val d = bestOffsetWeighted(frameWindow, refWindow, frameWeights, refWeights, n, n, inset, REFINE_RANGE, ccx, ccy)
                ?: return Out(null, p.psr, null, "edge", true)
            val c = nccWeighted(frameWindow, refWindow, n, n, inset, Math.round(d.dx).toInt(), Math.round(d.dy).toInt(), refWeights, frameWeights)
            if (c < MIN_NCC) return Out(null, p.psr, c, "ncc")
            return Out(Shift(cx - d.dx, cy - d.dy), p.psr, c, null)
        }
    }

    /**
     * Where the fine window goes (review M1, 2026-12-27): the [side] × [side] tile with the most gradient energy inside
     * the eyepiece [circle] (or the whole image), searched on [img] in steps of a quarter tile. A bird or a crescent off
     * centre is then measured where its detail is, not in blank sky at the circle's centre. Returns the tile's
     * top-left. Cost: one pass of absolute gradients over [img] (callers give a downscaled copy).
     */
    fun bestTile(img: LumaImage, side: Int, circle: Circle?): Pair<Int, Int> {
        val w = img.w; val h = img.h
        val s = min(side, min(w, h))
        // Gradient energy per pixel, masked to the circle's inside.
        val e = DoubleArray(w * h)
        for (y in 1 until h - 1) for (x in 1 until w - 1) {
            if (circle != null && hypot(x + 0.5 - circle.cx, y + 0.5 - circle.cy) > TAPER_INNER * circle.r) continue
            val i = y * w + x
            e[i] = (abs(img.v[i + 1] - img.v[i - 1]) + abs(img.v[i + w] - img.v[i - w])).toDouble()
        }
        // Summed-area table, so each tile's sum is four reads.
        val sat = DoubleArray((w + 1) * (h + 1))
        for (y in 0 until h) { var row = 0.0; for (x in 0 until w) { row += e[y * w + x]; sat[(y + 1) * (w + 1) + x + 1] = sat[y * (w + 1) + x + 1] + row } }
        fun sum(x: Int, y: Int) = sat[(y + s) * (w + 1) + x + s] - sat[y * (w + 1) + x + s] - sat[(y + s) * (w + 1) + x] + sat[y * (w + 1) + x]
        val step = max(1, s / 4)
        val cxDefault = circle?.cx ?: (w / 2.0); val cyDefault = circle?.cy ?: (h / 2.0)
        var best = Pair(((cxDefault - s / 2.0).toInt()).coerceIn(0, w - s), ((cyDefault - s / 2.0).toInt()).coerceIn(0, h - s))
        var bestE = -1.0
        var y = 0
        while (y <= h - s) {
            var x = 0
            while (x <= w - s) {
                val v = sum(x, y)
                if (v > bestE) { bestE = v; best = Pair(x, y) }
                x += step
            }
            y += step
        }
        return best
    }

    /**
     * Straight-line drift of the shift in time (an untracked scope: the sky moves at a near-constant rate), fitted
     * robustly (Theil–Sen: the median of the pairwise slopes, per axis), so a few wrong matches cannot pull it.
     */
    class DriftModel(val ax: Double, val vx: Double, val ay: Double, val vy: Double, val t0: Double,
                     val samples: Int, val spread: Double) {
        fun predict(t: Double) = Shift(ax + vx * (t - t0), ay + vy * (t - t0))

        /** How far [s] at time [t] is off the line (pixels). */
        fun miss(t: Double, s: Shift) = predict(t).let { hypot(s.dx - it.dx, s.dy - it.dy) }

        /** A shift this far off the line is a wrong match: four robust spreads, at least [MIN_TOLERANCE] px. */
        val tolerance get() = max(MIN_TOLERANCE, 4 * spread)

        companion object {
            const val MINIMUM_SAMPLES = 4
            /** iPhone DriftLine.minTolerance: 8 px. */
            const val MIN_TOLERANCE = 8.0

            /** Null with fewer than [MINIMUM_SAMPLES] samples or no spread in time. */
            fun fit(samples: List<Pair<Double, Shift>>): DriftModel? {
                if (samples.size < MINIMUM_SAMPLES) return null
                val t0 = samples.map { it.first }.sorted()[samples.size / 2]
                fun line(value: (Shift) -> Double): Pair<Double, Double>? {
                    val slopes = ArrayList<Double>()
                    for (i in samples.indices) for (j in i + 1 until samples.size) {
                        val dt = samples[j].first - samples[i].first
                        if (abs(dt) > 1e-9) slopes += (value(samples[j].second) - value(samples[i].second)) / dt
                    }
                    if (slopes.isEmpty()) return null
                    slopes.sort()
                    val v = slopes[slopes.size / 2]
                    val a = samples.map { value(it.second) - v * (it.first - t0) }.sorted()[samples.size / 2]
                    return a to v
                }
                val (ax, vx) = line { it.dx } ?: return null
                val (ay, vy) = line { it.dy } ?: return null
                val probe = DriftModel(ax, vx, ay, vy, t0, samples.size, 0.0)
                val misses = samples.map { probe.miss(it.first, it.second) }.sorted()
                val mad = 1.4826 * misses[misses.size / 2]
                return DriftModel(ax, vx, ay, vy, t0, samples.size, mad)
            }
        }
    }

    /** Compact per-frame record for the log: "i:dx,dy psr ncc t gyro-prediction turn reason". */
    fun note(i: Int, s: Shift?, psr: Double?, ncc: Double?, why: String?, t: Double?, gyro: Shift?, turn: DoubleArray? = null): String {
        val parts = ArrayList<String>()
        parts += "$i:" + (s?.let { String.format(Locale.US, "%.1f,%.1f", it.dx, it.dy) } ?: "-")
        psr?.let { parts += String.format(Locale.US, "psr%.1f", it) }
        ncc?.let { parts += String.format(Locale.US, "ncc%.2f", it) }
        t?.let { parts += String.format(Locale.US, "t%.3f", it) }
        gyro?.let { parts += String.format(Locale.US, "gyro%.0f,%.0f", it.dx, it.dy) }
        turn?.let { parts += String.format(Locale.US, "turn%.5f,%.5f", it[0], it[1]) }
        why?.let { parts += it }
        return parts.joinToString(" ")
    }

    /** The middle half of [times] (the frames considered for the reference); all when times are unknown. */
    fun middleInTime(candidates: List<Int>, times: List<Double?>): List<Int> {
        val known = candidates.filter { times.getOrNull(it) != null }
        if (known.size < 4) return candidates
        val sorted = known.map { times[it]!! }.sorted()
        val lo = sorted[sorted.size / 4]; val hi = sorted[(sorted.size * 3) / 4]
        return known.filter { times[it]!! in lo..hi }.ifEmpty { candidates }
    }
}

/**
 * Stack's line-up (pure, unit-tested): each photo's shift onto the reference from a small whole-photo copy (phase
 * correlation inside the eyepiece circle) refined on a half-resolution patch around the circle's centre, with the same
 * gates and drift line as Lucky. Frames that fail are replaced by the next sharpest (spares). No "the phone was still,
 * so add it unshifted" step: the subject or the sky may have moved even when the phone did not (research note).
 */
object StackAlign {
    /**
     * One photo: [small] its brightness at [smallScale] of full size ([sw] × [sh]); [patch] a [pw] × [ph] brightness
     * patch at [patchScale] of full size whose top-left is ([left], [top]) full-resolution pixels (the same place for
     * every photo); [time] when it was taken (any unit, same for all).
     */
    class Frame(val small: FloatArray, val sw: Int, val sh: Int, val smallScale: Double,
                val patch: FloatArray, val pw: Int, val ph: Int, val patchScale: Double, val left: Int, val top: Int,
                val time: Double)

    /** Shifts in Lucky's sense (a photo's pixel q belongs at q + shift on the reference), full-resolution pixels. */
    class Outcome(val shifts: Map<Int, Shift>, val notes: List<String>, val fromSpares: Int, val offDrift: Int,
                  val byDrift: Int, val drift: Registration.DriftModel?, val tooFar: List<Int>)

    /** Side of the reference window compared in the patch (patch pixels). */
    const val WINDOW = 256

    /**
     * Lines [order] (best first, reference excluded) up on [ref] until [target] photos are kept besides it. [circle]:
     * the eyepiece circle in the small copies' pixels, or null. [fullWidth]: photo width (a shift over 5 % is too far).
     */
    fun align(frames: List<Frame>, ref: Int, order: List<Int>, target: Int, circle: Registration.Circle?, fullWidth: Int,
              kept: Set<Int> = emptySet()): Outcome {
        val r = frames[ref]
        val region = Registration.region(r.sw, r.sh, circle)
        val refGrid = Registration.grid(r.small, r.sw, r.sh, region, circle)
        // The fine step works on the half-resolution patch (the same place in every photo), at 1:1 of the patch: a
        // power-of-two window in its middle, with the circle in patch pixels so the ring stays masked (review H2).
        val win = Registration.pow2AtMost(min(WINDOW, min(r.pw, r.ph) - 2 * (Registration.DRIFT_RANGE + 1)), WINDOW)
        val wx = (r.pw - win) / 2; val wy = (r.ph - win) / 2
        fun patchImage(f: Frame) = LumaImage(f.pw, f.ph, f.patch)
        val k = r.patchScale
        val patchCircle = circle?.let {
            Registration.Circle((it.cx / r.smallScale - r.left) * k, (it.cy / r.smallScale - r.top) * k, it.r / r.smallScale * k)
        }
        val refiner = Registration.Refiner(patchImage(r), wx, wy, win, patchCircle)
        val notes = ArrayList<String>()
        val tooFar = ArrayList<Int>()

        /** The fine step from a first estimate (full-resolution shift); null with a reason. */
        fun refine(i: Int, guess: Shift, psr: Double?, label: String?): Shift? {
            val f = frames[i]
            if (f.pw != r.pw || f.ph != r.ph) { notes += Registration.note(i, null, psr, null, "size", f.time, null); return null }
            val o = refiner.refine(patchImage(f), Shift(guess.dx * k, guess.dy * k))
            var shift: Shift? = null
            val why = when {
                o.shift == null -> o.why
                else -> {
                    val s = Shift(o.shift.dx / k, o.shift.dy / k)
                    if (max(abs(s.dx), abs(s.dy)) > fullWidth * 0.05) { tooFar += i; "too far" } else { shift = s; null }
                }
            }
            notes += Registration.note(i, shift ?: guess, o.psr ?: psr, o.ncc, listOfNotNull(label, why).joinToString(": ").ifEmpty { null }, f.time, null)
            return shift
        }

        fun lineUp(i: Int): Shift? {
            val f = frames[i]
            if (f.sw != r.sw || f.sh != r.sh) { notes += Registration.note(i, null, null, null, "size", f.time, null); return null }
            val p = Registration.phaseShift(refGrid, Registration.grid(f.small, f.sw, f.sh, region, circle))
            if (p == null || p.beyondRange || p.psr < Registration.MIN_PSR) {
                notes += Registration.note(i, p?.shift?.let { Shift(it.dx / f.smallScale, it.dy / f.smallScale) }, p?.psr, null,
                    if (p?.beyondRange == true) "beyond range" else "psr", f.time, null)
                return null
            }
            return refine(i, Shift(p.shift.dx / f.smallScale, p.shift.dy / f.smallScale), p.psr, null)
        }

        val shifts = LinkedHashMap<Int, Shift>().apply { put(ref, Shift.ZERO) }
        val tried = HashSet<Int>(); val failed = ArrayList<Int>()
        // 1. Best first until enough line up.
        for (i in order) {
            if (shifts.size - 1 >= target) break
            tried += i
            val s = lineUp(i)
            if (s != null) shifts[i] = s else failed += i
        }
        // 2. The drift line: matches off it are wrong; failed photos are searched around its prediction.
        fun samples() = shifts.entries.map { frames[it.key].time to it.value }
        var drift = Registration.DriftModel.fit(samples())
        var offDrift = 0
        drift?.let { d ->
            for ((i, s) in shifts.entries.toList()) {
                if (i != ref && d.miss(frames[i].time, s) > d.tolerance) {
                    shifts.remove(i); failed += i; offDrift++
                    notes += Registration.note(i, s, null, null, String.format(Locale.US, "off drift by %.1f px", d.miss(frames[i].time, s)), frames[i].time, null)
                }
            }
            if (offDrift > 0) drift = Registration.DriftModel.fit(samples()) ?: d
        }
        var byDrift = 0
        fun byLine(i: Int): Shift? {
            val d = drift ?: return null
            val s = refine(i, d.predict(frames[i].time), null, "drift") ?: return null
            return if (d.miss(frames[i].time, s) > d.tolerance) null else s.also { byDrift++ }
        }
        // 3. Fill up: photos not tried yet the usual way (checked against the line), failed ones around the line.
        for (i in order) {
            if (shifts.size - 1 >= target) break
            if (i in shifts) continue
            val s = if (i !in tried) {
                tried += i
                lineUp(i)?.let { s -> drift?.let { d -> if (d.miss(frames[i].time, s) > d.tolerance) null else s } ?: s } ?: byLine(i)
            } else byLine(i)
            if (s != null) shifts[i] = s
        }
        val fromSpares = shifts.keys.count { it != ref && kept.isNotEmpty() && it !in kept }
        return Outcome(shifts, notes, fromSpares, offDrift, byDrift, drift, tooFar.distinct())
    }
}

/** Where Stack measures: the eyepiece circle in a small grey copy, and the half-resolution patch's side. */
object StackRegion {
    /** Patch side (half-resolution pixels) around the circle's centre: 1024 full-resolution pixels. */
    const val PATCH = 512

    /** The eyepiece circle in the pixels of a grey copy [g] (0..255, [w] × [h]), or null when none is seen. */
    fun circle(g: IntArray, w: Int, h: Int): Registration.Circle? {
        val bytes = ByteArray(g.size) { g[it].coerceIn(0, 255).toByte() }
        val (small, sh) = EyepieceRing.downsample(bytes, w, h, w)
        val found = EyepieceRing.find(small, EyepieceRing.SEARCH_WIDTH, sh) as? EyepieceRing.Result.Found ?: return null
        val r = found.ring
        return Registration.Circle(r.centreX * w, r.centreY * h, r.radius * h)
    }
}

/** Radix-2 complex FFT (in place) on separate real and imaginary arrays; 2D by rows then columns. */
object Fft {
    private val twiddles = HashMap<Int, Pair<FloatArray, FloatArray>>()

    private fun table(n: Int): Pair<FloatArray, FloatArray> = synchronized(twiddles) {
        twiddles.getOrPut(n) { Pair(FloatArray(n / 2) { cos(-2 * PI * it / n).toFloat() }, FloatArray(n / 2) { sin(-2 * PI * it / n).toFloat() }) }
    }

    /** One transform of length [n] (a power of two) over re[off + k·step], im[...]; [inverse] unscaled. */
    fun transform(re: FloatArray, im: FloatArray, off: Int, step: Int, n: Int, inverse: Boolean) {
        var j = 0
        for (i in 0 until n - 1) {
            if (i < j) {
                val a = off + i * step; val b = off + j * step
                val tr = re[a]; re[a] = re[b]; re[b] = tr
                val ti = im[a]; im[a] = im[b]; im[b] = ti
            }
            var k = n shr 1
            while (k <= j) { j -= k; k = k shr 1 }
            j += k
        }
        val (c, s) = table(n)
        var len = 2
        while (len <= n) {
            val half = len / 2; val stride = n / len
            var start = 0
            while (start < n) {
                for (k in 0 until half) {
                    val wr = c[k * stride]; val wi = if (inverse) -s[k * stride] else s[k * stride]
                    val a = off + (start + k) * step; val b = off + (start + k + half) * step
                    val xr = re[b] * wr - im[b] * wi; val xi = re[b] * wi + im[b] * wr
                    re[b] = re[a] - xr; im[b] = im[a] - xi
                    re[a] += xr; im[a] += xi
                }
                start += len
            }
            len = len shl 1
        }
    }

    fun forward2d(re: FloatArray, im: FloatArray, n: Int) {
        for (r in 0 until n) transform(re, im, r * n, 1, n, false)
        for (c in 0 until n) transform(re, im, c, n, n, false)
    }

    /** Inverse 2D transform, scaled by 1/n². */
    fun inverse2d(re: FloatArray, im: FloatArray, n: Int) {
        for (r in 0 until n) transform(re, im, r * n, 1, n, true)
        for (c in 0 until n) transform(re, im, c, n, n, true)
        val k = 1f / (n * n)
        for (i in re.indices) { re[i] *= k; im[i] *= k }
    }
}
