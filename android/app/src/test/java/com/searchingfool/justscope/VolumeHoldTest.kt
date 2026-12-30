//
// File: android/app/src/test/java/com/searchingfool/justscope/VolumeHoldTest.kt
// Description: JVM tests of the volume-up hold to lock (VolumeHold.kt, plan J6; the iPhone's VolumeHoldCheck checks the
//              same rules): clicker taps are the shutter, a 500 ms hold toggles the lock and its release does nothing
//              more, a late timer locks at release, the setting off or mounting leaves the press as before.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)
// Created: 2026-12-30
//

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VolumeHoldTest {
    @Test fun holdIsHalfASecond() = assertEquals(500L, VolumeHold.HOLD_MS)

    @Test fun armedOnlyWithTheSettingOnAndNotMounting() {
        assertTrue(VolumeHold.armsHold(enabled = true, mounting = false))
        assertFalse(VolumeHold.armsHold(enabled = false, mounting = false))
        assertFalse(VolumeHold.armsHold(enabled = true, mounting = true))
    }

    @Test fun clickerAndFingerPressesAreTheShutter() {
        for (ms in listOf(40L, 60L, 100L, 150L, 200L, 250L, 499L)) {
            assertEquals("$ms ms", VolumeHold.Release.SHUTTER, VolumeHold.release(ms, holdFired = false))
        }
    }

    @Test fun afterTheHoldTheReleaseDoesNothing() {
        assertEquals(VolumeHold.Release.NOTHING_HOLD_DONE, VolumeHold.release(900L, holdFired = true))
        assertEquals(VolumeHold.Release.NOTHING_HOLD_DONE, VolumeHold.release(450L, holdFired = true))
    }

    @Test fun lateTimerLocksAtRelease() {
        assertEquals(VolumeHold.Release.TOGGLE_LOCK_LATE, VolumeHold.release(500L, holdFired = false))
        assertEquals(VolumeHold.Release.TOGGLE_LOCK_LATE, VolumeHold.release(2000L, holdFired = false))
    }

    @Test fun toggle() {
        assertEquals(VolumeHold.Step.LOCK, VolumeHold.toggle(holdLockOn = false))
        assertEquals(VolumeHold.Step.UNLOCK, VolumeHold.toggle(holdLockOn = true))
    }

    /** Shoot → More… "Side buttons" row: Off / Photo / Photo + hold lock map onto the two settings and back. */
    @Test fun sideButtonsChoiceRoundTrips() {
        assertEquals(0, SideButtonsChoice.index(sideButtons = false, volumeHold = true))
        assertEquals(1, SideButtonsChoice.index(sideButtons = true, volumeHold = false))
        assertEquals(2, SideButtonsChoice.index(sideButtons = true, volumeHold = true))
        assertEquals(false to true, SideButtonsChoice.settings(0, volumeHoldNow = true))   // Off keeps the hold for later
        assertEquals(true to false, SideButtonsChoice.settings(1, volumeHoldNow = true))
        assertEquals(true to true, SideButtonsChoice.settings(2, volumeHoldNow = false))
        for (i in 0..2) {
            val (on, hold) = SideButtonsChoice.settings(i, volumeHoldNow = true)
            assertEquals(i, SideButtonsChoice.index(on, hold))
        }
    }

    @Test fun logLineMatchesTheIphone() =
        assertEquals("side button: volume up released after 123 ms [VOLUME_HOLD] – shutter", VolumeHold.logLine("released", 123L, "shutter"))
}
