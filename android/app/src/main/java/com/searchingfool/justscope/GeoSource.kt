// File: android/app/src/main/java/com/searchingfool/justscope/GeoSource.kt
// Description: The live inputs of "Record location and direction" (counterpart of the iPhone app's
//              CaptureGeoSource.swift): position fixes from Android's location service (asked for only when the
//              user turns the switch on), and the camera's aim from the rotation-vector sensor (or accelerometer +
//              magnetometer where there is none). Runs only while the switch is on and the camera is running.
//              snapshot() gives a validated CaptureGeo for one photo or video. Coordinates are never logged.
//              GPS altitude is the altitude above mean sea level (Android 14+); the satellite (ellipsoid) height is
//              tens of metres off and is not recorded.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Looper
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

enum class GeoStatus { OFF, WAITING_PERMISSION, DENIED, APPROXIMATE, WAITING_FIX, RECORDING }

class GeoSource(private val context: Context) : SensorEventListener, LocationListener {
    private val lm = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val rotationSensor: Sensor? = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
    private val accel: Sensor? = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private val magnet: Sensor? = sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
    private val prefs = context.getSharedPreferences("geo", Context.MODE_PRIVATE)

    val cache = GeoPositionCache(permissionNow())
    private val _status = MutableStateFlow(GeoStatus.OFF)
    val status: StateFlow<GeoStatus> = _status

    private var enabled = false
    private var cameraRunning = false
    private var running = false
    private var loggedFirstFix = false
    private var loggedClockGap = false

    // Latest attitude: the phone's rotation matrix (phone → world), its time and the compass calibration; and the
    // last second of them, for calibrating the scope's aim.
    @Volatile private var axis: DoubleArray? = null
    @Volatile private var axisMs = 0L
    private val recent = ArrayDeque<Pair<Long, DoubleArray>>()

    /** The scope's axis in the phone's frame, found after mounting (ScopeAim); null: the phone camera's is recorded. */
    private val _aimCalibration = MutableStateFlow(AimCalibration.fromJson(prefs.getString("aimCalibration", null)))
    val aimCalibration: StateFlow<AimCalibration?> = _aimCalibration
    @Volatile private var calibration = "uncalibrated"
    private val gravity = FloatArray(3); private val geomag = FloatArray(3)
    private var haveGravity = false; private var haveGeomag = false

    /** The switch. [asked]: the permission question was just put to the user. */
    @Synchronized fun setEnabled(on: Boolean) {
        enabled = on
        if (!on) cache.clear()
        update()
    }

    @Synchronized fun setCameraRunning(on: Boolean) {
        cameraRunning = on
        update()
    }

    /** The location question was put to the user (so "not allowed" now means a refusal, not "not asked yet"). */
    fun markAsked() = prefs.edit().putBoolean("asked", true).apply()

    /** Re-reads the permission (after the question, and on every return to the app). */
    @Synchronized fun refreshPermission() {
        val p = permissionNow()
        val old = cache.currentPermission
        if (cache.setPermission(p) || old != p) {
            DiagnosticsLog.info("location.permission", mapOf("was" to old.toString(), "now" to p.toString()))
        }
        if (running) { stopUpdates(); startUpdates() }
        publish()
    }

    fun hasFinePermission() = context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun permissionNow(): GeoPositionCache.Permission {
        val fine = context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val servicesOn = try { lm.isLocationEnabled } catch (_: Exception) { true }
        return when {
            (fine || coarse) && !servicesOn -> GeoPositionCache.Permission.Denied
            fine -> GeoPositionCache.Permission.Allowed(true)
            coarse -> GeoPositionCache.Permission.Allowed(false)
            prefs.getBoolean("asked", false) -> GeoPositionCache.Permission.Denied
            else -> GeoPositionCache.Permission.NotAsked
        }
    }

    private fun update() {
        val want = enabled && cameraRunning
        if (want && !running) {
            running = true
            startUpdates()
            startSensors()
            DiagnosticsLog.info("location.start", mapOf("permission" to cache.currentPermission.toString(),
                "sensor" to (if (rotationSensor != null) "rotation vector" else if (accel != null && magnet != null) "accelerometer+magnetometer" else "none")))
        } else if (!want && running) {
            running = false
            stopUpdates()
            sm.unregisterListener(this)
            axis = null
            DiagnosticsLog.info("location.stop", mapOf("enabled" to enabled))
        }
        publish()
    }

    @SuppressLint("MissingPermission")
    private fun startUpdates() {
        if (cache.currentPermission !is GeoPositionCache.Permission.Allowed) return
        try {
            val providers = if (Build.VERSION.SDK_INT >= 31 && lm.allProviders.contains(LocationManager.FUSED_PROVIDER))
                listOf(LocationManager.FUSED_PROVIDER) else listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            for (p in providers) {
                if (!lm.allProviders.contains(p)) continue
                lm.getLastKnownLocation(p)?.let { onLocationChanged(it) }
                // High accuracy (satellites on), as the iPhone's best accuracy: the default "balanced" request
                // uses only Wi-Fi and cell towers, which are vague outdoors and absent on the emulator (found
                // 2026-12-24: no fix ever arrived there).
                if (Build.VERSION.SDK_INT >= 31) {
                    val req = android.location.LocationRequest.Builder(2000L)
                        .setQuality(android.location.LocationRequest.QUALITY_HIGH_ACCURACY).build()
                    lm.requestLocationUpdates(p, req, context.mainExecutor, this)
                } else lm.requestLocationUpdates(p, 2000L, 0f, this, Looper.getMainLooper())
            }
            DiagnosticsLog.info("location.updates", mapOf("providers" to providers.joinToString(), "quality" to "high accuracy"))
        } catch (e: Exception) {
            DiagnosticsLog.warn("location.updates_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }

    private fun stopUpdates() { try { lm.removeUpdates(this) } catch (_: Exception) {} }

    private fun startSensors() {
        if (rotationSensor != null) sm.registerListener(this, rotationSensor, SensorManager.SENSOR_DELAY_GAME)
        else if (accel != null && magnet != null) {
            sm.registerListener(this, accel, SensorManager.SENSOR_DELAY_GAME)
            sm.registerListener(this, magnet, SensorManager.SENSOR_DELAY_GAME)
        } else DiagnosticsLog.warn("location.no_orientation_sensor")
    }

    private fun publish() {
        _status.value = when {
            !enabled -> GeoStatus.OFF
            else -> when (val p = cache.currentPermission) {
                GeoPositionCache.Permission.NotAsked -> GeoStatus.WAITING_PERMISSION
                GeoPositionCache.Permission.Denied -> GeoStatus.DENIED
                is GeoPositionCache.Permission.Allowed -> if (!p.precise) GeoStatus.APPROXIMATE
                    else if (cache.current().first?.let { CaptureGeo.isFresh(it, System.currentTimeMillis()) } == true) GeoStatus.RECORDING
                    else GeoStatus.WAITING_FIX
            }
        }
    }

    // ---- location --------------------------------------------------------------------------------

    override fun onLocationChanged(l: Location) {
        val fix = toPosition(l)
        if (cache.offer(fix)) {
            if (!loggedFirstFix) {
                loggedFirstFix = true
                DiagnosticsLog.info("location.first_fix", mapOf("accuracyM" to fix.horizontalAccuracyM, "provider" to l.provider,
                    "mslAltitude" to (fix.altitudeM != null), "ageS" to (System.currentTimeMillis() - fix.timeMs) / 1000))
            }
            publish()
        }
    }

    override fun onProviderDisabled(provider: String) { refreshPermission() }
    override fun onProviderEnabled(provider: String) { refreshPermission() }
    @Deprecated("Deprecated in Java") override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) {}

    private fun toPosition(l: Location): GeoPosition {
        var alt: Double? = null; var va: Double? = null
        if (Build.VERSION.SDK_INT >= 34 && l.hasMslAltitude()) {
            alt = l.mslAltitudeMeters
            if (l.hasMslAltitudeAccuracy()) va = l.mslAltitudeAccuracyMeters.toDouble()
        }
        // The fix's age from the monotonic clock, not its own (GPS) time, which can be hours off the phone's clock.
        val t = CaptureGeo.fixTimeMs(System.currentTimeMillis(), android.os.SystemClock.elapsedRealtimeNanos(), l.elapsedRealtimeNanos)
        if (kotlin.math.abs(t - l.time) > 60_000 && !loggedClockGap) {
            loggedClockGap = true
            DiagnosticsLog.warn("location.fix_clock_gap", mapOf("gapS" to (t - l.time) / 1000, "provider" to l.provider))
        }
        return GeoPosition(l.latitude, l.longitude, if (l.hasAccuracy()) l.accuracy.toDouble() else -1.0, t, alt, va)
    }

    // ---- attitude --------------------------------------------------------------------------------

    override fun onSensorChanged(e: SensorEvent) {
        val r = FloatArray(9)
        when (e.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR -> {
                SensorManager.getRotationMatrixFromVector(r, e.values)
                calibration = calibrationName(e.accuracy)
            }
            Sensor.TYPE_ACCELEROMETER -> { e.values.copyInto(gravity, 0, 0, 3); haveGravity = true; return }
            Sensor.TYPE_MAGNETIC_FIELD -> {
                e.values.copyInto(geomag, 0, 0, 3); haveGeomag = true
                calibration = calibrationName(e.accuracy)
                if (!haveGravity || !SensorManager.getRotationMatrix(r, null, gravity, geomag)) return
            }
            else -> return
        }
        val m = DoubleArray(9) { r[it].toDouble() }
        val now = System.currentTimeMillis()
        axis = m
        axisMs = now
        synchronized(recent) {
            recent.addLast(now to m)
            while (recent.isNotEmpty() && now - recent.first().first > 1000) recent.removeFirst()
        }
    }

    enum class CalibrateResult { OK, NO_READINGS, MOVED }

    /**
     * Calibrates the scope's aim from the last second of readings: the scope held on a landmark at [bearingTrueDeg]
     * (from a map, true north) and [elevationDeg] above the horizon, or level when [bearingTrueDeg] is null
     * (tilt only). The map bearing is turned into the sensor's magnetic one with the declination at the current
     * (or last known) position; without one it is taken as magnetic, and that is recorded.
     */
    fun calibrateAim(bearingTrueDeg: Double?, elevationDeg: Double): CalibrateResult {
        val samples = synchronized(recent) {
            val now = System.currentTimeMillis()
            recent.filter { now - it.first <= 1000 }.map { it.second }
        }
        if (samples.isEmpty()) {
            DiagnosticsLog.warn("aim.calibrate_failed", mapOf("reason" to "no orientation readings", "running" to running))
            return CalibrateResult.NO_READINGS
        }
        var trueNorth = true
        val magnetic = bearingTrueDeg?.let { b ->
            val p = cache.current().first ?: lastKnown()
            if (p == null) { trueNorth = false; b }
            else b - GeomagneticField(p.latitude.toFloat(), p.longitude.toFloat(), (p.altitudeM ?: 0.0).toFloat(), System.currentTimeMillis()).declination
        }
        val v = ScopeAim.calibrate(samples, magnetic, elevationDeg)
        if (v == null) {
            DiagnosticsLog.warn("aim.calibrate_failed", mapOf("reason" to "scope moved during the second of readings", "samples" to samples.size))
            return CalibrateResult.MOVED
        }
        val c = AimCalibration(v[0], v[1], v[2], System.currentTimeMillis(), if (bearingTrueDeg == null) "level" else "landmark",
            bearingTrueDeg, elevationDeg, ScopeAim.angleBetween(v, ScopeAim.CAMERA), trueNorth)
        prefs.edit().putString("aimCalibration", c.toJson()).apply()
        _aimCalibration.value = c
        DiagnosticsLog.info("aim.calibrated", mapOf("method" to c.method, "bearingDeg" to bearingTrueDeg, "elevationDeg" to elevationDeg,
            "cameraToScopeDeg" to Math.round(c.offsetDeg * 10) / 10.0, "northReference" to if (trueNorth) "true" else "magnetic (no position)",
            "samples" to samples.size, "compass" to calibration))
        return CalibrateResult.OK
    }

    fun clearAimCalibration() {
        prefs.edit().remove("aimCalibration").apply()
        _aimCalibration.value = null
        DiagnosticsLog.info("aim.calibration_cleared")
    }

    @SuppressLint("MissingPermission")
    private fun lastKnown(): GeoPosition? = try {
        if (!cache.currentPermission.allowsPrecise) null
        else listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, "fused")
            .filter { lm.allProviders.contains(it) }.mapNotNull { lm.getLastKnownLocation(it) }.firstOrNull()?.let { toPosition(it) }
    } catch (_: Exception) { null }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        if (sensor?.type == Sensor.TYPE_ROTATION_VECTOR || sensor?.type == Sensor.TYPE_MAGNETIC_FIELD) calibration = calibrationName(accuracy)
    }

    private fun calibrationName(a: Int) = when (a) {
        SensorManager.SENSOR_STATUS_ACCURACY_HIGH -> "high"
        SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM -> "medium"
        SensorManager.SENSOR_STATUS_ACCURACY_LOW -> "low"
        else -> "uncalibrated"
    }

    // ---- snapshot --------------------------------------------------------------------------------

    /** Where and which way now, validated; null when the switch is off. */
    fun snapshot(nowMs: Long = System.currentTimeMillis()): CaptureGeo? {
        if (!enabled) return null
        val omitted = mutableListOf<String>()
        val (pos, why) = cache.current()
        why?.let { omitted += it }
        var aim: GeoAim? = null
        val a = axis
        val cal = _aimCalibration.value
        if (a == null) omitted += "aim: no orientation sample"
        else {
            // The scope's axis when calibrated on this mounting, else the phone camera's.
            val (elev, magHeading) = if (cal != null) ScopeAim.scopeAngles(a, cal) else CaptureGeo.cameraAxis(a[2], a[5], a[8])
            // True north with a position (the magnetic declination there), magnetic north without.
            val (heading, ref) = if (pos != null) {
                val decl = GeomagneticField(pos.latitude.toFloat(), pos.longitude.toFloat(), (pos.altitudeM ?: 0.0).toFloat(), pos.timeMs).declination
                (magHeading + decl) to "T"
            } else magHeading to "M"
            aim = GeoAim(elev, heading, ref, calibration, axisMs, cal)
        }
        return CaptureGeo(pos, aim, omitted).validated(nowMs)
    }
}
