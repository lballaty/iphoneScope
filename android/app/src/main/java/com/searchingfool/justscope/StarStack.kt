// File: android/app/src/main/java/com/searchingfool/justscope/StarStack.kt
// Description: Long astro stacks and star trails (counterpart of the iPhone app's StarStack.swift,
//              LongStackCapture.swift's LongStacker and StarTrails.swift's accumulator): the parts that work on
//              pictures. Pure Kotlin (no android.*), unit-tested.
//              - StarField.detect: stars in a frame (local peaks 6 noise levels above the sky, compact, with
//                brightness-weighted centres to a fraction of a pixel), brightest first, at most 40.
//              - StarField.match: lines a frame's stars up with the previous frame's. A shift is chosen by voting
//                (the offset most star pairs agree on), then rotation and shift are fitted to the matched pairs
//                (least squares). Frame-to-previous-frame steps are chained back to the first frame.
//              - StarField.pictureShift / detail: a night scene with too few stars is lined up by picture (Lucky's
//                search, accepted only at correlation >= 0.5); without detail it is combined as taken (tripod).
//              - RunningMean: frames averaged as they arrive into one float buffer (12 bytes a pixel, the same
//                for 3 or 300 frames). RunningMax: the brightest value each pixel has had (lighten), for trails.
//              - LongStack: the whole per-frame flow (dark subtraction, alignment chosen by the first frame,
//                skip counting, stop after 10 unmatched frames in a row, frame means for the self-check).
//              Brightness: in linear light, as on the iPhone (it measures with LuckyImaging.grey, which renders
//              Core Image's linear working space, and averages into an extended-linear-sRGB buffer): star detection
//              (sky, noise floor 0.002, SIGMAS 6, the compactness ring), detail (MIN_DETAIL 0.01), the running mean
//              and the frame means of the self-check all work on linear values (LinearLight), with the iPhone's
//              constants unchanged. RunningMax (lighten) is the same either way (the transfer curve keeps order).
//              Remaining difference: the dark master is subtracted on sRGB-encoded values (DarkFrames.subtract).
//              Coordinates: pixel (i, j) covers [i, i+1] x [j, j+1] from the top-left, y down; a transform maps a
//              frame's coordinates onto the first frame's. Rotation angles are therefore clockwise on screen.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): RunningMean.preview / RunningMax.preview / LongStack.preview, the
//               live composite's picture sampled out of the accumulators (Design/Live-Long-Exposure.md)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): RunningMean.linearSample and LongStack.meanImage for the long stack's 16-bit TIFF

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** x' = a x + c y + tx, y' = b x + d y + ty (the same layout as Core Graphics' affine transform). */
data class Affine(val a: Double, val b: Double, val c: Double, val d: Double, val tx: Double, val ty: Double) {
    fun applyX(x: Double, y: Double) = a * x + c * y + tx
    fun applyY(x: Double, y: Double) = b * x + d * y + ty

    /** This transform, then [next]. */
    fun then(next: Affine) = Affine(
        next.a * a + next.c * b, next.b * a + next.d * b,
        next.a * c + next.c * d, next.b * c + next.d * d,
        next.a * tx + next.c * ty + next.tx, next.b * tx + next.d * ty + next.ty)

    fun inverse(): Affine {
        val det = a * d - b * c
        val ia = d / det; val ib = -b / det; val ic = -c / det; val id = a / det
        return Affine(ia, ib, ic, id, -(ia * tx + ic * ty), -(ib * tx + id * ty))
    }

    /** Turn in degrees (clockwise on screen, as y points down). */
    val rotationDegrees get() = Math.toDegrees(atan2(b, a))
    val isIdentity get() = this == IDENTITY

    companion object {
        val IDENTITY = Affine(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
        fun translation(dx: Double, dy: Double) = Affine(1.0, 0.0, 0.0, 1.0, dx, dy)
        fun rotation(radians: Double, dx: Double = 0.0, dy: Double = 0.0) =
            Affine(cos(radians), sin(radians), -sin(radians), cos(radians), dx, dy)
    }
}

data class Star(
    /** Centre, full-resolution pixels (top-left origin, y down). */
    val x: Double,
    val y: Double,
    /** Light above the sky (arbitrary units; for ranking). */
    val flux: Double,
)

object StarField {
    /** Long side of the copy stars are found in (sub-pixel centres keep the full-resolution error small). */
    const val DETECT_LONG_SIDE = 1600
    /** A star stands this many noise levels above the sky. */
    const val SIGMAS = 6f
    /** Stars kept per frame, brightest first. */
    const val MAX_STARS = 40
    /** Fewer stars than this in the first frame: align by picture instead (night scene). */
    const val MIN_STARS_FOR_STAR_ALIGNMENT = 8
    /** Matched pairs needed to trust a frame's alignment. */
    const val MIN_MATCHES = 5
    /** Lowest normalised correlation accepted for a picture alignment. */
    const val MIN_PICTURE_CORRELATION = 0.5
    /** A frame whose smoothed small copy varies less than this (0..1) has no detail to line up. */
    const val MIN_DETAIL = 0.01

    data class Match(val transform: Affine, val matched: Int, val rms: Double)

    fun detect(img: LumaImage): List<Star> {
        val scale = min(1.0, DETECT_LONG_SIDE.toDouble() / max(img.w, img.h))
        val small = AstroPixels.resample(img, scale)
        val w = small.w; val h = small.h; val g = small.v
        if (w <= 10 || h <= 10) return emptyList()
        val sky = AstroPixels.percentile(g, 0.5)
        // Noise from the spread below the median (stars only add light above it).
        val low = AstroPixels.percentile(g, 0.16)
        val noise = max(0.002f, sky - low)
        val threshold = sky + SIGMAS * noise
        val stars = ArrayList<Star>()
        val r = 2
        for (y in r until h - r) for (x in r until w - r) {
            val v = g[y * w + x]
            if (v <= threshold) continue
            var peak = true
            loop@ for (j in -r..r) for (i in -r..r) {
                if (i == 0 && j == 0) continue
                val u = g[(y + j) * w + x + i]
                if (u > v || (u == v && (j < 0 || (j == 0 && i < 0)))) { peak = false; break@loop }
            }
            if (!peak) continue
            // A star is compact: 4 pixels out its light has mostly gone. Lit windows and lamps stay bright.
            if (x >= 4 && y >= 4 && x < w - 4 && y < h - 4) {
                val ring = (g[(y - 4) * w + x] + g[(y + 4) * w + x] + g[y * w + x - 4] + g[y * w + x + 4] +
                    g[(y - 3) * w + x - 3] + g[(y - 3) * w + x + 3] + g[(y + 3) * w + x - 3] + g[(y + 3) * w + x + 3]) / 8
                if (ring - sky >= 0.5f * (v - sky)) continue
            }
            var sw = 0.0; var sx = 0.0; var sy = 0.0
            for (j in -r..r) for (i in -r..r) {
                val wgt = max(0f, g[(y + j) * w + x + i] - sky).toDouble()
                sw += wgt; sx += wgt * i; sy += wgt * j
            }
            if (sw <= 0) continue
            // Small-copy pixel centre -> full resolution.
            stars.add(Star((x + 0.5 + sx / sw) / scale, (y + 0.5 + sy / sw) / scale, sw))
        }
        return stars.sortedByDescending { it.flux }.take(MAX_STARS)
    }

    /**
     * Rotation and shift that take [frame] star positions onto [previous] ones, with the pairs used and the
     * fit's leftover error (pixels). Null when fewer than MIN_MATCHES stars agree.
     */
    fun match(frame: List<Star>, previous: List<Star>, tolerance: Double = 3.0, maxShift: Double = 400.0): Match? {
        val a = frame.take(25); val b = previous.take(25)
        if (a.size < MIN_MATCHES || b.size < MIN_MATCHES) return null
        // Voting: every pairing proposes a shift; keep the one most stars agree with.
        var bestDx = 0.0; var bestDy = 0.0; var bestVotes = 0
        for (p in a) for (q in b) {
            val dx = q.x - p.x; val dy = q.y - p.y
            if (abs(dx) > maxShift || abs(dy) > maxShift) continue
            var votes = 0
            for (s in a) if (b.any { abs(it.x - s.x - dx) <= tolerance && abs(it.y - s.y - dy) <= tolerance }) votes++
            if (votes > bestVotes) { bestDx = dx; bestDy = dy; bestVotes = votes }
        }
        if (bestVotes < MIN_MATCHES) return null
        // Pairs under that shift (nearest previous star for each frame star).
        val pairs = ArrayList<Pair<Star, Star>>()
        for (s in frame) {
            val c = previous.minByOrNull { hypot(it.x - s.x - bestDx, it.y - s.y - bestDy) } ?: continue
            if (hypot(c.x - s.x - bestDx, c.y - s.y - bestDy) <= tolerance) pairs.add(Pair(s, c))
        }
        if (pairs.size < MIN_MATCHES) return null
        val t = rigidFit(pairs) ?: return null
        var sq = 0.0
        for ((p, q) in pairs) {
            val ex = t.applyX(p.x, p.y) - q.x; val ey = t.applyY(p.x, p.y) - q.y
            sq += ex * ex + ey * ey
        }
        return Match(t, pairs.size, sqrt(sq / pairs.size))
    }

    /** Least-squares rotation + shift taking the first point of each pair onto the second (2D Kabsch). */
    fun rigidFit(pairs: List<Pair<Star, Star>>): Affine? {
        val n = pairs.size.toDouble()
        if (n < 2) return null
        val ax = pairs.sumOf { it.first.x } / n; val ay = pairs.sumOf { it.first.y } / n
        val bx = pairs.sumOf { it.second.x } / n; val by = pairs.sumOf { it.second.y } / n
        var sxx = 0.0; var sxy = 0.0
        for ((p, q) in pairs) {
            val px = p.x - ax; val py = p.y - ay; val qx = q.x - bx; val qy = q.y - by
            sxx += px * qx + py * qy
            sxy += px * qy - py * qx
        }
        val theta = atan2(sxy, sxx)
        val c = cos(theta); val s = sin(theta)
        // q = R p + t, t = b - R a
        return Affine(c, s, -s, c, bx - (c * ax - s * ay), by - (s * ax + c * ay))
    }

    /**
     * Night scene without enough stars: the shift that puts [frame] on [reference] by picture, with Lucky's
     * search (two-level on small copies, then +/-4 px with sub-pixel refinement on a full-resolution centre
     * window). Null when the sizes differ or the best place is not a real match (correlation < 0.5).
     */
    fun pictureShift(frame: LumaImage, reference: LumaImage): Shift? {
        if (frame.w != reference.w || frame.h != reference.h) return null
        val w = reference.w; val h = reference.h
        val scale = min(1.0, LuckyImaging.FIND_LONG_SIDE.toDouble() / max(w, h))
        val sa = AstroPixels.resample(frame, scale); val sb = AstroPixels.resample(reference, scale)
        val d = LuckyImaging.coarseOffset(AstroPixels.normalised(sa.v), AstroPixels.normalised(sb.v), sa.w, sa.h,
            max(8, min(sa.w, sa.h) / 6)) ?: return null
        val cx = Math.round(-d.dx / scale).toInt(); val cy = Math.round(-d.dy / scale).toInt()
        val window = LuckyImaging.windowRect(w / 2.0, h / 2.0, w, h, margin = LuckyImaging.FINE_RANGE + 1)
        val ws = window.w
        val r = AstroPixels.normalised(AstroPixels.crop(reference, window.x, window.y, ws, ws))
        val f = AstroPixels.normalised(AstroPixels.crop(frame, window.x - cx, window.y - cy, ws, ws))
        val inset = LuckyImaging.FINE_RANGE
        val fine = LuckyImaging.bestOffset(f, r, ws, ws, inset, inset) ?: return null
        // The match must be a real one: on black, noisy frames the search still finds a "best" place.
        val ix = Math.round(fine.dx).toInt(); val iy = Math.round(fine.dy).toInt()
        var sum = 0.0; var n = 0.0
        for (y in inset until ws - inset) for (x in inset until ws - inset) {
            sum += (f[(y + iy) * ws + x + ix] * r[y * ws + x]).toDouble(); n++
        }
        if (n <= 0 || sum / n < MIN_PICTURE_CORRELATION) return null
        return Shift(cx - fine.dx, cy - fine.dy)
    }

    /** How much detail a frame has to line frames up on (spread of a smoothed small copy, 0..1). */
    fun detail(img: LumaImage): Double {
        val scale = min(1.0, LuckyImaging.FIND_LONG_SIDE.toDouble() / max(img.w, img.h))
        val s = AstroPixels.resample(img, scale)
        val g = AstroPixels.boxSmooth(s.v, s.w, s.h)
        if (g.isEmpty()) return 0.0
        var m = 0.0; for (v in g) m += v; m /= g.size
        var q = 0.0; for (v in g) q += (v - m) * (v - m)
        return sqrt(q / g.size)
    }
}

/**
 * Frames averaged as they arrive, in one float buffer (RGB in linear light, 0..1), as the iPhone's RunningMean
 * (a 32-bit extended-linear-sRGB accumulator): averaging linear values is averaging light. Use from one thread.
 */
class RunningMean(val w: Int, val h: Int) {
    private val mean = FloatArray(w * h * 3)
    var count = 0
        private set

    /**
     * Adds an ARGB frame ([w] x [h]) placed by [transform] (frame coordinates -> stack coordinates), bilinear
     * sampling in linear light with edges clamped. Mean so far = old + (new - old) / n. Returns the placed frame's
     * mean linear luma (0..1, every 4th pixel each way) for the self-check.
     */
    fun add(argb: IntArray, transform: Affine = Affine.IDENTITY): Double {
        require(argb.size >= w * h) { "frame has ${argb.size} pixels, stack is $w x $h" }
        count++
        val k = 1f / count
        val inv = transform.inverse()
        val plain = transform.isIdentity
        var lumaSum = 0.0; var lumaN = 0
        for (y in 0 until h) for (x in 0 until w) {
            val r: Float; val g: Float; val b: Float
            if (plain) {
                val p = argb[y * w + x]
                r = LinearLight.fromLevel((p shr 16) and 255); g = LinearLight.fromLevel((p shr 8) and 255)
                b = LinearLight.fromLevel(p and 255)
            } else {
                val px = x + 0.5; val py = y + 0.5
                val fx = inv.applyX(px, py) - 0.5; val fy = inv.applyY(px, py) - 0.5
                r = AstroPixels.bilinearLinear(argb, w, h, fx, fy, 16)
                g = AstroPixels.bilinearLinear(argb, w, h, fx, fy, 8)
                b = AstroPixels.bilinearLinear(argb, w, h, fx, fy, 0)
            }
            val i = (y * w + x) * 3
            mean[i] += (r - mean[i]) * k; mean[i + 1] += (g - mean[i + 1]) * k; mean[i + 2] += (b - mean[i + 2]) * k
            if (x % 4 == 0 && y % 4 == 0) { lumaSum += 0.299 * r + 0.587 * g + 0.114 * b; lumaN++ }
        }
        return if (lumaN == 0) 0.0 else lumaSum / lumaN
    }

    /** The mean so far as ARGB (each channel encoded back to the nearest 8-bit sRGB level). */
    fun toArgb(): IntArray = IntArray(w * h) {
        val i = it * 3
        (0xFF shl 24) or (LinearLight.toLevel(mean[i]) shl 16) or (LinearLight.toLevel(mean[i + 1]) shl 8) or
            LinearLight.toLevel(mean[i + 2])
    }

    /** Linear-light mean of sample [i] (pixel i / 3, channel i % 3, R G B), clamped 0..1, for the 16-bit TIFF (build 13). */
    fun linearSample(i: Int): Double = mean[i].toDouble().coerceIn(0.0, 1.0)

    /**
     * The live composite's preview (J18): the mean so far sampled (nearest, every k-th pixel) into [pw] x [ph] ARGB,
     * without copying the whole buffer. ≈ pw x ph samples (0.7 M at 960 x 720).
     */
    fun preview(pw: Int, ph: Int): IntArray {
        val out = IntArray(pw * ph)
        for (y in 0 until ph) {
            val sy = minOf(h - 1, ((y + 0.5) * h / ph).toInt())
            for (x in 0 until pw) {
                val sx = minOf(w - 1, ((x + 0.5) * w / pw).toInt())
                val i = (sy * w + sx) * 3
                out[y * pw + x] = (0xFF shl 24) or (LinearLight.toLevel(mean[i]) shl 16) or (LinearLight.toLevel(mean[i + 1]) shl 8) or
                    LinearLight.toLevel(mean[i + 2])
            }
        }
        return out
    }

    /** Mean linear luma (0..1) of the whole stack. */
    fun meanLuma(): Double {
        var s = 0.0
        for (p in 0 until w * h) s += 0.299 * mean[p * 3] + 0.587 * mean[p * 3 + 1] + 0.114 * mean[p * 3 + 2]
        return s / (w * h)
    }
}

/** The brightest value each pixel has had, per channel (lighten), for star trails. Use from one thread. */
class RunningMax(val w: Int, val h: Int) {
    private val max = IntArray(w * h)
    var count = 0
        private set

    fun add(argb: IntArray) {
        require(argb.size >= w * h) { "frame has ${argb.size} pixels, trail is $w x $h" }
        count++
        for (i in 0 until w * h) {
            val a = max[i]; val p = argb[i]
            max[i] = (0xFF shl 24) or
                (max((a shr 16) and 255, (p shr 16) and 255) shl 16) or
                (max((a shr 8) and 255, (p shr 8) and 255) shl 8) or
                max(a and 255, p and 255)
        }
    }

    fun toArgb(): IntArray = max.copyOf()

    /** The live composite's preview (J18): the lighten so far sampled into [pw] x [ph] ARGB. */
    fun preview(pw: Int, ph: Int): IntArray = LiveCompositeRules.sample(max, w, h, pw, ph)
}

/**
 * One long stack (LongStacker without the threads and decoding): add frames in order; the first decides how
 * the rest are lined up; each frame is combined into a running mean or skipped with a reason. Stop when
 * [shouldStop] (MAX_SKIPPED_IN_A_ROW frames in a row could not be lined up). Use from one thread.
 */
class LongStack(
    private val dark: DarkFrames.Master? = null,
    private val exposureSeconds: Double = 0.0,
    private val iso: Float = 0f,
) {
    enum class Alignment(val text: String) {
        STARS("on the stars"),
        PICTURE("by picture (night scene)"),
        /** No stars and no detail (a black or flat first frame): combined as taken, as on a tripod. */
        AS_TAKEN("not at all: no detail to line up, combined as taken (tripod)"),
    }

    companion object {
        /** Frame counts offered for Stack: 12 is the normal Stack; more is a long stack. */
        val FRAME_CHOICES = listOf(12, 50, 100, 200, 300)
        /** This many frames in a row not lined up: the stars have left the view. */
        const val MAX_SKIPPED_IN_A_ROW = 10

        fun alignmentFor(stars: Int, detail: Double) = when {
            stars >= StarField.MIN_STARS_FOR_STAR_ALIGNMENT -> Alignment.STARS
            detail >= StarField.MIN_DETAIL -> Alignment.PICTURE
            else -> Alignment.AS_TAKEN
        }
    }

    var alignment: Alignment? = null; private set
    var combined = 0; private set
    val skipped = LinkedHashMap<String, Int>()
    var skippedInARow = 0; private set
    /** Mean brightness of each combined frame (after alignment), for the self-check. */
    val frameMeans = ArrayList<Double>()
    /** Whether the dark master was used (decided on the first frame); null = no master or no frame yet. */
    var darkUsed: Boolean? = null; private set
    /** The chain from the last lined-up frame onto the first. */
    var chain = Affine.IDENTITY; private set

    private var mean: RunningMean? = null
    /** The running mean itself (linear light), for the 16-bit TIFF (build 13); null before the first frame. */
    val meanImage: RunningMean? get() = mean
    private var first: LumaImage? = null
    private var previousStars: List<Star> = emptyList()

    val shouldStop get() = skippedInARow >= MAX_SKIPPED_IN_A_ROW

    /** Why the stack stopped when [shouldStop] (for the user). */
    fun stopText(): String = if (alignment == Alignment.STARS)
        "stars left the view ($skippedInARow frames in a row not matched)"
    else "the scene could not be lined up ($skippedInARow frames in a row)"

    private fun skip(reason: String, number: Int): String {
        skipped[reason] = (skipped[reason] ?: 0) + 1
        skippedInARow++
        return "long stack frame $number: skipped ($reason)"
    }

    /** Combines one ARGB frame ([w] x [h], upright); returns the log line for it. */
    fun add(frame: IntArray, w: Int, h: Int, number: Int): String {
        var image = frame
        if (dark != null) {
            val fits = DarkFrames.matches(dark.info, exposureSeconds, iso, w, h)
            if (darkUsed == null) darkUsed = fits
            if (fits) image = DarkFrames.subtract(dark, frame)
        }
        val luma = AstroPixels.fromArgb(image, w, h)
        val start = first
        if (start == null) {
            val stars = StarField.detect(luma)
            val detail = StarField.detail(luma)
            val a = alignmentFor(stars.size, detail)
            alignment = a
            previousStars = stars
            first = luma
            val m = RunningMean(w, h).also { mean = it }
            frameMeans.add(m.add(image))
            combined = 1; skippedInARow = 0
            return String.format(Locale.US, "long stack frame %d: first frame, %d stars, detail %.4f → aligned %s",
                number, stars.size, detail, a.text)
        }
        val m = mean
        if (w != start.w || h != start.h || m == null) return skip("size differs from the first frame (phone turned?)", number)
        val detail: String
        when (alignment) {
            Alignment.STARS -> {
                val stars = StarField.detect(luma)
                // Not matched: the next frame is compared with the last frame that was.
                val found = StarField.match(stars, previousStars) ?: return skip("${stars.size} stars, too few matched", number)
                chain = found.transform.then(chain)
                previousStars = stars
                detail = String.format(Locale.US, "%d stars, %d matched, fit %.2f px, turn %.2f deg, shift (%.1f, %.1f)",
                    stars.size, found.matched, found.rms, chain.rotationDegrees, chain.tx, chain.ty)
            }
            Alignment.PICTURE -> {
                val shift = StarField.pictureShift(luma, start) ?: return skip("picture could not be lined up", number)
                chain = Affine.translation(shift.dx, shift.dy)
                detail = String.format(Locale.US, "by picture, shift (%.1f, %.1f)", shift.dx, shift.dy)
            }
            else -> { chain = Affine.IDENTITY; detail = "combined as taken" }
        }
        frameMeans.add(m.add(image, chain))
        combined++; skippedInARow = 0
        return "long stack frame $number: $detail"
    }

    /** The live composite's preview (J18): the running mean at preview size (pixels, width, height), or null before a frame. */
    fun preview(): Triple<IntArray, Int, Int>? {
        val m = mean ?: return null
        if (m.count == 0) return null
        val (pw, ph) = LiveCompositeRules.previewSize(m.w, m.h)
        return Triple(m.preview(pw, ph), pw, ph)
    }

    /** The combined picture as ARGB and its mean brightness (0..1), or null if nothing was combined. */
    fun result(): Pair<IntArray, Double>? {
        val m = mean ?: return null
        if (m.count == 0) return null
        return Pair(m.toArgb(), m.meanLuma())
    }
}
