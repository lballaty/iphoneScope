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
// Last Updated: 2026-12-27 (batterypackageandroid): Location updates setting (When I move / Once per session / Always
//               precise, BatteryPolicy.kt LocationPlan) instead of high accuracy every 2 s all the time.
//               Review fixes the same day: Once per session processes last-known fixes before working out its request,
//               ignores fixes over 2 min old and ends after 60 s by a cancellable deadline; a photo's position is bound
//               to the shot (snapshotForShot / refineForShot); each session has a generation, so callbacks from an
//               ended one are dropped and single requests are cancelled on opt-out; mode change and re-enable reset
//               the session; "When I move" without fused location uses the network provider only.
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb
//               worker, geofix): a cached fix over 2 min old or worse than 50 m no longer stops the fresh fix at start
//               (a two-hour-old one did, and the first photo lost its position); last-known fixes over 2 min old are not
//               kept outside "Always precise"; the status says recording only when a photo would carry the fix
//               (location.status logged on each change); a photo prefers a 50 m fix, else the best up to 100 m at the
//               end of its wait, else none (LocationPlan.decideShotFix), and location.shot_fix says what is written.
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): calibrateLevel, the ⋯ menu's quick level calibration from the level sensor's gravity
//               (saved as the same "level" calibration), with its spread logged
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): calibrateLevel keeps the phone's roll on the screen (rollDeg, Scope's photo hold)
//               and logs it with the hold it gives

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

    // ---- Battery package: how often location is read (BatteryPolicy.kt LocationPlan; operator 2026-12-27) ----
    private val _mode = MutableStateFlow(LocationMode.fromKey(prefs.getString("locationMode", null)))
    /** Settings → Location → Location updates: When I move (default), Once per session, Always precise. */
    val mode: StateFlow<LocationMode> = _mode
    /** "Once per session": when updates started this session, and whether the session fix is in. */
    private var onceStartMs = 0L
    /** The same start on the wall clock: only a fix made after it is the session's own, kept 6 h (as on the iPhone). */
    @Volatile private var onceStartWallMs = 0L
    private var onceDone = false

    /** [p] is "Once per session"'s own fix (made after its session started), not a last-known one from before. */
    private fun sessionFix(p: GeoPosition?): Boolean = p != null && onceStartWallMs != 0L && p.timeMs >= onceStartWallMs - 1_000L

    /** A photo taken now would carry [p] (LocationPlan.usableNow): what "recording" in the status means. */
    private fun usableNow(p: GeoPosition?, nowMs: Long = System.currentTimeMillis()): Boolean =
        p != null && LocationPlan.usableNow(_mode.value, nowMs - p.timeMs, p.horizontalAccuracyM, stationary(p), sessionFix(p))
    /**
     * "When I move": when the 30 m movement-filtered updates were registered (cleared when they stop). A fix made since
     * then that no newer update replaced is one the phone has not moved away from (LocationPlan.stationaryFixGood;
     * parity with the iPhone's trackingSince).
     */
    @Volatile private var trackingSinceMs: Long? = null

    /** [p] is a "When I move" fix the phone has not moved away from, however old. */
    private fun stationary(p: GeoPosition?): Boolean =
        p != null && _mode.value == LocationMode.WHEN_MOVING &&
            LocationPlan.stationaryFixGood(p.timeMs, trackingSinceMs, p.horizontalAccuracyM)
    private val main = android.os.Handler(Looper.getMainLooper())
    /**
     * Review 2026-12-27: every start, stop, mode change and opt-out moves the generation on; the continuous listener
     * and single requests of an earlier generation are ignored (and the single requests cancelled), so a late fix can
     * neither refill the cache after opt-out nor complete a different mode's session.
     */
    private val generation = LocationGeneration()
    private var listener: SessionListener? = null
    private val singles = mutableListOf<android.os.CancellationSignal>()
    /** "When I move": a single check every 5 min, so a still phone's fix never passes the 10-minute limit. */
    private val refreshTick = object : Runnable {
        override fun run() {
            if (!running) return
            val age = cache.current().first?.let { System.currentTimeMillis() - it.timeMs }
            if (LocationPlan.refreshDue(_mode.value, age)) singleFix(LocationPlan.QUALITY_BALANCED, "refresh (no movement for ${(age ?: 0L) / 60_000} min)")
            synchronized(this@GeoSource) { publish() }   // a fix that aged out is no longer "recording"
            main.postDelayed(this, 60_000L)
        }
    }
    /** "Once per session": ends the attempt after ONCE_MAX_MS even when no fix was ever accepted (review 2026-12-27). */
    private val onceDeadline = Runnable { onceTimeUp() }

    /** The continuous updates of one generation; anything it delivers after that generation ended is dropped. */
    private inner class SessionListener(val gen: Long) : LocationListener {
        override fun onLocationChanged(l: Location) = accept(l, gen, "continuous")
        override fun onProviderDisabled(provider: String) { refreshPermission() }
        override fun onProviderEnabled(provider: String) { refreshPermission() }
        @Deprecated("Deprecated in Java") override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) {}
    }

    /** A new session of the mode's fields (start time and session-fix flag): a mode change, and the switch turned back on. */
    private fun resetOnceSession(why: String) {
        if (onceStartMs != 0L || onceDone) DiagnosticsLog.info("location.session_reset", mapOf("why" to why, "wasDone" to onceDone))
        onceStartMs = 0L
        onceStartWallMs = 0L
        onceDone = false
    }

    @Synchronized fun setMode(m: LocationMode) {
        if (m == _mode.value) return
        val old = _mode.value
        _mode.value = m
        prefs.edit().putString("locationMode", m.key).apply()
        DiagnosticsLog.info("location.mode", mapOf("from" to old.key, "to" to m.key))
        if (running) stopUpdates()
        resetOnceSession("mode changed")
        if (running) startUpdates()
        publish()
    }

    // ---- A photo's position ("When I move"; review 2026-12-27) -------------------------------------
    // The press snapshots the position as before. When that fix is not good for a photo (over a minute old or worse
    // than 50 m), a precise fix is asked for at once and the photo's metadata, written later on the save thread, waits
    // up to 1.5 s from the press for it; it never delays the shutter. Without one, the position is left out (logged).
    // Lead decision 2026-12-29: without a 50 m fix by the end of the wait, the best fix made within a minute of the press
    // is written if it is 100 m or better (its accuracy goes into the photo); worse is left out (LocationPlan.decideShotFix).
    private val shotLock = Object()
    /** A press waiting for a fresh fix: when, and the cached fix at the press as it was (before validation). */
    private class PendingShot(val pressMs: Long, val fix: GeoPosition?)
    private val pendingShots = java.util.IdentityHashMap<CaptureGeo, PendingShot>()

    /** [g] (from snapshotForShot) still waits for a fresh fix, so what it records is decided when the photo is saved. */
    fun waitsForFreshFix(g: CaptureGeo): Boolean = synchronized(shotLock) { pendingShots.containsKey(g) }

    /**
     * The position and aim for a photo or video, taken at the press (every capture path: shutter, timer, Steady,
     * Repeat, motion trigger, the remote). "When I move" also asks for a fresh precise fix unless the cached one is
     * good for a photo.
     */
    fun snapshotForShot(nowMs: Long = System.currentTimeMillis()): CaptureGeo? {
        val g = snapshot(nowMs) ?: return null
        if (!running || _mode.value != LocationMode.WHEN_MOVING) return g
        val (pos, _) = cache.current()
        val age = pos?.let { nowMs - it.timeMs }
        if (stationary(pos)) {
            DiagnosticsLog.info("location.shot_fix", mapOf("result" to "stationary fix kept (no movement since it was made)",
                "ageS" to age?.div(1000), "accuracyM" to pos?.horizontalAccuracyM))
        } else if (cache.currentPermission.allowsPrecise && LocationPlan.refixAtPhoto(_mode.value, age, pos?.horizontalAccuracyM)) {
            synchronized(shotLock) {
                if (pendingShots.size > 32) pendingShots.clear()   // never grows: a press's entry is read once
                pendingShots[g] = PendingShot(nowMs, pos)
            }
            main.post { singleFix(LocationPlan.QUALITY_HIGH, "photo (last fix ${age?.div(1000) ?: "none"} s old, ${pos?.horizontalAccuracyM?.toInt() ?: "?"} m)") }
        }
        return g
    }

    /**
     * On the save thread, just before a photo's metadata is written: [g] as taken at the press, or, when the press asked
     * for a fresh fix, the position bound to the shot. It waits until 1.5 s after the press for a fix of 50 m or better
     * made within a minute before and 1.5 s after the press; then LocationPlan.decideShotFix picks the press fix if good
     * for a photo, else the best fix up to 100 m (its accuracy goes into the photo), else none. The log line says
     * exactly what is written. Never waits on the main thread.
     */
    fun refineForShot(g: CaptureGeo?): CaptureGeo? {
        if (g == null) return null
        val shot = synchronized(shotLock) { pendingShots.remove(g) } ?: return g
        val pressMs = shot.pressMs
        val deadline = pressMs + LocationPlan.SHOT_WAIT_MS
        val mayWait = Looper.myLooper() != Looper.getMainLooper()
        var late: GeoPosition? = null   // the best fix seen since the press that is not the press fix (any accuracy)
        synchronized(shotLock) {
            while (true) {
                val p = cache.current().first
                if (p != null && p != shot.fix && LocationPlan.lateFixInWindow(pressMs, p.timeMs) && p.horizontalAccuracyM >= 0 &&
                    (late == null || p.horizontalAccuracyM < late!!.horizontalAccuracyM)) late = p
                if (late?.let { LocationPlan.lateFixForShot(pressMs, it.timeMs, it.horizontalAccuracyM) } == true) break
                val left = deadline - System.currentTimeMillis()
                if (left <= 0 || !mayWait) break
                shotLock.wait(left)
            }
        }
        val press = shot.fix
        val d = LocationPlan.decideShotFix(pressMs, press?.timeMs, press?.horizontalAccuracyM, stationary(press),
            late?.timeMs, late?.horizontalAccuracyM)
        val out = when (d.source) {
            // Validated like any snapshot (altitude only with a valid vertical accuracy).
            LocationPlan.ShotSource.LATE -> g.copy(position = CaptureGeo(late).validated(System.currentTimeMillis()).position,
                omitted = g.omitted.filterNot { it.startsWith("location") })
            LocationPlan.ShotSource.PRESS -> g
            // Nothing to bind: the press's own reason (not allowed, no fix yet …) is kept when there was no fix at all.
            LocationPlan.ShotSource.NONE -> if (press == null && late == null) g
                else g.copy(position = null, omitted = g.omitted.filterNot { it.startsWith("location") } + d.omitted!!)
        }
        // Truthful by construction: the line is read off what is returned, not off the decision alone.
        val result = if (out.position != null) d.log
            else "location not recorded: " + (out.omitted.filter { it.startsWith("location") }.joinToString("; ").removePrefix("location: ").ifEmpty { "no fix" })
        DiagnosticsLog.info("location.shot_fix", mapOf("result" to result, "accuracyM" to out.position?.horizontalAccuracyM,
            "waitedMs" to System.currentTimeMillis() - pressMs, "onMainThread" to !mayWait))
        return out
    }

    /** One fix (Android 11+ getCurrentLocation); it lands in the cache like any other, if its generation is still current. */
    @SuppressLint("MissingPermission")
    private fun singleFix(quality: Int, why: String) {
        if (!running || cache.currentPermission !is GeoPositionCache.Permission.Allowed) return
        try {
            val provider = if (Build.VERSION.SDK_INT >= 31 && lm.allProviders.contains(LocationManager.FUSED_PROVIDER))
                LocationManager.FUSED_PROVIDER else LocationManager.GPS_PROVIDER
            if (!lm.allProviders.contains(provider)) return
            val t0 = android.os.SystemClock.elapsedRealtime()
            val gen = generation.current()
            val signal = android.os.CancellationSignal()
            synchronized(this) { singles += signal }
            // The platform may hand null (no fix in time), so the parameter is read as nullable.
            val onFix = java.util.function.Consumer<Location> { fix ->
                val l: Location? = fix
                synchronized(this) { singles.remove(signal) }
                DiagnosticsLog.info("location.single_fix", mapOf("why" to why, "got" to (l != null),
                    "accuracyM" to l?.accuracy, "ms" to android.os.SystemClock.elapsedRealtime() - t0))
                l?.let { accept(it, gen, "single") }
            }
            if (Build.VERSION.SDK_INT >= 31) {
                val req = android.location.LocationRequest.Builder(0L).setQuality(quality).setDurationMillis(30_000L).build()
                lm.getCurrentLocation(provider, req, signal, context.mainExecutor, onFix)
            } else lm.getCurrentLocation(provider, signal, context.mainExecutor, onFix)
        } catch (e: Exception) {
            DiagnosticsLog.warn("location.single_fix_failed", mapOf("why" to why, "exception" to e.javaClass.simpleName))
        }
    }

    /** Cancels the single requests still out (opt-out, stop, mode change). */
    private fun cancelSingles() {
        val out = synchronized(this) { singles.toList().also { singles.clear() } }
        out.forEach { try { it.cancel() } catch (_: Exception) {} }
        if (out.isNotEmpty()) DiagnosticsLog.info("location.single_fix_cancelled", mapOf("count" to out.size))
    }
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
    /** E23: the scope aim calibration applies (Scope); false in No scope, where the camera's direction is recorded. */
    @Volatile var scopeAimApplies: Boolean = true
    @Volatile private var calibration = "uncalibrated"
    private val gravity = FloatArray(3); private val geomag = FloatArray(3)
    private var haveGravity = false; private var haveGeomag = false

    /** The switch. [asked]: the permission question was just put to the user. */
    @Synchronized fun setEnabled(on: Boolean) {
        if (on && !enabled) resetOnceSession("switch turned back on")
        enabled = on
        if (!on) {
            // Opt-out: the session ends now, outstanding single requests are cancelled, and anything still in flight
            // is from an old generation, so it cannot refill the cache.
            generation.next()
            cancelSingles()
            cache.clear()
        }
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
            stopUpdates()
            running = false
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
            val fused = Build.VERSION.SDK_INT >= 31 && lm.allProviders.contains(LocationManager.FUSED_PROVIDER)
            // Battery package: the request follows Location updates (LocationPlan). "Always precise" is the old
            // high-accuracy request every 2 s (satellites on: the default "balanced" one uses only Wi-Fi and cell
            // towers, vague outdoors and absent on the emulator, found 2026-12-24). "When I move" is balanced power
            // with a 30 m step, plus a precise fix at a photo and a check every 5 min; without fused location (Android
            // 11, or a phone without it) it uses the network provider only, not GPS (review 2026-12-27). "Once per
            // session" runs precise until 20 m or 60 s, then stops.
            val mode = _mode.value
            val providers = LocationPlan.continuousProviders(mode, fused).map {
                when (it) { "fused" -> LocationManager.FUSED_PROVIDER; "network" -> LocationManager.NETWORK_PROVIDER; else -> LocationManager.GPS_PROVIDER }
            }.filter { lm.allProviders.contains(it) }
            val gen = generation.next()
            if (mode == LocationMode.ONCE && onceStartMs == 0L) {
                onceStartMs = android.os.SystemClock.elapsedRealtime()
                onceStartWallMs = System.currentTimeMillis()
            }
            // The last known fixes first (review 2026-12-27): they may complete "Once per session", and the request
            // is worked out only after them, so it is never registered after the session is already done.
            for (p in providers) lm.getLastKnownLocation(p)?.let { accept(it, gen, "last known ($p)") }
            val plan = LocationPlan.request(mode, onceDone)
            val l = SessionListener(gen).also { listener = it }
            // Set before registering, so the first filtered update already counts as made after it.
            trackingSinceMs = if (mode == LocationMode.WHEN_MOVING && plan != null && providers.isNotEmpty()) System.currentTimeMillis() else null
            if (plan != null) for (p in providers) {
                if (Build.VERSION.SDK_INT >= 31) {
                    val req = android.location.LocationRequest.Builder(plan.intervalMs)
                        .setQuality(plan.quality).setMinUpdateDistanceMeters(plan.minDistanceM).build()
                    lm.requestLocationUpdates(p, req, context.mainExecutor, l)
                } else lm.requestLocationUpdates(p, plan.intervalMs, plan.minDistanceM, l, Looper.getMainLooper())
            }
            // Every mode: the minute tick re-reads the status (a fix ages out of "recording"); only When I move refreshes.
            main.removeCallbacks(refreshTick); main.postDelayed(refreshTick, 60_000L)
            // A cached fix over 2 min old or worse than 50 m does not stand in for a fresh one at start (found 2026-12-29:
            // a two-hour-old one did, and the first photo lost its position).
            val cached = cache.current().first
            val cachedAge = cached?.let { System.currentTimeMillis() - it.timeMs }
            if (mode == LocationMode.WHEN_MOVING && LocationPlan.startNeedsFreshFix(cachedAge, cached?.horizontalAccuracyM))
                singleFix(LocationPlan.QUALITY_HIGH, if (cached == null) "start (no fix)" else "start (cached fix ${cachedAge!! / 1000} s old, ±${cached.horizontalAccuracyM.toInt()} m)")
            main.removeCallbacks(onceDeadline)
            if (mode == LocationMode.ONCE && !onceDone) {
                val left = LocationPlan.ONCE_MAX_MS - (android.os.SystemClock.elapsedRealtime() - onceStartMs)
                main.postDelayed(onceDeadline, left.coerceAtLeast(0L))
            }
            DiagnosticsLog.info("location.updates", mapOf("providers" to providers.joinToString(), "mode" to mode.key,
                "fusedAvailable" to fused, "gpsKept" to providers.contains(LocationManager.GPS_PROVIDER),
                "quality" to (plan?.qualityName ?: "none (session fix in)"), "intervalMs" to plan?.intervalMs, "minDistanceM" to plan?.minDistanceM))
        } catch (e: Exception) {
            DiagnosticsLog.warn("location.updates_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }

    private fun stopUpdates() {
        trackingSinceMs = null
        main.removeCallbacks(refreshTick)
        main.removeCallbacks(onceDeadline)
        generation.next()
        cancelSingles()
        listener?.let { try { lm.removeUpdates(it) } catch (_: Exception) {} }
        listener = null
    }

    /** "Once per session" ran ONCE_MAX_MS without a good fix: it ends here, keeping whatever fix there is. */
    @Synchronized private fun onceTimeUp() {
        if (!running || _mode.value != LocationMode.ONCE || onceDone) return
        onceDone = true
        listener?.let { try { lm.removeUpdates(it) } catch (_: Exception) {} }
        val p = cache.current().first
        DiagnosticsLog.info("location.once_done", mapOf("why" to "time up", "hasFix" to (p != null), "accuracyM" to p?.horizontalAccuracyM,
            "afterS" to (android.os.SystemClock.elapsedRealtime() - onceStartMs) / 1000))
        publish()
    }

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
                // "Recording" only when a photo taken now would carry the cached fix (2026-12-29: a two-hour-old one
                // counted, while the photo left it out).
                is GeoPositionCache.Permission.Allowed -> if (!p.precise) GeoStatus.APPROXIMATE
                    else if (usableNow(cache.current().first)) GeoStatus.RECORDING
                    else GeoStatus.WAITING_FIX
            }
        }
        if (_status.value != lastPublished) {
            val p = cache.current().first
            DiagnosticsLog.info("location.status", mapOf("status" to _status.value.name, "was" to lastPublished.name,
                "fixAgeS" to p?.let { (System.currentTimeMillis() - it.timeMs) / 1000 }, "accuracyM" to p?.horizontalAccuracyM))
            lastPublished = _status.value
        }
    }
    private var lastPublished = GeoStatus.OFF

    // ---- location --------------------------------------------------------------------------------

    /** A fix from generation [gen] ([via]: continuous, single, last known); dropped when that generation has ended. */
    @Synchronized private fun accept(l: Location, gen: Long, via: String) {
        if (!generation.isCurrent(gen) || !enabled) {
            DiagnosticsLog.info("location.fix_dropped", mapOf("via" to via, "why" to if (!enabled) "switch off" else "from an earlier session"))
            return
        }
        val fix = toPosition(l)
        // A last-known fix over 2 min old is not kept in "When I move" or "Once per session" (the iPhone's
        // fixCountsForSession): it may be hours old and from elsewhere. "Always precise" keeps the 10-minute limit.
        val seedAgeMs = System.currentTimeMillis() - fix.timeMs
        if (via.startsWith("last known") && _mode.value != LocationMode.ALWAYS_PRECISE && seedAgeMs > LocationPlan.SEED_MAX_AGE_MS) {
            DiagnosticsLog.info("location.fix_dropped", mapOf("via" to via, "why" to "last known fix ${seedAgeMs / 1000} s old (over ${LocationPlan.SEED_MAX_AGE_MS / 1000} s)",
                "accuracyM" to fix.horizontalAccuracyM))
            return
        }
        if (cache.offer(fix)) {
            synchronized(shotLock) { shotLock.notifyAll() }   // a photo may be waiting for this fix
            if (!loggedFirstFix) {
                loggedFirstFix = true
                DiagnosticsLog.info("location.first_fix", mapOf("accuracyM" to fix.horizontalAccuracyM, "provider" to l.provider,
                    "mslAltitude" to (fix.altitudeM != null), "ageS" to (System.currentTimeMillis() - fix.timeMs) / 1000))
            }
            // "Once per session": precise until 20 m or 60 s, then updates stop and the fix is kept for the session.
            // A fix over 2 minutes old (a last known one) never completes it (review 2026-12-27).
            val ageMs = System.currentTimeMillis() - fix.timeMs
            if (_mode.value == LocationMode.ONCE && !onceDone && running &&
                LocationPlan.onceDone(fix.horizontalAccuracyM, android.os.SystemClock.elapsedRealtime() - onceStartMs, ageMs)) {
                onceDone = true
                main.removeCallbacks(onceDeadline)
                listener?.let { try { lm.removeUpdates(it) } catch (_: Exception) {} }
                DiagnosticsLog.info("location.once_done", mapOf("why" to "good fix", "via" to via, "accuracyM" to fix.horizontalAccuracyM,
                    "ageS" to ageMs / 1000, "afterS" to (android.os.SystemClock.elapsedRealtime() - onceStartMs) / 1000))
            }
            publish()
        }
    }

    // The class itself no longer registers for updates (each generation has its own SessionListener); kept for the
    // LocationListener contract.
    override fun onLocationChanged(l: Location) = accept(l, generation.current(), "direct")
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

    /**
     * The ⋯ menu's quick level calibration (feat/scopelevelcal): the level method from the last second of the level
     * sensor's smoothed gravity ([gravity], ScopeAim.calibrateLevelFromGravity), saved as the same "level" calibration
     * (no bearing, elevation 0). Works with location off. [source] is logged. Returns the result and the spread (°).
     */
    fun calibrateLevel(gravity: List<DoubleArray>, source: String, displayRotationDeg: Int = 0): Pair<CalibrateResult, Double?> {
        if (gravity.isEmpty()) {
            DiagnosticsLog.warn("aim.calibrate_failed", mapOf("reason" to "no level readings", "method" to "level", "source" to source,
                "line" to ScopeLevelCalibration.failedLine(source, "no readings", null)))
            return CalibrateResult.NO_READINGS to null
        }
        val (v, spread) = ScopeAim.calibrateLevelFromGravity(gravity)
        if (v == null) {
            DiagnosticsLog.warn("aim.calibrate_failed", mapOf("reason" to "scope moved during the second of readings", "method" to "level",
                "source" to source, "samples" to gravity.size, "spreadDeg" to spread?.let { Math.round(it * 10) / 10.0 },
                "line" to ScopeLevelCalibration.failedLine(source, "the scope moved", spread)))
            return CalibrateResult.MOVED to spread
        }
        // Build 13: the phone's roll on the screen, whose quarter turn is Scope's photo hold (null: phone nearly flat).
        val roll = ScopeAim.calibrationRoll(gravity, displayRotationDeg)
        val c = AimCalibration(v[0], v[1], v[2], System.currentTimeMillis(), "level", null, 0.0,
            ScopeAim.angleBetween(v, ScopeAim.CAMERA), true, roll)
        prefs.edit().putString("aimCalibration", c.toJson()).apply()
        _aimCalibration.value = c
        val hold = PhoneHold.scope(true, roll)
        DiagnosticsLog.info("aim.calibrated", mapOf("method" to "level", "source" to source, "elevationDeg" to 0.0,
            "cameraToScopeDeg" to Math.round(c.offsetDeg * 10) / 10.0, "samples" to gravity.size,
            "spreadDeg" to spread?.let { Math.round(it * 10) / 10.0 },
            "rollDeg" to roll?.let { Math.round(it * 10) / 10.0 }, "hold" to hold.angle, "code" to PhoneHold.CODE,
            // The iPhone's ending (Design/Phone-Hold.md section 5), the roll on the screen in place of its capture angle.
            "line" to ScopeLevelCalibration.succeededLine(source, c.offsetDeg, spread) + ", phone hold on the mount " +
                (roll?.let { String.format(java.util.Locale.US, "roll %+.1f° (photos saved at %d°, %s)", it, hold.angle, PhoneHold.name(hold.angle)) }
                    ?: "unknown, the phone lay nearly flat (photos saved upright)") + " [${PhoneHold.CODE}]"))
        return CalibrateResult.OK to spread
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
        // E23: in No scope the camera's own direction is the aim (the scope calibration is kept for Scope).
        val cal = _aimCalibration.value?.takeIf { scopeAimApplies }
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
        // A "When I move" fix the phone has not moved away from has no age limit (parity with the iPhone's
        // positionMaxAge: never dropped right at the shutter while standing still).
        val maxAge = if (stationary(pos)) Long.MAX_VALUE / 2 else LocationPlan.maxFixAgeMs(_mode.value, sessionFix(pos))
        return CaptureGeo(pos, aim, omitted).validated(nowMs, maxAge)
    }
}
