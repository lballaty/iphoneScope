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

package com.searchingfool.justscope

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager

class LevelMonitor(
    context: Context,
    private val onTilt: (Double?) -> Unit,
    private val onPitch: (Double?) -> Unit,
) : SensorEventListener {
    private val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val accel: Sensor? = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private val g = FloatArray(3)
    private var primed = false
    private var lastShown: Double? = null
    private var lastPitch: Double? = null
    private var lastFlat = false

    val available: Boolean get() = accel != null
    @Volatile var running = false
        private set

    fun start() {
        if (running) return
        running = true
        primed = false; lastShown = null; lastPitch = null; lastFlat = false
        accel?.let { sm.registerListener(this, it, SensorManager.SENSOR_DELAY_UI) }
    }

    fun stop() {
        if (!running) return
        running = false
        sm.unregisterListener(this)
    }

    override fun onSensorChanged(e: SensorEvent) {
        // Low-pass into gravity (hand shake does not make the level jitter).
        if (!primed) { e.values.copyInto(g, 0, 0, 3); primed = true }
        else for (i in 0..2) g[i] = g[i] * (1 - ALPHA) + e.values[i] * ALPHA
        // Front/back tilt first: it is published flat too (the line hides then, but the reading stays current).
        LevelMath.pitchDegrees(g[0], g[1], g[2])?.let { p ->
            val shownPitch = LevelMath.updatedPitch(lastPitch, p)
            if (shownPitch != lastPitch) { lastPitch = shownPitch; onPitch(shownPitch) }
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
