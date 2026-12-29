// File: android/app/src/main/java/com/searchingfool/justscope/CaptureGeo.kt
// Description: Where a photo or video was taken and which way the scope pointed (counterpart of the iPhone app's
//              CaptureGeo.swift, Design/Capture-Location-And-Direction.md on release/build6): GPS position and GPS
//              altitude, the rear camera's compass direction and its elevation above the horizon (from the camera
//              axis, never the phone's travel course). Each input is checked when the snapshot is taken; a missing,
//              stale or unreliable part is left out on its own and the rest is still recorded. Outside temperature
//              is not recorded: no source is approved (same as the iPhone).
//              Written as standard EXIF GPS tags (photos), the MP4 location (videos) and the full detail in the
//              justScope XMP namespace. GeoPositionCache ties a fix to the permission it was given under.
//              Pure Kotlin (unit-tested in CaptureGeoTest); the Android sources are in GeoSource.kt.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb
//               worker, geofix): no position worse than 100 m is recorded (was 1000 m; lead decision, LocationPlan
//               PHOTO_MAX_ACCURACY_M), and the reason says so

package com.searchingfool.justscope

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.roundToLong

data class GeoPosition(
    val latitude: Double,
    val longitude: Double,
    /** Radius of uncertainty (m). */
    val horizontalAccuracyM: Double,
    /** When the fix was made (epoch ms). */
    val timeMs: Long,
    /** GPS altitude above mean sea level (m), only with a valid vertical accuracy. Not the camera's aim. */
    val altitudeM: Double? = null,
    val verticalAccuracyM: Double? = null,
)

/** Which way the rear camera points. */
data class GeoAim(
    /** Angle of the camera axis above the horizon (degrees, + up, − down). */
    val elevationDeg: Double,
    /** Compass direction of the camera axis (degrees clockwise from north); null when unreliable. */
    val headingDeg: Double? = null,
    /** "T" true north, "M" magnetic north (EXIF GPSImgDirectionRef). */
    val headingReference: String? = null,
    /** Compass calibration: high, medium, low, uncalibrated. */
    val headingCalibration: String? = null,
    val timeMs: Long,
    /** Whose axis: the scope's (aim calibrated after mounting, see ScopeAim) or, uncalibrated, the phone camera's. */
    val scopeCalibration: AimCalibration? = null,
)

data class CaptureGeo(
    val position: GeoPosition? = null,
    val aim: GeoAim? = null,
    /** Why each left-out part was left out (for the log; never the coordinates). */
    val omitted: List<String> = emptyList(),
) {
    val isEmpty get() = position == null && aim == null

    companion object {
        const val MAX_POSITION_AGE_MS = 600_000L
        /** No position worse than this is recorded (LocationPlan.PHOTO_MAX_ACCURACY_M; lead decision 2026-12-29). */
        const val MAX_HORIZONTAL_ACCURACY_M = 100.0
        const val MAX_VERTICAL_ACCURACY_M = 200.0
        const val MAX_AIM_AGE_MS = 1_000L
        /** Above this elevation the compass direction of the camera axis is meaningless (sky or ground). */
        const val MAX_HEADING_ELEVATION_DEG = 75.0

        /**
         * When a fix was made, on the phone's own wall clock: now minus its age on the monotonic clock. A fix's own
         * time (GPS time) can be far off the phone's clock (found on the emulator: 6 h), which would make every
         * fix look stale or fresh wrongly; Android documents the monotonic clock for a fix's age.
         */
        fun fixTimeMs(nowWallMs: Long, nowElapsedNs: Long, fixElapsedNs: Long): Long =
            nowWallMs - (nowElapsedNs - fixElapsedNs) / 1_000_000

        /** A fix fresh enough to record now. */
        fun isFresh(p: GeoPosition, nowMs: Long) = nowMs - p.timeMs in -60_000..MAX_POSITION_AGE_MS

        fun normalisedDegrees(d: Double): Double { val r = d % 360.0; return if (r < 0) r + 360.0 else r }

        /**
         * Elevation and compass direction of the rear camera axis from Android's rotation matrix
         * (SensorManager.getRotationMatrixFromVector, row-major, device → world with x east, y north, z up).
         * The rear camera looks along the phone's −z, so its direction in the world is −(third column):
         * east = −r[2], north = −r[5], up = −r[8].
         */
        fun cameraAxis(r2: Double, r5: Double, r8: Double): Pair<Double, Double> {
            val east = -r2; val north = -r5; val up = -r8
            val elevation = Math.toDegrees(asin(up.coerceIn(-1.0, 1.0)))
            val heading = normalisedDegrees(Math.toDegrees(atan2(east, north)))
            return elevation to heading
        }

        private fun fmt(f: String, vararg a: Any?) = String.format(Locale.US, f, *a)

        /** Number as text without a trailing ".0" (same as the setup record). */
        fun number(d: Double): String = if (d == Math.rint(d) && abs(d) < 1e15) d.toLong().toString() else d.toString()

        /** EXIF rational for degrees as d/1,m/1,s×1000/1000. */
        fun dms(deg: Double): String {
            val a = abs(deg)
            val d = a.toLong()
            val mFull = (a - d) * 60
            val m = mFull.toLong()
            val sMilli = ((mFull - m) * 60 * 1000).roundToLong()
            return "$d/1,$m/1,$sMilli/1000"
        }

        private fun rational(v: Double, den: Long) = "${(abs(v) * den).roundToLong()}/$den"

        private fun utc(pattern: String, ms: Long) =
            SimpleDateFormat(pattern, Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(ms))
    }

    /** The snapshot keeping only valid parts, each dropped part with its reason in [omitted]. */
    /**
     * [maxAgeMs]: the oldest fix recorded (10 min normally; "Once per session" keeps its session fix longer,
     * LocationPlan.maxFixAgeMs, battery package 2026-12-27).
     */
    fun validated(nowMs: Long, maxAgeMs: Long = MAX_POSITION_AGE_MS): CaptureGeo {
        val out = omitted.toMutableList()
        var pos: GeoPosition? = null
        position?.let { p ->
            val age = nowMs - p.timeMs
            when {
                !p.latitude.isFinite() || !p.longitude.isFinite() || p.latitude !in -90.0..90.0 || p.longitude !in -180.0..180.0 ->
                    out += "location: invalid coordinates"
                !(p.horizontalAccuracyM > 0) ->
                    out += fmt("location: accuracy %.0f m not usable", p.horizontalAccuracyM)
                p.horizontalAccuracyM > MAX_HORIZONTAL_ACCURACY_M ->
                    out += fmt("location: fix ±%.0f m worse than the %.0f m limit", p.horizontalAccuracyM, MAX_HORIZONTAL_ACCURACY_M)
                age > maxAgeMs || age < -60_000 ->
                    out += fmt("location: fix %.0f s old (limit %.0f s)", age / 1000.0, maxAgeMs / 1000.0)
                else -> {
                    val alt = p.altitudeM; val va = p.verticalAccuracyM
                    pos = if (alt != null && va != null && alt.isFinite() && va > 0 && va <= MAX_VERTICAL_ACCURACY_M) p
                    else {
                        if (alt != null) out += "GPS altitude: no valid vertical accuracy"
                        p.copy(altitudeM = null, verticalAccuracyM = null)
                    }
                }
            }
        }
        var aimOut: GeoAim? = null
        aim?.let { a0 ->
            val age = nowMs - a0.timeMs
            when {
                !a0.elevationDeg.isFinite() || abs(a0.elevationDeg) > 90 -> out += "aim: invalid elevation"
                age > MAX_AIM_AGE_MS || age < -1_000 -> out += fmt("aim: attitude %.1f s old", age / 1000.0)
                else -> {
                    var a = a0
                    val h = a.headingDeg
                    if (h != null) {
                        a = when {
                            !h.isFinite() -> { out += "direction: invalid"; a.copy(headingDeg = null) }
                            abs(a.elevationDeg) > MAX_HEADING_ELEVATION_DEG -> {
                                out += fmt("direction: camera %.0f° from level, compass direction meaningless", a.elevationDeg)
                                a.copy(headingDeg = null)
                            }
                            a.headingCalibration == null || a.headingCalibration == "uncalibrated" -> {
                                out += "direction: compass uncalibrated"; a.copy(headingDeg = null)
                            }
                            else -> a.copy(headingDeg = normalisedDegrees(h))
                        }
                    }
                    if (a.headingDeg == null) a = a.copy(headingReference = null, headingCalibration = null)
                    aimOut = a
                }
            }
        }
        return CaptureGeo(pos, aimOut, out)
    }

    /** One line for the always-on log: what was recorded and what was left out, never the coordinates. */
    val logText: String get() {
        val parts = mutableListOf<String>()
        position?.let { p ->
            parts += fmt("location recorded (±%.0f m%s, coordinates not logged)", p.horizontalAccuracyM,
                if (p.altitudeM != null) fmt(", GPS altitude ±%.0f m", p.verticalAccuracyM ?: 0.0) else ", no GPS altitude")
        }
        aim?.let { a ->
            parts += fmt("%s %.1f° %s", a.scopeCalibration?.let { "scope aim (calibrated, ${it.method})" } ?: "aim (phone camera, not calibrated)",
                abs(a.elevationDeg), if (a.elevationDeg >= 0) "up" else "down")
            a.headingDeg?.let { h ->
                parts += fmt("direction %.0f° %s (%s calibration)", h, if (a.headingReference == "T") "true" else "magnetic",
                    a.headingCalibration ?: "?")
            }
        }
        if (parts.isEmpty()) parts += "nothing recorded"
        if (omitted.isNotEmpty()) parts += "left out: " + omitted.joinToString("; ")
        return parts.joinToString(", ")
    }

    /**
     * Standard EXIF GPS tags (ExifInterface tag names → values) for position, GPS altitude and the camera's
     * direction. Empty when there is nothing to write. No GPSTrack/GPSSpeed: the phone's travel is not the scope's.
     */
    fun exifTags(): Map<String, String> {
        val t = LinkedHashMap<String, String>()
        position?.let { p ->
            t["GPSLatitude"] = dms(p.latitude); t["GPSLatitudeRef"] = if (p.latitude >= 0) "N" else "S"
            t["GPSLongitude"] = dms(p.longitude); t["GPSLongitudeRef"] = if (p.longitude >= 0) "E" else "W"
            t["GPSHPositioningError"] = rational(p.horizontalAccuracyM, 100)
            t["GPSDateStamp"] = utc("yyyy:MM:dd", p.timeMs)
            // ExifInterface takes the GPS time as "HH:mm:ss" (and silently drops anything else: found 2026-12-24).
            t["GPSTimeStamp"] = utc("HH:mm:ss", p.timeMs)
            p.altitudeM?.let { alt -> t["GPSAltitude"] = rational(alt, 100); t["GPSAltitudeRef"] = if (alt >= 0) "0" else "1" }
        }
        val a = aim
        if (a?.headingDeg != null && a.headingReference != null) {
            t["GPSImgDirection"] = rational(a.headingDeg, 100)
            t["GPSImgDirectionRef"] = a.headingReference
        }
        return t
    }

    /** Fields for the justScope XMP namespace (same names as the iPhone app's DigiScope namespace). */
    fun fields(): List<Pair<String, String>> {
        val iso = { ms: Long -> utc("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", ms) }
        val f = mutableListOf<Pair<String, String>>()
        position?.let { p ->
            f += "gpsHorizontalAccuracyM" to number(p.horizontalAccuracyM)
            f += "gpsFixTime" to iso(p.timeMs)
            p.altitudeM?.let { f += "gpsAltitudeM" to number(it) }
            p.verticalAccuracyM?.let { f += "gpsVerticalAccuracyM" to number(it) }
        }
        aim?.let { a ->
            f += "aimElevationDeg" to number(Math.round(a.elevationDeg * 10) / 10.0)
            a.headingDeg?.let { h ->
                f += "aimHeadingDeg" to number(Math.round(h * 10) / 10.0)
                a.headingReference?.let { f += "aimHeadingReference" to if (it == "T") "true" else "magnetic" }
                a.headingCalibration?.let { f += "aimHeadingCalibration" to it }
            }
            f += "aimTime" to iso(a.timeMs)
            // Whose axis the aim is: the scope's after a calibration on this mounting, else the phone camera's.
            val c = a.scopeCalibration
            f += "aimSource" to if (c != null) "scope" else "phone camera"
            if (c != null) {
                f += "aimCalibrationMethod" to c.method
                f += "aimCalibrationTime" to iso(c.timeMs)
                c.bearingDeg?.let { f += "aimCalibrationBearingDeg" to number(it) }
                f += "aimCalibrationElevationDeg" to number(c.elevationDeg)
                f += "aimCalibrationNorth" to if (c.trueNorth) "true" else "magnetic"
                f += "aimCameraToScopeDeg" to number(Math.round(c.offsetDeg * 10) / 10.0)
            }
        }
        return f
    }
}

/**
 * The latest position fix, tied to the location permission it was given under (thread-safe). A fix is only handed
 * out while the permission in force allows a precise position: revoking access, switching to approximate location
 * or turning the setting off clears it, and a fix arriving after that (a late callback) is refused.
 */
class GeoPositionCache(private var permission: Permission) {
    sealed class Permission {
        object NotAsked : Permission() { override fun toString() = "not asked" }
        object Denied : Permission() { override fun toString() = "denied" }
        data class Allowed(val precise: Boolean) : Permission() { override fun toString() = if (precise) "precise" else "approximate" }
        val allowsPrecise get() = this == Allowed(true)
    }

    private var position: GeoPosition? = null

    /** Records the permission now in force; any change clears the cached fix. Returns true if a fix was cleared. */
    @Synchronized fun setPermission(new: Permission): Boolean {
        if (new == permission) return false
        permission = new
        val had = position != null
        position = null
        return had
    }

    @get:Synchronized val currentPermission get() = permission

    /** Offers a new fix. Refused unless a precise position is allowed now; a much vaguer fix soon after a good one is ignored. */
    @Synchronized fun offer(fix: GeoPosition): Boolean {
        if (!permission.allowsPrecise || fix.horizontalAccuracyM < 0) return false
        val old = position
        if (old != null && fix.timeMs - old.timeMs < 30_000 && fix.horizontalAccuracyM > old.horizontalAccuracyM * 3) return false
        position = fix
        return true
    }

    @Synchronized fun clear() { position = null }

    /** The cached fix if the permission in force allows it, else null and why. */
    @Synchronized fun current(): Pair<GeoPosition?, String?> = when (val p = permission) {
        Permission.NotAsked -> null to "location: permission not asked yet"
        Permission.Denied -> null to "location: not allowed"
        is Permission.Allowed -> if (!p.precise) null to "location: approximate only (precise location off)"
            else position?.let { it to null } ?: (null to "location: no fix yet")
    }

    companion object {
        /** fix → revoked → late callback → allowed again → approximate → late callback. Returns the failed steps. */
        fun checkSequence(fix: GeoPosition): List<String> {
            val failed = mutableListOf<String>()
            val c = GeoPositionCache(Permission.Allowed(true))
            if (!c.offer(fix) || c.current().first != fix) failed += "fix not cached while allowed"
            c.setPermission(Permission.Denied)
            if (c.current().first != null) failed += "fix handed out after revocation"
            if (c.offer(fix)) failed += "late callback accepted after revocation"
            c.setPermission(Permission.Allowed(true))
            if (c.current().first != null) failed += "old fix came back when allowed again"
            c.offer(fix)
            c.setPermission(Permission.Allowed(false))
            if (c.current().first != null) failed += "fix handed out after switch to approximate"
            if (c.offer(fix)) failed += "late callback accepted while approximate"
            return failed
        }
    }
}
