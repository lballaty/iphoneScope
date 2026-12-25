// File: android/app/src/test/java/com/searchingfool/justscope/ScopeAimTest.kt
// Description: Scope-aim calibration (ScopeAim): a phone on a 45° angled eyepiece looks 45° down while the scope is
//              level; after calibrating on a landmark (or level, tilt only), turning and tilting the whole assembly
//              must give the scope's own bearing and elevation, not the phone camera's. Also: the eyepiece turned
//              sideways, a moving scope refused, and the stored calibration read back.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin

class ScopeAimTest {
    /** Row-major 3×3 product. */
    private fun mul(a: DoubleArray, b: DoubleArray) = DoubleArray(9) { k ->
        val i = k / 3; val j = k % 3
        (0..2).sumOf { a[i * 3 + it] * b[it * 3 + j] }
    }

    /** Rotation by [deg] about a world axis (0 east, 1 north, 2 up), right-handed. */
    private fun rot(axis: Int, deg: Double): DoubleArray {
        val c = cos(Math.toRadians(deg)); val s = sin(Math.toRadians(deg))
        return when (axis) {
            0 -> doubleArrayOf(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c)
            1 -> doubleArrayOf(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c)
            else -> doubleArrayOf(c, -s, 0.0, s, c, 0.0, 0.0, 0.0, 1.0)
        }
    }

    /** Phone upright in portrait, camera looking north and level (x east, y up, z south). */
    private val upright = doubleArrayOf(1.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.0, 1.0, 0.0)
    /** On a 45° angled eyepiece with the scope level and pointing north: the phone camera looks 45° down. */
    private val angled = mul(rot(0, -45.0), upright)

    private fun cameraAngles(r: DoubleArray) = ScopeAim.angles(ScopeAim.toWorld(r, ScopeAim.CAMERA))

    private fun cal(v: DoubleArray, method: String = "landmark") =
        AimCalibration(v[0], v[1], v[2], 0L, method, 0.0, 0.0, ScopeAim.angleBetween(v, ScopeAim.CAMERA))

    @Test fun setupIsWhatItSays() {
        val (e, b) = cameraAngles(angled)
        assertEquals(-45.0, e, 1e-9); assertEquals(0.0, b, 1e-9)
    }

    @Test fun landmarkCalibrationGivesTheScopesDirection() {
        val v = ScopeAim.calibrate(listOf(angled), 0.0, 0.0)!!
        val c = cal(v)
        assertEquals(45.0, c.offsetDeg, 1e-6)
        // Turn the whole assembly 60° right: the scope points at 60°, level (the camera still looks 45° down).
        val turned = mul(rot(2, -60.0), angled)
        val (e, b) = ScopeAim.scopeAngles(turned, c)
        assertEquals(0.0, e, 1e-6); assertEquals(60.0, b, 1e-6)
        assertEquals(-45.0, cameraAngles(turned).first, 1e-6)
        // Tilt it up 10° (about the east axis, scope still north): the scope is 10° up.
        val (e2, b2) = ScopeAim.scopeAngles(mul(rot(0, 10.0), angled), c)
        assertEquals(10.0, e2, 1e-6); assertEquals(0.0, b2, 1e-6)
    }

    @Test fun eyepieceTurnedSidewaysNeedsTheLandmark() {
        // The angled eyepiece rolled 40° to the side about the scope's axis (north): the camera no longer looks north.
        val sideways = mul(rot(1, 40.0), angled)
        val (_, camBearing) = cameraAngles(sideways)
        assert(kotlin.math.abs(camBearing) > 5 && kotlin.math.abs(camBearing - 360) > 5) { "camera bearing $camBearing" }
        val c = cal(ScopeAim.calibrate(listOf(sideways), 0.0, 0.0)!!)
        val (e, b) = ScopeAim.scopeAngles(mul(rot(2, -100.0), sideways), c)
        assertEquals(0.0, e, 1e-6); assertEquals(100.0, b, 1e-6)
    }

    @Test fun levelCalibrationFixesTheTilt() {
        val c = cal(ScopeAim.calibrate(listOf(angled), null, 0.0)!!, "level")
        val (e, b) = ScopeAim.scopeAngles(mul(rot(2, -30.0), mul(rot(0, 15.0), angled)), c)
        assertEquals(15.0, e, 1e-6); assertEquals(30.0, b, 1e-6)
    }

    @Test fun landmarkAboveTheHorizon() {
        // Scope aimed at a mountain top 8° up at bearing 200°: the calibrated scope then reads exactly that.
        val pose = mul(rot(2, -200.0), mul(rot(0, 8.0), angled))
        val c = cal(ScopeAim.calibrate(listOf(pose), 200.0, 8.0)!!)
        val (e, b) = ScopeAim.scopeAngles(pose, c)
        assertEquals(8.0, e, 1e-6); assertEquals(200.0, b, 1e-6)
    }

    @Test fun refusesAScopeThatMoved() {
        assertNull(ScopeAim.calibrate(emptyList(), 0.0, 0.0))
        assertNull(ScopeAim.calibrate(listOf(angled, mul(rot(2, -10.0), angled)), 0.0, 0.0))
        assertNotNull(ScopeAim.calibrate(listOf(angled, mul(rot(2, -1.0), angled)), 0.0, 0.0))
    }

    @Test fun storedCalibrationReadsBack() {
        val c = AimCalibration(0.1, 0.7, -0.7, 1_766_570_400_000L, "landmark", 232.5, 1.5, 44.9, trueNorth = false)
        assertEquals(c, AimCalibration.fromJson(c.toJson()))
        assertEquals(null, AimCalibration.fromJson(c.toJson().replace("\"x\"", "\"q\"")))
        assertEquals(null, AimCalibration.fromJson(null))
        val level = c.copy(method = "level", bearingDeg = null)
        assertEquals(level, AimCalibration.fromJson(level.toJson()))
    }
}
