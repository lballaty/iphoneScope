// File: android/app/src/main/java/com/searchingfool/justscope/WhiteBalance.kt
// Description: Colour temperature and tint for manual white balance (Colour tab → Manual), as on the iPhone:
//              Temp in kelvin (lower = bluer picture, higher = warmer) and Tint −50..+50 (green − / magenta +).
//              Converts to Camera2 white-balance gains (R, G, B; smallest gain 1) and back, so Auto can show the
//              temperature it measured. Light colour from Tanner Helland's black-body approximation (good to a
//              few per cent over 1000–40000 K, enough for a temperature slider). Pure Kotlin, unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import kotlin.math.ln
import kotlin.math.pow

object WhiteBalance {
    const val KELVIN_MIN = 2500
    const val KELVIN_MAX = 10000
    const val TINT_RANGE = 50

    /** Approximate colour (0..1 per channel) of a black body at [kelvin]. */
    fun lightColour(kelvin: Float): FloatArray {
        val t = kelvin / 100f
        val r = if (t <= 66) 1f else (329.698727446f * (t - 60).toDouble().pow(-0.1332047592).toFloat() / 255f)
        val g = if (t <= 66) (99.4708025861f * ln(t) - 161.1195681661f) / 255f
            else (288.1221695283f * (t - 60).toDouble().pow(-0.0755148492).toFloat() / 255f)
        val b = when {
            t >= 66 -> 1f
            t <= 19 -> 0f
            else -> (138.5177312231f * ln(t - 10) - 305.0447927307f) / 255f
        }
        return floatArrayOf(r.coerceIn(0.01f, 1f), g.coerceIn(0.01f, 1f), b.coerceIn(0.01f, 1f))
    }

    /**
     * Gains (R, G, B) that make light of [kelvin] neutral, with [tint] (+ = more magenta, i.e. less green).
     * Normalised so the smallest gain is 1, as camera drivers expect.
     */
    fun gains(kelvin: Float, tint: Float): FloatArray {
        val c = lightColour(kelvin)
        val g = floatArrayOf(c[1] / c[0], 1f * (1f - tint / TINT_RANGE * 0.15f), c[1] / c[2])
        val m = g.min()
        return floatArrayOf(g[0] / m, g[1] / m, g[2] / m)
    }

    /** The temperature whose gains have the same red/blue balance as [gainR]/[gainB] (what Auto chose). */
    fun kelvinFromGains(gainR: Float, gainB: Float): Int {
        val target = gainR / gainB
        var best = KELVIN_MIN; var bestErr = Float.MAX_VALUE
        var k = 1500
        while (k <= 15000) {
            val g = gains(k.toFloat(), 0f)
            val err = kotlin.math.abs(ln(g[0] / g[2]) - ln(target))
            if (err < bestErr) { bestErr = err; best = k }
            k += 50
        }
        return best
    }
}
