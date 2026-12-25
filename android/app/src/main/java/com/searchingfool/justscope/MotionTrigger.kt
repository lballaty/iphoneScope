// File: android/app/src/main/java/com/searchingfool/justscope/MotionTrigger.kt
// Description: Motion trigger (Shoot tab → Trigger + Armed): shoots by itself when something moves in the middle
//              of the picture, such as a bird landing. A port of the iPhone app's SceneMotionDetector.swift with
//              its tuning (made on the operator's 3x scope photo with grain, bumps, wobble and light ramps):
//              - the centre 70 % of the picture as a 48 x 64 grey grid, normalised by its mean brightness;
//              - compared with a slowly updated background, after lining the whole picture up (a shift of 2 or
//                more cells means the phone or scope moved: start afresh, report "paused");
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

package com.searchingfool.justscope

import kotlin.math.abs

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

        /** The trigger grid from a frame: centre 70 % of the upright picture, 48 x 64, brightness 0..1. */
        fun grid(f: LumaFrame, orientation: Int): FloatArray {
            val g = FloatArray(W * H)
            val x0 = (1 - CENTRE) / 2; val y0 = (1 - CENTRE) / 2
            for (r in 0 until H) for (c in 0 until W) {
                var sum = 0
                for (j in 0..1) for (i in 0..1) {
                    val nx = x0 + CENTRE * (c + (i + 0.5f) / 2) / W
                    val ny = y0 + CENTRE * (r + (j + 0.5f) / 2) / H
                    val (sx, sy) = CameraMath.viewToSensor(nx, ny, orientation)
                    sum += f.at((sx * (f.w - 1)).toInt().coerceIn(0, f.w - 1), (sy * (f.h - 1)).toInt().coerceIn(0, f.h - 1))
                }
                g[r * W + c] = sum / 4f / 255f
            }
            return g
        }
    }

    data class Result(val score: Float, val fire: Boolean, val pictureMoved: Boolean)

    private var background: FloatArray? = null
    private var overCount = 0
    private var lastMean: Float? = null
    private val held = IntArray(W * H)

    fun reset() {
        background = null; overCount = 0; lastMean = null; held.fill(0)
    }

    fun feed(grid: FloatArray, sensitivity: TriggerSensitivity): Result {
        val threshold = sensitivity.threshold
        if (threshold == null || grid.isEmpty()) { reset(); return Result(0f, false, false) }
        val mean = grid.average().toFloat()
        val norm = FloatArray(grid.size) { grid[it] / maxOf(mean, 0.02f) }
        val prev = lastMean
        lastMean = mean
        if (prev != null && prev > 0.02f && abs(mean / prev - 1) > LIGHT_CHANGE) {
            background = norm; overCount = 0
            return Result(0f, false, true)
        }
        val bg = background
        if (bg == null || bg.size != norm.size) { background = norm; return Result(0f, false, false) }
        val (sdx, sdy) = bestShift(norm, bg)
        if (maxOf(abs(sdx), abs(sdy)) >= MOVED_SHIFT) {
            background = norm; overCount = 0
            return Result(0f, false, true)
        }
        val (score, changed) = changedCells(norm, bg, sdx, sdy)
        if (score < 0) {
            background = norm; overCount = 0
            return Result(0f, false, true)
        }
        overCount = if (score > threshold) overCount + 1 else 0
        val fire = overCount >= 2
        if (fire) {
            overCount = 0
            background = norm
        } else {
            for (i in bg.indices) {
                if (changed[i] && held[i] < HOLD_LIMIT) held[i]++
                else { held[i] = 0; bg[i] = bg[i] * (1 - BACKGROUND_RATE) + norm[i] * BACKGROUND_RATE }
            }
        }
        return Result(score, fire, false)
    }

    private fun bestShift(g: FloatArray, bg: FloatArray): Pair<Int, Int> {
        var best = 0 to 0; var bestErr = Float.MAX_VALUE
        for (dy in -SEARCH..SEARCH) for (dx in -SEARCH..SEARCH) {
            var err = 0f
            for (y in SEARCH until H - SEARCH) for (x in SEARCH until W - SEARCH) err += abs(g[y * W + x] - bg[(y + dy) * W + (x + dx)])
            if (err < bestErr - 1e-4f || (abs(err - bestErr) <= 1e-4f && abs(dx) + abs(dy) < abs(best.first) + abs(best.second))) {
                bestErr = err; best = dx to dy
            }
        }
        return best
    }

    private fun changedCells(g: FloatArray, bg: FloatArray, dx: Int, dy: Int): Pair<Float, BooleanArray> {
        val m = SEARCH + 1
        val changed = BooleanArray(W * H)
        var count = 0; var total = 0
        for (y in m until H - m) for (x in m until W - m) {
            total++
            val v = g[y * W + x]
            var closest = Float.MAX_VALUE
            for (ny in -1..1) for (nx in -1..1) closest = minOf(closest, abs(v - bg[(y + dy + ny) * W + (x + dx + nx)]))
            if (closest > CELL_THRESHOLD) { changed[y * W + x] = true; count++ }
        }
        if (total == 0) return 0f to changed
        if (count.toFloat() / total > GLOBAL_CHANGE) return -1f to changed
        var solid = 0
        for (y in m + 1 until H - m - 1) for (x in m + 1 until W - m - 1) {
            val i = y * W + x
            if (changed[i] && changed[i - 1] && changed[i + 1] && changed[i - W] && changed[i + W]) solid++
        }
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

    fun update(grid: FloatArray, sensitivity: TriggerSensitivity, rotation: Float, nowMs: Long): TriggerState {
        if (rotation > PHONE_MOVING) { pausedUntil = nowMs + PAUSE_MS; detector.reset(); return TriggerState.PAUSED }
        if (nowMs < pausedUntil) return TriggerState.PAUSED
        val r = detector.feed(grid, sensitivity)
        if (r.pictureMoved) { pausedUntil = nowMs + PAUSE_MS; return TriggerState.PAUSED }
        if (nowMs < cooldownUntil) return TriggerState.ARMED
        return if (r.fire) TriggerState.FIRE else TriggerState.ARMED
    }
}
