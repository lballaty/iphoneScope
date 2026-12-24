// File: android/app/src/main/java/com/searchingfool/justscope/LinearLight.kt
// Description: sRGB values to linear light and back (IEC 61966-2-1 transfer function), with lookup tables so the
//              astro code can measure and average per pixel cheaply. The iPhone app measures and combines in Core
//              Image's working space, which is linear (extended linear sRGB): its thresholds (Lucky MIN_CONTRAST
//              0.03, dark MAX_MEAN 0.08, star SIGMAS, ...) are on linear values, so the Android counterparts
//              convert the camera's 8-bit sRGB values with these tables first.
//              - fromLevel(k): linear value (0..1) of 8-bit level k (256-entry table).
//              - toLevel(l): the 8-bit level nearest to linear value l in sRGB terms (exact rounding at the
//                midpoints between levels, through a 65536-entry first guess plus a check against the midpoints).
//              - fromEncoded16 / encoded16ToLinear16 / linear16ToEncoded16: the same for 16-bit samples
//                (dark-frame master: kept in memory sRGB-encoded, stored linear as the iPhone's TIFF).
//              Pure Kotlin, unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import kotlin.math.pow
import kotlin.math.roundToInt

object LinearLight {
    /** sRGB-encoded value (0..1) to linear light (0..1). */
    fun toLinear(c: Double): Double = if (c <= 0.04045) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)

    /** Linear light (0..1) to the sRGB-encoded value (0..1). */
    fun toEncoded(l: Double): Double = if (l <= 0.0031308) l * 12.92 else 1.055 * l.pow(1 / 2.4) - 0.055

    /** Linear value of each 8-bit level. */
    private val LEVEL = FloatArray(256) { toLinear(it / 255.0).toFloat() }

    /** Linear value at the midpoint between level k and k + 1 (k = 0..254): above it, round up. */
    private val MID = FloatArray(255) { toLinear((it + 0.5) / 255.0).toFloat() }

    /** First guess of the level for linear value i / 65535. */
    private val GUESS = ByteArray(65536) { (toEncoded(it / 65535.0) * 255).roundToInt().coerceIn(0, 255).toByte() }

    /** Linear value (0..1) of an 8-bit sRGB level. */
    fun fromLevel(level: Int): Float = LEVEL[level]

    /** The 8-bit sRGB level nearest to linear value [l] (clamped to 0..255). */
    fun toLevel(l: Float): Int {
        if (!(l > 0f)) return 0
        if (l >= 1f) return 255
        var k = GUESS[(l * 65535f).toInt()].toInt() and 0xFF
        while (k < 255 && l >= MID[k]) k++
        while (k > 0 && l < MID[k - 1]) k--
        return k
    }

    /** Linear luma (0..1) of an ARGB pixel: 0.299 R + 0.587 G + 0.114 B of the linear channels (as the iPhone's grey()). */
    fun luma(p: Int): Float =
        0.299f * LEVEL[(p shr 16) and 255] + 0.587f * LEVEL[(p shr 8) and 255] + 0.114f * LEVEL[p and 255]

    private val ENC16_LIN by lazy { FloatArray(65536) { toLinear(it / 65535.0).toFloat() } }
    private val ENC16_TO_LIN16 by lazy { ShortArray(65536) { (toLinear(it / 65535.0) * 65535).roundToInt().toShort() } }
    private val LIN16_TO_ENC16 by lazy { ShortArray(65536) { (toEncoded(it / 65535.0) * 65535).roundToInt().toShort() } }

    /** Linear value (0..1) of a 16-bit sRGB-encoded sample (0..65535). */
    fun fromEncoded16(sample: Int): Float = ENC16_LIN[sample and 0xFFFF]

    /** 16-bit sRGB-encoded sample to 16-bit linear sample. */
    fun encoded16ToLinear16(sample: Int): Int = ENC16_TO_LIN16[sample and 0xFFFF].toInt() and 0xFFFF

    /** 16-bit linear sample to 16-bit sRGB-encoded sample. */
    fun linear16ToEncoded16(sample: Int): Int = LIN16_TO_ENC16[sample and 0xFFFF].toInt() and 0xFFFF
}
