// File: android/app/src/main/java/com/searchingfool/justscope/LevelMonitor.kt
// Description: The No scope level (horizon) indicator's sensor (plan E23, operator Q4): the accelerometer at the UI
//              rate (SENSOR_DELAY_UI, about 16 Hz; the accelerometer is the cheapest motion sensor), smoothed into
//              gravity, turned into the tilt from level (LevelMath) and passed on only when the shown value (half a
//              degree) changes, so the screen redraws only then. Started only while No scope is on and the camera
//              runs (CameraController.updateLevel); nothing runs in Scope. A phone without an accelerometer shows no
//              level (logged by the controller as available=false).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, scopemodeandroid)
// Created: 2026-12-29
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the front/back tilt (operator 2026-12-30) from the same smoothed gravity
//               (LevelMath.pitchDegrees, updatedPitch), passed on through onPitch only when its shown value changes, also
//               while the phone lies nearly flat (no roll then, but pointing steeply down is when it matters)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): with a scope axis ([scopeAxis], Scope after "Calibrate scope level") the tilt is
//               the scope's elevation from the same gravity (LevelMath.scopePitchDegrees), onPitch says which; the last
//               second of smoothed gravity is kept for the quick level calibration (recentGravity)

package com.searchingfool.justscope

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock

class LevelMonitor(
    context: Context,
    private val onTilt: (Double?) -> Unit,
    /** The tilt shown (null: none) and whether it is the scope's own elevation (calibrated) rather than the camera's. */
    private val onPitch: (Double?, Boolean) -> Unit,
    /**
     * The scope's axis in the phone's frame while a calibration is used (Scope; LevelMath.pitchAxis), read with each
     * reading (cheap); null: the camera's elevation is shown. A change republishes the tilt from scratch.
     */
    private val scopeAxis: () -> DoubleArray? = { null },
) : SensorEventListener {
    private val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val accel: Sensor? = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private val g = FloatArray(3)
    private var primed = false
    private var lastShown: Double? = null
    private var lastPitch: Double? = null
    private var lastFlat = false
    /** The last second of smoothed gravity with its time (elapsed ms), for the quick level calibration. */
    private val recent = ArrayDeque<Pair<Long, DoubleArray>>()

    /** The axis the last tilt was worked out with (null: the camera's). */
    private var lastAxis: DoubleArray? = null

    val available: Boolean get() = accel != null
    @Volatile var running = false
        private set

    fun start() {
        if (running) return
        running = true
        primed = false; lastShown = null; lastPitch = null; lastFlat = false; lastAxis = null
        synchronized(recent) { recent.clear() }
        accel?.let { sm.registerListener(this, it, SensorManager.SENSOR_DELAY_UI) }
    }

    fun stop() {
        if (!running) return
        running = false
        sm.unregisterListener(this)
    }

    /** Smoothed gravity readings of the last [windowMs] (oldest first), for ScopeAim.calibrateLevelFromGravity. */
    fun recentGravity(windowMs: Long = 1000): List<DoubleArray> = synchronized(recent) {
        val now = SystemClock.elapsedRealtime()
        recent.filter { now - it.first <= windowMs }.map { it.second }
    }

    override fun onSensorChanged(e: SensorEvent) {
        // Low-pass into gravity (hand shake does not make the level jitter).
        if (!primed) { e.values.copyInto(g, 0, 0, 3); primed = true }
        else for (i in 0..2) g[i] = g[i] * (1 - ALPHA) + e.values[i] * ALPHA
        val now = SystemClock.elapsedRealtime()
        synchronized(recent) {
            recent.addLast(now to doubleArrayOf(g[0].toDouble(), g[1].toDouble(), g[2].toDouble()))
            while (recent.isNotEmpty() && now - recent.first().first > 1500) recent.removeFirst()
        }
        // Front/back tilt first: it is published flat too (the line hides then, but the reading stays current). The
        // scope's elevation while a scope axis is set, else the camera's.
        val axis = scopeAxis()
        // The two elevations differ by the eyepiece's angle: a new axis (or none) starts the steps afresh.
        if (!(axis?.contentEquals(lastAxis) ?: (lastAxis == null))) { lastAxis = axis; lastPitch = null }
        val p = if (axis != null) LevelMath.scopePitchDegrees(g[0], g[1], g[2], axis) else LevelMath.pitchDegrees(g[0], g[1], g[2])
        p?.let {
            val shownPitch = LevelMath.updatedPitch(lastPitch, it)
            if (shownPitch != lastPitch) { lastPitch = shownPitch; onPitch(shownPitch, axis != null) }
        }
        val roll = LevelMath.rollDegrees(g[0], g[1], g[2])
        if (roll == null) {
            if (!lastFlat) { lastFlat = true; lastShown = null; onTilt(null) }
            return
        }
        lastFlat = false
        // The whole roll (clockwise positive), in 0.5° steps with a 0.2° band (review 2026-12-29: the line is drawn
        // turned by minus it, so it lies along the horizon held upright or sideways).
        val shown = LevelMath.updated(lastShown, roll)
        if (shown != lastShown) { lastShown = shown; onTilt(shown) }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private companion object { const val ALPHA = 0.2f }
}
