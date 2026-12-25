// File: android/app/src/test/java/com/searchingfool/justscope/ShootModesTest.kt
// Description: Unit tests for the shooting-mode helpers: burst settings limits and "keep all", sharpness that
//              ranks a sharp frame above a blurred one, burst ranking that prefers still frames, and the
//              "Moved during the shot" verdict.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShootModesTest {
    @Test fun burstSettings() {
        assertEquals(BurstSettings(10, 3), BurstSettings().clamped())
        assertEquals(BurstSettings(30, 10), BurstSettings(99, 50).clamped())
        assertEquals(BurstSettings(5, 5), BurstSettings(2, 8).clamped())
        assertTrue(BurstSettings(10, BurstSettings.KEEP_ALL).keepsAll)
        assertEquals(10, BurstSettings(10, BurstSettings.KEEP_ALL).saved)
    }

    @Test fun sharpBeatsBlurred() {
        val w = 32; val h = 32
        val sharp = IntArray(w * h) { if ((it % w) / 4 % 2 == 0) 40 else 200 }
        val blurred = IntArray(w * h) { 40 + 160 * (it % w) / w }
        assertTrue(Sharpness.laplacianVariance(sharp, w, h) > 10 * Sharpness.laplacianVariance(blurred, w, h) + 1)
    }

    @Test fun rankingPrefersStillAndSharp() {
        val frames = listOf(
            BurstFrame(0, 100.0, 0f),
            BurstFrame(1, 120.0, 0.2f),   // sharpest number, but taken while moving
            BurstFrame(2, 90.0, 0f),
            BurstFrame(3, 10.0, 0f),
        )
        assertEquals(listOf(0, 2), BurstRanking.keep(frames, BurstSettings(4, 2)))
        assertEquals(4, BurstRanking.keep(frames, BurstSettings(4, BurstSettings.KEEP_ALL)).size)
    }

    @Test fun videoSizePrefersFourByThreeUpTo1920() {
        val sizes = listOf(3840 to 2160, 1920 to 1440, 1920 to 1080, 1280 to 960, 640 to 480)
        assertEquals(1920 to 1440, VideoSize.choose(sizes))
        assertEquals(1920 to 1080, VideoSize.choose(listOf(3840 to 2160, 1920 to 1080, 1280 to 720)))
        assertEquals(1280 to 960, VideoSize.choose(listOf(1280 to 960, 640 to 480)))
    }

    @Test fun rawOrientation() {
        assertEquals(android.media.ExifInterface.ORIENTATION_ROTATE_90, RawSaver.exifOrientation(90))
        assertEquals(android.media.ExifInterface.ORIENTATION_NORMAL, RawSaver.exifOrientation(0))
    }

    @Test fun movedDuringShot() {
        assertFalse(MovedDuringShot.moved(0.002f, 4000f, 1 / 500f))
        assertTrue(MovedDuringShot.moved(0.1f, 4000f, 1 / 30f))
    }
}
