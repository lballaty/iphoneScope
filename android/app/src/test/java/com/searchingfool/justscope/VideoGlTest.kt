// File: android/app/src/test/java/com/searchingfool/justscope/VideoGlTest.kt
// Description: Tests for the video GPU path's pure parts: frame accounting (frame rate, frames missed from gaps in
//              the camera times, the 15-slow-frames fallback to unadjusted frames, as on the iPhone), removing the
//              camera's rotation tag from the SurfaceTexture transform, the shader uniforms matching the live
//              view's, and the recordable sizes.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-video)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VideoGlTest {
    private val frameNs = 1_000_000_000L / 30

    @Test fun steadyThirtyFramesASecond() {
        val s = VideoFrameStats()
        for (i in 0 until 91) assertFalse(s.frame(5_000_000_000L + i * frameNs, 5.0, adjusted = true))
        assertEquals(91, s.rendered)
        assertEquals(0L, s.missed)
        assertEquals(30.0, s.fps, 0.05)
        assertEquals(0, s.slow)
        assertEquals(3.0, s.summary()["seconds"] as Double, 0.01)
    }

    @Test fun gapsCountAsMissedFrames() {
        val s = VideoFrameStats()
        var t = 0L
        s.frame(t, 1.0, true)
        t += frameNs; s.frame(t, 1.0, true)
        t += 3 * frameNs; s.frame(t, 1.0, true)        // 2 frames never came
        t += frameNs * 13 / 10; s.frame(t, 1.0, true)  // jitter, not a missed frame
        assertEquals(2L, s.missed)
        assertEquals(4, s.rendered)
    }

    @Test fun fifteenSlowFramesInARowFallBackToUnadjusted() {
        val s = VideoFrameStats()
        var t = 0L
        // 14 slow, then a fast one: the streak starts again.
        repeat(14) { assertFalse(s.frame(t, 40.0, true)); t += frameNs }
        assertFalse(s.frame(t, 10.0, true)); t += frameNs
        repeat(14) { assertFalse(s.frame(t, 40.0, true)); t += frameNs }
        assertTrue(s.adjustedNow)
        assertTrue(s.frame(t, 40.0, true)); t += frameNs
        assertFalse(s.adjustedNow)
        assertEquals(30, s.fellBackAtFrame)
        repeat(5) { s.frame(t, 2.0, s.adjustedNow); t += frameNs }
        assertEquals(5, s.unadjusted)
        assertEquals(29, s.slow)
        assertEquals(40.0, s.renderMsMax, 0.0)
    }

    // Column-major helpers.
    private val flipV = floatArrayOf(1f, 0f, 0f, 0f, 0f, -1f, 0f, 0f, 0f, 0f, 1f, 0f, 0f, 1f, 0f, 1f)
    private fun crop(sx: Float, sy: Float, tx: Float, ty: Float) = floatArrayOf(sx, 0f, 0f, 0f, 0f, sy, 0f, 0f, 0f, 0f, 1f, 0f, tx, ty, 0f, 1f)
    private val rot90 = floatArrayOf(0f, 1f, 0f, 0f, -1f, 0f, 0f, 0f, 0f, 0f, 1f, 0f, 1f, 0f, 0f, 1f)
    private fun pow(m: FloatArray, k: Int): FloatArray {
        var r = floatArrayOf(1f, 0f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 0f, 1f)
        repeat(k) { r = VideoGlMath.multiply(r, m) }
        return r
    }

    @Test fun cameraRotationTagIsRemoved() {
        val base = VideoGlMath.multiply(flipV, crop(0.99f, 0.98f, 0.005f, 0.01f))
        for (k in 0..3) {
            val tagged = VideoGlMath.multiply(base, pow(rot90, k))
            val (m, steps) = VideoGlMath.withoutRotation(tagged)
            assertEquals("rotation $k", (4 - k) % 4, steps)
            for (i in 0 until 16) assertEquals("rotation $k entry $i", base[i], m[i], 1e-5f)
        }
        // The rotation step itself: (s, t) → (1 − t, s), as GLConsumer's mtxRot90.
        val (x, y) = VideoGlMath.apply(rot90, 0.2f, 0.7f)
        assertEquals(0.3f, x, 1e-6f); assertEquals(0.2f, y, 1e-6f)
    }

    @Test fun mirroredTransformIsLeftAlone() {
        val mirrored = VideoGlMath.multiply(flipV, crop(-1f, 1f, 1f, 0f))
        val (m, steps) = VideoGlMath.withoutRotation(mirrored)
        assertNull(steps)
        for (i in 0 until 16) assertEquals(mirrored[i], m[i], 0f)
    }

    @Test fun uniformsMatchTheLiveViewAndPhotos() {
        val a = Adjustments(haze = 2, detail = 5, contrast = -2, shadows = 4, highlights = 6)
        val u = VideoGlMath.uniforms(a, 0.1f)
        assertEquals(PictureAdjust.hazeOffset(a, 0.1f), u["hazeOffset"]!!, 0f)
        assertEquals(0.1f, u["hazeOffset"]!!, 1e-6f)
        assertEquals(1.2f, u["hazeSat"]!!, 1e-6f)
        assertEquals(0.4f, u["shadows"]!!, 1e-6f)
        assertEquals(0.6f, u["highlights"]!!, 1e-6f)
        assertEquals(0.84f, u["contrast"]!!, 1e-6f)
        assertEquals(PictureAdjust.detailAmount(a), u["amount"]!!, 0f)
        assertEquals(PictureAdjust.detailThreshold(a), u["threshold"]!!, 0f)
    }

    @Test fun recordableSizesAreThoseBothTake() {
        val rec = listOf(1920 to 1440, 1920 to 1080, 1280 to 720)
        assertEquals(listOf(1920 to 1080, 1280 to 720), VideoSize.recordable(rec, listOf(1920 to 1080, 1280 to 720, 640 to 480)))
        assertEquals(rec, VideoSize.recordable(rec, emptyList()))
    }
}
