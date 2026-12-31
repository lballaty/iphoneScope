// File: android/app/src/test/java/com/searchingfool/justscope/PhoneHoldTest.kt
// Description: JVM tests of build 13's phone hold and Aspect ratio Auto (PhoneHold.kt, spec "phone hold, Scope Auto
//              shape"): the hold per mode (Scope from the calibration's roll, never live gravity; No scope horizon level
//              with its margin and the last hold kept near flat), the orientation written for each hold on a phone and
//              on a landscape-native tablet shown in portrait (D5), the level's screen roll, the icon and remote turns,
//              the preview correction, Auto's shape with its margin, the calibration's roll, the settings defaults
//              (Scope Auto, No scope 4:3), and a source scan that every output path writes the press's hold.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 Android hold)
// Created: 2026-12-31

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PhoneHoldTest {

    // ---- the hold from a roll ---------------------------------------------------------------------------------------

    @Test fun rollToHoldIsTheNearestQuarterTurn() {
        assertEquals(90, PhoneHold.fromRoll(0.0))
        assertEquals(90, PhoneHold.fromRoll(44.0))
        assertEquals(180, PhoneHold.fromRoll(89.0))      // turned clockwise: the top to the right
        assertEquals(0, PhoneHold.fromRoll(-89.0))       // turned anticlockwise: the top to the left
        assertEquals(270, PhoneHold.fromRoll(180.0))     // upside down
        assertEquals(270, PhoneHold.fromRoll(-170.0))
        assertEquals(270, PhoneHold.fromRoll(-140.0))
        assertEquals(90, PhoneHold.fromRoll(Double.NaN))
    }

    @Test fun rollOfIsTheMiddleOfEachHold() {
        assertEquals(0.0, PhoneHold.rollOf(90), 1e-9)
        assertEquals(90.0, PhoneHold.rollOf(180), 1e-9)
        assertEquals(-90.0, PhoneHold.rollOf(0), 1e-9)
        assertEquals(180.0, kotlin.math.abs(PhoneHold.rollOf(270)), 1e-9)
    }

    @Test fun noScopeHoldChangesOnlyFifteenDegreesPastHalfway() {
        assertEquals(90, PhoneHold.next(null, 10.0))
        assertEquals(90, PhoneHold.next(90, 50.0))       // past 45 but inside the margin (the iPhone's 15°)
        assertEquals(90, PhoneHold.next(90, 60.0))
        assertEquals(180, PhoneHold.next(90, 61.0))
        assertEquals(180, PhoneHold.next(180, 35.0))     // back towards upright, still inside the margin
        assertEquals(90, PhoneHold.next(180, 29.0))
        assertEquals(0, PhoneHold.next(90, -61.0))
        assertEquals(0, PhoneHold.next(0, -150.0))      // 60° from the hold's middle: still inside
        assertEquals(270, PhoneHold.next(0, -155.0))
        assertEquals(270, PhoneHold.next(90, 179.0))
    }

    @Test fun nearlyFlatKeepsTheLastHold() {
        assertEquals(180, PhoneHold.next(180, null))
        assertNull(PhoneHold.next(null, null))
        // LevelMath's cut-off: lying nearly flat has no roll, so the tracker keeps what it had.
        assertNull(LevelMath.rollDegrees(0.5f, 0.5f, 9.8f))
        assertNotNull(LevelMath.rollDegrees(0f, 7f, 6f))
    }

    // ---- the hold per mode ------------------------------------------------------------------------------------------

    @Test fun scopeHoldComesFromTheCalibrationNeverLiveGravity() {
        assertEquals(ShotHold(90, HoldSource.SCOPE_PORTRAIT), PhoneHold.scope(false, null))
        assertEquals(ShotHold(90, HoldSource.SCOPE_PORTRAIT), PhoneHold.scope(false, 88.0))   // no calibration: roll ignored
        assertEquals(ShotHold(90, HoldSource.SCOPE_NO_ROLL), PhoneHold.scope(true, null))
        assertEquals(180, PhoneHold.scope(true, 85.0).angle)    // clamped sideways on the scope: landscape photos
        assertEquals(HoldSource.SCOPE_CALIBRATION, PhoneHold.scope(true, 85.0).source)
        assertEquals(0, PhoneHold.scope(true, -92.0).angle)
        assertEquals(270, PhoneHold.scope(true, 175.0).angle)
        assertEquals(90, PhoneHold.scope(true, 12.0).angle)     // a scope's slight tilt stays portrait
        assertEquals(ShotHold(0, HoldSource.FAKE), PhoneHold.scope(true, 12.0, fake = 0))
        assertEquals(90, PhoneHold.scope(false, null, fake = 45).angle)   // a fake that is not a quarter turn: upright
    }

    @Test fun noScopeHoldIsHorizonLevel() {
        assertEquals(ShotHold(90, HoldSource.NO_READING), PhoneHold.noScope(null, false, null))
        assertEquals(ShotHold(180, HoldSource.HORIZON, 88.0), PhoneHold.noScope(180, false, 88.0))
        assertEquals(ShotHold(0, HoldSource.HORIZON_FLAT), PhoneHold.noScope(0, true, null))
        assertEquals(ShotHold(270, HoldSource.FAKE), PhoneHold.noScope(90, false, 3.0, fake = 270))
        assertTrue(ShotHold(0, HoldSource.HORIZON).isSideways)
        assertFalse(ShotHold(270, HoldSource.HORIZON).isSideways)
    }

    // ---- orientation values (JPEG_ORIENTATION, EXIF, DNG, TIFF, video hint) -------------------------------------------

    @Test fun phoneOrientationPerHold() {
        val up = PhoneHold.uprightOrientation(90, 0)
        assertEquals(90, up)
        assertEquals(90, PhoneHold.outputOrientation(up, 90))
        assertEquals(180, PhoneHold.outputOrientation(up, 180))
        assertEquals(0, PhoneHold.outputOrientation(up, 0))
        assertEquals(270, PhoneHold.outputOrientation(up, 270))
        // A phone whose sensor is mounted the other way (270): Camera2's rule sensor + device turn.
        val up270 = PhoneHold.uprightOrientation(270, 0)
        assertEquals(270, PhoneHold.outputOrientation(up270, 90))
        assertEquals(0, PhoneHold.outputOrientation(up270, 180))     // device turned 90 clockwise: 270 + 90
        assertEquals(180, PhoneHold.outputOrientation(up270, 0))
    }

    @Test fun landscapeNativeTabletShownInPortrait() {
        // D5: sensor 0 (landscape native), the display turned 90 to show the portrait app.
        val up = PhoneHold.uprightOrientation(0, 90)
        assertEquals(270, up)
        assertEquals(270, PhoneHold.outputOrientation(up, 90))
        // Camera2's own rule: sensor + the device's clockwise turn from its natural orientation (hold − 90 − display).
        for (hold in listOf(0, 90, 180, 270)) {
            val deviceTurn = PhoneHold.norm(hold - 90 - 90)
            assertEquals(PhoneHold.norm(0 + deviceTurn), PhoneHold.outputOrientation(up, hold))
        }
        // Held so the screen is upright, the device is turned −90 from natural: the level reads 0.
        assertEquals(0.0, PhoneHold.screenRoll(-90.0, 90), 1e-9)
        assertEquals(90.0, PhoneHold.screenRoll(0.0, 90), 1e-9)
        assertEquals(12.5, PhoneHold.screenRoll(12.5, 0), 1e-9)
    }

    @Test fun iconAndRemoteTurns() {
        assertEquals(0f, PhoneHold.iconTurn(90))
        assertEquals(90f, PhoneHold.iconTurn(0))       // top to the left: icons turn clockwise to stay readable
        assertEquals(-90f, PhoneHold.iconTurn(180))
        assertEquals(180f, kotlin.math.abs(PhoneHold.iconTurn(270)))
        assertEquals(0, PhoneHold.remoteTurn(90))
        assertEquals(90, PhoneHold.remoteTurn(0))
        assertEquals(270, PhoneHold.remoteTurn(180))
        assertEquals(180, PhoneHold.remoteTurn(270))
        assertEquals(90, PhoneHold.valid(null)); assertEquals(90, PhoneHold.valid(45)); assertEquals(180, PhoneHold.valid(180))
        assertEquals(listOf(0, 90, 180, 270), (0..3).map { PhoneHold.rotationDegrees(it) })
    }

    @Test fun previewCorrectionOnlyWhenTheDisplayIsRotated() {
        assertNull(PhoneHold.previewFix(1080f, 1440f, 1440, 1080, 90, 0))   // every phone
        val f = PhoneHold.previewFix(1080f, 1440f, 1440, 1080, 0, 90)!!
        assertEquals(1440f, f.contentW); assertEquals(1080f, f.contentH)   // the tablet's natural picture is landscape
        assertEquals(-90, f.rotateDeg)
        assertEquals(1f, f.scale, 1e-6f)
        assertEquals(90, PhoneHold.previewFix(1080f, 1440f, 1440, 1080, 0, 270)!!.rotateDeg)
        assertEquals(180, kotlin.math.abs(PhoneHold.previewFix(1080f, 1440f, 1440, 1080, 90, 180)!!.rotateDeg))
        assertNull(PhoneHold.previewFix(0f, 0f, 1440, 1080, 0, 90))
    }

    @Test fun logLinesAreTheIphones() {
        // Design/Phone-Hold.md section 5, word for word.
        assertEquals("phone hold: 0° (sideways, top to the left) from the scope level calibration, Scope, for single [PHONE_HOLD]",
            PhoneHold.pressLine("single", ShotHold(0, HoldSource.SCOPE_CALIBRATION, -88.0), true))
        assertEquals("phone hold: 180° (sideways, top to the right) from the phone's hold, No scope, for burst [PHONE_HOLD]",
            PhoneHold.pressLine("burst", ShotHold(180, HoldSource.HORIZON, 88.46), false))
        assertEquals("phone hold: 90° (upright) from no scope level calibration: portrait, Scope, for single [PHONE_HOLD]",
            PhoneHold.pressLine("single", PhoneHold.scope(false, null), true))
        assertEquals("phone hold: 270° (upside down) from -diagFakeHold (test), No scope, for video [PHONE_HOLD]",
            PhoneHold.pressLine("video", ShotHold(270, HoldSource.FAKE), false))
        assertEquals("phone hold changed: 90° -> 0° (sideways, top to the left), roll -64.0° [PHONE_HOLD]", PhoneHold.changedLine(90, 0, -64.0))
        assertEquals("phone hold changed: none -> 90° (upright), roll 3.0° [PHONE_HOLD]", PhoneHold.changedLine(null, 90, 3.0))
        assertEquals("photo orientation [PHOTO_ORIENTATION] name=a.jpg stored=4032x3024 exif=6 upright=3024x4032 portrait",
            PhotoOrientationLine.text("a.jpg", 4032, 3024, 6))
        assertEquals("photo orientation [PHOTO_ORIENTATION] name=b.jpg stored=1280x960 exif=1 upright=1280x960 landscape",
            PhotoOrientationLine.text("b.jpg", 1280, 960, 1))
        assertTrue(PhotoOrientationLine.text(null, 0, 0, 1).endsWith("unreadable"))
        assertTrue(PhoneHold.displayLine(0, 0, 900, 1280).contains("WARNING"))
        assertFalse(PhoneHold.displayLine(90, 0, 411, 891).contains("WARNING"))
    }

    // ---- the calibration's roll -------------------------------------------------------------------------------------

    @Test fun calibrationRollFromGravity() {
        assertEquals(0.0, ScopeAim.calibrationRoll(listOf(doubleArrayOf(0.0, 9.81, 0.5)), 0)!!, 0.5)
        // Clamped sideways, turned clockwise (the accelerometer's x reads negative): +90, Scope photos at 180.
        val r = ScopeAim.calibrationRoll(listOf(doubleArrayOf(-9.81, 0.2, 0.3), doubleArrayOf(-9.7, 0.1, 0.4)), 0)!!
        assertEquals(90.0, r, 2.0)
        assertEquals(180, PhoneHold.scope(true, r).angle)
        assertNull(ScopeAim.calibrationRoll(listOf(doubleArrayOf(0.1, 0.1, 9.8)), 0))   // phone flat: no roll
        assertNull(ScopeAim.calibrationRoll(emptyList(), 0))
        assertEquals(90.0, ScopeAim.calibrationRoll(listOf(doubleArrayOf(0.0, 9.81, 0.0)), 90)!!, 0.5)
    }

    @Test fun calibrationKeepsItsRollAndOlderOnesHaveNone() {
        val c = AimCalibration(0.0, 0.0, -1.0, 1L, "level", null, 0.0, 3.0, true, 87.5)
        assertEquals(87.5, AimCalibration.fromJson(c.toJson())!!.rollDeg!!, 1e-9)
        val old = """{"x":0,"y":0,"z":-1,"timeMs":1,"method":"level","bearingDeg":null,"elevationDeg":0,"offsetDeg":3,"trueNorth":true}"""
        assertNull(AimCalibration.fromJson(old)!!.rollDeg)
        assertNull(AimCalibration.fromJson(c.copy(rollDeg = null).toJson())!!.rollDeg)
    }

    // ---- Aspect ratio Auto ------------------------------------------------------------------------------------------

    @Test fun autoCoverage() {
        assertEquals(0.48, AutoAspect.coverage(PictureCircle(0.5, 0.5, 0.3), 0.75)!!, 1e-9)
        assertEquals(1.0, AutoAspect.coverage(PictureCircle(0.5, 0.5, 0.625), 0.75)!!, 1e-9)
        assertNull(AutoAspect.coverage(null, 0.75))
        assertNull(AutoAspect.coverage(PictureCircle(0.5, 0.5, 0.0), 0.75))
        // Off centre: the farthest corner counts.
        assertTrue(AutoAspect.coverage(PictureCircle(0.3, 0.3, 0.625), 0.75)!! < 1.0)
    }

    @Test fun autoShapeWithItsMargin() {
        assertEquals(AspectRatio.EYEPIECE_SQUARE, AutoAspect.decide(null, 0.48).shape)
        assertEquals(AspectRatio.FOUR_THREE, AutoAspect.decide(null, 1.02).shape)
        assertEquals(AspectRatio.EYEPIECE_SQUARE, AutoAspect.decide(AspectRatio.EYEPIECE_SQUARE, 0.99).shape)  // not yet full
        assertEquals(AspectRatio.FOUR_THREE, AutoAspect.decide(AspectRatio.EYEPIECE_SQUARE, 1.0).shape)
        assertEquals(AspectRatio.FOUR_THREE, AutoAspect.decide(AspectRatio.FOUR_THREE, 0.93).shape)   // inside the margin
        assertEquals(AspectRatio.EYEPIECE_SQUARE, AutoAspect.decide(AspectRatio.FOUR_THREE, 0.89).shape)
        val none = AutoAspect.decide(AspectRatio.EYEPIECE_SQUARE, null)
        assertEquals(AspectRatio.FOUR_THREE, none.shape); assertEquals("no eyepiece circle seen", none.reason)
        // The iPhone's lines and codes (coverage in place of its zoom).
        assertEquals("aspect ratio: Auto now Eyepiece square: eyepiece circle visible (coverage 0.48, the circle fills the frame from 1.00) [ASPECT_RATIO]",
            AutoAspect.changedLine(AutoAspect.decide(null, 0.48)))
        assertEquals("aspect ratio: Auto at the press (single): 4:3, no eyepiece circle seen [ASPECT_CROP]", AutoAspect.pressLine(none, "single"))
        assertTrue(AutoAspect.decide(AspectRatio.FOUR_THREE, 0.93).reason.startsWith("inside the change-over margin"))
        assertTrue(AutoAspect.decide(null, 1.2).reason.startsWith("zoomed in to fill the frame"))
    }

    @Test fun autoIsScopesDefaultAndOnlyThere() {
        assertEquals(AspectRatio.AUTO, AspectRatio.defaultFor("scope"))
        assertEquals(AspectRatio.AUTO, AspectRatio.defaultFor(null))
        assertEquals(AspectRatio.FOUR_THREE, AspectRatio.defaultFor("noScope"))
        assertEquals(AspectRatio.AUTO, AspectRatio.stored(null, "scope"))
        assertEquals(AspectRatio.FOUR_THREE, AspectRatio.stored(null, "noScope"))
        assertEquals(AspectRatio.FOUR_THREE, AspectRatio.stored("4:3", "scope"))    // a stored choice is kept
        assertEquals(AspectRatio.AUTO, AspectRatio.from("auto"))
        assertTrue(AspectRatio.AUTO in AspectRatio.offered("scope"))
        assertEquals(AspectRatio.AUTO, AspectRatio.offered("scope").first())
        assertFalse(AspectRatio.AUTO in AspectRatio.offered("noScope"))
        assertEquals(AspectRatio.FOUR_THREE, AspectRatio.usable(AspectRatio.AUTO, "noScope"))
        assertEquals(AspectRatio.SQUARE, AspectRatio.usable(AspectRatio.EYEPIECE_SQUARE, "noScope"))
        assertNull(AspectRatio.AUTO.storedValue("scope"))
        assertEquals("4:3", AspectRatio.FOUR_THREE.storedValue("scope"))
        assertNull(AspectRatio.FOUR_THREE.storedValue("noScope"))
        assertEquals("Auto", AspectRatio.AUTO.recordName)
    }

    @Test fun settingsDefaultsPerMode() {
        assertEquals(AspectRatio.AUTO, CameraSettings().aspectRatio)
        assertEquals(AspectRatio.AUTO, CameraSettings.fromMap(emptyMap<String, Any>()).aspectRatio)
        assertEquals(AspectRatio.FOUR_THREE, CameraSettings.fromMap(mapOf(CameraMode.SETTINGS_KEY to "noScope")).aspectRatio)
        assertEquals(AspectRatio.FOUR_THREE, CameraSettings.fromMap(mapOf(AspectRatio.KEY to "4:3")).aspectRatio)
        assertEquals(AspectRatio.FOUR_THREE, ScopeModeSettings.photoDefault(CameraSettings()).aspectRatio)
        assertTrue(CameraSettings().hiddenChanges("Shoot", false).none { it.startsWith("aspect") })
        assertTrue(CameraSettings(aspectRatio = AspectRatio.FOUR_THREE).hiddenChanges("Shoot", false).contains("aspect ratio 4:3"))
    }

    @Test fun configurationsStoreTheRatioOnlyWhenNotTheModesDefault() {
        val scopeAuto = SetupsModel.configOf(CameraSettings())
        assertFalse(scopeAuto.containsKey(AspectRatio.KEY))
        assertEquals("4:3", SetupsModel.configOf(CameraSettings(aspectRatio = AspectRatio.FOUR_THREE))[AspectRatio.KEY])
        assertFalse(SetupsModel.configOf(CameraSettings(cameraMode = CameraMode.NO_SCOPE, aspectRatio = AspectRatio.FOUR_THREE))
            .containsKey(AspectRatio.KEY))
        // A Scope configuration without a ratio (saved at 4:3 before Auto existed) loads Auto, as the spec intends.
        val loaded = SetupsModel.apply(scopeAuto, CameraSettings(aspectRatio = AspectRatio.SIXTEEN_NINE))
        assertEquals(AspectRatio.AUTO, loaded.aspectRatio)
        assertTrue(SetupsModel.changes(CameraSettings(aspectRatio = AspectRatio.FOUR_THREE), scopeAuto).contains(AspectRatio.KEY))
        assertFalse(SetupsModel.changes(CameraSettings(), scopeAuto).contains(AspectRatio.KEY))
    }

    @Test fun cropTakesTheHold() {
        val c = AspectCrop.eyepiece(0.3, 0.4, 0.2, AspectCrop.FRAME_ASPECT).atHold(0)
        assertEquals(0.0, c.captureAngle, 0.0)
        assertEquals(0.0, c.forLiveFrames.captureAngle, 0.0)   // live frames keep the hold now
        // Held sideways (hold 0) the photo is landscape: the square lands in the sensor's own layout.
        val r = c.photoRect(4032, 3024)
        assertEquals(r.width, r.height)
        assertTrue(AspectRatioLog.cropped(c.copy(auto = true), 4032, 3024, r).startsWith("aspect ratio: photo cropped Auto as Eyepiece square, "))
    }

    // ---- every output path writes the press's hold (source scan) -----------------------------------------------------

    @Test fun everyOutputWritesTheHold() {
        val src = java.io.File("src/main/java/com/searchingfool/justscope/CameraController.kt").readText()
        // JPEG_ORIENTATION: only the dark frames keep the screen's upright (their master is kept in the sensor's layout).
        val jpegSensor = Regex("""JPEG_ORIENTATION, caps\.sensorOrientation""").findAll(src).count()
        assertEquals("only takeDarkFrames writes the upright orientation", 1, jpegSensor)
        assertTrue(src.contains("JPEG_ORIENTATION, orientationFor(caps)"))                   // Single, Burst, Stack, Repeat
        assertEquals(2, Regex("""JPEG_ORIENTATION, orient\)""").findAll(src).count())          // exposure and focus brackets
        assertTrue(src.contains("JPEG_ORIENTATION, orientationFor(caps, run.photoHold)"))     // long stack, Long exposure
        // Live-frame photos (pre-capture, sharpest before the press, high-speed burst, remote's seen frame, Lucky).
        assertFalse(src.contains("Yuv.toJpeg(f, caps.sensorOrientation") || src.contains("Yuv.toJpeg(it, caps.sensorOrientation"))
        assertFalse(src.contains("argbToJpeg(out.argb, out.w, out.h, caps.sensorOrientation"))
        assertTrue(src.contains("orientationFor(caps, state.photoHold)"))
        // RAW, Burst RAW, video and pre-roll.
        assertTrue(src.contains("RawSaver.save(context, chars, res, img, rawOrient,"))
        assertTrue(src.contains("BurstRawSet(count, dir, manager.getCameraCharacteristics(caps.cameraId), orientationFor(caps),"))
        assertTrue(src.contains("video.prepare(Size(w, h), orientationFor(caps, videoHold)"))
        assertTrue(src.contains("rec.press(PhotoNaming.next(context, ShootMode.VIDEO), orientationFor(caps, rollHold)"))
        // Read at the press; a Repeat series keeps its first press's.
        assertTrue(src.contains("holdAtPress(shotName, caps)"))
        assertTrue(src.contains("series.hold ?: holdAtPress(\"repeat series\", caps)"))
        // Scope never reads live gravity for the hold: the hold sensor runs in No scope only.
        assertTrue(src.contains("val want = noScope && device != null"))
    }
}
