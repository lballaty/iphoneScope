// File: android/app/src/test/java/com/searchingfool/justscope/PowerSaverPolicyTest.kt
// Description: Field power saver's stronger settings (PowerSaverPolicy.kt): the iPhone's PowerSaverPolicyCheck ported
//              (15 fps idle, full rate for shots and recording, motion at half rate, dimming 60 % with a 25 % floor and
//              never brighter, the log line), plus Android's choice of frame-rate range, manual-exposure frame duration,
//              motion fade per reading and the brightness setting's scale.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PowerSaverPolicyTest {
    private val pixelRanges = listOf(15 to 15, 7 to 15, 15 to 24, 24 to 24, 7 to 30, 30 to 30)

    @Test fun cameraRunsAt15WhileIdleOnly() {
        assertFalse("saver off: full rate", PowerSaverPolicy.idleCap(saver = false, busy = false))
        assertTrue("saver on, idle: capped", PowerSaverPolicy.idleCap(saver = true, busy = false))
        assertFalse("saver on, a shot or recording: full rate", PowerSaverPolicy.idleCap(saver = true, busy = true))
        assertEquals(7 to 15, PowerSaverPolicy.cameraFpsRange(pixelRanges, capped = true))
        assertNull(PowerSaverPolicy.cameraFpsRange(pixelRanges, capped = false))
        assertEquals("only faster ranges offered: no cap", null, PowerSaverPolicy.cameraFpsRange(listOf(24 to 30, 30 to 30), capped = true))
        assertEquals("a slower top is used when 15 is not offered", 5 to 12, PowerSaverPolicy.cameraFpsRange(listOf(5 to 12, 30 to 30), true))
    }

    @Test fun manualExposureFrameDuration() {
        assertEquals(66_666_666L, PowerSaverPolicy.frameDurationNs(10_000_000L, 33_333_333L, capped = true))
        assertEquals("a long exposure keeps its own", 500_000_000L, PowerSaverPolicy.frameDurationNs(500_000_000L, 500_000_000L, true))
        assertEquals(33_333_333L, PowerSaverPolicy.frameDurationNs(10_000_000L, 33_333_333L, capped = false))
    }

    @Test fun motionAtHalfRateFadesTheSameOverTime() {
        assertEquals(50, PowerSaverPolicy.motionHz(false))
        assertEquals(25, PowerSaverPolicy.motionHz(true))
        assertEquals(0.85f, PowerSaverPolicy.motionDecay(50), 1e-6f)
        assertEquals(0.7225f, PowerSaverPolicy.motionDecay(25), 1e-5f)
    }

    @Test fun screenDimming() {
        assertEquals(0.6f, PowerSaverPolicy.dimmedBrightness(1f), 1e-6f)
        assertEquals("not below 25 %", 0.25f, PowerSaverPolicy.dimmedBrightness(0.3f), 1e-6f)
        assertEquals("never brighter than the person had it", 0.1f, PowerSaverPolicy.dimmedBrightness(0.1f), 1e-6f)
        assertEquals(1f, PowerSaverPolicy.userBrightness(255), 1e-6f)
        assertEquals(0.5f, PowerSaverPolicy.userBrightness(2048, 4096), 1e-6f)
    }

    @Test fun logLineNamesWhatItDoes() {
        assertTrue(PowerSaverPolicy.summary(true).contains("camera 15 fps while idle"))
        assertTrue(PowerSaverPolicy.summary(true).contains("screen dimmed to 60 %"))
        assertEquals("off", PowerSaverPolicy.summary(false))
    }
}
