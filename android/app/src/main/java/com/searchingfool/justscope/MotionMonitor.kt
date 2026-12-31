// File: android/app/src/main/java/com/searchingfool/justscope/MotionMonitor.kt
// Description: Reads the phone's gyroscope for the shake dot and Steady (the counterpart of the iPhone app's
//              MotionMonitor.swift). Keeps a short smoothed rotation speed (rad/s). A phone without a gyroscope
//              reports 0, so the picture's own movement decides alone; that is logged once.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): `reading` (gyroscope present and running) for smart suggestions

package com.searchingfool.justscope

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import kotlin.math.sqrt

class MotionMonitor(context: Context) : SensorEventListener {
    private val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val gyro: Sensor? = sm.getDefaultSensor(Sensor.TYPE_GYROSCOPE)

    /** Smoothed rotation speed in rad/s (peak-holding decay, so a bump is not missed between frames). */
    @Volatile var rotationSpeed = 0f
        private set

    /** The phone's turn about its x and y axes (radians), the gyroscope readings added up since start (plan B6). */
    @Volatile private var turnX = 0.0
    @Volatile private var turnY = 0.0
    private var lastNs = 0L

    /** The added-up turn now (any thread): Lucky records it with each frame; differences between frames are what count. */
    fun turn(): FloatArray? = if (gyro == null || !running) null else floatArrayOf(turnX.toFloat(), turnY.toFloat())

    /** Readings per second (PowerSaverPolicy: half with Field power saver); the fade per reading follows it. */
    @Volatile private var hz = PowerSaverPolicy.MOTION_HZ
    @Volatile private var decay = PowerSaverPolicy.motionDecay(hz)
    @Volatile private var running = false

    /** The gyroscope exists and is being read (smart suggestions record no hand-held sample otherwise, E29). */
    val reading: Boolean get() = gyro != null && running

    fun start() {
        if (gyro == null) {
            DiagnosticsLog.warn("motion.no_gyroscope")
            return
        }
        running = true
        sm.registerListener(this, gyro, 1_000_000 / hz)
    }

    fun stop() {
        running = false
        sm.unregisterListener(this)
        rotationSpeed = 0f
    }

    /** Field power saver: the gyroscope at half rate (or back to full), re-registered at once when running. */
    fun setRate(newHz: Int, why: String) {
        if (newHz == hz) return
        hz = newHz; decay = PowerSaverPolicy.motionDecay(newHz)
        DiagnosticsLog.info("motion.rate", mapOf("hz" to newHz, "periodUs" to 1_000_000 / newHz, "decay" to decay, "why" to why,
            "applied" to (running && gyro != null)))
        if (running && gyro != null) {
            sm.unregisterListener(this)
            sm.registerListener(this, gyro, 1_000_000 / newHz)
        }
    }

    override fun onSensorChanged(e: SensorEvent) {
        val v = sqrt(e.values[0] * e.values[0] + e.values[1] * e.values[1] + e.values[2] * e.values[2])
        rotationSpeed = maxOf(v, rotationSpeed * decay)
        // Added up for Lucky's line-up: a gap over 0.5 s (paused, re-registered) is not bridged.
        val dt = if (lastNs == 0L) 0.0 else (e.timestamp - lastNs) / 1e9
        lastNs = e.timestamp
        if (dt in 0.0..0.5) { turnX += e.values[0] * dt; turnY += e.values[1] * dt }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
}
