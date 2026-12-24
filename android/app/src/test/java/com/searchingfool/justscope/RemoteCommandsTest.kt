// File: android/app/src/test/java/com/searchingfool/justscope/RemoteCommandsTest.kt
// Description: Tests the browser remote's commands: each one parses to the right RemoteCommand, and anything else is
//              refused with a code (unknown names, wrong types, numbers out of range or not finite, choices not
//              offered on the phone). Also the click mapping: whole picture, app zoom and the 4x loupe area, back to
//              the upright picture that tap focus takes.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.fail
import org.junit.Test

class RemoteCommandsTest {
    private fun refused(json: String): String = try {
        RemoteCommand.parse(json); fail("expected a refusal for $json"); ""
    } catch (e: CommandError) { e.code }

    @Test fun parsesEveryCommand() {
        assertEquals(RemoteCommand.Shutter(null), RemoteCommand.parse("""{"cmd":"shutter"}"""))
        assertEquals(RemoteCommand.Shutter(true), RemoteCommand.parse("""{"cmd":"shutter","expectRunning":true}"""))
        assertEquals(RemoteCommand.CancelTimer, RemoteCommand.parse("""{"cmd":"cancelTimer"}"""))
        assertEquals(RemoteCommand.Mode(ShootMode.LUCKY), RemoteCommand.parse("""{"cmd":"mode","value":"LUCKY"}"""))
        assertEquals(RemoteCommand.Timer(CameraSettings.STEADY), RemoteCommand.parse("""{"cmd":"timer","value":-1}"""))
        assertEquals(RemoteCommand.Timer(5), RemoteCommand.parse("""{"cmd":"timer","value":5}"""))
        assertEquals(RemoteCommand.Zoom(2.5f), RemoteCommand.parse("""{"cmd":"zoom","value":2.5}"""))
        assertEquals(RemoteCommand.FocusStep(-1), RemoteCommand.parse("""{"cmd":"focusStep","value":-1}"""))
        assertEquals(RemoteCommand.FocusInfinity, RemoteCommand.parse("""{"cmd":"focusInfinity"}"""))
        assertEquals(RemoteCommand.FocusPosition(0.25f), RemoteCommand.parse("""{"cmd":"focusPosition","value":0.25}"""))
        assertEquals(RemoteCommand.AfCentre, RemoteCommand.parse("""{"cmd":"afCentre"}"""))
        assertEquals(RemoteCommand.AllAuto, RemoteCommand.parse("""{"cmd":"allAuto"}"""))
        assertEquals(RemoteCommand.Unlock, RemoteCommand.parse("""{"cmd":"unlock"}"""))
        assertEquals(RemoteCommand.Tap(0.1f, 0.9f, FrameRegion.FULL), RemoteCommand.parse("""{"cmd":"tap","x":0.1,"y":0.9}"""))
        assertEquals(RemoteCommand.Tap(0.5f, 0.5f, FrameRegion(0.25f, 0.25f, 0.5f, 0.5f)),
            RemoteCommand.parse("""{"cmd":"tap","x":0.5,"y":0.5,"region":[0.25,0.25,0.5,0.5]}"""))
        assertEquals(RemoteCommand.Ev(-3), RemoteCommand.parse("""{"cmd":"ev","value":-3}"""))
        assertEquals(RemoteCommand.AeLock(true), RemoteCommand.parse("""{"cmd":"aeLock","value":true}"""))
        assertEquals(RemoteCommand.WbLock(false), RemoteCommand.parse("""{"cmd":"wbLock","value":false}"""))
        assertEquals(RemoteCommand.RepeatRun(true), RemoteCommand.parse("""{"cmd":"repeat","start":true}"""))
        assertEquals(RemoteCommand.RepeatSettings(every = 30, shots = null, minutes = 60, battery = 20, timelapse = true, trails = null, on = null),
            RemoteCommand.parse("""{"cmd":"repeatSettings","every":30,"minutes":60,"battery":20,"timelapse":true}"""))
        assertEquals(RemoteCommand.Trigger(TriggerSensitivity.HIGH), RemoteCommand.parse("""{"cmd":"trigger","value":"HIGH"}"""))
        assertEquals(RemoteCommand.Armed(true), RemoteCommand.parse("""{"cmd":"armed","value":true}"""))
        assertEquals(RemoteCommand.Loupe(true, 0.2f, 0.7f), RemoteCommand.parse("""{"cmd":"loupe","on":true,"x":0.2,"y":0.7}"""))
        assertEquals(RemoteCommand.Loupe(false, 0.5f, 0.5f), RemoteCommand.parse("""{"cmd":"loupe","on":false}"""))
    }

    @Test fun refusesAnythingElse() {
        assertEquals("BAD_JSON", refused("not json"))
        assertEquals("BAD_JSON", refused("[1,2]"))
        assertEquals("NO_COMMAND", refused("{}"))
        assertEquals("UNKNOWN_COMMAND", refused("""{"cmd":"deleteAllPhotos"}"""))
        assertEquals("UNKNOWN_COMMAND", refused("""{"cmd":"setups"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"zoom","value":"2"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"zoom","value":0.5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"zoom","value":1e9}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"zoom"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"timer","value":10}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"timer","value":2.5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"mode","value":"single"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"mode","value":3}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"focusStep","value":5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"focusPosition","value":1.5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"tap","x":1.2,"y":0.5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"tap","x":0.5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"tap","x":0.5,"y":0.5,"region":[0,0,1]}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"tap","x":0.5,"y":0.5,"region":[0.5,0,0.5,1]}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"tap","x":0.5,"y":0.5,"region":[0,0,2,1]}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"aeLock","value":"yes"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"repeat"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"repeatSettings","every":7}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"repeatSettings","battery":15}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"repeatSettings","shots":50}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"trigger","value":"EXTREME"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"ev","value":1000}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"loupe","on":true,"x":-0.1}"""))
    }

    // ---- click mapping ----

    private fun near(e: Pair<Float, Float>, a: Pair<Float, Float>) {
        assertEquals(e.first, a.first, 1e-5f); assertEquals(e.second, a.second, 1e-5f)
    }

    @Test fun wholePictureMapsOneToOne() {
        val r = RemoteGeometry.frameRegion(1f, false, 0.9f, 0.9f)
        assertEquals(FrameRegion.FULL, r)
        near(0.3f to 0.8f, RemoteGeometry.toPicture(0.3f, 0.8f, r))
    }

    @Test fun loupeShowsAQuarterEachWayKeptInside() {
        val r = RemoteGeometry.frameRegion(1f, true, 0.5f, 0.5f)
        assertEquals(FrameRegion(0.375f, 0.375f, 0.625f, 0.625f), r)
        near(0.5f to 0.5f, RemoteGeometry.toPicture(0.5f, 0.5f, r))
        near(0.375f to 0.625f, RemoteGeometry.toPicture(0f, 1f, r))
        // Near a corner the area stops at the edge.
        val c = RemoteGeometry.frameRegion(1f, true, 0.02f, 0.99f)
        assertEquals(0f, c.x0, 1e-6f); assertEquals(0.25f, c.x1, 1e-6f)
        assertEquals(0.75f, c.y0, 1e-6f); assertEquals(1f, c.y1, 1e-6f)
        near(0f to 1f, RemoteGeometry.toPicture(0f, 1f, c))
    }

    @Test fun appZoomCropsTheCentre() {
        val r = RemoteGeometry.frameRegion(2f, false, 0.1f, 0.1f)
        assertEquals(FrameRegion(0.25f, 0.25f, 0.75f, 0.75f), r)
        near(0.25f to 0.75f, RemoteGeometry.toPicture(0f, 1f, r))
        // App zoom and loupe together: 8x.
        val l = RemoteGeometry.frameRegion(2f, true, 0.5f, 0.5f)
        assertEquals(0.125f, l.w, 1e-6f)
    }

    @Test fun clicksOutsideAreClamped() {
        near(1f to 0f, RemoteGeometry.toPicture(1.5f, -0.2f, FrameRegion.FULL))
    }
}
