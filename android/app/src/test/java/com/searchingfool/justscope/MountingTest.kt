// File: android/app/src/test/java/com/searchingfool/justscope/MountingTest.kt
// Description: Mounting mode's rules (Mounting.kt; the iPhone's MountingModeCheck ported): the state machine, the
//              settings it sets and the restore comparison with its tolerances, the remote command decisions (captures
//              blocked, camera changes refused, views allowed), the capture sources and paths named in the log, the
//              log lines with their codes, the ignored-touch counter (one line per 5 s) and the setMounting command.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MountingTest {
    private val user = MountingSettings(zoom = 2.5f, focusManual = true, focusDiopters = 0.8f, exposureManual = true,
        iso = 400, exposureNs = 4_000_000L, aeLocked = false, evIndex = 0)

    @Test fun machineTurnsOnOnceAndOffOnce() {
        val m = MountingMachine()
        assertEquals(MountingMachine.Transition.Entered, m.turnOn("camera phone", user, 1_000))
        assertEquals(MountingMachine.Transition.AlreadyOn("camera phone"), m.turnOn("remote: Edge", null, 2_000))
        assertEquals(user, m.saved)   // a second "on" does not replace what was saved
        val off = m.turnOff(31_000)
        assertEquals(MountingMachine.Transition.Left(user, 30.0), off)
        assertFalse(m.isOn)
        assertNull(m.saved)
        assertEquals(MountingMachine.Transition.NotOn, m.turnOff(32_000))
    }

    @Test fun mountedIsZoomOneFocusInfinityAutoExposureEvZero() {
        val m = user.copy(aeLocked = true, evIndex = 3, exposureManual = false).mounted()
        assertEquals(1f, m.zoom)
        assertTrue(m.focusManual)
        assertEquals(0f, m.focusDiopters)   // Camera2 LENS_FOCUS_DISTANCE 0 = infinity
        assertFalse(m.exposureManual)
        assertFalse(m.aeLocked)
        assertEquals(0, m.evIndex)
    }

    @Test fun settingsRoundTripThroughCameraSettings() {
        val s = user.applyTo(CameraSettings())
        assertEquals(FocusMode.MANUAL, s.focusMode)
        assertEquals(ExposureMode.MANUAL, s.exposureMode)
        assertEquals(user, MountingSettings.of(s))
        // Everything else in the settings stays as it was.
        val other = CameraSettings(peaking = true, grid = true)
        val applied = user.applyTo(other)
        assertTrue(applied.peaking && applied.grid)
    }

    @Test fun restoreCheckPassesWithinTolerances() {
        val close = user.copy(zoom = 2.505f, focusDiopters = 0.81f, exposureNs = 4_050_000L, iso = 401)
        assertEquals(emptyList<String>(), MountingSettings.differences(user, close))
        val (line, ok) = MountingLog.restoreCheck(user, close)
        assertTrue(ok)
        assertTrue(line.startsWith("mounting: restore SELF-CHECK PASS [MOUNTING_RESTORE_CHECK]"))
    }

    @Test fun restoreCheckNamesEachDifference() {
        val wrong = user.copy(zoom = 1f, focusDiopters = 0f, exposureNs = 8_000_000L, iso = 800, evIndex = 2)
        val d = MountingSettings.differences(user, wrong)
        assertEquals(5, d.size)
        assertTrue(d[0].startsWith("zoom 1.00× (saved 2.50×)"))
        assertTrue(d[1].startsWith("focus 0.00 D (saved 0.80 D)"))
        assertTrue(d.any { it.startsWith("ISO 800 (saved 400)") })
        assertTrue(d.any { it == "EV step +2 (saved +0)" })
        val (line, ok) = MountingLog.restoreCheck(user, wrong)
        assertFalse(ok)
        assertTrue(line.contains("SELF-CHECK FAIL [MOUNTING_RESTORE_CHECK]"))
        // Mode changes are named, not compared by value.
        assertEquals(listOf("focus auto (saved: manual at 0.80 D)", "exposure auto (saved: manual)"),
            MountingSettings.differences(user, user.copy(focusManual = false, exposureManual = false)))
        val auto = user.copy(exposureManual = false, aeLocked = true)
        assertEquals(listOf("exposure not locked (saved locked)"), MountingSettings.differences(auto, auto.copy(aeLocked = false)))
    }

    @Test fun capturesAreBlockedCameraChangesRefusedViewsAllowed() {
        fun d(json: String) = MountingRules.decide(RemoteCommand.parse(json))
        assertEquals(MountingDecision.CAPTURE, d("""{"cmd":"shutter"}"""))
        assertEquals(MountingDecision.CAPTURE, d("""{"cmd":"repeat","start":true}"""))
        assertEquals(MountingDecision.ALLOW, d("""{"cmd":"repeat","start":false}"""))
        for (j in listOf("""{"cmd":"zoom","value":2}""", """{"cmd":"focusInfinity"}""", """{"cmd":"focusPosition","value":0.5}""",
            """{"cmd":"tap","x":0.5,"y":0.5}""", """{"cmd":"ev","value":1}""", """{"cmd":"aeLock","value":true}""",
            """{"cmd":"mode","value":"VIDEO"}""", """{"cmd":"fitZoomToEyepiece"}""", """{"cmd":"config","name":"Moon"}""",
            """{"cmd":"hold","value":"zoom_1x"}""", """{"cmd":"options","tapMode":"FOCUS"}""", """{"cmd":"picture","haze":1}""",
            """{"cmd":"unlock"}""", """{"cmd":"allAuto"}""", """{"cmd":"shootOptions","raw":true}""")) {
            assertEquals(j, MountingDecision.REFUSE, d(j))
        }
        for (j in listOf("""{"cmd":"setMounting","value":false}""", """{"cmd":"loupe","on":true}""",
            """{"cmd":"options","nightMode":true,"peaking":true}""", """{"cmd":"picture","enhanced":false}""",
            """{"cmd":"theme","id":"night"}""", """{"cmd":"hold","value":"more"}""", """{"cmd":"cancelTimer"}""")) {
            assertEquals(j, MountingDecision.ALLOW, d(j))
        }
    }

    @Test fun setMountingCommandParses() {
        assertEquals(RemoteCommand.SetMounting(true), RemoteCommand.parse("""{"cmd":"setMounting","value":true}"""))
        assertEquals("setMounting", RemoteCommand.SetMounting(false).logName())
        try { RemoteCommand.parse("""{"cmd":"setMounting","value":"yes"}"""); throw AssertionError("accepted") }
        catch (e: CommandError) { assertEquals("BAD_VALUE", e.code) }
    }

    @Test fun sourcesAndPathsAreNamed() {
        assertEquals(CaptureSource.ON_SCREEN_SHUTTER, CaptureSource.of("button"))
        assertEquals(CaptureSource.SIDE_BUTTON, CaptureSource.of("volume"))
        assertEquals(CaptureSource.CLICKER, CaptureSource.of("key:enter"))
        assertEquals(CaptureSource.REMOTE, CaptureSource.of("remote: Edge on PC"))
        assertEquals(CaptureSource.OTHER, CaptureSource.of("something new"))
        assertEquals(MountingPath.SideButton, MountingPath.ofShutterSource("volume"))
        assertEquals(MountingPath.ClickerKey, MountingPath.ofShutterSource("key:space"))
        assertEquals(MountingPath.Shutter, MountingPath.ofShutterSource("button"))
        assertEquals("capture BURST (Repeat shot)", MountingPath.Capture("BURST", "Repeat shot").name)
        assertEquals("mounting: capture BLOCKED [MOUNTING_CAPTURE_BLOCKED] path=side button source=side button (volume)",
            MountingLog.blocked(MountingPath.SideButton, CaptureSource.SIDE_BUTTON))
        assertEquals("mounting: capture BLOCKED [MOUNTING_CAPTURE_BLOCKED] path=command shutter source=remote (x)",
            MountingLog.blocked(MountingPath.Command("shutter"), CaptureSource.REMOTE, "x"))
    }

    @Test fun logLinesCarryTheirCodes() {
        assertEquals("mounting: ON [MOUNTING_ON] (asked by camera phone); shutter off, every capture blocked", MountingLog.on("camera phone"))
        assertEquals("mounting: OFF [MOUNTING_OFF] (asked by remote: Edge) after 42 s; shutter on again", MountingLog.off("remote: Edge", 42.2))
        assertTrue(MountingLog.alreadyOn("a", "b").contains("[MOUNTING_ALREADY_ON]"))
        assertTrue(MountingLog.notOn("a").contains("[MOUNTING_NOT_ON]"))
        assertTrue(MountingLog.saved(user).contains("[MOUNTING_SAVED]: zoom 2.50×, focus manual at 0.80 D, exposure manual"))
        assertTrue(MountingLog.set(user.mounted()).endsWith("zoom 1.00×, focus manual at 0.00 D, exposure auto, EV step +0"))
        assertTrue(MountingLog.refused("zoom", "remote: Edge").contains("[MOUNTING_COMMAND_REFUSED] zoom"))
        assertEquals("mounting: Done released after 0.4 s [MOUNTING_DONE_SHORT] – not left (hold 1.5 s)", MountingLog.doneShort(0.4))
    }

    @Test fun ignoredTouchesAreCountedOneLineEveryFiveSeconds() {
        val t = MountingTouches()
        assertEquals(0L, t.ignored("tap", 100_000))   // the first line may come at once
        assertEquals("mounting: touches ignored [MOUNTING_TOUCH_IGNORED]: 1 tap", t.flush(null, 100_000))
        assertEquals(4_000L, t.ignored("tap", 101_000))
        t.ignored("swipe", 101_500); t.ignored("tap", 102_000); t.ignored("pinch", 102_500)
        assertEquals("mounting: touches ignored [MOUNTING_TOUCH_IGNORED]: 1 pinch, 1 swipe, 2 taps (screen closed)",
            t.flush("screen closed", 105_000))
        assertNull(t.flush(null, 106_000))
        assertEquals(1_500L, MountingTouches.DONE_HOLD_MS)
    }
}
