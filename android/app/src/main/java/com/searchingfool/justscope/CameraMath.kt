// File: android/app/src/main/java/com/searchingfool/justscope/CameraMath.kt
// Description: Pure calculations for justScope Android, kept free of Android types so they are unit-tested:
//              - zoom limit that keeps the camera on its main lens (a Pixel's back camera switches to the
//                telephoto lens at the tele/main focal-length ratio; justScope must stay on one lens),
//              - mapping a tap on the portrait picture to the sensor's coordinates,
//              - log-scale shutter slider, and readable shutter/ISO/focus text,
//              - the larger live-frame size for Lucky runs (luckyStreamSize).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** How a camera zooms: its own zoom ratio (Android 11+), a sensor crop (older), or in the app (neither). */
enum class ZoomKind { RATIO, CROP, SOFTWARE }

object CameraMath {
    private const val FULL_FRAME_DIAGONAL_MM = 43.27f
    const val SOFTWARE_ZOOM_MAX = 4f

    /** Picks how to zoom from the camera's reported zoom-ratio maximum (null if not reported) and max sensor crop. */
    fun zoomKind(ratioUpper: Float?, maxDigitalZoom: Float): ZoomKind = when {
        ratioUpper != null && ratioUpper > 1.01f -> ZoomKind.RATIO
        maxDigitalZoom > 1.01f -> ZoomKind.CROP
        else -> ZoomKind.SOFTWARE
    }

    /** 35 mm-equivalent focal length from a lens focal length and the sensor's physical size. */
    fun equivalentFocal(focalMm: Float, sensorWidthMm: Float, sensorHeightMm: Float): Float {
        val diag = sqrt(sensorWidthMm * sensorWidthMm + sensorHeightMm * sensorHeightMm)
        return if (diag <= 0f) focalMm else focalMm * FULL_FRAME_DIAGONAL_MM / diag
    }

    /**
     * Highest zoom that stays on the main lens. [mainEq] and [otherEqs] are 35 mm-equivalent focal lengths of
     * the physical lenses behind the logical back camera. A lens at least 1.5x longer than the main is a
     * telephoto; the camera switches to it at that ratio, so the limit sits 2% below it.
     */
    fun mainLensZoomLimit(mainEq: Float, otherEqs: List<Float>, maxZoom: Float): Float {
        if (mainEq <= 0f) return maxZoom
        val tele = otherEqs.filter { it >= mainEq * 1.5f }.minOrNull() ?: return maxZoom
        return minOf(maxZoom, (tele / mainEq) * 0.98f).coerceAtLeast(1f)
    }

    /** Index of the main lens: the one whose equivalent focal length is closest to 26 mm. */
    fun mainLensIndex(equivalents: List<Float>): Int =
        equivalents.indices.minByOrNull { kotlin.math.abs(equivalents[it] - 26f) } ?: -1

    /**
     * Converts a tap at ([nx], [ny]) on the upright picture (0..1, origin top-left) into sensor coordinates
     * (0..1, origin top-left of the sensor's native landscape frame), for a back camera with the given
     * sensor orientation and the phone held upright (portrait).
     */
    fun viewToSensor(nx: Float, ny: Float, sensorOrientation: Int): Pair<Float, Float> = when (((sensorOrientation % 360) + 360) % 360) {
        90 -> Pair(ny, 1f - nx)
        180 -> Pair(1f - nx, 1f - ny)
        270 -> Pair(1f - ny, nx)
        else -> Pair(nx, ny)
    }

    /** A square region of [fraction] of the shorter side, centred on (sx, sy), clamped into width x height. */
    fun meteringRect(sx: Float, sy: Float, width: Int, height: Int, fraction: Float = 0.1f): IntArray {
        val half = (minOf(width, height) * fraction / 2f).roundToInt().coerceAtLeast(1)
        val cx = (sx * width).roundToInt().coerceIn(half, width - half)
        val cy = (sy * height).roundToInt().coerceIn(half, height - half)
        return intArrayOf(cx - half, cy - half, cx + half, cy + half)
    }

    /** Slider position 0..1 to exposure time, on a log scale between [minNs] and [maxNs]. */
    fun shutterFromSlider(p: Float, minNs: Long, maxNs: Long): Long {
        val lo = ln(minNs.toDouble()); val hi = ln(maxNs.toDouble())
        return Math.round(exp(lo + (hi - lo) * p.coerceIn(0f, 1f))).coerceIn(minNs, maxNs)
    }

    fun sliderFromShutter(ns: Long, minNs: Long, maxNs: Long): Float {
        val lo = ln(minNs.toDouble()); val hi = ln(maxNs.toDouble())
        if (hi <= lo) return 0f
        return ((ln(ns.coerceIn(minNs, maxNs).toDouble()) - lo) / (hi - lo)).toFloat()
    }

    /**
     * Slowest-shutter rule for auto exposure: if auto chose [exposureNs] longer than [slowestNs], shoot at the
     * limit with ISO raised in proportion (same brightness), capped at [isoMax] (then the photo is darker).
     * Returns (exposureNs, iso) to use, or null when no change is needed.
     */
    fun slowestLimit(exposureNs: Long, iso: Int, slowestNs: Long, isoMin: Int, isoMax: Int): Pair<Long, Int>? {
        if (slowestNs <= 0 || exposureNs <= slowestNs) return null
        val newIso = (iso.toDouble() * exposureNs / slowestNs).roundToInt().coerceIn(isoMin, isoMax)
        return slowestNs to newIso
    }

    fun shutterText(ns: Long): String {
        val s = ns / 1e9
        return if (s >= 0.5) String.format(java.util.Locale.US, "%.1f s", s)
        else "1/${(1.0 / s).roundToInt()} s"
    }

    /** Focus distance text: diopters 0 = infinity, otherwise metres = 1/diopters. */
    fun focusText(diopters: Float): String =
        if (diopters <= 0.01f) "∞" else String.format(java.util.Locale.US, "%.2f m", 1f / diopters)

    /** A live-stream size the camera offers and its fastest frame time (StreamConfigurationMap.getOutputMinFrameDuration). */
    data class StreamSize(val width: Int, val height: Int, val minFrameNs: Long)

    /** Largest live-frame size Lucky asks for: about 3 MP (2016 × 1512), twice the iPhone 12's 1504 × 1128. */
    const val LUCKY_MAX_PIXELS = 2016 * 1512
    /** Lucky needs about 30 frames a second: a size the camera can't deliver that fast is not used. */
    const val LUCKY_MAX_FRAME_NS = 33_400_000L

    /**
     * The larger 4:3 live-frame size for Lucky runs (plan, operator 2026-12-27: Android took Lucky frames at up to
     * 1280 × 960, the iPhone 12 at 1504 × 1128): the largest 4:3 size within [LUCKY_MAX_PIXELS] that the camera
     * delivers at 30 frames a second. null when none is larger than [current] (the normal size is kept).
     * A size with an unknown frame time (0) is not trusted.
     */
    fun luckyStreamSize(sizes: List<StreamSize>, current: Pair<Int, Int>): StreamSize? =
        sizes.filter { abs(it.width * 3 - it.height * 4) <= it.height / 50 }
            .filter { it.width.toLong() * it.height <= LUCKY_MAX_PIXELS }
            .filter { it.minFrameNs in 1..LUCKY_MAX_FRAME_NS }
            .filter { it.width.toLong() * it.height > current.first.toLong() * current.second }
            .maxByOrNull { it.width.toLong() * it.height }
}
