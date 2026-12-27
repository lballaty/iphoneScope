// File: android/app/src/test/java/com/searchingfool/justscope/MotionTriggerTest.kt
// Description: Unit tests for the motion trigger, on synthetic grids like the iPhone tuning cases: grain alone
//              never fires, a brightness ramp (exposure) never fires, a bump of the whole picture pauses instead
//              of firing, a bird-sized object arriving fires on Med within two checks, a tiny one fires only on
//              High, phone movement pauses, and nothing fires during the 5 s after a shot.
//              Drift (2026-12-27): a scene drifting 12.5 px/s for 60 s, a slow brightness ramp and sensor noise never
//              fire; a bird-sized object flying in while the field drifts does; a drifting scene inside a black
//              eyepiece circle does not fire, an object inside it does. The same cases as Tools/LiveAnalysis/
//              MotionTriggerCheck on the iPhone.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               motiondrift): drift, brightness ramp, noise, object-while-drifting and eyepiece-circle cases

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.floor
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

    // ---- drift (Android 0.4.0 emulator UI test, 2026-12-27: Armed fired every 6-8 s on a scene drifting ~12.5 px/s) ----

    /**
     * A textured scene that can be moved by any fraction of a cell: gentle shading plus crater-like discs (sharp-edged,
     * ±0.25, the kind of edge that gave the drift false fires), each cell the mean of 4 x 4 samples, as the camera's
     * area-averaged grid. ([ox], [oy]) is where the view sits on the scene, in cells.
     */
    private fun craterValue(x: Double, y: Double): Double {
        var v = 0.45 + 0.08 * sin(x / 5.3 + y / 9.1) + 0.06 * sin(y / 3.7 - x / 7.9)
        val lx = floor(x / 9.0).toInt(); val ly = floor(y / 9.0).toInt()
        for (j in ly - 1..ly + 1) for (i in lx - 1..lx + 1) {
            val h = (i * 73856093) xor (j * 19349663)
            val cx = i * 9.0 + 2 + ((h ushr 3) and 0xFF) / 255.0 * 5
            val cy = j * 9.0 + 2 + ((h ushr 11) and 0xFF) / 255.0 * 5
            val r = 1.2 + ((h ushr 19) and 0xFF) / 255.0 * 1.6
            val dx = x - cx; val dy = y - cy
            if (dx * dx + dy * dy < r * r) v += if (h and 1 == 0) 0.25 else -0.2
        }
        return v
    }
    private fun driftScene(ox: Double, oy: Double, gain: Double = 1.0, grain: Float = 0.01f) = FloatArray(W * H) { k ->
        val c = k % W; val r = k / W
        var sum = 0.0
        for (j in 0 until 4) for (i in 0 until 4) sum += craterValue(c + ox + (i + 0.5) / 4, r + oy + (j + 0.5) / 4)
        ((sum / 16 * gain).toFloat() + (rnd.nextFloat() - 0.5f) * grain).coerceIn(0f, 1f)
    }
    /** 12.5 px/s on the 0.4.0 emulator's 960 px wide upright frame: a cell is 0.7 x 960 / 48 = 14 px. */
    private val cellsPerCheck = 12.5 / (0.7 * 960 / 48) / 5   // 5 checks a second
    private fun at(k: Int) = (k * cellsPerCheck * 0.8) to (k * cellsPerCheck * 0.6)

    @Test fun steadyDriftDoesNotFireFor60s() {
        for (s in listOf(TriggerSensitivity.LOW, TriggerSensitivity.MED, TriggerSensitivity.HIGH)) {
            val d = SceneMotionDetector()
            val results = (0 until 300).map { k -> val (x, y) = at(k); d.feed(driftScene(x, y), s) }
            val fires = results.withIndex().filter { it.value.fire }.map { it.index }
            assertTrue("$s fired at checks $fires (max score ${results.maxOf { it.score }})", fires.isEmpty())
            assertTrue("$s drift paused the trigger", results.none { it.pictureMoved })
            // The shift it measures is the drift's fraction of a cell, not zero (it is following the drift).
            val late = results.drop(20)
            assertTrue("shift follows the drift: ${late.take(5).map { it.shiftX }}", late.all { abs(it.shiftX) <= 1.0f && abs(it.shiftY) <= 1.0f })
        }
    }

    @Test fun slowBrightnessRampDoesNotFire() {
        // 60 s from full brightness down to half (1 EV) while drifting, and up by 0.4 EV: a cloud or dusk.
        val down = SceneMotionDetector()
        assertTrue((0 until 300).map { k -> val (x, y) = at(k); down.feed(driftScene(x, y, gain = 1.0 - 0.5 * k / 300), TriggerSensitivity.HIGH) }.none { it.fire })
        val up = SceneMotionDetector()
        assertTrue((0 until 300).map { k -> up.feed(driftScene(3.0, 2.0, gain = 1.0 + 0.3 * k / 300), TriggerSensitivity.HIGH) }.none { it.fire })
    }

    @Test fun objectEnteringWhileDriftingFires() {
        // A bird-sized dark object (6 x 6 cells, about 84 x 84 px) flies in from the right at 1 cell per check while
        // the field keeps drifting. It must fire on Med while it crosses.
        val d = SceneMotionDetector()
        val before = (0 until 50).map { k -> val (x, y) = at(k); d.feed(driftScene(x, y), TriggerSensitivity.MED) }
        assertTrue("no fire before it arrives", before.none { it.fire })
        val during = (0 until 40).map { n ->
            val (x, y) = at(50 + n)
            d.feed(withObjectAt(driftScene(x, y), W - n, 30, 6), TriggerSensitivity.MED)
        }
        val first = during.indexOfFirst { it.fire }
        assertTrue("fires while it crosses: ${during.map { "%.4f".format(it.score) }}", first >= 0)
        assertTrue("fires within 20 checks of entering (fired at $first)", first in 0..20)
        // The log says where: on the right, at the object's height (row 30 of 64 is 0.48 of the picture).
        val at = during[first]
        assertTrue("change located at the object: ${at.changeX},${at.changeY}", (at.changeX ?: 0f) > 0.5f && abs((at.changeY ?: 0f) - 0.48f) < 0.06f)
    }

    @Test fun sensorNoiseAloneDoesNotFire() {
        val d = SceneMotionDetector()
        assertTrue((0 until 300).map { d.feed(driftScene(5.0, 5.0, grain = 0.05f), TriggerSensitivity.HIGH) }.none { it.fire })
    }

    @Test fun eyepieceCircleIsNotTheScene() {
        // The scene drifts inside a black eyepiece circle fixed to the phone: with the circle, neither the edge nor
        // the black surround counts, so it does not fire; an object inside the circle still does.
        val circle = SceneMotionDetector.Circle(0.5f, 0.5f, 0.36f, 0.75f)
        fun inCircle(g: FloatArray) = g.also {
            for (k in it.indices) {
                val ux = 0.15f + 0.7f * (k % W + 0.5f) / W; val uy = 0.15f + 0.7f * (k / W + 0.5f) / H
                val dx = (ux - 0.5f) * 0.75f; val dy = uy - 0.5f
                if (dx * dx + dy * dy > 0.36f * 0.36f) it[k] = 0.02f
            }
        }
        // 12.5 px/s, and faster (25 and 50 px/s): the scene entering at the circle's leading edge is not a change.
        for (speed in listOf(2.0, 4.0)) {
            val f = SceneMotionDetector()
            val fast = (0 until 300).map { k -> f.feed(inCircle(driftScene(k * cellsPerCheck * speed * 0.6, -k * cellsPerCheck * speed * 0.8)),
                TriggerSensitivity.HIGH, circle) }
            assertTrue("drift x$speed inside the circle fired at ${fast.withIndex().filter { it.value.fire }.map { it.index }}", fast.none { it.fire })
        }
        val d = SceneMotionDetector()
        val drift = (0 until 300).map { k -> val (x, y) = at(k); d.feed(inCircle(driftScene(x, y)), TriggerSensitivity.HIGH, circle) }
        assertTrue("drift inside the circle fired at ${drift.withIndex().filter { it.value.fire }.map { it.index }}", drift.none { it.fire })
        assertTrue("the circle is used", drift.last().insideCells in 100 until W * H)
        val obj = (0 until 6).map { n -> val (x, y) = at(300 + n); d.feed(inCircle(withObjectAt(driftScene(x, y), 24, 32, 8)), TriggerSensitivity.MED, circle) }
        assertTrue("object inside the circle fires: ${obj.map { it.score }}", obj.any { it.fire })
    }

    /** JVM proxy for the cost of one check (printed; device numbers come from the profiler), and the drift margins. */
    @Test fun printCostAndMargins() {
        val d = SceneMotionDetector()
        val frames = (0 until 400).map { k -> val (x, y) = at(k); driftScene(x, y) }
        repeat(100) { d.feed(frames[it], TriggerSensitivity.HIGH) }   // warm up the JIT
        val t0 = System.nanoTime()
        val rs = (100 until 400).map { d.feed(frames[it], TriggerSensitivity.HIGH) }
        val ms = (System.nanoTime() - t0) / 1e6 / 300
        for (speed in listOf(1.0, 3.0)) {
            val dd = SceneMotionDetector()
            val max = (0 until 300).maxOf { k -> dd.feed(driftScene(k * cellsPerCheck * speed * 0.8, k * cellsPerCheck * speed * 0.6), TriggerSensitivity.HIGH).score }
            println(String.format(java.util.Locale.US, "TRIGGER DRIFT x%.0f: max score %.4f (High fires above 0.0004)", speed, max))
        }
        println(String.format(java.util.Locale.US, "TRIGGER COST (JVM) %.3f ms per check, %.1f ms CPU per second at 5 checks/s; shift seen %.2f,%.2f cells/check",
            ms, ms * 5, rs.last().shiftX, rs.last().shiftY))
    }

    @Test fun circleFromRingReading() {
        // A ring centred in a 1280 x 960 sensor frame turned 90° (upright 960 x 1280), radius 0.45 of the sensor height.
        val ring = EyepieceRing.Ring(0.5, 0.5, 0.45, 1.0, 100.0, 60.0, 0.3, 4.0 / 3)
        val c = SceneMotionDetector.circle(ring, 1280, 960, 90)!!
        assertEquals(0.5f, c.centreX, 1e-6f); assertEquals(0.5f, c.centreY, 1e-6f)
        assertEquals(0.45f * 960 / 1280, c.radius, 1e-6f); assertEquals(0.75f, c.aspect, 1e-6f)
        assertEquals(null, SceneMotionDetector.circle(null, 1280, 960, 90))
    }

    @Test fun gateKeepsLastCheckForTheLog() {
        val gate = TriggerGate()
        gate.update(scene(), TriggerSensitivity.MED, 0f, 0)
        assertTrue(gate.last != null)
        gate.update(scene(), TriggerSensitivity.MED, rotation = 0.2f, nowMs = 200)
        assertEquals(null, gate.last)
    }

    private fun withObjectAt(g: FloatArray, cx: Int, cy: Int, size: Int) = g.also {
        for (y in cy - size / 2 until cy + size / 2) for (x in cx - size / 2 until cx + size / 2)
            if (x in 0 until W && y in 0 until H) it[y * W + x] = maxOf(0f, it[y * W + x] - 0.25f)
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
