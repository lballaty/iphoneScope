// File: android/app/src/test/java/com/searchingfool/justscope/FieldPowerSaverTest.kt
// Description: Field power saver rules (FieldPowerSaver.kt, port of the iPhone's 3d966a3): the threshold list, when the
//              battery switches it on, how a manual switch is kept or dropped, the darkened screen only with a remote
//              watching, the remote's frame rate cap (at most 6 a second), and the remote page's commands for it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b11battery): the setting Off / Automatic / Always on, the Automatic rule (unplugged and at most 50 % or
//               Battery saver), the setting at start (earlier choices kept), the reason logged, the page's powerMode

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

    // ---- The setting (build 11): Off / Automatic (default) / Always on ----
    @Test fun automaticIsUnpluggedAndAtMostFiftyOrBatterySaver() {
        val t = r.AUTOMATIC_THRESHOLD
        assertEquals(50, t)
        val auto = FieldPowerMode.AUTOMATIC
        assertTrue("50 % unplugged", r.modeTurnsOn(auto, t, 50, systemSaver = false))
        assertFalse("51 % unplugged", r.modeTurnsOn(auto, t, 51, systemSaver = false))
        assertTrue("5 % unplugged", r.modeTurnsOn(auto, t, 5, systemSaver = false))
        assertTrue("Battery saver at 90 % unplugged", r.modeTurnsOn(auto, t, 90, systemSaver = true))
        assertFalse("charging at 20 %", r.modeTurnsOn(auto, t, null, systemSaver = false))
        assertFalse("charging with Battery saver", r.modeTurnsOn(auto, t, null, systemSaver = true))
        assertFalse("Off never, even at 5 % with Battery saver", r.modeTurnsOn(FieldPowerMode.OFF, t, 5, systemSaver = true))
        assertTrue("Always on, even charging", r.modeTurnsOn(FieldPowerMode.ALWAYS_ON, t, null, systemSaver = false))
    }

    @Test fun settingAtStartKeepsEarlierChoices() {
        assertEquals("never chose: Automatic 50 %", FieldPowerMode.AUTOMATIC to 50, r.launchSetting(null, null))
        assertEquals("Auto power saver at 20 % before", FieldPowerMode.AUTOMATIC to 20, r.launchSetting(null, 20))
        assertEquals("Auto power saver at Off before", FieldPowerMode.OFF to 50, r.launchSetting(null, 0))
        assertEquals("saved Always on wins", FieldPowerMode.ALWAYS_ON to 20, r.launchSetting("on", 20))
        assertEquals("saved Off", FieldPowerMode.OFF to 50, r.launchSetting("off", null))
        assertEquals("saved Automatic at 30 %", FieldPowerMode.AUTOMATIC to 30, r.launchSetting("automatic", 30))
        assertEquals("unknown saved value: the old rule", FieldPowerMode.AUTOMATIC to 50, r.launchSetting("bogus", null))
        for (m in FieldPowerMode.entries) assertEquals(m, FieldPowerMode.fromKey(m.key))
        assertNull(FieldPowerMode.fromKey("sometimes"))
    }

    @Test fun reasonNamesTheCauseAndTheBattery() {
        val a = r.reason(FieldPowerMode.AUTOMATIC, null, 50, 48, systemSaver = false)
        assertTrue(a, "Automatic" in a && "48 %" in a && "at or below 50 %" in a)
        val s = r.reason(FieldPowerMode.AUTOMATIC, null, 50, 80, systemSaver = true)
        assertTrue(s, "Battery saver" in s && "80 %" in s)
        assertTrue(r.reason(FieldPowerMode.AUTOMATIC, null, 50, null, systemSaver = false).contains("charging"))
        val h = r.reason(FieldPowerMode.AUTOMATIC, false, 50, 30, systemSaver = false)
        assertTrue(h, "by hand" in h && "30 %" in h)
    }

    /** A walk through Automatic with a switch by hand: as the iPhone's manualFieldPowerSaver. */
    @Test fun automaticWithASwitchByHand() {
        val t = r.AUTOMATIC_THRESHOLD
        fun auto(p: Int?) = r.modeTurnsOn(FieldPowerMode.AUTOMATIC, t, p, systemSaver = false)
        var manual: Boolean? = null
        assertFalse("70 % unplugged: off", r.enabled(manual, auto(70)))
        manual = r.manualAfterBattery(manual, auto(50))
        assertTrue("50 %: on by itself", r.enabled(manual, auto(50)))
        manual = r.manualAfterSwitch(false, auto(49))
        assertFalse("switched off by hand at 49 %: stays off", r.enabled(manual, auto(45)))
        manual = r.manualAfterBattery(manual, auto(null))
        assertNull("plugged in: the hand switch is dropped", manual)
        assertTrue("unplugged again at 40 %: on by itself", r.enabled(manual, auto(40)))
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
        assertEquals(RemoteCommand.Options(powerMode = FieldPowerMode.AUTOMATIC), RemoteCommand.parse("""{"cmd":"options","powerMode":"automatic"}"""))
        assertEquals(RemoteCommand.Options(powerMode = FieldPowerMode.ALWAYS_ON), RemoteCommand.parse("""{"cmd":"options","powerMode":"on"}"""))
        for (bad in listOf(""""powerThreshold":35""", """"powerThreshold":-10""", """"powerSaver":"yes"""", """"powerMode":"sometimes"""", """"powerMode":1""")) {
            val code = try { RemoteCommand.parse("""{"cmd":"options",$bad}"""); "accepted" } catch (e: CommandError) { e.code }
            assertEquals(bad, "BAD_VALUE", code)
        }
    }
}
