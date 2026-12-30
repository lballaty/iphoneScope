// File: android/app/src/test/java/com/searchingfool/justscope/RemoteCommandsTest.kt
// Description: Tests the browser remote's commands: each one parses to the right RemoteCommand, and anything else is
//              refused with a code (unknown names, wrong types, numbers out of range or not finite, choices not
//              offered on the phone). Round 2: manual exposure, white balance, picture adjustments, Setups by name
//              (names never in toString), Shoot More…, screen and tap options, free Repeat values. Also the click mapping: whole picture, app zoom and the 4x loupe area, back to
//              the upright picture that tap focus takes.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter hold's presets from the page
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): videoSettings (whole value, strict checks, microphone id kept out of the log) and photoVideo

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
        // The frame the page showed at the click (seen-frame photo); a bad value is dropped, the shutter still goes.
        assertEquals(RemoteCommand.Shutter(false, 42L, 130L),
            RemoteCommand.parse("""{"cmd":"shutter","expectRunning":false,"seenSeq":42,"shownForMs":130}"""))
        assertEquals(RemoteCommand.Shutter(null, null, null), RemoteCommand.parse("""{"cmd":"shutter","seenSeq":0,"shownForMs":-5}"""))
        assertEquals(RemoteCommand.Shutter(null, null, null), RemoteCommand.parse("""{"cmd":"shutter","seenSeq":"x","shownForMs":1.5}"""))
        assertEquals(RemoteCommand.CancelTimer, RemoteCommand.parse("""{"cmd":"cancelTimer"}"""))
        assertEquals(RemoteCommand.Mode(ShootMode.LUCKY), RemoteCommand.parse("""{"cmd":"mode","value":"LUCKY"}"""))
        assertEquals(RemoteCommand.Timer(CameraSettings.STEADY), RemoteCommand.parse("""{"cmd":"timer","value":-1}"""))
        assertEquals(RemoteCommand.Timer(5), RemoteCommand.parse("""{"cmd":"timer","value":5}"""))
        assertEquals(RemoteCommand.Zoom(2.5f), RemoteCommand.parse("""{"cmd":"zoom","value":2.5}"""))
        assertEquals(RemoteCommand.FocusStep(-1), RemoteCommand.parse("""{"cmd":"focusStep","value":-1}"""))
        assertEquals(RemoteCommand.FocusInfinity, RemoteCommand.parse("""{"cmd":"focusInfinity"}"""))
        assertEquals(RemoteCommand.FocusPosition(0.25f), RemoteCommand.parse("""{"cmd":"focusPosition","value":0.25}"""))
        assertEquals(RemoteCommand.AfCentre, RemoteCommand.parse("""{"cmd":"afCentre"}"""))
        // The iPhone's command name for Fit to eyepiece.
        assertEquals(RemoteCommand.FitZoomToEyepiece, RemoteCommand.parse("""{"cmd":"fitZoomToEyepiece"}"""))
        assertEquals("fitZoomToEyepiece", RemoteCommand.FitZoomToEyepiece.logName())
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
        // 0.5 is No scope's ultra wide (E23); below the 0.1 floor is refused.
        assertEquals(RemoteCommand.Zoom(0.5f), RemoteCommand.parse("""{"cmd":"zoom","value":0.5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"zoom","value":0.05}"""))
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
        assertEquals("BAD_VALUE", refused("""{"cmd":"repeatSettings","battery":15}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"trigger","value":"EXTREME"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"ev","value":1000}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"loupe","on":true,"x":-0.1}"""))
    }

    // ---- round 2 ----

    @Test fun repeatTakesFreeValuesWithinThePhonesRanges() {
        assertEquals(RemoteCommand.RepeatSettings(every = 7, shots = 50, minutes = 45, battery = null, timelapse = null, trails = null),
            RemoteCommand.parse("""{"cmd":"repeatSettings","every":7,"shots":50,"minutes":45}"""))
        assertEquals(RemoteCommand.RepeatSettings(every = 3600, shots = 9999, minutes = 1440, battery = null, timelapse = null, trails = null),
            RemoteCommand.parse("""{"cmd":"repeatSettings","every":3600,"shots":9999,"minutes":1440}"""))
        assertEquals(RemoteCommand.RepeatSettings(every = 1, shots = 0, minutes = 0, battery = null, timelapse = null, trails = null),
            RemoteCommand.parse("""{"cmd":"repeatSettings","every":1,"shots":0,"minutes":0}"""))
        assertEquals(RemoteCommand.RepeatSettings(null, null, null, null, null, null, fps = 30),
            RemoteCommand.parse("""{"cmd":"repeatSettings","fps":30}"""))
        for (bad in listOf(""""every":0""", """"every":3601""", """"every":2.5""", """"shots":-1""", """"shots":10000""",
                """"minutes":1441""", """"minutes":-5""", """"fps":24""", """"fps":"15"""")) {
            assertEquals(bad, "BAD_VALUE", refused("""{"cmd":"repeatSettings",$bad}"""))
        }
    }

    @Test fun manualExposure() {
        assertEquals(RemoteCommand.Exposure(ExposureMode.MANUAL), RemoteCommand.parse("""{"cmd":"exposureMode","value":"MANUAL"}"""))
        assertEquals(RemoteCommand.Exposure(ExposureMode.AUTO), RemoteCommand.parse("""{"cmd":"exposureMode","value":"AUTO"}"""))
        assertEquals(RemoteCommand.Iso(800), RemoteCommand.parse("""{"cmd":"iso","value":800}"""))
        assertEquals(RemoteCommand.ExposureTime(4_000_000L), RemoteCommand.parse("""{"cmd":"exposureTime","value":4000000}"""))
        assertEquals(RemoteCommand.ExposureTime(30_000_000_000L), RemoteCommand.parse("""{"cmd":"exposureTime","value":30000000000}"""))
        for (ns in CameraSettings.SLOWEST_CHOICES) assertEquals(RemoteCommand.Slowest(ns), RemoteCommand.parse("""{"cmd":"slowest","value":$ns}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"exposureMode","value":"manual"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"exposureMode","value":"SHUTTER"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"iso","value":0}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"iso","value":2000000}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"iso","value":100.5}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"iso"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"exposureTime","value":0}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"exposureTime","value":200000000000}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"exposureTime","value":"1/250"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"slowest","value":3000000}"""))
    }

    @Test fun whiteBalance() {
        assertEquals(RemoteCommand.WbMode(RemoteCommand.WbChoice.AUTO), RemoteCommand.parse("""{"cmd":"wbMode","value":"AUTO"}"""))
        assertEquals(RemoteCommand.WbMode(RemoteCommand.WbChoice.LOCK), RemoteCommand.parse("""{"cmd":"wbMode","value":"LOCK"}"""))
        assertEquals(RemoteCommand.WbMode(RemoteCommand.WbChoice.MANUAL), RemoteCommand.parse("""{"cmd":"wbMode","value":"MANUAL"}"""))
        assertEquals(RemoteCommand.WbTemp(5500), RemoteCommand.parse("""{"cmd":"wbTemp","value":5500}"""))
        // The phone's 50 K steps.
        assertEquals(RemoteCommand.WbTemp(5550), RemoteCommand.parse("""{"cmd":"wbTemp","value":5537}"""))
        assertEquals(RemoteCommand.WbTemp(WhiteBalance.KELVIN_MIN), RemoteCommand.parse("""{"cmd":"wbTemp","value":${WhiteBalance.KELVIN_MIN}}"""))
        assertEquals(RemoteCommand.WbTemp(WhiteBalance.KELVIN_MAX), RemoteCommand.parse("""{"cmd":"wbTemp","value":${WhiteBalance.KELVIN_MAX}}"""))
        assertEquals(RemoteCommand.WbTint(-WhiteBalance.TINT_RANGE), RemoteCommand.parse("""{"cmd":"wbTint","value":-${WhiteBalance.TINT_RANGE}}"""))
        assertEquals(RemoteCommand.WbTint(12), RemoteCommand.parse("""{"cmd":"wbTint","value":12}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"wbMode","value":"DAYLIGHT"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"wbTemp","value":${WhiteBalance.KELVIN_MIN - 1}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"wbTemp","value":${WhiteBalance.KELVIN_MAX + 1}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"wbTint","value":${WhiteBalance.TINT_RANGE + 1}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"wbTint","value":1.5}"""))
    }

    @Test fun pictureAdjustments() {
        assertEquals(RemoteCommand.Picture(haze = 2), RemoteCommand.parse("""{"cmd":"picture","haze":2}"""))
        assertEquals(RemoteCommand.Picture(detail = 10, edge = 0, contrast = -5, shadows = 10, highlights = 0, enhanced = false),
            RemoteCommand.parse("""{"cmd":"picture","detail":10,"edge":0,"contrast":-5,"shadows":10,"highlights":0,"enhanced":false}"""))
        assertEquals(RemoteCommand.Picture(edge = 10, contrast = 5), RemoteCommand.parse("""{"cmd":"picture","edge":10,"contrast":5}"""))
        for (bad in listOf(""""haze":3""", """"haze":-1""", """"detail":11""", """"edge":11""", """"contrast":6""", """"contrast":-6""",
                """"shadows":-1""", """"highlights":11""", """"enhanced":1""", """"detail":"5"""")) {
            assertEquals(bad, "BAD_VALUE", refused("""{"cmd":"picture",$bad}"""))
        }
        assertEquals("BAD_VALUE", refused("""{"cmd":"picture"}"""))
    }

    @Test fun setupsByNameNeverShownInText() {
        val f = RemoteCommand.parse("""{"cmd":"framing","name":"Swarovski ATX 25x"}""")
        assertEquals(RemoteCommand.UseFraming("Swarovski ATX 25x"), f)
        assertEquals("framing", f.logName())
        assertEquals(false, f.toString().contains("Swarovski"))
        val c = RemoteCommand.parse("""{"cmd":"config","name":"Moon"}""")
        assertEquals(RemoteCommand.LoadConfig("Moon"), c)
        assertEquals(false, c.toString().contains("Moon"))
        assertEquals("BAD_VALUE", refused("""{"cmd":"framing"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"framing","name":""}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"config","name":3}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"config","name":"${"x".repeat(RemoteCommand.NAME_MAX + 1)}"}"""))
    }

    @Test fun shootOptions() {
        assertEquals(RemoteCommand.ShootOptions(burstShots = 30, burstKeep = 11), RemoteCommand.parse("""{"cmd":"shootOptions","burstShots":30,"burstKeep":11}"""))
        assertEquals(RemoteCommand.ShootOptions(burstShots = 5, burstKeep = 1), RemoteCommand.parse("""{"cmd":"shootOptions","burstShots":5,"burstKeep":1}"""))
        for (n in LongStack.FRAME_CHOICES) assertEquals(RemoteCommand.ShootOptions(stackFrames = n), RemoteCommand.parse("""{"cmd":"shootOptions","stackFrames":$n}"""))
        assertEquals(RemoteCommand.ShootOptions(luckyTarget = LuckyImaging.Target.PLANET), RemoteCommand.parse("""{"cmd":"shootOptions","luckyTarget":"PLANET"}"""))
        assertEquals(RemoteCommand.ShootOptions(raw = true, videoStabilization = false, fastShutter = true, highSpeedBurst = false),
            RemoteCommand.parse("""{"cmd":"shootOptions","raw":true,"videoStabilization":false,"fastShutter":true,"highSpeedBurst":false}"""))
        for (p in CameraSettings.PRE_CAPTURE_CHOICES) assertEquals(RemoteCommand.ShootOptions(preCapture = p), RemoteCommand.parse("""{"cmd":"shootOptions","preCapture":$p}"""))
        for (bad in listOf(""""burstShots":4""", """"burstShots":31""", """"burstKeep":0""", """"burstKeep":12""", """"stackFrames":13""",
                """"luckyTarget":"SUN"""", """"raw":"yes"""", """"preCapture":0.7""", """"preCapture":3""")) {
            assertEquals(bad, "BAD_VALUE", refused("""{"cmd":"shootOptions",$bad}"""))
        }
        assertEquals("BAD_VALUE", refused("""{"cmd":"shootOptions"}"""))
    }

    @Test fun screenAndTapOptions() {
        assertEquals(RemoteCommand.Options(peaking = true), RemoteCommand.parse("""{"cmd":"options","peaking":true}"""))
        assertEquals(RemoteCommand.Options(exposureWarnings = true, nightMode = false, screenOff = true),
            RemoteCommand.parse("""{"cmd":"options","exposureWarnings":true,"nightMode":false,"screenOff":true}"""))
        for (m in TapMode.entries) assertEquals(RemoteCommand.Options(tapMode = m), RemoteCommand.parse("""{"cmd":"options","tapMode":"${m.name}"}"""))
        assertEquals(RemoteCommand.Options(brightView = CameraSettings.BRIGHT_MAX), RemoteCommand.parse("""{"cmd":"options","brightView":${CameraSettings.BRIGHT_MAX}}"""))
        assertEquals(RemoteCommand.Options(brightView = 0), RemoteCommand.parse("""{"cmd":"options","brightView":0}"""))
        for (bad in listOf(""""brightView":${CameraSettings.BRIGHT_MAX + 1}""", """"brightView":-1""", """"tapMode":"ZOOM"""",
                """"peaking":"on"""", """"screenOff":1""")) {
            assertEquals(bad, "BAD_VALUE", refused("""{"cmd":"options",$bad}"""))
        }
        assertEquals("BAD_VALUE", refused("""{"cmd":"options"}"""))
    }

    @Test fun everyCommandHasALogNameWithoutUserText() {
        val all = listOf("""{"cmd":"exposureMode","value":"AUTO"}""" to "exposureMode", """{"cmd":"iso","value":100}""" to "iso",
            """{"cmd":"exposureTime","value":1000000}""" to "exposureTime", """{"cmd":"slowest","value":0}""" to "slowest",
            """{"cmd":"wbMode","value":"AUTO"}""" to "wbMode", """{"cmd":"wbTemp","value":5000}""" to "wbTemp", """{"cmd":"wbTint","value":0}""" to "wbTint",
            """{"cmd":"picture","haze":1}""" to "picture", """{"cmd":"config","name":"a"}""" to "config", """{"cmd":"framing","name":"a"}""" to "framing",
            """{"cmd":"shootOptions","raw":false}""" to "shootOptions", """{"cmd":"options","peaking":false}""" to "options")
        all.forEach { (json, name) -> assertEquals(name, RemoteCommand.parse(json).logName()) }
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

    // ---- press and hold from the page (Design/Press-And-Hold.md; right-click or a touch hold) ----

    @Test fun pictureHoldIsATapThatLocks() {
        assertEquals(RemoteCommand.Tap(0.3f, 0.6f, FrameRegion.FULL, lock = true),
            RemoteCommand.parse("""{"cmd":"tap","x":0.3,"y":0.6,"lock":true}"""))
        // A plain click stays a plain tap.
        assertEquals(RemoteCommand.Tap(0.3f, 0.6f, FrameRegion.FULL, lock = false), RemoteCommand.parse("""{"cmd":"tap","x":0.3,"y":0.6}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"tap","x":0.3,"y":0.6,"lock":"yes"}"""))
    }

    @Test fun tabAndSliderResets() {
        assertEquals(RemoteCommand.ResetTabCmd(ResetTab.EXPOSURE), RemoteCommand.parse("""{"cmd":"resetTab","value":"EXPOSURE"}"""))
        assertEquals(RemoteCommand.ResetTabCmd(ResetTab.COLOUR), RemoteCommand.parse("""{"cmd":"resetTab","value":"COLOUR"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"resetTab","value":"ZOOM"}"""))   // Zoom and Shoot have no hold
        assertEquals("BAD_VALUE", refused("""{"cmd":"resetTab"}"""))
        assertEquals(RemoteCommand.ResetControlCmd(ResetControl.EV), RemoteCommand.parse("""{"cmd":"resetControl","value":"ev"}"""))
        assertEquals(RemoteCommand.ResetControlCmd(ResetControl.HIGHLIGHTS), RemoteCommand.parse("""{"cmd":"resetControl","value":"highlights"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"resetControl","value":"zoom"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"resetControl","value":3}"""))
        assertEquals("resetTab", RemoteCommand.ResetTabCmd(ResetTab.FOCUS).logName())
        assertEquals("resetControl", RemoteCommand.ResetControlCmd(ResetControl.EV).logName())
    }

    @Test fun lastPhotoActionsNameThePhoto() {
        assertEquals(RemoteCommand.LastPhoto(LastPhotoAction.DELETE, 2), RemoteCommand.parse("""{"cmd":"lastPhoto","action":"DELETE","photo":2}"""))
        assertEquals(RemoteCommand.LastPhoto(LastPhotoAction.FLAG, 1), RemoteCommand.parse("""{"cmd":"lastPhoto","action":"FLAG","photo":1}"""))
        assertEquals(RemoteCommand.LastPhoto(LastPhotoAction.REJECT, 7), RemoteCommand.parse("""{"cmd":"lastPhoto","action":"REJECT","photo":7}"""))
        // Share is the page's download; the photo number is required (the remote's safety rule: only the last photo).
        assertEquals("BAD_VALUE", refused("""{"cmd":"lastPhoto","action":"SHARE","photo":1}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"lastPhoto","action":"DELETE"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"lastPhoto","action":"DELETE","photo":0}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"lastPhoto","action":"DELETE","photo":1.5}"""))
    }

    @Test fun pinAndShortcutHolds() {
        val p = RemoteCommand.parse("""{"cmd":"pin","name":"Moon 60x"}""")
        assertEquals(RemoteCommand.Pin("Moon 60x"), p)
        assertEquals("Pin(…)", p.toString())   // user text is never logged
        assertEquals("BAD_VALUE", refused("""{"cmd":"pin","name":""}"""))
        assertEquals(RemoteCommand.HoldShortcut(Hold.ZOOM_1X), RemoteCommand.parse("""{"cmd":"hold","value":"zoom_1x"}"""))
        assertEquals(RemoteCommand.HoldShortcut(Hold.MORE), RemoteCommand.parse("""{"cmd":"hold","value":"more"}"""))
        assertEquals(RemoteCommand.HoldShortcut(Hold.SETTINGS), RemoteCommand.parse("""{"cmd":"hold","value":"settings"}"""))
        // Holds with their own commands (and unknown names) are refused here.
        assertEquals("BAD_VALUE", refused("""{"cmd":"hold","value":"picture"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"hold","value":"thumbnail"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"hold","value":"shutter"}"""))   // the shutter's hold is "presets", no photo
        assertEquals("hold", RemoteCommand.HoldShortcut(Hold.MORE).logName())
    }

    @Test fun shutterHoldPresetsFromThePage() {
        // The page shows the preset list and tells the phone (for its log) it opened, which row was chosen, or closed.
        assertEquals(RemoteCommand.HoldShortcut(Hold.PRESETS), RemoteCommand.parse("""{"cmd":"hold","value":"presets"}"""))
        assertEquals(RemoteCommand.HoldShortcut(Hold.PRESETS, "chosen", 3),
            RemoteCommand.parse("""{"cmd":"hold","value":"presets","result":"chosen","row":3}"""))
        assertEquals(RemoteCommand.HoldShortcut(Hold.PRESETS, "closed", null),
            RemoteCommand.parse("""{"cmd":"hold","value":"presets","result":"closed"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"hold","value":"presets","result":"photo"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"hold","value":"presets","result":"chosen","row":10}"""))
        // A result only belongs to the presets hold; others ignore it.
        assertEquals(RemoteCommand.HoldShortcut(Hold.MORE), RemoteCommand.parse("""{"cmd":"hold","value":"more","result":"closed"}"""))
    }

    // ---- video settings and the Photo / Video switch (J10, Design/Video-Settings.md) ----

    @Test fun videoSettingsCommand() {
        assertEquals(RemoteCommand.SetVideoSettings(VideoSettings(VideoResolution.UHD4K, 25, true, VideoStabilization.CINEMATIC, "usb-1")),
            RemoteCommand.parse("""{"cmd":"videoSettings","value":{"resolution":"4K","fps":25,"sound":true,"stabilization":"Cinematic","microphone":"usb-1"}}"""))
        // No stabilisation = the mode default; missing values = the defaults.
        assertEquals(RemoteCommand.SetVideoSettings(VideoSettings()), RemoteCommand.parse("""{"cmd":"videoSettings","value":{}}"""))
        assertEquals(RemoteCommand.SetVideoSettings(VideoSettings(stabilization = null)),
            RemoteCommand.parse("""{"cmd":"videoSettings","value":{"stabilization":null}}"""))
        assertEquals("videoSettings", RemoteCommand.parse("""{"cmd":"videoSettings","value":{}}""").logName())
        // The microphone id is not in toString (the log).
        assertEquals(false, RemoteCommand.parse("""{"cmd":"videoSettings","value":{"sound":true,"microphone":"usb-1"}}""").toString().contains("usb-1"))
    }

    @Test fun videoSettingsRefusals() {
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":"1080p"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":{"resolution":"8K"}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":{"fps":1000}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":{"fps":0}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":{"fps":29.97}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":{"sound":"yes"}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":{"stabilization":"Hyper"}}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"videoSettings","value":{"microphone":""}}"""))
    }

    @Test fun photoVideoCommand() {
        assertEquals(RemoteCommand.PhotoVideo(true), RemoteCommand.parse("""{"cmd":"photoVideo","value":"video"}"""))
        assertEquals(RemoteCommand.PhotoVideo(false), RemoteCommand.parse("""{"cmd":"photoVideo","value":"photo"}"""))
        assertEquals("photoVideo", RemoteCommand.PhotoVideo(true).logName())
        assertEquals("BAD_VALUE", refused("""{"cmd":"photoVideo","value":"VIDEO"}"""))
        assertEquals("BAD_VALUE", refused("""{"cmd":"photoVideo"}"""))
    }
}
