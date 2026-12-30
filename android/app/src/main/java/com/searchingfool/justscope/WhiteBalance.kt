// File: android/app/src/main/java/com/searchingfool/justscope/WhiteBalance.kt
// Description: Colour temperature and tint for manual white balance (Colour tab → Manual), as on the iPhone:
//              Temp in kelvin (lower = bluer picture, higher = warmer) and Tint −50..+50 (green − / magenta +).
//              Converts to Camera2 white-balance gains (R, G, B; smallest gain 1) and back, so Auto can show the
//              temperature it measured. Light colour from Tanner Helland's black-body approximation (good to a
//              few per cent over 1000–40000 K, enough for a temperature slider). Pure Kotlin, unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J7): WbPreset, the white-balance presets (Auto, Daylight, Cloudy, Shade, Tungsten, Fluorescent)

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

/**
 * White-balance presets beside Temp (plan J7, Design/White-Balance-Presets.md; same table as the iPhone's
 * WhiteBalancePreset.swift). Not stored on their own: Auto is auto white balance, the others are Manual at [kelvin]
 * with tint 0, so the preset is read back from the saved settings (per mode, configurations, the browser remote and
 * settings saved before presets all carry it). Kelvin: Adobe Camera Raw / Lightroom presets. On the camera, a preset
 * the camera lists in CONTROL_AWB_AVAILABLE_MODES uses that mode (the camera's own tuning for that light); otherwise
 * the Temp/Tint gains, as Manual always did.
 */
enum class WbPreset(val key: String, val kelvin: Int?, val awbMode: Int) {
    AUTO("auto", null, android.hardware.camera2.CameraMetadata.CONTROL_AWB_MODE_AUTO),
    DAYLIGHT("daylight", 5500, android.hardware.camera2.CameraMetadata.CONTROL_AWB_MODE_DAYLIGHT),
    CLOUDY("cloudy", 6500, android.hardware.camera2.CameraMetadata.CONTROL_AWB_MODE_CLOUDY_DAYLIGHT),
    SHADE("shade", 7500, android.hardware.camera2.CameraMetadata.CONTROL_AWB_MODE_SHADE),
    TUNGSTEN("tungsten", 2850, android.hardware.camera2.CameraMetadata.CONTROL_AWB_MODE_INCANDESCENT),
    FLUORESCENT("fluorescent", 3800, android.hardware.camera2.CameraMetadata.CONTROL_AWB_MODE_FLUORESCENT);

    /** How the camera is asked for the white balance. */
    enum class Path { AUTO, PRESET_MODE, GAINS }

    companion object {
        fun byKey(key: String): WbPreset? = entries.firstOrNull { it.key == key }

        /** The preset the settings are, or null (Custom, or Lock). */
        fun matching(s: CameraSettings): WbPreset? = when {
            !s.wbManual && !s.wbLocked -> AUTO
            s.wbManual && s.wbTint == 0 -> entries.firstOrNull { it.kelvin == s.wbKelvin }
            else -> null
        }

        /** [s] with [p] chosen. */
        fun apply(s: CameraSettings, p: WbPreset): CameraSettings =
            if (p.kelvin == null) s.copy(wbManual = false, wbLocked = false)
            else s.copy(wbManual = true, wbLocked = false, wbKelvin = p.kelvin, wbTint = 0)

        /** The presets this camera can take: Auto always; the others by their own mode, or by the gains (manualWb). */
        fun offered(awbModes: Set<Int>, manualWb: Boolean): List<WbPreset> =
            entries.filter { it == AUTO || manualWb || it.awbMode in awbModes }

        /** The request path for [s]: a preset by its own mode where listed, else the gains, else auto. */
        fun path(s: CameraSettings, awbModes: Set<Int>, manualWb: Boolean): Pair<Path, WbPreset?> {
            val p = matching(s)
            return when {
                p != null && p != AUTO && p.awbMode in awbModes -> Path.PRESET_MODE to p
                s.wbManual && manualWb -> Path.GAINS to p
                else -> Path.AUTO to p
            }
        }

        /** The always-on log fields (actual values). */
        fun logFields(s: CameraSettings, path: Path, p: WbPreset?, gains: FloatArray?): Map<String, Any?> = mapOf(
            "preset" to (p?.key ?: if (s.wbLocked) "lock" else "custom"), "kelvin" to s.wbKelvin, "tint" to s.wbTint,
            "path" to path.name.lowercase(), "awbMode" to if (path == Path.PRESET_MODE) p?.awbMode else null,
            "gains" to gains?.joinToString("/") { String.format(java.util.Locale.US, "%.3f", it) })
    }
}
