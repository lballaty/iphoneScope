// File: android/app/src/main/java/com/searchingfool/justscope/ScopeAim.kt
// Description: Scope-aim calibration for "Record location and direction" (operator 2026-12-24: the phone must be
//              calibrated after each mounting, because the phone can sit at an angle to the scope's main lens,
//              e.g. on a scope with an angled eyepiece). Once clamped, the scope's axis is a fixed direction in
//              the phone's own frame, so one sighting finds it:
//              - landmark: the scope aimed at a landmark of known bearing (from a map) and angle above the horizon;
//              - level: the scope aimed level, tilt only (its compass direction taken as the phone camera's).
//              The axis (unit vector in the phone's frame) is averaged over the last second of orientation
//              readings, kept until recalibrated or cleared, and turned back into the scope's direction for each
//              photo. Pure Kotlin (unit-tested in ScopeAimTest). Rotation matrices are Android's
//              (SensorManager.getRotationMatrix*, row-major, phone frame → world frame east/north/up).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): calibrateLevelFromGravity, the level method from the accelerometer alone with its
//               spread (the ⋯ menu's quick "Calibrate scope level" works with location off)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): AimCalibration.rollDeg, the phone's roll on the screen when "Calibrate scope
//               level" ran (null: phone flat, the landmark method, or an older calibration); Scope's photo hold is it
//               rounded to a quarter turn (PhoneHold.scope); calibrationRoll works it out from the readings

package com.searchingfool.justscope

import org.json.JSONObject
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/** The scope's axis in the phone's frame, and how and when it was found. */
data class AimCalibration(
    val x: Double, val y: Double, val z: Double,
    val timeMs: Long,
    /** "landmark" or "level". */
    val method: String,
    /** The landmark's bearing as entered (true north), null for "level". */
    val bearingDeg: Double?,
    val elevationDeg: Double,
    /** Angle between the phone camera's axis and the scope's axis (degrees). */
    val offsetDeg: Double,
    /** False when the bearing had to be taken as magnetic (no position for the declination). */
    val trueNorth: Boolean = true,
    /**
     * The phone's roll on the screen when "Calibrate scope level" ran (degrees, clockwise positive, LevelMath), whose
     * nearest quarter turn is Scope's photo hold (PhoneHold.scope). Null: the phone lay nearly flat, the landmark
     * method, or a calibration from before build 13 (Scope then saves portrait).
     */
    val rollDeg: Double? = null,
) {
    fun toJson(): String = JSONObject().put("x", x).put("y", y).put("z", z).put("timeMs", timeMs).put("method", method)
        .put("bearingDeg", bearingDeg ?: JSONObject.NULL).put("elevationDeg", elevationDeg).put("offsetDeg", offsetDeg)
        .put("trueNorth", trueNorth).put("rollDeg", rollDeg ?: JSONObject.NULL).toString()

    companion object {
        fun fromJson(s: String?): AimCalibration? = try {
            s?.let { JSONObject(it) }?.let { o ->
                AimCalibration(o.getDouble("x"), o.getDouble("y"), o.getDouble("z"), o.getLong("timeMs"), o.getString("method"),
                    if (o.isNull("bearingDeg")) null else o.getDouble("bearingDeg"), o.getDouble("elevationDeg"),
                    o.getDouble("offsetDeg"), o.optBoolean("trueNorth", true),
                    if (!o.has("rollDeg") || o.isNull("rollDeg")) null else o.getDouble("rollDeg"))
            }
        } catch (_: Exception) { null }
    }
}

object ScopeAim {
    /** Unit direction (east, north, up) for a compass bearing and an angle above the horizon. */
    fun worldDirection(bearingDeg: Double, elevationDeg: Double): DoubleArray {
        val b = Math.toRadians(bearingDeg); val e = Math.toRadians(elevationDeg)
        return doubleArrayOf(sin(b) * cos(e), cos(b) * cos(e), sin(e))
    }

    /** Elevation and bearing (0–360) of a world direction. */
    fun angles(w: DoubleArray): Pair<Double, Double> {
        val n = norm(w)
        return Math.toDegrees(asin((w[2] / n).coerceIn(-1.0, 1.0))) to
            CaptureGeo.normalisedDegrees(Math.toDegrees(atan2(w[0], w[1])))
    }

    /** World → phone frame (Rᵀ·w). */
    fun toPhone(r: DoubleArray, w: DoubleArray) = DoubleArray(3) { i -> r[i] * w[0] + r[3 + i] * w[1] + r[6 + i] * w[2] }

    /** Phone frame → world (R·v). */
    fun toWorld(r: DoubleArray, v: DoubleArray) = DoubleArray(3) { i -> r[3 * i] * v[0] + r[3 * i + 1] * v[1] + r[3 * i + 2] * v[2] }

    private fun norm(v: DoubleArray) = sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])

    /** The phone camera looks along the phone's −z. */
    val CAMERA = doubleArrayOf(0.0, 0.0, -1.0)

    /**
     * The scope's axis in the phone's frame, averaged over [samples] (rotation matrices taken while the scope was
     * held on the target). [magneticBearingDeg] is the target's bearing against magnetic north (the sensor's
     * north); null calibrates the tilt only, taking each sample's camera bearing as the scope's.
     * Null when there are no samples or they disagree too much (the scope moved).
     */
    fun calibrate(samples: List<DoubleArray>, magneticBearingDeg: Double?, elevationDeg: Double): DoubleArray? {
        if (samples.isEmpty()) return null
        val sum = DoubleArray(3)
        val each = samples.map { r ->
            val bearing = magneticBearingDeg ?: angles(toWorld(r, CAMERA)).second
            toPhone(r, worldDirection(bearing, elevationDeg))
        }
        each.forEach { v -> for (i in 0..2) sum[i] += v[i] }
        val n = norm(sum)
        if (n < 1e-9) return null
        val mean = DoubleArray(3) { sum[it] / n }
        // Held still: every sample within 3° of the mean.
        if (each.any { angleBetween(it, mean) > 3.0 }) return null
        return mean
    }

    fun angleBetween(a: DoubleArray, b: DoubleArray): Double =
        Math.toDegrees(acos(((a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) / (norm(a) * norm(b))).coerceIn(-1.0, 1.0)))

    /** The scope's elevation and magnetic bearing now, from the phone's rotation matrix [r]. */
    fun scopeAngles(r: DoubleArray, c: AimCalibration): Pair<Double, Double> =
        angles(toWorld(r, doubleArrayOf(c.x, c.y, c.z)))

    /** Samples must lie within this of their mean (degrees): the scope held still (the rule in [calibrate]). */
    const val MAX_SPREAD_DEG = 3.0

    /**
     * The quick level calibration (⋯ "Calibrate scope level", feat/scopelevelcal) from accelerometer readings alone
     * ([gravity]: x, y, z in m/s², device axes; the accelerometer reads "up", the reaction to gravity). It is the level
     * method of [calibrate] (no bearing, elevation 0): each reading's camera axis laid horizontal in its own vertical
     * plane, v = c − (c·u)u with u = up, then averaged with the same 3° spread rule. It needs no rotation sensor, so it
     * works with "Record location and direction" off. Returns the axis (null: no readings or the scope moved) and the
     * readings' spread (the largest angle from their mean; null without readings).
     */
    fun calibrateLevelFromGravity(gravity: List<DoubleArray>): Pair<DoubleArray?, Double?> {
        val each = gravity.mapNotNull { a ->
            val g = norm(a)
            if (g < 1e-3 || !g.isFinite()) return@mapNotNull null
            val u = DoubleArray(3) { a[it] / g }
            val cu = CAMERA[0] * u[0] + CAMERA[1] * u[1] + CAMERA[2] * u[2]
            val h = DoubleArray(3) { CAMERA[it] - cu * u[it] }
            val n = norm(h)
            if (n < 1e-6) null else DoubleArray(3) { h[it] / n }   // camera straight up or down: no horizontal direction
        }
        if (each.isEmpty()) return null to null
        val sum = DoubleArray(3)
        each.forEach { v -> for (i in 0..2) sum[i] += v[i] }
        val n = norm(sum)
        if (n < 1e-9) return null to null
        val mean = DoubleArray(3) { sum[it] / n }
        val spread = each.maxOf { angleBetween(it, mean) }
        return (if (spread <= MAX_SPREAD_DEG) mean else null) to spread
    }

    /**
     * The phone's roll on the screen while calibrating (build 13 phone hold): the mean of the accelerometer readings
     * [gravity] (device axes) as LevelMath.rollDegrees, plus the display's rotation [displayRotationDeg] (a
     * landscape-native tablet shown in portrait). Null without readings or with the phone nearly flat (no roll).
     */
    fun calibrationRoll(gravity: List<DoubleArray>, displayRotationDeg: Int): Double? {
        if (gravity.isEmpty()) return null
        val m = DoubleArray(3)
        gravity.forEach { a -> if (a.size >= 3) for (i in 0..2) m[i] += a[i] }
        val roll = LevelMath.rollDegrees(m[0].toFloat(), m[1].toFloat(), m[2].toFloat()) ?: return null
        return PhoneHold.screenRoll(roll, displayRotationDeg)
    }
}
