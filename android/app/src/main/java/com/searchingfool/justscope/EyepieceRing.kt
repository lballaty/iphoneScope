// File: android/app/src/main/java/com/searchingfool/justscope/EyepieceRing.kt
// Description: Finds the eyepiece's image circle (the round picture inside the dark ring) in a live frame, the port of
//              the iPhone's DigiScope/EyepieceRing.swift (feat/photonaming bf8babc), with the same steps, thresholds and
//              log wording:
//                1. dark and bright are split by the frame's own histogram (Otsu), never a fixed level;
//                2. the rays start from the middle of the bright area, wherever it is, not from the frame's centre;
//                3. along each of 72 rays the edge is where the picture turns dark for good (dark from there to the
//                   frame's edge, 3 px at least); the circle is chosen by consensus (the circle through three edges
//                   that most edges agree with) and fitted by least squares (Kåsa) to the edges on it;
//                4. a ring counts only when it is large (radius ≥ 0.2 of the height), holds the bright area, the
//                   corners are dark, its centre is in the frame, its edge is seen over at least 150° (a circle cut by
//                   the frame's edges is found from its visible arcs) and a zoom of at most ×8 crops it.
//              Partial circles (2026-12-25, ringfixes): designed on the iPhone (feat/photonaming EyepieceRing.swift) and
//              ported with the same algorithm, thresholds and log wording.
//              From the circle: the zoom factor that just crops the ring away (4% margin; digital zoom crops around
//              the frame's centre, so an off-centre circle needs more), the offset from the centre, and the mean
//              brightness inside the circle for metering on the image only.
//              Works on a 120 px wide grey copy of the analysis stream's brightness plane, in the sensor's own landscape
//              layout, which is what the iPhone analyses too. RingWatch holds the iPhone's ringMeasured logic (publish on
//              a real change, metering correction with hysteresis, log on a change) so it is unit-tested.
//              Zoom (iPhone on-scope test 2026-12-25, two defects): rings are kept in zoom-1 terms, so Fit sets the same
//              zoom from any zoom; each frame is read with the zoom it was really taken at (FrameZoomLog, from the
//              capture results; frames not yet at the asked zoom are skipped); RingKeeper keeps a ring seen whole valid
//              while zooming in shows only an arc (mapped through the zoom; dropped when the phone is handled, after
//              10 minutes, or when the whole circle should be in view but is not seen).
//              Pure Kotlin, no Android classes.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-ring)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes):
//              partial circles (port of the iPhone's design); follow-ups: kept ring dropped after 3 s unseen at one zoom
//              with enough of it in view, or when found again moved over 0.05; hint names the black's side and the control
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a08f7c27d5a372940): Result.None carries a typed reason (NoRingKind, the iPhone's
//              EyepieceRing.NoRing.Kind) beside its log text; only noDarkEdge and cornersNotDark say "no telescope"

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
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
     * [darkShare]: share of the frame outside the circle; [aspect]: width / height; [arcDegrees]: how much of the
     * circle's edge was seen (10° steps), under 360 when the frame cuts the circle.
     */
    data class Ring(val centreX: Double, val centreY: Double, val radius: Double, val fitFactor: Double,
                    val insideMean: Double, val frameMean: Double, val darkShare: Double, val aspect: Double,
                    val arcDegrees: Int = 360) {
        /** Circle centre's offset from the frame's centre, fraction of the frame's height (x right, y down). */
        val offsetX get() = (centreX - 0.5) * aspect
        val offsetY get() = centreY - 0.5
    }

    sealed class Result {
        data class Found(val ring: Ring) : Result()
        /** [why]: the text for the log; [kind]: the typed reason (a reason made from text alone is [NoRingKind.OTHER]). */
        data class None(val why: String, val kind: NoRingKind = NoRingKind.OTHER, val dark: Double? = null) : Result() {
            /**
             * This reading says "no telescope" (the iPhone's NoRing.saysNoTelescope): a reason that found no circle, or an
             * arc whose dark side is not black (a room's darker part); an arc with a black surround (a telescope zoomed
             * in) never counts.
             */
            val saysNoTelescope: Boolean get() =
                if (kind == NoRingKind.PARTIAL_ARC) (dark ?: 0.0) >= BLACK_SURROUND else kind.noCircleFound
        }
    }

    /**
     * An eyepiece's surround is near black, so an arc whose dark side is at least this bright (0–255) is a room's darker
     * part (iPhone 12 desk 2027-01-01: partialArc with the dark side at 50–69).
     */
    const val BLACK_SURROUND = 25.0

    /**
     * Why the finder found no ring, as a typed reason (the smart suggestion "No telescope seen" reads the kind, never the
     * text; operator 2027-01-01). [key] is the iPhone's raw value, as in the [RING_REASONS] log line.
     */
    enum class NoRingKind(val key: String) {
        FRAME_TOO_SMALL("frameTooSmall"), ONE_BRIGHTNESS("oneBrightness"), NO_DARK_EDGE("noDarkEdge"),
        BRIGHT_AREA_TOO_SMALL("brightAreaTooSmall"), FEW_EDGES("fewEdges"), NO_CIRCLE("noCircle"), NOT_ON_CIRCLE("notOnCircle"),
        EDGES_SPREAD("edgesSpread"), CENTRE_OUTSIDE("centreOutside"), PARTIAL_ARC("partialArc"), CIRCLE_TOO_SMALL("circleTooSmall"),
        BRIGHT_NOT_CIRCLE("brightNotCircle"), CORNERS_NOT_DARK("cornersNotDark"), ZOOM_TOO_BIG("zoomTooBig"), NO_FRAME("noFrame"),
        OTHER("other");

        /** The brief's two daylight reasons: "no dark edge" and "corners not dark". */
        val daylight: Boolean get() = this == NO_DARK_EDGE || this == CORNERS_NOT_DARK

        /**
         * Reasons that say the finder saw the picture and found no circle in it (iPhone 12 desk, no telescope, 2027-01-01:
         * notOnCircle 53 of 58 at 1×, so the daylight reasons alone never fire in a room). Left out: a dark or plain picture
         * and partialArc (see [Result.None.saysNoTelescope]).
         */
        val noCircleFound: Boolean get() = when (this) {
            NO_DARK_EDGE, CORNERS_NOT_DARK, FEW_EDGES, NO_CIRCLE, NOT_ON_CIRCLE, EDGES_SPREAD, CENTRE_OUTSIDE,
            CIRCLE_TOO_SMALL, BRIGHT_NOT_CIRCLE, ZOOM_TOO_BIG -> true
            else -> false
        }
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
        if (w < 16 || h < 16 || luma.size < w * h) return Result.None("frame too small", NoRingKind.FRAME_TOO_SMALL)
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
        if (nD == 0 || nB == 0) return Result.None("one brightness only", NoRingKind.ONE_BRIGHTNESS)
        darkMean /= nD; brightMean /= nB
        if (!(brightMean >= 20 && brightMean - darkMean >= 15 && darkMean < 0.5 * brightMean)) {
            return Result.None(f("no dark edge (dark %.0f, bright %.0f)", darkMean, brightMean), NoRingKind.NO_DARK_EDGE)
        }
        val threshold = (darkMean + brightMean) / 2

        // 2. Start from the middle of the bright area.
        var cx = 0.0; var cy = 0.0; var n = 0.0
        for (y in 0 until h) for (x in 0 until w) if (at(x, y) > threshold) { cx += x; cy += y; n += 1 }
        // A circle of the smallest accepted radius (a fifth of the height) covers about 9% of a 4:3 frame.
        if (n <= total * 0.07) return Result.None("bright area too small", NoRingKind.BRIGHT_AREA_TOO_SMALL)
        cx /= n; cy /= n

        // 3. Rays: the edge is where the picture turns dark for good, dark from there to the frame's edge (3 px at
        //    least). A ray still bright at the frame's edge has none (the frame cuts the circle there). A dark subject
        //    inside the circle (a branch) is crossed, not taken for the edge.
        val edges = ArrayList<DoubleArray>()
        val rays = 72
        for (k in 0 until rays) {
            val a = k * 2 * PI / rays
            val dx = cos(a); val dy = sin(a)
            var r = 1.0
            var lastBright = -1.0
            var darkRun = 0
            while (true) {
                val x = swiftRound(cx + dx * r); val y = swiftRound(cy + dy * r)
                if (x < 0 || y < 0 || x >= w || y >= h) break
                if (at(x, y) <= threshold) darkRun += 1 else { darkRun = 0; lastBright = r }
                r += 1
            }
            if (lastBright >= 0 && darkRun >= 3) edges += doubleArrayOf(cx + dx * (lastBright + 0.5), cy + dy * (lastBright + 0.5))
        }
        if (edges.size < 12) return Result.None("edge found on ${edges.size} of $rays rays", NoRingKind.FEW_EDGES)

        // Which edges lie on a circle: within 6% of its radius (2 px at least).
        fun onCircle(c: DoubleArray) = edges.filter { abs(hypot(it[0] - c[0], it[1] - c[1]) - c[2]) < maxOf(2.0, c[2] * 0.06) }
        // Partial circles (iPhone on-scope test 2026-12-25, 60×: the frame's edges cut the circle, and one least-squares
        // fit over every edge, stray ones included, gave "edges do not lie on a circle"): the circle is first chosen by
        // consensus, then fitted by least squares to the edges on it, twice.
        var c = consensus(edges, 4.0 * maxOf(w, h)) { onCircle(it).size } ?: return Result.None("no circle fits the edges", NoRingKind.NO_CIRCLE)
        var kept = onCircle(c)
        for (pass in 0 until 2) {
            val refit = if (kept.size >= 12) fit(kept) else null
            if (refit == null) break
            c = refit
            kept = onCircle(c)
        }
        if (kept.size < 12) return Result.None("edges do not lie on a circle", NoRingKind.NOT_ON_CIRCLE)
        val spread = kept.sumOf { abs(hypot(it[0] - c[0], it[1] - c[1]) - c[2]) } / kept.size
        if (spread >= maxOf(1.5, c[2] * 0.04)) return Result.None(f("edges spread %.1f px from a circle", spread), NoRingKind.EDGES_SPREAD)
        // The circle's centre must be in the frame, and its edge seen over at least MIN_ARC_DEGREES (150°): on an arc of
        // θ an edge error of 1 px moves the radius by about 1 / (1 − cos(θ/2)) px (1 at 180°, 1.35 at 150°, 2 at 120°,
        // 3.4 at 90°); at 150° that is 2% of a 60× circle's radius, half the 4% margin Fit keeps.
        if (c[0] < 0 || c[0] > w || c[1] < 0 || c[1] > h) {
            return Result.None(f("circle centre outside the frame (%.2f,%.2f)", c[0] / w, c[1] / h), NoRingKind.CENTRE_OUTSIDE)
        }
        val arc = arcSeen(kept, c[0], c[1])
        if (arc < MIN_ARC_DEGREES) return Result.None("only $arc° of the circle's edge seen (needs $MIN_ARC_DEGREES°)", NoRingKind.PARTIAL_ARC, darkMean)

        // A real eyepiece circle is large, holds most of the bright area, and can be cropped by a sensible zoom
        // (iPhone 12 indoors without a scope, 2026-12-19: a dark room gave "circles" of 1% of the height, fit ×64).
        val radiusShare = c[2] / h
        if (radiusShare < MIN_RADIUS) return Result.None(f("circle too small (%.2f of the height)", radiusShare), NoRingKind.CIRCLE_TOO_SMALL)
        // The circle's area inside the frame (a circle cut by the frame's edges has less there than π r²).
        var circlePixels = 0.0
        for (y in 0 until h) {
            val ddy = y - c[1]
            for (x in 0 until w) { val ddx = x - c[0]; if (ddx * ddx + ddy * ddy <= c[2] * c[2]) circlePixels += 1 }
        }
        if (!(n >= 0.5 * circlePixels && n <= 1.6 * circlePixels)) {
            return Result.None(f("bright area (%.0f px) is not the circle (%.0f px)", n, circlePixels), NoRingKind.BRIGHT_NOT_CIRCLE)
        }

        // 4. The corners must be dark (below the threshold).
        val patch = maxOf(2, minOf(w, h) / 12)
        var cornersDark = 0
        for ((x0, y0) in listOf(0 to 0, (w - patch) to 0, 0 to (h - patch), (w - patch) to (h - patch))) {
            var s = 0.0
            for (y in y0 until y0 + patch) for (x in x0 until x0 + patch) s += at(x, y)
            if (s / (patch * patch) <= threshold) cornersDark++
        }
        if (cornersDark < 2) return Result.None("corners not dark ($cornersDark of 4)", NoRingKind.CORNERS_NOT_DARK)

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
        val darkShare = (1 - circlePixels / total).coerceIn(0.0, 1.0)
        val factor = fitFactor(c[0], c[1], c[2], w.toDouble(), h.toDouble())
        if (factor > MAX_FIT) return Result.None(f("no sensible zoom crops it (×%.1f)", factor), NoRingKind.ZOOM_TOO_BIG)
        return Result.Found(Ring(c[0] / w, c[1] / h, c[2] / h, factor, insideMean, frameMean, darkShare, w.toDouble() / h, arc))
    }

    /** The least edge arc a circle is taken from (degrees; see find). The iPhone's minArcDegrees. */
    const val MIN_ARC_DEGREES = 150

    /**
     * The circle most edges agree with ([agree]), among those through three edges a third and then a quarter of the
     * edges apart (deterministic, the same as the iPhone): centre x, y and radius in px. Circles larger than [limit] are
     * skipped; on a tie the first wins.
     */
    fun consensus(p: List<DoubleArray>, limit: Double, agree: (DoubleArray) -> Int): DoubleArray? {
        val n = p.size
        var best: DoubleArray? = null
        var bestCount = 0
        for (step in intArrayOf(n / 3, n / 4)) {
            if (step < 1) continue
            for (i in 0 until n) {
                val c = through(p[i], p[(i + step) % n], p[(i + 2 * step) % n]) ?: continue
                if (c[2] > limit) continue
                val count = agree(c)
                if (count > bestCount) { bestCount = count; best = c }
            }
        }
        return best
    }

    /** The circle through three points, or null when they (nearly) lie on a line. */
    fun through(a: DoubleArray, b: DoubleArray, c: DoubleArray): DoubleArray? {
        val d = 2 * (a[0] * (b[1] - c[1]) + b[0] * (c[1] - a[1]) + c[0] * (a[1] - b[1]))
        if (abs(d) <= 1e-6) return null
        val a2 = a[0] * a[0] + a[1] * a[1]; val b2 = b[0] * b[0] + b[1] * b[1]; val c2 = c[0] * c[0] + c[1] * c[1]
        val x = (a2 * (b[1] - c[1]) + b2 * (c[1] - a[1]) + c2 * (a[1] - b[1])) / d
        val y = (a2 * (c[0] - b[0]) + b2 * (a[0] - c[0]) + c2 * (b[0] - a[0])) / d
        return doubleArrayOf(x, y, hypot(a[0] - x, a[1] - y))
    }

    /** How much of the circle's edge the points cover, in degrees, in 10° steps around the centre. */
    fun arcSeen(p: List<DoubleArray>, centreX: Double, centreY: Double): Int {
        val bins = HashSet<Int>()
        for (q in p) {
            var deg = atan2(q[1] - centreY, q[0] - centreX) * 180 / PI
            if (deg < 0) deg += 360
            bins += minOf(35, (deg / 10).toInt())
        }
        return bins.size * 10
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

    // ---- Zoom (iPhone on-scope test 2026-12-25: ring lost past ~2×, and a stale frame read with the new zoom) ----
    //
    // Camera zoom crops about the frame's centre, so a circle seen in a frame taken at zoom z is the zoom-1 circle
    // scaled by z about the centre. Rings are kept in zoom-1 terms ("normalised"): their fit factor is then the zoom
    // Fit to eyepiece sets, from any zoom, and they stay valid while the zoom changes.

    /** A ring seen in a frame taken at [frameZoom], in zoom-1 terms (centre and radius scaled by 1/[frameZoom]). */
    fun normalize(r: Ring, frameZoom: Double): Ring = atZoom(r, 1.0 / frameZoom)

    /** A zoom-1 ring as it lies in a frame taken at [zoom]. Its fit factor is the further zoom from there (≥ 1). */
    fun mapToZoom(r1: Ring, zoom: Double): Ring = atZoom(r1, zoom)

    private fun atZoom(r: Ring, k: Double): Ring {
        if (k == 1.0) return r
        val cx = 0.5 + (r.centreX - 0.5) * k; val cy = 0.5 + (r.centreY - 0.5) * k; val rad = r.radius * k
        val area = PI * rad * rad / r.aspect   // the frame is aspect × 1 in these units
        return r.copy(centreX = cx, centreY = cy, radius = rad, fitFactor = fitFactor(cx * r.aspect, cy, rad, r.aspect, 1.0),
            darkShare = (1 - minOf(area, 1.0)).coerceIn(0.0, 1.0))
    }

    /** The zoom Fit to eyepiece sets for a zoom-1 ring, within the camera's maximum. */
    fun fitZoom(r1: Ring, maxZoom: Double): Double = minOf(maxZoom, r1.fitFactor)

    /** True when the whole circle lies inside the frame (so a frame showing it should have found it). */
    fun wholeInView(r: Ring): Boolean {
        val x = r.centreX * r.aspect
        return x - r.radius >= 0 && x + r.radius <= r.aspect && r.centreY - r.radius >= 0 && r.centreY + r.radius <= 1
    }

    /** A frame's zoom matches the zoom asked for (1% for crop rounding and the camera's own steps). */
    fun sameZoom(frameZoom: Double, requested: Double): Boolean = abs(frameZoom / requested - 1) <= 0.01

    /**
     * Brightness inside [r] (0.95 of its radius, pixels in the frame only) and of the whole [w] × [h] frame, and the share
     * of the frame outside the circle: the metering inputs for a kept ring in the current frame.
     */
    fun measure(luma: ByteArray, w: Int, h: Int, r: Ring): Ring {
        val cx = r.centreX * w; val cy = r.centreY * h; val rad = r.radius * h
        val r2 = (rad * 0.95) * (rad * 0.95); val full2 = rad * rad
        var all = 0.0; var inSum = 0.0; var inN = 0; var outside = 0
        for (y in 0 until h) {
            val dy = y - cy
            for (x in 0 until w) {
                val v = (luma[y * w + x].toInt() and 0xFF).toDouble()
                all += v
                val dx = x - cx; val d2 = dx * dx + dy * dy
                if (d2 <= r2) { inSum += v; inN++ }
                if (d2 > full2) outside++
            }
        }
        val frameMean = all / (w * h)
        return r.copy(insideMean = if (inN > 0) inSum / inN else frameMean, frameMean = frameMean,
            darkShare = outside.toDouble() / (w * h))
    }

    /** Longest a kept ring is used without being seen whole again, and the phone movement that ends it (rad/s). */
    const val MAX_KEEP_MS = 10 * 60 * 1000L
    const val MOVE_LIMIT = 1.5
    /**
     * A kept ring is dropped when the finder sees nothing this long at one zoom while enough of the circle should be in
     * view, or when it is found again at the zoom it was seen at with its centre moved more than [KEPT_MOVE_LIMIT]
     * (fraction of the frame's height). Follow-up A (iPhone on-scope 2026-12-25 10:29); the iPhone's lostAfterSeconds,
     * keptMoveLimit.
     */
    const val LOST_AFTER_MS = 3000L
    const val KEPT_MOVE_LIMIT = 0.05

    /** How much of a circle's edge lies inside the frame (degrees, 10° steps): what the finder could see of it. */
    fun arcInView(r: Ring): Int {
        val bins = HashSet<Int>()
        val cx = r.centreX * r.aspect
        for (k in 0 until 72) {
            val a = k * 5 * PI / 180
            val x = cx + r.radius * cos(a); val y = r.centreY + r.radius * sin(a)
            if (x >= 0 && x <= r.aspect && y >= 0 && y <= 1) bins += k / 2
        }
        return bins.size * 10
    }

    /**
     * The hint in English, for the log (the screen shows the localised R.string.ring_*): where the black shows on the
     * upright screen and which control moves it (operator's adapter, measured 2026-12-25: turning the phone clockwise
     * moves the round image right). Same words as the iPhone.
     */
    fun hintEnglish(s: Side): String = when (s) {
        Side.RIGHT -> "Black on the left: turn the phone a little anticlockwise"
        Side.LEFT -> "Black on the right: turn the phone a little clockwise"
        Side.LOW -> "Black at the top: slide the phone in the adapter"
        Side.HIGH -> "Black at the bottom: slide the phone in the adapter"
    }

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

    /**
     * [result]: the reading in zoom-1 terms (RingKeeper.Reading.result), so zoom changes alone are not a change; its
     * means are the current frame's. [frame]: the same ring in the analysed frame, for the log line; [frameZoom]: the
     * zoom that frame was taken at. [autoExposure]: auto exposure and not locked (the only case the correction applies,
     * as on the iPhone).
     */
    fun measured(result: EyepieceRing.Result, frame: EyepieceRing.Ring?, frameZoom: Double, maxZoom: Double, autoExposure: Boolean): Outcome {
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
        // The iPhone's line, on the ring as it lies in the analysed frame; the zoom it crops at is the absolute one.
        val text = if (ring != null) {
            val f = frame ?: EyepieceRing.mapToZoom(ring, frameZoom)
            val target = EyepieceRing.fitZoom(ring, maxZoom)
            String.format(Locale.US,
                "seen: circle centre %.2f,%.2f, radius %.2f of the frame height, off-centre %+.2f,%+.2f; zoom ×%.2f crops it (%.1f → %.1f); %.0f%% of the frame dark",
                f.centreX, f.centreY, f.radius, f.offsetX, f.offsetY, target / frameZoom, frameZoom, target, f.darkShare * 100) +
                (if (f.arcDegrees < 360) "; frame cuts the circle, edge seen over ${f.arcDegrees}°" else "")
        } else "none (${(result as EyepieceRing.Result.None).why})"
        val key = if (ring == null) "none" else String.format(Locale.US, "%.1f %.2f %.2f", ring.fitFactor, ring.centreX, ring.centreY)
        if (key != lastLog && (ring != null || lastLog != "none")) {
            lastLog = key
            lines += "eyepiece ring: $text"
        }
        return Outcome(changed, biasChanged, lines)
    }
}

/**
 * Keeps a ring seen whole valid while the zoom goes up (iPhone on-scope test 2026-12-25: past about 2× only an arc is
 * in view, the finder says "none (edges do not lie on a circle)", the metering correction fell back to 0 and Fit had
 * nothing to fit). Every ring found is stored in zoom-1 terms; when a later frame finds none, the kept ring is mapped
 * to that frame's zoom and used, with its brightness measured in that frame, as long as:
 *  - the mapped circle is not wholly in view (if it were, the finder would have seen it: the ring is gone or moved);
 *  - the phone has not been handled (rotation over [moveLimit] rad/s, e.g. re-seating it in the adapter; slow scope
 *    pans stay well below);
 *  - it was last seen whole less than [maxAgeMs] ago.
 * A ring found again replaces it. Every drop and the first use at each zoom are logged.
 * Not thread-safe: called on one thread (the analysis thread).
 */
class RingKeeper(private val maxAgeMs: Long = EyepieceRing.MAX_KEEP_MS, private val moveLimit: Double = EyepieceRing.MOVE_LIMIT,
                 private val lostAfterMs: Long = EyepieceRing.LOST_AFTER_MS) {
    class Kept(val ring1: EyepieceRing.Ring, val zoomSeen: Double, val seenAtMs: Long)

    /** [result] in zoom-1 terms (for RingWatch); [frame]: the same ring in the analysed frame, for the exposure warnings. */
    class Reading(val result: EyepieceRing.Result, val frame: EyepieceRing.Ring?, val usedKept: Boolean, val lines: List<String>)

    var kept: Kept? = null
        private set
    private var lastKeptLogZoom = 0.0
    /** Since when (and at which zoom) nothing was found while enough of the kept circle should be in view (follow-up A). */
    private var missSinceMs: Long? = null
    private var missZoom = 0.0
    /** Frames the kept ring was used through while it should have been found; at most one [RING_BRIDGED] line in 10 s. */
    private var bridgedMisses = 0
    private var lastBridgeLogMs: Long? = null

    fun next(found: EyepieceRing.Result, frameZoom: Double, nowMs: Long, rotation: Double, luma: ByteArray, w: Int, h: Int): Reading {
        val lines = ArrayList<String>()
        fun drop(why: String) {
            kept = null; lastKeptLogZoom = 0.0; missSinceMs = null
            lines += "eyepiece ring: kept ring dropped ($why)"
        }
        if (kept != null && rotation > moveLimit) drop(String.format(Locale.US, "phone moved, %.1f rad/s", rotation))
        if (found is EyepieceRing.Result.Found) {
            val r1 = EyepieceRing.normalize(found.ring, frameZoom)
            // Seen at this same zoom before and now somewhere else (the phone turned in the adapter): said in the log,
            // and the new circle replaces it.
            val k = kept
            if (k != null && EyepieceRing.sameZoom(k.zoomSeen, frameZoom)) {
                val moved = hypot((r1.centreX - k.ring1.centreX) * r1.aspect, r1.centreY - k.ring1.centreY)
                if (moved > EyepieceRing.KEPT_MOVE_LIMIT) drop(String.format(Locale.US,
                    "circle moved %.2f at zoom %.1f: centre %.2f,%.2f → %.2f,%.2f", moved, frameZoom,
                    k.ring1.centreX, k.ring1.centreY, r1.centreX, r1.centreY))
            }
            kept = Kept(r1, frameZoom, nowMs); lastKeptLogZoom = 0.0; missSinceMs = null
            return Reading(EyepieceRing.Result.Found(r1), found.ring, false, lines)
        }
        val k = kept ?: return Reading(found, null, false, lines)
        if (nowMs - k.seenAtMs > maxAgeMs) {
            drop("not seen whole for ${maxAgeMs / 1000} s")
            return Reading(found, null, false, lines)
        }
        val mapped = EyepieceRing.mapToZoom(k.ring1, frameZoom)
        // Enough of the kept circle should be in view for the finder (whole, or a partial circle) but it finds none:
        // after LOST_AFTER_MS at the same zoom the ring has moved or gone (iPhone on-scope 10:29:03: the phone turned
        // slowly in the adapter and the old ring was kept). At the fit zoom too little is in view, so it is kept.
        // The whole-circle case waits too (iPhone build 13 run 19:51: dropped on one missed frame, a circle found in every
        // other frame switched the metering correction between -0.8 and 0 EV twice a second). A phone taken off the
        // scope is still dropped at once by the rotation check.
        val whole = EyepieceRing.wholeInView(mapped)
        if (whole || EyepieceRing.arcInView(mapped) >= EyepieceRing.MIN_ARC_DEGREES) {
            val since = missSinceMs
            if (since != null && EyepieceRing.sameZoom(missZoom, frameZoom)) {
                if (nowMs - since >= lostAfterMs) {
                    if (whole) drop(String.format(Locale.US, "the whole circle would be in view at zoom %.1f but none is seen for %d s: %s",
                        frameZoom, lostAfterMs / 1000, (found as? EyepieceRing.Result.None)?.why ?: ""))
                    else drop(String.format(Locale.US, "not seen again for %d s at zoom %.1f", lostAfterMs / 1000, frameZoom))
                    return Reading(found, null, false, lines)
                }
            } else { missSinceMs = nowMs; missZoom = frameZoom }
            bridgedMisses += 1
            val last = lastBridgeLogMs
            if (last == null || nowMs - last >= 10_000L) {
                lastBridgeLogMs = nowMs
                lines += String.format(Locale.US, "eyepiece ring: kept through %d missed frame(s) at zoom %.1f (let go after %d s unseen) [RING_BRIDGED]",
                    bridgedMisses, frameZoom, lostAfterMs / 1000)
                bridgedMisses = 0
            }
        } else missSinceMs = null
        val inFrame = EyepieceRing.measure(luma, w, h, mapped)
        if (abs(frameZoom - lastKeptLogZoom) > 0.05) {
            lastKeptLogZoom = frameZoom
            lines += String.format(Locale.US, "eyepiece ring: kept from zoom %.1f, mapped to %.1f", k.zoomSeen, frameZoom)
        }
        val r1 = k.ring1.copy(insideMean = inFrame.insideMean, frameMean = inFrame.frameMean)
        return Reading(EyepieceRing.Result.Found(r1), inFrame, true, lines)
    }
}

/**
 * The zoom each live frame was really taken at, by sensor timestamp (iPhone on-scope test 2026-12-25, 09:15:14: right
 * after a zoom change from 1.5 to 2.0 a frame still taken at 1.5 was read as if at 2.0, fit ×3.4 instead of ×2.6).
 * Filled from the capture results on the camera thread, read on the analysis thread; keeps the last [size] frames.
 */
class FrameZoomLog(private val size: Int = 32) {
    private val stamps = LongArray(size) { Long.MIN_VALUE }
    private val zooms = DoubleArray(size)
    private var next = 0

    @Synchronized fun record(timestampNs: Long, zoom: Double) {
        stamps[next] = timestampNs; zooms[next] = zoom
        next = (next + 1) % size
    }

    /** The zoom of the frame with this sensor timestamp, or null when its capture result has not arrived (yet). */
    @Synchronized fun zoomOf(timestampNs: Long): Double? {
        for (i in 0 until size) if (stamps[i] == timestampNs) return zooms[i]
        return null
    }
}
