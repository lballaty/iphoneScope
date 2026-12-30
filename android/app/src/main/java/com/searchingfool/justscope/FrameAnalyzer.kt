// File: android/app/src/main/java/com/searchingfool/justscope/FrameAnalyzer.kt
// Description: Live-picture analysis for justScope Android, the counterpart of the iPhone app's
//              ExposureAnalysis / ImageMotionMeter / peaking. Works on the brightness (luma) plane of a small
//              analysis stream, in the sensor's own landscape layout; results are returned in upright-picture
//              layout (via CameraMath.viewToSensor) so the screen can draw them directly.
//              - histogram (64 bins) and the share of blown-out pixels, plus a coarse mask of where they are; with
//                an eyepiece circle (EyepieceRing.kt) only pixels inside it count, as the iPhone's ExposureAnalysis;
//              - picture movement between frames (best whole-picture shift, in analysis pixels) and whether the
//                picture has enough detail for that to be trusted (blank sky has not);
//              - focus peaking: a mask of the strongest edges inside the visible area (normal view or loupe).
//              Pure Kotlin on IntArray/ByteArray so it is unit-tested without a camera.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): the blown mask at the chosen zebra level (ZebraLevel.kt); blown share unchanged

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.sqrt

/** A brightness plane: [w] x [h] values 0..255, row stride [stride], in sensor layout. */
class LumaFrame(val data: ByteArray, val w: Int, val h: Int, val stride: Int) {
    fun at(x: Int, y: Int): Int = data[y * stride + x].toInt() and 0xFF
}

/** A coarse grid mask in upright-picture layout (cols x rows), true where marked. */
class GridMask(val cols: Int, val rows: Int, val cells: BooleanArray) {
    fun get(c: Int, r: Int) = cells[r * cols + c]
    val count get() = cells.count { it }
}

data class FrameStats(
    val histogram: IntArray,
    val blownFraction: Float,
    val blownMask: GridMask,
    /** Small upright grayscale thumbnail (thumbCols x thumbRows) for the loupe overview box. */
    val thumb: IntArray,
    val thumbCols: Int,
    val thumbRows: Int,
)

object FrameAnalyzer {
    const val BLOWN_LEVEL = 250
    const val MOTION_GRID_W = 96
    const val MOTION_GRID_H = 72

    /**
     * The eyepiece's image circle (EyepieceRing.kt), in the frame's sensor layout: centre as fractions of the frame,
     * radius as a fraction of its height. Pixels outside it are not counted (the black edge is not part of the picture).
     */
    class Circle(val centreX: Double, val centreY: Double, val radius: Double) {
        /** True when sensor-layout point ([sx], [sy]) (0..1) of a [w] × [h] frame lies inside 97% of the radius. */
        fun contains(sx: Float, sy: Float, w: Int, h: Int): Boolean {
            val dx = (sx - centreX) * w; val dy = (sy - centreY) * h
            val rr = radius * h * EyepieceRing.WARNING_RADIUS_SHARE
            return dx * dx + dy * dy <= rr * rr
        }
    }

    /**
     * [zebraLevel] (ZebraLevel.kt): the mask marks cells at or over the level, solid where blown and striped between;
     * the blown share stays ≥ [BLOWN_LEVEL] at every level.
     */
    fun stats(f: LumaFrame, orientation: Int, maskCols: Int = 48, maskRows: Int = 64, circle: Circle? = null,
              zebraLevel: Int = ZebraLevel.STANDARD): FrameStats {
        val hist = IntArray(64)
        var blown = 0; var total = 0
        val step = maxOf(1, minOf(f.w, f.h) / 240)
        var y = 0
        while (y < f.h) {
            var x = 0
            while (x < f.w) {
                if (circle != null && !circle.contains(x.toFloat() / f.w, y.toFloat() / f.h, f.w, f.h)) { x += step; continue }
                val v = f.at(x, y)
                hist[v shr 2]++
                if (v >= BLOWN_LEVEL) blown++
                total++
                x += step
            }
            y += step
        }
        val cells = BooleanArray(maskCols * maskRows)
        val thumb = IntArray(maskCols * maskRows)
        val up = UprightSampler(orientation)
        for (r in 0 until maskRows) for (c in 0 until maskCols) {
            val nx = (c + 0.5f) / maskCols; val ny = (r + 0.5f) / maskRows
            val v = up.sample(f, nx, ny)
            val inside = circle == null || circle.contains(up.sensorX(nx, ny), up.sensorY(nx, ny), f.w, f.h)
            cells[r * maskCols + c] = inside && ZebraLevel.mark(v, zebraLevel, c, r) > 0
            thumb[r * maskCols + c] = v
        }
        return FrameStats(hist, if (total == 0) 0f else blown.toFloat() / total, GridMask(maskCols, maskRows, cells), thumb, maskCols, maskRows)
    }

    /** Downsamples to the motion grid (sensor layout), averaging blocks. */
    fun motionGrid(f: LumaFrame): IntArray {
        val g = IntArray(MOTION_GRID_W * MOTION_GRID_H)
        val bw = f.w / MOTION_GRID_W; val bh = f.h / MOTION_GRID_H
        // Average every second pixel of each block: sparse sampling aliases on fine repeating detail
        // (feathers, foliage) and reports false movement.
        for (gy in 0 until MOTION_GRID_H) for (gx in 0 until MOTION_GRID_W) {
            var sum = 0; var n = 0
            val x0 = gx * bw; val y0 = gy * bh
            var y = y0
            while (y < y0 + bh) {
                var x = x0
                while (x < x0 + bw) { sum += f.at(x, y); n++; x += 2 }
                y += 2
            }
            g[gy * MOTION_GRID_W + gx] = if (n == 0) 0 else sum / n
        }
        return g
    }

    /** Standard deviation of a motion grid: below ~6 the picture is too plain to measure movement. */
    fun detail(g: IntArray): Float {
        val mean = g.average()
        return sqrt(g.sumOf { (it - mean) * (it - mean) } / g.size).toFloat()
    }

    /**
     * Whole-picture shift from [prev] to [cur] (motion grids), searched within ±[range] cells, with sub-cell
     * refinement. Returns the shift length in grid cells.
     */
    fun shift(prev: IntArray, cur: IntArray, range: Int = 4): Float {
        val v = shiftVector(prev, cur, range)
        return sqrt(v[0] * v[0] + v[1] * v[1])
    }

    /**
     * The whole-picture match from [prev] to [cur] as a vector in grid cells (sensor layout): cur(x, y) best matches
     * prev(x + v[0], y + v[1]), so the picture's content moved by −v. v[2] is 1 when the best match lies at the edge of
     * the search (the picture moved further than it can follow: a bump), else 0. For the drift arrow (DriftMeasure.kt).
     */
    fun shiftVector(prev: IntArray, cur: IntArray, range: Int = 4): FloatArray {
        val w = MOTION_GRID_W; val h = MOTION_GRID_H
        fun sad(dx: Int, dy: Int): Double {
            var s = 0L; var n = 0
            for (y in range until h - range) for (x in range until w - range) {
                s += abs(cur[y * w + x] - prev[(y + dy) * w + (x + dx)]); n++
            }
            return s.toDouble() / n
        }
        var best = Double.MAX_VALUE; var bx = 0; var by = 0
        for (dy in -range..range) for (dx in -range..range) {
            val s = sad(dx, dy)
            if (s < best) { best = s; bx = dx; by = dy }
        }
        fun refine(m: Double, c: Double, p: Double): Double {
            val d = m - 2 * c + p
            return if (d <= 0) 0.0 else ((m - p) / (2 * d)).coerceIn(-0.5, 0.5)
        }
        val fx = if (abs(bx) < range) bx + refine(sad(bx - 1, by), best, sad(bx + 1, by)) else bx.toDouble()
        val fy = if (abs(by) < range) by + refine(sad(bx, by - 1), best, sad(bx, by + 1)) else by.toDouble()
        return floatArrayOf(fx.toFloat(), fy.toFloat(), if (abs(bx) >= range || abs(by) >= range) 1f else 0f)
    }

    /**
     * Focus peaking inside the visible area [x0..x1] x [y0..y1] of the upright picture (0..1), on a
     * [cols] x [rows] grid. A cell is marked when its local contrast (gradient) is in the strongest few
     * percent and above a floor, so a blurred picture shows little or nothing.
     */
    fun peaking(f: LumaFrame, orientation: Int, x0: Float, y0: Float, x1: Float, y1: Float, cols: Int = 120, rows: Int = 160): GridMask {
        val g = FloatArray(cols * rows)
        val dx = (x1 - x0) / cols; val dy = (y1 - y0) / rows
        // Sharpness is a steep step between neighbouring source pixels. Each cell is searched every 2 source
        // pixels (gradient over ±1 pixel), so no edge falls between samples; a gentle ramp never scores high.
        val spanX = 1f / f.h   // upright x runs along the sensor's short side for 90/270 sensors; close enough for both
        val spanY = 1f / f.w
        val px = minOf(spanX, spanY)
        val subX = ((dx / (2 * spanX)).toInt()).coerceIn(1, 6)
        val subY = ((dy / (2 * spanY)).toInt()).coerceIn(1, 6)
        // Orientation resolved once (UprightSampler): no Pair per sample (up to ~2.7 M boxed pairs per pass before).
        val up = UprightSampler(orientation)
        for (r in 0 until rows) for (c in 0 until cols) {
            var best = 0
            for (j in 0 until subY) for (i in 0 until subX) {
                val nx = x0 + (c + (i + 0.5f) / subX) * dx; val ny = y0 + (r + (j + 0.5f) / subY) * dy
                val l = up.sample(f, nx - px, ny); val rr = up.sample(f, nx + px, ny)
                val u = up.sample(f, nx, ny - px); val d = up.sample(f, nx, ny + px)
                best = maxOf(best, abs(rr - l) + abs(d - u))
            }
            g[r * cols + c] = best.toFloat()
        }
        val sorted = g.sortedArray()
        val threshold = maxOf(sorted[(sorted.size * 0.93).toInt().coerceAtMost(sorted.size - 1)], 40f)
        return GridMask(cols, rows, BooleanArray(g.size) { g[it] >= threshold })
    }
}

/**
 * The shake dot's verdict: whether current movement would blur a photo at the shutter time in use.
 * [blurPx] is the expected smear in photo pixels during one exposure.
 */
enum class Shake { STILL, SETTLING, SHAKING }

object ShakeJudge {
    fun level(blurPx: Float): Shake = when {
        blurPx < 1.5f -> Shake.STILL
        blurPx < 4f -> Shake.SETTLING
        else -> Shake.SHAKING
    }

    /**
     * Expected smear in photo pixels during one exposure.
     * - [gyroRadPerS]: phone rotation speed; [focalPx]: lens focal length in photo pixels (incl. zoom).
     * - [imageShiftPxPerS]: measured picture movement in photo pixels per second (null when too plain to judge).
     */
    fun blurPx(gyroRadPerS: Float, focalPx: Float, imageShiftPxPerS: Float?, exposureS: Float): Float {
        val fromSensor = gyroRadPerS * focalPx * exposureS
        val fromPicture = (imageShiftPxPerS ?: 0f) * exposureS
        return maxOf(fromSensor, fromPicture)
    }
}
