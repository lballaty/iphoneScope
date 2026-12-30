// File: android/app/src/test/java/com/searchingfool/justscope/ScopeAimTest.kt
// Description: Scope-aim calibration (ScopeAim): a phone on a 45° angled eyepiece looks 45° down while the scope is
//              level; after calibrating on a landmark (or level, tilt only), turning and tilting the whole assembly
//              must give the scope's own bearing and elevation, not the phone camera's. Also: the eyepiece turned
//              sideways, a moving scope refused, and the stored calibration read back.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): the quick level calibration from the accelerometer (the same axis as the level
//               method), the scope's elevation after it (straight scope, 45° eyepiece, phone rolled on the adapter,
//               turned in azimuth), a moving scope's spread, No scope ignoring it, the rules and log lines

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

    // ---- "Calibrate scope level" (feat/scopelevelcal): the level method from the accelerometer, and the scope's
    // elevation from the same reading (LevelMath.scopePitchDegrees). ----

    /** The accelerometer (m/s², device axes, it reads "up") for the attitude [r]: the world's up in the phone's frame. */
    private fun accel(r: DoubleArray): FloatArray = ScopeAim.toPhone(r, doubleArrayOf(0.0, 0.0, 9.81)).let { a ->
        floatArrayOf(a[0].toFloat(), a[1].toFloat(), a[2].toFloat())
    }
    private fun scopePitch(r: DoubleArray, axis: DoubleArray): Double { val a = accel(r); return LevelMath.scopePitchDegrees(a[0], a[1], a[2], axis)!! }
    private fun cameraPitch(r: DoubleArray): Double { val a = accel(r); return LevelMath.pitchDegrees(a[0], a[1], a[2])!! }
    private fun gravityOf(vararg rs: DoubleArray) = rs.map { r -> accel(r).let { doubleArrayOf(it[0].toDouble(), it[1].toDouble(), it[2].toDouble()) } }

    @Test fun levelFromGravityIsTheLevelMethod() {
        // The same axis as ScopeAim.calibrate's level method (no bearing, elevation 0) from the rotation matrices.
        for (r in listOf(upright, angled, mul(angled, rot(2, 20.0)), mul(rot(2, -60.0), angled))) {
            val fromMatrices = ScopeAim.calibrate(listOf(r), null, 0.0)!!
            val (fromGravity, spread) = ScopeAim.calibrateLevelFromGravity(gravityOf(r))
            assertNotNull(fromGravity)
            assertEquals(0.0, ScopeAim.angleBetween(fromMatrices, fromGravity!!), 1e-4)
            assertEquals(0.0, spread!!, 1e-6)
        }
    }

    @Test fun straightScopeReadsAsTheCamera() {
        val (v, _) = ScopeAim.calibrateLevelFromGravity(gravityOf(upright, upright))
        assertEquals(0.0, ScopeAim.angleBetween(v!!, ScopeAim.CAMERA), 1e-4)
        val up5 = mul(rot(0, 5.0), upright)
        assertEquals(5.0, scopePitch(up5, v), 1e-3)
        assertEquals(cameraPitch(up5), scopePitch(up5, v), 1e-3)
    }

    @Test fun angledEyepieceReadsTheScopesElevation() {
        val (v, _) = ScopeAim.calibrateLevelFromGravity(gravityOf(angled))
        assertEquals(45.0, ScopeAim.angleBetween(v!!, ScopeAim.CAMERA), 1e-3)
        assertEquals(-45.0, cameraPitch(angled), 1e-3)
        assertEquals(0.0, scopePitch(angled, v), 1e-3)
        val up10 = mul(rot(0, 10.0), angled)
        assertEquals(10.0, scopePitch(up10, v), 1e-3)
        assertEquals(-35.0, cameraPitch(up10), 1e-3)
        assertEquals(-20.0, scopePitch(mul(rot(0, -20.0), angled), v), 1e-3)
        // Turned in azimuth too: still the scope's 10° up; agrees with the attitude-based scope angles for photos.
        val turned = mul(rot(2, -60.0), up10)
        assertEquals(10.0, scopePitch(turned, v), 1e-3)
        assertEquals(ScopeAim.scopeAngles(turned, cal(v, "level")).first, scopePitch(turned, v), 1e-3)
    }

    @Test fun phoneRolledOnTheAdapter() {
        val rolled = mul(angled, rot(2, 20.0))   // turned 20° about its own camera axis
        val (v, _) = ScopeAim.calibrateLevelFromGravity(gravityOf(rolled))
        assertEquals(0.0, scopePitch(rolled, v!!), 1e-3)
        assertEquals(8.0, scopePitch(mul(rot(0, 8.0), rolled), v), 1e-3)
    }

    @Test fun movingScopeRefusedWithItsSpread() {
        val (moved, spread) = ScopeAim.calibrateLevelFromGravity(gravityOf(angled, mul(rot(0, 8.0), angled)))
        assertNull(moved); assertEquals(4.0, spread!!, 0.05)
        val (still, small) = ScopeAim.calibrateLevelFromGravity(gravityOf(angled, mul(rot(0, 1.0), angled)))
        assertNotNull(still); assertEquals(0.5, small!!, 0.05)
        assertEquals(null to null, ScopeAim.calibrateLevelFromGravity(emptyList()))
    }

    @Test fun noScopeIgnoresTheCalibration() {
        val c = cal(ScopeAim.calibrate(listOf(angled), null, 0.0)!!, "level")
        assertNotNull(LevelMath.pitchAxis(CameraMode.SCOPE, c))
        assertNull(LevelMath.pitchAxis(CameraMode.NO_SCOPE, c))
        assertNull(LevelMath.pitchAxis(CameraMode.SCOPE, null))
        assertEquals(true, "scope's elevation (calibrated, eyepiece at 44.5°" in LevelMath.pitchSourceLine(true, 44.5, CameraMode.SCOPE))
        assertEquals(true, "No scope" in LevelMath.pitchSourceLine(false, null, CameraMode.NO_SCOPE))
    }

    @Test fun calibrationRulesAndLogLines() {
        assertEquals(listOf(3, 2, 1), ScopeLevelCalibration.countdown)
        assertEquals(true, ScopeLevelCalibration.offered(CameraMode.SCOPE))
        assertEquals(false, ScopeLevelCalibration.offered(CameraMode.NO_SCOPE))
        assertEquals("scope level calibration: succeeded (remote): eyepiece at 44.5° to the scope, spread 0.8°",
            ScopeLevelCalibration.succeededLine("remote", 44.54, 0.8))
        assertEquals(true, "moved, spread 4.2° (limit 3°)" in ScopeLevelCalibration.failedLine("menu", "moved", 4.2))
        assertEquals(true, "hold still 3 s" in ScopeLevelCalibration.startedLine("the ⋯ menu (camera phone)"))
    }
}
