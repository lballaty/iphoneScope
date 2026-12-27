// File: android/app/src/main/java/com/searchingfool/justscope/MotionTrigger.kt
// Description: Motion trigger (Shoot tab → Trigger + Armed): shoots by itself when something moves in the middle
//              of the picture, such as a bird landing. A port of the iPhone app's SceneMotionDetector.swift with
//              its tuning (made on the operator's 3x scope photo with grain, bumps, wobble and light ramps):
//              - the centre 70 % of the picture as a 48 x 64 grey grid, normalised by its mean brightness;
//              - compared with a slowly updated background, after lining the whole picture up to a fraction of a
//                cell (a jump of 2 or more cells in one check means the phone or scope moved: start afresh, report
//                "paused"). The background follows a steady drift (an untracked scope) in whole cells, and the
//                fraction left is taken out by resampling, so drift alone leaves nothing to fire on
//                (Design/Motion-Trigger.md; 2026-12-27, Armed fired every 6-8 s on a scene drifting 12.5 px/s);
//              - only inside the eyepiece circle when one is seen (its edge and the black surround stay put);
//              - a sudden overall brightness change (> 3 %) or more than a third of cells changing at once is
//                light or exposure: start afresh;
//              - a cell counts only if it differs from the background cell and all its neighbours (wobble), and
//                only solid patches count (a changed cell whose 4 neighbours changed too);
//              - fires when the solid share is over the sensitivity's threshold on 2 checks in a row; changed
//                cells keep their background for up to ~5 s so an arrival that then sits still still counts.
//              TriggerGate adds the timing: a 1 s pause after the phone itself moves, 5 s after each shot.
//              Pure Kotlin, unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               motiondrift): drift-compensated comparison (sub-cell shift, background follows the drift), eyepiece
//               circle mask, TriggerGate.last for the log

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.round

enum class TriggerSensitivity(val threshold: Float?) {
    OFF(null), LOW(0.006f), MED(0.003f), HIGH(0.0004f)
}

class SceneMotionDetector {
    companion object {
        const val W = 48
        const val H = 64
        const val CENTRE = 0.7f
        const val CELL_THRESHOLD = 0.15f
        const val BACKGROUND_RATE = 0.1f
        const val SEARCH = 4
        const val MOVED_SHIFT = 2
        const val LIGHT_CHANGE = 0.03f
        const val HOLD_LIMIT = 25
        const val GLOBAL_CHANGE = 0.33f
        /**
         * Cells kept clear of the eyepiece circle's edge when comparing (the edge stays put on the phone while the scene
         * drifts, and the comparison reads the background up to 3 cells around each cell: resampling and neighbours).
         */
        const val CIRCLE_INSET_CELLS = 3.5f
        /** Cells kept clear of the edge when learning the background (the edge itself is not the scene). */
        const val CIRCLE_LEARN_INSET_CELLS = 0.5f
        /** Fewer cells than this inside the circle: the circle is ignored (too small to judge, or a wrong reading). */
        const val MIN_INSIDE_CELLS = 100

        /** The trigger grid from a frame: centre 70 % of the upright picture, 48 x 64, brightness 0..1. */
        fun grid(f: LumaFrame, orientation: Int): FloatArray {
            val g = FloatArray(W * H)
            val x0 = (1 - CENTRE) / 2; val y0 = (1 - CENTRE) / 2
            val up = UprightSampler(orientation)   // no Pair per sample (UprightSampler.kt)
            for (r in 0 until H) for (c in 0 until W) {
                var sum = 0
                for (j in 0..1) for (i in 0..1) {
                    val nx = x0 + CENTRE * (c + (i + 0.5f) / 2) / W
                    val ny = y0 + CENTRE * (r + (j + 0.5f) / 2) / H
                    sum += up.sample(f, nx, ny)
                }
                g[r * W + c] = sum / 4f / 255f
            }
            return g
        }

        /**
         * The eyepiece circle in the trigger's terms from a ring reading ([ring]: sensor layout of a [w] x [h] frame,
         * radius a share of its height), for [orientation]. Null when there is no ring.
         */
        fun circle(ring: EyepieceRing.Ring?, w: Int, h: Int, orientation: Int): Circle? {
            ring ?: return null
            val (uw, uh) = DriftMeasure.uprightSize(w, h, orientation)
            val (cx, cy) = DriftMeasure.sensorToUprightPoint(ring.centreX.toFloat(), ring.centreY.toFloat(), orientation)
            return Circle(cx, cy, (ring.radius * h / uh).toFloat(), uw.toFloat() / uh)
        }

        /** Catmull-Rom weights for the 4 cells around a point [t] (0..<1) past the second of them. */
        private fun cubicWeights(t: Float): FloatArray {
            val t2 = t * t; val t3 = t2 * t
            return floatArrayOf((-t3 + 2 * t2 - t) / 2, (3 * t3 - 5 * t2 + 2) / 2, (-3 * t3 + 4 * t2 + t) / 2, (t3 - t2) / 2)
        }

        /**
         * [g] read at every cell moved by (ox, oy) cells: out(x, y) = g(x + ox, y + oy), clamped at the edges.
         * Catmull-Rom (bicubic) rather than bilinear: bilinear blurs a crater's sharp edge by up to half a cell when the
         * shift is half a cell, which left a cell over the threshold on High (the iPhone check, 2026-12-27).
         */
        fun shifted(g: FloatArray, ox: Float, oy: Float): FloatArray {
            val fx = floor(ox); val fy = floor(oy)
            val ix = fx.toInt(); val iy = fy.toInt()
            val wx = cubicWeights(ox - fx); val wy = cubicWeights(oy - fy)
            val rows = FloatArray(W * H)
            for (y in 0 until H) for (x in 0 until W) {
                var v = 0f
                for (k in 0..3) v += wx[k] * g[y * W + (x + ix - 1 + k).coerceIn(0, W - 1)]
                rows[y * W + x] = v
            }
            val out = FloatArray(W * H)
            for (y in 0 until H) for (x in 0 until W) {
                var v = 0f
                for (k in 0..3) v += wy[k] * rows[(y + iy - 1 + k).coerceIn(0, H - 1) * W + x]
                out[y * W + x] = v
            }
            return out
        }
    }

    /**
     * The eyepiece circle in the upright picture: centre as fractions of its width and height, radius as a fraction
     * of its height, [aspect] its width / height. Cells outside it (less an inset) are not compared: the black
     * surround and the circle's edge stay put on the phone while the scene drifts, so they are not the scene.
     */
    data class Circle(val centreX: Float, val centreY: Float, val radius: Float, val aspect: Float)

    /**
     * One check. [shiftX], [shiftY]: the whole-picture shift against the background, in grid cells (one cell is 1/48
     * of 70 % of the picture's width), to a fraction of a cell; [score]: the share of solid changed cells left after
     * that shift is taken out; [pictureMoved]: the picture jumped (2 cells or more in one check), nothing compared.
     */
    data class Result(val score: Float, val fire: Boolean, val pictureMoved: Boolean, val shiftX: Float = 0f, val shiftY: Float = 0f,
                      val insideCells: Int = 0, val changeX: Float? = null, val changeY: Float? = null)

    private var background: FloatArray? = null
    private var overCount = 0
    private var lastMean: Float? = null
    /** Checks each background cell has been held (background coordinates). */
    private var held = IntArray(W * H)
    /**
     * Background cells that hold the scene (background coordinates). A cell whose scene was outside the circle is
     * unknown, and is taken straight from the picture when the drift brings it inside, as the edge uncovered by a
     * rebase is: learning it slowly left a band at the circle's leading edge that fired (25 px/s, 2026-12-27).
     */
    private var known = BooleanArray(W * H) { true }
    private var maskFor: Circle? = null
    private var mask: BooleanArray? = null
    private var learnMask: BooleanArray? = null
    /** Centre of the last check's solid changed cells (fractions of the upright picture), or null when there were none. */
    private var solidCentre: Pair<Float, Float>? = null

    fun reset() {
        background = null; overCount = 0; lastMean = null; held = IntArray(W * H); known = BooleanArray(W * H) { true }
    }

    /** Which cells are compared inside [c] (null: all), cached while the circle stays the same; also the cells learned. */
    private fun maskOf(c: Circle?): BooleanArray? {
        if (c == maskFor) return mask
        maskFor = c
        mask = c?.let { insideMask(it, CIRCLE_INSET_CELLS) }
        learnMask = if (mask == null) null else c?.let { insideMask(it, CIRCLE_LEARN_INSET_CELLS) }
        return mask
    }

    /** Cells whose centre is inside [circle] less [inset] cells, or null when fewer than MIN_INSIDE_CELLS are. */
    fun insideMask(circle: Circle, inset: Float = CIRCLE_INSET_CELLS): BooleanArray? {
        val limit = circle.radius * EyepieceRing.WARNING_RADIUS_SHARE.toFloat() - inset * CENTRE / H
        if (limit <= 0) return null
        val m = BooleanArray(W * H) { i ->
            val ux = (1 - CENTRE) / 2 + CENTRE * (i % W + 0.5f) / W
            val uy = (1 - CENTRE) / 2 + CENTRE * (i / W + 0.5f) / H
            val dx = (ux - circle.centreX) * circle.aspect; val dy = uy - circle.centreY
            dx * dx + dy * dy <= limit * limit
        }
        return if (m.count { it } < MIN_INSIDE_CELLS) null else m
    }

    fun feed(grid: FloatArray, sensitivity: TriggerSensitivity, circle: Circle? = null): Result {
        val threshold = sensitivity.threshold
        if (threshold == null || grid.isEmpty()) { reset(); return Result(0f, false, false) }
        val inside = maskOf(circle)
        var sum = 0.0; var n = 0
        for (i in grid.indices) if (inside == null || inside[i]) { sum += grid[i]; n++ }
        val mean = (sum / maxOf(n, 1)).toFloat()
        val norm = FloatArray(grid.size) { grid[it] / maxOf(mean, 0.02f) }
        val prev = lastMean
        lastMean = mean
        if (prev != null && prev > 0.02f && abs(mean / prev - 1) > LIGHT_CHANGE) {
            restart(norm)
            return Result(0f, false, true, insideCells = n)
        }
        val bg = background
        if (bg == null || bg.size != norm.size) { restart(norm); return Result(0f, false, false, insideCells = n) }
        val (sx, sy) = bestShift(norm, bg, inside)
        if (maxOf(abs(sx), abs(sy)) >= MOVED_SHIFT) {
            restart(norm)
            return Result(0f, false, true, sx, sy, n)
        }
        // The background lined up with this picture to a fraction of a cell, so a steady drift leaves nothing behind.
        val aligned = shifted(bg, sx, sy)
        val (score, changed) = changedCells(norm, aligned, 0, 0, inside)
        if (score < 0) {
            restart(norm)
            return Result(0f, false, true, sx, sy, n)
        }
        overCount = if (score > threshold) overCount + 1 else 0
        val fire = overCount >= 2
        if (fire) {
            overCount = 0
            restart(norm)
        } else {
            // The picture in the background's coordinates; a cell's change is looked up at the nearest picture cell.
            val here = shifted(norm, -sx, -sy)
            val ix = round(sx).toInt(); val iy = round(sy).toInt()   // half to even, as the iPhone
            val learn = learnMask
            for (i in bg.indices) {
                val x = i % W - ix; val y = i / W - iy
                val onPicture = x in 0 until W && y in 0 until H
                if (learn != null) {
                    // Scene outside the circle now: unknown until the drift brings it back inside.
                    if (!onPicture || !learn[y * W + x]) { known[i] = false; held[i] = 0; continue }
                    if (!known[i]) { known[i] = true; held[i] = 0; bg[i] = here[i]; continue }
                }
                val wasChanged = onPicture && changed[y * W + x]
                if (wasChanged && held[i] < HOLD_LIMIT) held[i]++
                else { held[i] = 0; bg[i] = bg[i] * (1 - BACKGROUND_RATE) + here[i] * BACKGROUND_RATE }
            }
            // Follow the drift in whole cells (no resampling, so the background never blurs); the uncovered edge
            // takes the picture. The next check then finds only the fraction of a cell that is left.
            if (ix != 0 || iy != 0) rebase(bg, ix, iy, norm)
        }
        return Result(score, fire, false, sx, sy, n, solidCentre?.first, solidCentre?.second)
    }

    private fun restart(norm: FloatArray) {
        background = norm; overCount = 0; held = IntArray(W * H); known = learnMask?.copyOf() ?: BooleanArray(W * H) { true }
    }

    /** Moves the background by whole cells so it lines up with the picture: new(x, y) = old(x + ix, y + iy). */
    private fun rebase(bg: FloatArray, ix: Int, iy: Int, norm: FloatArray) {
        val nb = FloatArray(W * H); val nh = IntArray(W * H); val nk = BooleanArray(W * H)
        val learn = learnMask
        for (y in 0 until H) for (x in 0 until W) {
            val ox = x + ix; val oy = y + iy
            if (ox in 0 until W && oy in 0 until H) {
                nb[y * W + x] = bg[oy * W + ox]; nh[y * W + x] = held[oy * W + ox]; nk[y * W + x] = known[oy * W + ox]
            } else { nb[y * W + x] = norm[y * W + x]; nk[y * W + x] = learn?.get(y * W + x) ?: true }
        }
        background = nb; held = nh; known = nk
    }

    /**
     * The whole-picture shift (cells, to a fraction) that lines [g] up with [bg]: g(x) ~ bg(x + shift). Whole cells by
     * the least mean difference over the inner area (inside the circle when there is one), then the fraction from a
     * parabola through the squared differences either side of the best whole cell.
     */
    private fun bestShift(g: FloatArray, bg: FloatArray, inside: BooleanArray?): Pair<Float, Float> {
        var bx = 0; var by = 0; var bestErr = Float.MAX_VALUE
        for (dy in -SEARCH..SEARCH) for (dx in -SEARCH..SEARCH) {
            var err = 0f
            for (y in SEARCH until H - SEARCH) for (x in SEARCH until W - SEARCH) {
                if (inside != null && !inside[y * W + x]) continue
                err += abs(g[y * W + x] - bg[(y + dy) * W + (x + dx)])
            }
            if (err < bestErr - 1e-4f || (abs(err - bestErr) <= 1e-4f && abs(dx) + abs(dy) < abs(bx) + abs(by))) {
                bestErr = err; bx = dx; by = dy
            }
        }
        fun ssd(dx: Int, dy: Int): Float {
            var e = 0f
            for (y in SEARCH until H - SEARCH) for (x in SEARCH until W - SEARCH) {
                if (inside != null && !inside[y * W + x]) continue
                val yy = (y + dy).coerceIn(0, H - 1); val xx = (x + dx).coerceIn(0, W - 1)
                val d = g[y * W + x] - bg[yy * W + xx]; e += d * d
            }
            return e
        }
        fun vertex(minus: Float, mid: Float, plus: Float): Float {
            val den = minus - 2 * mid + plus
            return if (den > 1e-9f) ((minus - plus) / (2 * den)).coerceIn(-0.5f, 0.5f) else 0f
        }
        val e0 = ssd(bx, by)
        val fx = vertex(ssd(bx - 1, by), e0, ssd(bx + 1, by))
        val fy = vertex(ssd(bx, by - 1), e0, ssd(bx, by + 1))
        return (bx + fx) to (by + fy)
    }

    private fun changedCells(g: FloatArray, bg: FloatArray, dx: Int, dy: Int, inside: BooleanArray?): Pair<Float, BooleanArray> {
        val m = SEARCH + 1
        val changed = BooleanArray(W * H)
        var count = 0; var total = 0; var compared = 0
        for (y in m until H - m) for (x in m until W - m) {
            total++
            if (inside != null && !inside[y * W + x]) continue
            compared++
            val v = g[y * W + x]
            var closest = Float.MAX_VALUE
            for (ny in -1..1) for (nx in -1..1) closest = minOf(closest, abs(v - bg[(y + dy + ny) * W + (x + dx + nx)]))
            if (closest > CELL_THRESHOLD) { changed[y * W + x] = true; count++ }
        }
        solidCentre = null
        if (compared == 0) return 0f to changed
        if (count.toFloat() / compared > GLOBAL_CHANGE) return -1f to changed
        var solid = 0; var sumX = 0f; var sumY = 0f
        for (y in m + 1 until H - m - 1) for (x in m + 1 until W - m - 1) {
            val i = y * W + x
            if (changed[i] && changed[i - 1] && changed[i + 1] && changed[i - W] && changed[i + W]) { solid++; sumX += x + 0.5f; sumY += y + 0.5f }
        }
        // Where the change is (for the log): the centre of the solid cells on the upright picture.
        solidCentre = if (solid == 0) null else
            ((1 - CENTRE) / 2 + CENTRE * sumX / solid / W) to ((1 - CENTRE) / 2 + CENTRE * sumY / solid / H)
        // The share of the whole inner area, so a sensitivity means the same size of change with or without a circle.
        return solid.toFloat() / total to changed
    }
}

/** What the trigger shows and does: watching (ARMED), paused (PAUSED), or fire now. */
enum class TriggerState { ARMED, PAUSED, FIRE }

/** Timing around the detector: pause 1 s after the phone or whole picture moves, 5 s after each shot. */
class TriggerGate(private val detector: SceneMotionDetector = SceneMotionDetector()) {
    companion object {
        const val PAUSE_MS = 1000L
        const val COOLDOWN_MS = 5000L
        /** Phone rotation (rad/s) treated as the phone or scope being moved, not tremor. */
        const val PHONE_MOVING = 0.05f
    }

    private var pausedUntil = 0L
    private var cooldownUntil = 0L

    fun reset() { detector.reset(); pausedUntil = 0; cooldownUntil = 0 }

    fun shotTaken(nowMs: Long) { cooldownUntil = nowMs + COOLDOWN_MS; detector.reset() }

    /** The detector's last check (for the log), or null when it did not run (phone moving, paused). */
    var last: SceneMotionDetector.Result? = null
        private set

    fun update(grid: FloatArray, sensitivity: TriggerSensitivity, rotation: Float, nowMs: Long,
               circle: SceneMotionDetector.Circle? = null): TriggerState {
        last = null
        if (rotation > PHONE_MOVING) { pausedUntil = nowMs + PAUSE_MS; detector.reset(); return TriggerState.PAUSED }
        if (nowMs < pausedUntil) return TriggerState.PAUSED
        val r = detector.feed(grid, sensitivity, circle)
        last = r
        if (r.pictureMoved) { pausedUntil = nowMs + PAUSE_MS; return TriggerState.PAUSED }
        if (nowMs < cooldownUntil) return TriggerState.ARMED
        return if (r.fire) TriggerState.FIRE else TriggerState.ARMED
    }
}
