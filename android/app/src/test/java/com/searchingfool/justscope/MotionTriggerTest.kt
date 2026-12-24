// File: android/app/src/test/java/com/searchingfool/justscope/MotionTriggerTest.kt
// Description: Unit tests for the motion trigger, on synthetic grids like the iPhone tuning cases: grain alone
//              never fires, a brightness ramp (exposure) never fires, a bump of the whole picture pauses instead
//              of firing, a bird-sized object arriving fires on Med within two checks, a tiny one fires only on
//              High, phone movement pauses, and nothing fires during the 5 s after a shot.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.sin
import kotlin.random.Random

class MotionTriggerTest {
    private val W = SceneMotionDetector.W; private val H = SceneMotionDetector.H
    private val rnd = Random(3)
    private fun scene(dx: Int = 0, dy: Int = 0, gain: Float = 1f, grain: Float = 0.01f) = FloatArray(W * H) { i ->
        val x = i % W + dx; val y = i / W + dy
        ((0.45f + 0.15f * sin(x / 3.0).toFloat() + 0.12f * sin(y / 4.0).toFloat()) * gain + (rnd.nextFloat() - 0.5f) * grain).coerceIn(0f, 1f)
    }
    // An object darker than its surroundings by ~0.2: clearly changed cells, while the whole picture's brightness
    // moves by ~1-2 % like a real animal (iPhone tuning note), under the 3 % "light changed" limit.
    private fun withObject(g: FloatArray, cx: Int, cy: Int, size: Int) = g.copyOf().also {
        for (y in cy - size / 2 until cy + size / 2) for (x in cx - size / 2 until cx + size / 2) it[y * W + x] = maxOf(0f, it[y * W + x] - 0.2f)
    }
    private fun feedMany(d: SceneMotionDetector, s: TriggerSensitivity, n: Int, make: () -> FloatArray) =
        (0 until n).map { d.feed(make(), s) }

    @Test fun grainNeverFires() {
        val d = SceneMotionDetector()
        assertTrue(feedMany(d, TriggerSensitivity.HIGH, 50) { scene(grain = 0.04f) }.none { it.fire })
    }

    @Test fun exposureRampNeverFires() {
        // The iPhone tuning covered ±1.5 EV: 1.5 EV darker (no clipping) and 0.6 EV brighter (this synthetic scene
        // clips to white beyond that, which is a different case from an exposure change).
        val down = SceneMotionDetector(); var gain = 1f
        assertTrue(feedMany(down, TriggerSensitivity.HIGH, 22) { gain /= 1.05f; scene(gain = gain) }.none { it.fire })
        val up = SceneMotionDetector(); gain = 1f
        assertTrue(feedMany(up, TriggerSensitivity.HIGH, 9) { gain *= 1.05f; scene(gain = gain) }.none { it.fire })
    }

    @Test fun bumpPausesNotFires() {
        val d = SceneMotionDetector()
        feedMany(d, TriggerSensitivity.HIGH, 5) { scene() }
        val r = d.feed(scene(dx = 3), TriggerSensitivity.HIGH)
        assertTrue(r.pictureMoved); assertFalse(r.fire)
    }

    @Test fun birdSizedObjectFiresOnMed() {
        val d = SceneMotionDetector()
        feedMany(d, TriggerSensitivity.MED, 5) { scene() }
        val results = feedMany(d, TriggerSensitivity.MED, 3) { withObject(scene(), 24, 32, 10) }
        assertTrue("fires within 2-3 checks: ${results.map { it.score }}", results.any { it.fire })
    }

    @Test fun tinyObjectOnlyOnHigh() {
        val med = SceneMotionDetector(); val high = SceneMotionDetector()
        feedMany(med, TriggerSensitivity.MED, 5) { scene() }; feedMany(high, TriggerSensitivity.HIGH, 5) { scene() }
        assertTrue(feedMany(med, TriggerSensitivity.MED, 3) { withObject(scene(), 24, 32, 4) }.none { it.fire })
        assertTrue(feedMany(high, TriggerSensitivity.HIGH, 3) { withObject(scene(), 24, 32, 4) }.any { it.fire })
    }

    @Test fun gatePausesAndCoolsDown() {
        val gate = TriggerGate()
        assertEquals(TriggerState.PAUSED, gate.update(scene(), TriggerSensitivity.MED, rotation = 0.2f, nowMs = 0))
        assertEquals(TriggerState.PAUSED, gate.update(scene(), TriggerSensitivity.MED, 0f, 500))
        gate.shotTaken(2000)
        repeat(5) { gate.update(scene(), TriggerSensitivity.MED, 0f, 2100L + it * 200) }
        val during = (0 until 3).map { gate.update(withObject(scene(), 24, 32, 10), TriggerSensitivity.MED, 0f, 3200L + it * 200) }
        assertTrue("no fire in cooldown: $during", during.none { it == TriggerState.FIRE })
    }
}
