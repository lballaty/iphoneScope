// File: android/app/src/test/java/com/searchingfool/justscope/FieldPowerSaverTest.kt
// Description: Field power saver rules (FieldPowerSaver.kt, port of the iPhone's 3d966a3): the threshold list, when the
//              battery switches it on, how a manual switch is kept or dropped, the darkened screen only with a remote
//              watching, the remote's frame rate cap (at most 6 a second), and the remote page's commands for it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FieldPowerSaverTest {
    private val r = FieldPowerRules

    @Test fun thresholdsAreTheIphones() = assertEquals(listOf(0, 10, 15, 20, 25, 30, 40, 50), r.THRESHOLDS)

    @Test fun batterySwitchesItOnOnlyUnpluggedAndAtOrBelowTheThreshold() {
        assertTrue(r.automatic(20, 20))
        assertTrue(r.automatic(20, 5))
        assertFalse(r.automatic(20, 21))
        assertFalse(r.automatic(20, null))   // charging or unknown
        assertFalse(r.automatic(0, 3))       // Off
    }

    /** A walk through the iPhone's state machine (manualFieldPowerSaver / automaticallySavesPower). */
    @Test fun manualSwitchAndBattery() {
        var manual: Boolean? = null
        // Threshold 20 %, battery 50 % unplugged: off. The person switches it on: kept.
        var auto = r.automatic(20, 50)
        manual = r.manualAfterSwitch(true, auto)
        assertTrue(r.enabled(manual, auto))
        // Switching it off again while the battery would not ask for it: back to automatic (null).
        manual = r.manualAfterSwitch(false, auto)
        assertNull(manual)
        assertFalse(r.enabled(manual, auto))
        // Battery drops to 18 %: automatic on.
        auto = r.automatic(20, 18)
        manual = r.manualAfterBattery(manual, auto)
        assertTrue(r.enabled(manual, auto))
        // The person switches it off below the threshold: kept off for now.
        manual = r.manualAfterSwitch(false, auto)
        assertEquals(false, manual)
        assertFalse(r.enabled(manual, auto))
        // Still low on the next reading: stays off.
        manual = r.manualAfterBattery(manual, r.automatic(20, 17))
        assertFalse(r.enabled(manual, r.automatic(20, 17)))
        // Plugged in (null): the manual "off" is dropped, so a later drop switches it on again.
        manual = r.manualAfterBattery(manual, r.automatic(20, null))
        assertNull(manual)
        assertTrue(r.enabled(manual, r.automatic(20, 15)))
    }

    @Test fun screenDarkOnlyWithARemoteWatching() {
        assertFalse(r.screenDark(screenOff = false, saverOn = true, remoteWatching = false))   // direct use: screen stays
        assertTrue(r.screenDark(screenOff = false, saverOn = true, remoteWatching = true))
        assertTrue(r.screenDark(screenOff = true, saverOn = false, remoteWatching = false))
        assertFalse(r.screenDark(screenOff = false, saverOn = false, remoteWatching = true))
    }

    @Test fun remoteAtMostSixFramesASecond() {
        assertEquals(RemoteFrames.INTERVAL_MS, r.remoteIntervalMs(RemoteFrames.INTERVAL_MS, false))
        val saving = r.remoteIntervalMs(RemoteFrames.INTERVAL_MS, true)
        assertTrue("$saving ms", 1000.0 / saving <= FieldPowerRules.REMOTE_MAX_FPS)
        assertTrue(1000.0 / saving > FieldPowerRules.REMOTE_MAX_FPS - 0.5)
    }

    @Test fun remotePageCommands() {
        assertEquals(RemoteCommand.Options(powerSaver = true), RemoteCommand.parse("""{"cmd":"options","powerSaver":true}"""))
        assertEquals(RemoteCommand.Options(powerThreshold = 25), RemoteCommand.parse("""{"cmd":"options","powerThreshold":25}"""))
        assertEquals(RemoteCommand.Options(powerThreshold = 0), RemoteCommand.parse("""{"cmd":"options","powerThreshold":0}"""))
        for (bad in listOf(""""powerThreshold":35""", """"powerThreshold":-10""", """"powerSaver":"yes"""")) {
            val code = try { RemoteCommand.parse("""{"cmd":"options",$bad}"""); "accepted" } catch (e: CommandError) { e.code }
            assertEquals(bad, "BAD_VALUE", code)
        }
    }
}
