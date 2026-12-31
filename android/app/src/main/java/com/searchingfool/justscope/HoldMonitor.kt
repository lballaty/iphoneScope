// File: android/app/src/main/java/com/searchingfool/justscope/HoldMonitor.kt
// Description: No scope's phone hold sensor (build 13, PhoneHold.kt; audit defect D4): the accelerometer at
//              SENSOR_DELAY_NORMAL (about 5 readings a second: the cheapest motion sensor at its slowest usual rate,
//              a few microamps; the hold needs no faster reading), smoothed into gravity, turned into the roll on the
//              screen (LevelMath.rollDegrees plus the display's rotation) and the hold (PhoneHold.next: a quarter turn
//              changes only 10 degrees past the half-way line; nearly flat keeps the last hold). Passes on only a
//              changed hold. Runs only in No scope while the camera runs and the screen is lit
//              (CameraController.updateHoldSensor); never in Scope, whose hold never follows live gravity.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 Android hold)
// Created: 2026-12-31

package com.searchingfool.justscope

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager

class HoldMonitor(
    context: Context,
    /** The display's rotation in degrees (read with each reading; a landscape-native tablet shown in portrait: 90 / 270). */
    private val displayRotation: () -> Int,
    /** A new hold (PhoneHold angle) and the screen roll that gave it. */
    private val onHold: (hold: Int, rollDeg: Double) -> Unit,
) : SensorEventListener {
    private val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val accel: Sensor? = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private val g = FloatArray(3)
    private var primed = false

    /** The hold now (null before the first reading that was not flat). */
    @Volatile var hold: Int? = null
        private set
    /** The phone lies nearly flat now (no roll: the last hold is kept). */
    @Volatile var flat: Boolean = false
        private set
    /** The last screen roll read (degrees, clockwise positive), null while flat or before any reading. */
    @Volatile var rollDeg: Double? = null
        private set

    val available: Boolean get() = accel != null
    @Volatile var running = false
        private set

    fun start() {
        if (running) return
        running = true
        primed = false
        accel?.let { sm.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL) }
    }

    /** Stops; the hold is kept (a press right after a short stop still has it; No scope entered again reads afresh). */
    fun stop() {
        if (!running) return
        running = false
        sm.unregisterListener(this)
    }

    /** Forgets the hold (leaving No scope): the next No scope starts from portrait until the first reading. */
    fun reset() { hold = null; rollDeg = null; flat = false }

    override fun onSensorChanged(e: SensorEvent) {
        if (!primed) { e.values.copyInto(g, 0, 0, 3); primed = true }
        else for (i in 0..2) g[i] = g[i] * (1 - ALPHA) + e.values[i] * ALPHA
        val device = LevelMath.rollDegrees(g[0], g[1], g[2])
        flat = device == null
        val roll = device?.let { PhoneHold.screenRoll(it, displayRotation()) }
        rollDeg = roll
        val next = PhoneHold.next(hold, roll)
        if (next != null && next != hold) {
            hold = next
            onHold(next, roll ?: 0.0)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    /** At about 5 readings a second, 0.5 settles within half a second (a turn of the phone shows quickly, a shake does not). */
    private companion object { const val ALPHA = 0.5f }
}
