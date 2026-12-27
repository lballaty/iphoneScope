// File: android/app/src/main/java/com/searchingfool/justscope/AlignmentFallback.kt
// Description: Help for frames that fail to line up in Lucky and Stack (plan B6, operator 2026-12-27; the iPhone's
//              AlignmentFallback in PhotoStacker.swift): spare frames are tried in place of the ones that failed, and
//              the gyroscope predicts where a frame's picture should be when the picture alone can't say. The phone's
//              turn between two frames comes from the gyroscope readings added up (MotionMonitor.turn); how a turn
//              moves the picture (zoom, lens, scope magnification) is learnt from the frames that did line up, so
//              nothing about the optics has to be known. Pure Kotlin, unit-tested (AlignmentFallbackTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, alignfallback)
// Created: 2026-12-27

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.sqrt

object AlignmentFallback {
    /** The phone's turn (radians about its x and y axes) from [reference] to [frame]: both added-up gyroscope angles. */
    fun turn(reference: FloatArray?, frame: FloatArray?): DoubleArray? {
        if (reference == null || frame == null || reference.size < 2 || frame.size < 2) return null
        val ax = (frame[0] - reference[0]).toDouble(); val ay = (frame[1] - reference[1]).toDouble()
        return if (ax.isFinite() && ay.isFinite()) doubleArrayOf(ax, ay) else null
    }

    /** shift ≈ G · turn, G a 2×2 fitted by least squares on the frames that lined up. */
    class MotionModel(val g: DoubleArray, val samples: Int, val residual: Double) {
        fun predict(a: DoubleArray) = Shift(g[0] * a[0] + g[1] * a[1], g[2] * a[0] + g[3] * a[1])

        companion object {
            /** Fewest lined-up frames a model is made from. */
            const val MINIMUM_SAMPLES = 3
            /** A model that misses its own frames by more than this (pixels) is not trusted. */
            const val MAX_RESIDUAL = 6.0
            /** Turns smaller than this (radians, ~0.01°) carry no information. */
            const val MIN_SPREAD = 0.0002

            /** null when there are too few frames, the turns can't separate the two axes, or the fit misses. */
            fun fit(samples: List<Pair<DoubleArray, Shift>>): MotionModel? {
                if (samples.size < MINIMUM_SAMPLES) return null
                var sxx = 0.0; var sxy = 0.0; var syy = 0.0
                var bxx = 0.0; var bxy = 0.0; var byx = 0.0; var byy = 0.0
                for ((a, s) in samples) {
                    sxx += a[0] * a[0]; sxy += a[0] * a[1]; syy += a[1] * a[1]
                    bxx += a[0] * s.dx; bxy += a[1] * s.dx; byx += a[0] * s.dy; byy += a[1] * s.dy
                }
                val n = samples.size.toDouble()
                val det = sxx * syy - sxy * sxy
                if (sxx / n <= MIN_SPREAD * MIN_SPREAD || syy / n <= MIN_SPREAD * MIN_SPREAD || abs(det) <= 1e-6 * sxx * syy) return null
                val g = doubleArrayOf((syy * bxx - sxy * bxy) / det, (sxx * bxy - sxy * bxx) / det,
                    (syy * byx - sxy * byy) / det, (sxx * byy - sxy * byx) / det)
                val probe = MotionModel(g, samples.size, 0.0)
                var miss = 0.0
                for ((a, s) in samples) {
                    val p = probe.predict(a)
                    miss += (p.dx - s.dx) * (p.dx - s.dx) + (p.dy - s.dy) * (p.dy - s.dy)
                }
                val rms = sqrt(miss / n)
                if (!rms.isFinite() || rms > MAX_RESIDUAL) return null
                return MotionModel(g, samples.size, rms)
            }
        }
    }

    /**
     * Goes through [order] (best first) and keeps every frame [lineUp] accepts until [target] are kept or the frames
     * run out: a frame that fails is replaced by the next one. Returns the kept frames in order and how many were tried.
     */
    fun fill(order: List<Int>, target: Int, lineUp: (Int) -> Boolean): Pair<List<Int>, Int> {
        val kept = ArrayList<Int>(); var tried = 0
        for (i in order) {
            if (kept.size >= target) break
            tried++
            if (lineUp(i)) kept += i
        }
        return kept to tried
    }

    /** Spares a Lucky run keeps besides its best [keep]: as many again, at most 30 (each is one live frame in memory). */
    fun spareCount(keep: Int) = minOf(keep, 30)

    /** Stack: still frames are combined unshifted only while the frames that lined up moved at most this much (median). */
    const val STILL_SHIFT_LIMIT = 2.0
    /** Stack: a frame counts as still when the gyroscope's smoothed speed was below this (rad/s) while it was taken. */
    const val STILL_ROTATION = 0.02f

    /** Median length of [shifts] (0 when there are none). */
    fun medianShift(shifts: List<Pair<Int, Int>>): Double {
        val l = shifts.map { sqrt((it.first * it.first + it.second * it.second).toDouble()) }.sorted()
        return if (l.isEmpty()) 0.0 else l[l.size / 2]
    }
}
