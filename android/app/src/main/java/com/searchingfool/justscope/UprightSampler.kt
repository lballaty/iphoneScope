// File: android/app/src/main/java/com/searchingfool/justscope/UprightSampler.kt
// Description: Reads a brightness frame (sensor layout) at upright-picture points without allocating anything per
//              sample. Peaking, the stats mask and thumbnail, and the trigger grid used to call CameraMath.viewToSensor
//              for every sample, which returns a Pair of boxed Floats: three objects per sample, up to about 2.7 million
//              per peaking pass (research RESEARCH-live-analysis-ring-focus-metering-motion.md, item 5). The orientation
//              is resolved once per frame into a branch-free mapping. It gives exactly the same sensor coordinates as
//              viewToSensor (same arithmetic per orientation), so the results are bit-identical; only the garbage and
//              the time go.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, androidanalysis)
// Created: 2026-12-27

package com.searchingfool.justscope

/** Upright point (nx, ny) → sensor point for one sensor orientation, as CameraMath.viewToSensor, without a Pair. */
class UprightSampler(orientation: Int) {
    /** 0, 90, 180 or 270. */
    private val o = ((orientation % 360) + 360) % 360

    /** Sensor x (0..1) of upright point (nx, ny). */
    fun sensorX(nx: Float, ny: Float): Float = when (o) {
        90 -> ny
        180 -> 1f - nx
        270 -> 1f - ny
        else -> nx
    }

    /** Sensor y (0..1) of upright point (nx, ny). */
    fun sensorY(nx: Float, ny: Float): Float = when (o) {
        90 -> 1f - nx
        180 -> 1f - ny
        270 -> nx
        else -> ny
    }

    /** The frame's brightness at upright point (nx, ny), clamped to the frame (as FrameAnalyzer.sampleUpright did). */
    fun sample(f: LumaFrame, nx: Float, ny: Float): Int {
        val x = (sensorX(nx, ny) * (f.w - 1)).toInt().coerceIn(0, f.w - 1)
        val y = (sensorY(nx, ny) * (f.h - 1)).toInt().coerceIn(0, f.h - 1)
        return f.data[y * f.stride + x].toInt() and 0xFF
    }
}
