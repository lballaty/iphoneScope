// File: android/app/src/main/java/com/searchingfool/justscope/FocusTools.kt
// Description: The Android side of the scope focus helper and the loupe's focus number (iPhone FocusHelperUI.swift,
//              FocusAid.swift): which pixels of the live analysis frame the loupe shows (pure, tested), and the
//              helper's sound (the iPhone's 0.16 s pulse from FocusFeedback.pulseSamples, played with AudioTrack)
//              and vibration (a light tick when the best is reached). A sound or vibration that fails is logged
//              once and then left off; the helper keeps working without it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

object FocusArea {
    /**
     * The analysis frame's pixels (left, top, width, height, sensor layout, [w] x [h]) under the visible area of the
     * upright picture [area] (x0, y0, x1, y1, 0..1), at least 16 px each way.
     */
    fun sensorRect(area: FloatArray, orientation: Int, w: Int, h: Int): IntArray {
        val (ax, ay) = CameraMath.viewToSensor(area[0], area[1], orientation)
        val (bx, by) = CameraMath.viewToSensor(area[2], area[3], orientation)
        val l = (minOf(ax, bx) * w).toInt().coerceIn(0, w - 16)
        val t = (minOf(ay, by) * h).toInt().coerceIn(0, h - 16)
        val r = (maxOf(ax, bx) * w).toInt().coerceIn(l + 16, w)
        val b = (maxOf(ay, by) * h).toInt().coerceIn(t + 16, h)
        return intArrayOf(l, t, r - l, b - t)
    }
}

/** Plays the helper's pulses and vibration (main or any thread; each call is short). */
class FocusFeedbackPlayer(private val context: Context) {
    private var track: AudioTrack? = null
    private var soundFailed = false
    private var hapticFailed = false

    fun play(cue: FocusCue) {
        cue.toneHz?.let { tone(it, cue.click) }
        if (cue.haptic) tick()
    }

    private fun tone(hz: Double, click: Boolean) {
        if (soundFailed) return
        try {
            val samples = FocusFeedback.pulseSamples(hz, click)
            val pcm = ShortArray(samples.size) { (samples[it].coerceIn(-1f, 1f) * Short.MAX_VALUE).toInt().toShort() }
            val t = track ?: AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(FocusFeedback.SAMPLE_RATE).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(pcm.size * 2).build().also { track = it }
            // A new pulse replaces the one playing (as the iPhone's .interrupts). A static track that has never had
            // data must not be stopped (IllegalStateException); every pulse has the same length.
            if (t.playState != AudioTrack.PLAYSTATE_STOPPED) t.stop()
            t.write(pcm, 0, pcm.size)
            t.play()
        } catch (e: Exception) {
            soundFailed = true
            DiagnosticsLog.warn("focus.helper_sound_unavailable", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }

    private fun tick() {
        if (hapticFailed) return
        try {
            val v = if (android.os.Build.VERSION.SDK_INT >= 31)
                (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
            else @Suppress("DEPRECATION") (context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator)
            v.vibrate(VibrationEffect.createPredefined(VibrationEffect.EFFECT_TICK))
        } catch (e: Exception) {
            hapticFailed = true
            DiagnosticsLog.warn("focus.helper_haptic_unavailable", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }

    fun stop() {
        runCatching { track?.stop(); track?.release() }
        track = null
    }
}
