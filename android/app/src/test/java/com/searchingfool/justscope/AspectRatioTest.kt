// File: android/app/src/test/java/com/searchingfool/justscope/AspectRatioTest.kt
// Description: JVM tests for photos' aspect ratio (AspectRatio.kt; operator 2026-12-30 "we need to be able to change the
//              aspect ratio too"), porting the iPhone's Tools/AspectRatio checks: centred crops for each ratio in the
//              0.75 portrait picture, Eyepiece square around an off-centre circle, clamped when larger than the frame
//              and near an edge, the centre fallback; photoRect on 3024x4032 portrait and 4032x3024 landscape at angles
//              0, 180 and 270 (centred crops equal in pixels both ways, an off-centre square moves with the hold),
//              squares square in pixels; offered/usable per mode; from() and storedValue; received(); the log codes.
//              Android only: the zoom-1 sensor-layout ring as a circle of the upright picture (camera zoom, in-app zoom,
//              sensor orientation); the setting saved and loaded per mode and in configurations (differences list);
//              the remote's command. Not on the JVM: the pixel crop (android.graphics.Bitmap) and the EXIF copy
//              (androidx ExifInterface needs android.util.Pair, a stub off the device: setAttribute fails); the rectangle
//              the crop cuts is tested here (photoRect), the crop and its EXIF on a phone (the [ASPECT_CROP] log line).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): stored values per mode default, Auto offered in Scope (PhoneHoldTest covers Auto)

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AspectRatioTest {
    private val eps = 1e-4

    // ---- the choice --------------------------------------------------------------------------------------------------

    @Test fun rawValuesMatchTheIphone() {
        // Build 13: "auto" (Scope's default) first.
        assertEquals(listOf("auto", "4:3", "3:2", "16:9", "1:1", "eyepiece"), AspectRatio.entries.map { it.raw })
        assertEquals("Eyepiece square", AspectRatio.EYEPIECE_SQUARE.recordName)
        assertEquals("16:9", AspectRatio.SIXTEEN_NINE.recordName)
    }

    @Test fun unknownOrMissingReadsAsFourThree() {
        assertEquals(AspectRatio.FOUR_THREE, AspectRatio.from(null))
        assertEquals(AspectRatio.FOUR_THREE, AspectRatio.from("21:9"))
        assertEquals(AspectRatio.FOUR_THREE, AspectRatio.from(42))
        assertEquals(AspectRatio.SIXTEEN_NINE, AspectRatio.from("16:9"))
        assertEquals(AspectRatio.EYEPIECE_SQUARE, AspectRatio.from("eyepiece"))
    }

    @Test fun storedOnlyWhenNotTheDefault() {
        // Build 13: the default is the mode's (No scope 4:3, Scope Auto).
        assertNull(AspectRatio.FOUR_THREE.storedValue("noScope"))
        assertEquals("3:2", AspectRatio.THREE_TWO.storedValue("noScope"))
        assertEquals("eyepiece", AspectRatio.EYEPIECE_SQUARE.storedValue("scope"))
        assertNull(AspectRatio.AUTO.storedValue("scope"))
    }

    @Test fun eyepieceSquareOfferedInScopeOnly() {
        assertEquals(6, AspectRatio.offered("scope").size)   // build 13: Auto too
        assertTrue(AspectRatio.EYEPIECE_SQUARE in AspectRatio.offered(null))
        assertFalse(AspectRatio.EYEPIECE_SQUARE in AspectRatio.offered("noScope"))
        assertEquals(AspectRatio.SQUARE, AspectRatio.usable(AspectRatio.EYEPIECE_SQUARE, "noScope"))
        assertEquals(AspectRatio.EYEPIECE_SQUARE, AspectRatio.usable(AspectRatio.EYEPIECE_SQUARE, "scope"))
        assertEquals(AspectRatio.SIXTEEN_NINE, AspectRatio.usable(AspectRatio.SIXTEEN_NINE, "noScope"))
    }

    // ---- centred crops in the 0.75 portrait picture ----------------------------------------------------------------

    @Test fun centredCropsForEachRatio() {
        val whole = AspectCrop.centred(AspectRatio.FOUR_THREE, 0.75)
        assertTrue(whole.isWhole)
        val c32 = AspectCrop.centred(AspectRatio.THREE_TWO, 0.75)
        assertEquals(0.8889, c32.width, eps); assertEquals(1.0, c32.height, eps); assertEquals(0.0556, c32.x, eps)
        val c169 = AspectCrop.centred(AspectRatio.SIXTEEN_NINE, 0.75)
        assertEquals(0.75, c169.width, eps); assertEquals(1.0, c169.height, eps); assertEquals(0.125, c169.x, eps)
        val sq = AspectCrop.centred(AspectRatio.SQUARE, 0.75)
        assertEquals(1.0, sq.width, eps); assertEquals(0.75, sq.height, eps); assertEquals(0.125, sq.y, eps)
        assertEquals("frame", sq.source)
        assertFalse(sq.isWhole)
    }

    // ---- Eyepiece square ---------------------------------------------------------------------------------------------

    @Test fun eyepieceSquareAroundAnOffCentreCircle() {
        val c = AspectCrop.eyepiece(0.4, 0.6, 0.2, 0.75)
        assertEquals("ring", c.source); assertFalse(c.clamped)
        assertEquals(0.4, c.height, eps); assertEquals(0.4 / 0.75, c.width, eps)
        assertEquals(0.4 - 0.2 / 0.75, c.x, eps); assertEquals(0.4, c.y, eps)
        // Square in the picture: width × 0.75 = height.
        assertEquals(c.height, c.width * 0.75, eps)
    }

    @Test fun eyepieceSquareLargerThanTheFrameIsClamped() {
        val c = AspectCrop.eyepiece(0.5, 0.5, 0.6, 0.75)
        assertTrue(c.clamped)
        assertEquals(1.0, c.width, eps); assertEquals(0.75, c.height, eps)
        assertEquals(0.0, c.x, eps); assertEquals(0.125, c.y, eps)
    }

    @Test fun eyepieceSquareNearAnEdgeMovesInside() {
        val c = AspectCrop.eyepiece(0.05, 0.97, 0.2, 0.75)
        assertTrue(c.clamped)
        assertEquals(0.0, c.x, eps); assertEquals(1 - c.height, c.y, eps)
        assertEquals(0.4, c.height, eps)
    }

    @Test fun noCircleFallsBackToTheCentre() {
        for (c in listOf(AspectCrop.eyepiece(null, null, null, 0.75), AspectCrop.eyepiece(0.5, 0.5, 0.0, 0.75),
                AspectCrop.eyepiece(Double.NaN, 0.5, 0.3, 0.75))) {
            assertEquals("centre", c.source)
            assertEquals(AspectRatio.EYEPIECE_SQUARE, c.ratio)
            assertEquals(1.0, c.width, eps); assertEquals(0.75, c.height, eps); assertEquals(0.125, c.y, eps)
        }
    }

    @Test fun planPicksCentredOrEyepiece() {
        assertEquals("frame", AspectCrop.plan(AspectRatio.SQUARE, 0.75, 0.3, 0.3, 0.1).source)
        assertEquals("ring", AspectCrop.plan(AspectRatio.EYEPIECE_SQUARE, 0.75, 0.3, 0.3, 0.1).source)
        assertEquals("centre", AspectCrop.plan(AspectRatio.EYEPIECE_SQUARE, 0.75, null, null, null).source)
    }

    // ---- photoRect -----------------------------------------------------------------------------------------------

    @Test fun centredCropsInPortraitPixels() {
        assertEquals(PhotoRect(378, 0, 2268, 4032), AspectCrop.centred(AspectRatio.SIXTEEN_NINE, 0.75).photoRect(3024, 4032))
        assertEquals(PhotoRect(168, 0, 2688, 4032), AspectCrop.centred(AspectRatio.THREE_TWO, 0.75).photoRect(3024, 4032))
        assertEquals(PhotoRect(0, 504, 3024, 3024), AspectCrop.centred(AspectRatio.SQUARE, 0.75).photoRect(3024, 4032))
        assertEquals(PhotoRect(0, 0, 3024, 4032), AspectCrop.centred(AspectRatio.FOUR_THREE, 0.75).photoRect(3024, 4032))
    }

    @Test fun centredCropsInLandscapePixelsAtEitherSideways() {
        for (angle in listOf(0.0, 180.0)) {
            val c169 = AspectCrop.centred(AspectRatio.SIXTEEN_NINE, 0.75).copy(captureAngle = angle)
            assertEquals(PhotoRect(0, 378, 4032, 2268), c169.photoRect(4032, 3024))
            val sq = AspectCrop.centred(AspectRatio.SQUARE, 0.75).copy(captureAngle = angle)
            assertEquals(PhotoRect(504, 0, 3024, 3024), sq.photoRect(4032, 3024))
            // The same part of the sensor either way: the pixel counts match the portrait crop turned.
            val p = AspectCrop.centred(AspectRatio.THREE_TWO, 0.75).photoRect(3024, 4032)
            val l = AspectCrop.centred(AspectRatio.THREE_TWO, 0.75).copy(captureAngle = angle).photoRect(4032, 3024)
            assertEquals(p.width, l.height); assertEquals(p.height, l.width)
        }
    }

    @Test fun anOffCentreSquareMovesWithTheHold() {
        val c = AspectCrop.eyepiece(0.4, 0.6, 0.2, 0.75)   // x 0.1333, y 0.4, w 0.5333, h 0.4
        val up = c.photoRect(3024, 4032)
        assertEquals(PhotoRect(403, 1613, 1613, 1613), up)
        // Upside down: turned round.
        assertEquals(PhotoRect(1008, 806, 1613, 1613), c.copy(captureAngle = 270.0).photoRect(3024, 4032))
        // Sideways at 0: the live picture's y runs left to right, its x from the bottom up.
        assertEquals(PhotoRect(1613, 1008, 1613, 1613), c.copy(captureAngle = 0.0).photoRect(4032, 3024))
        // Sideways at 180: the opposite.
        assertEquals(PhotoRect(806, 403, 1613, 1613), c.copy(captureAngle = 180.0).photoRect(4032, 3024))
        // Live frames are always taken as upright.
        assertEquals(up, c.copy(captureAngle = 0.0).forLiveFrames.photoRect(3024, 4032))
    }

    @Test fun squaresStaySquareInPixels() {
        for ((w, h) in listOf(3024 to 4032, 4032 to 3024, 3000 to 4001, 1001 to 1333)) {
            val e = AspectCrop.eyepiece(0.37, 0.52, 0.177, 0.75).photoRect(w, h)
            assertEquals(e.width, e.height)
            assertTrue(e.x >= 0 && e.y >= 0 && e.x + e.width <= w && e.y + e.height <= h)
            val s = AspectCrop.centred(AspectRatio.SQUARE, 0.75).photoRect(w, h)
            assertEquals(s.width, s.height)
        }
        assertEquals(PhotoRect(0, 0, 0, 0), AspectCrop.centred(AspectRatio.SQUARE, 0.75).photoRect(0, -5))
    }

    @Test fun rectTextAndSent() {
        assertEquals("378,0,2268,4032", AspectCrop.rectText(PhotoRect(378, 0, 2268, 4032)))
        assertEquals(listOf(0.0556, 0.0, 0.8889, 1.0), AspectCrop.centred(AspectRatio.THREE_TWO, 0.75).sent)
    }

    @Test fun receivedRejectsBadArrays() {
        assertNotNull(AspectCrop.received(listOf(0.125, 0.0, 0.75, 1.0)))
        assertNull(AspectCrop.received(null))
        assertNull(AspectCrop.received(listOf(0.1, 0.1, 0.5)))
        assertNull(AspectCrop.received(listOf(0.1, 0.1, 0.0, 0.5)))
        assertNull(AspectCrop.received(listOf(0.6, 0.0, 0.5, 1.0)))
        assertNull(AspectCrop.received(listOf(-0.1, 0.0, 0.5, 1.0)))
        assertNull(AspectCrop.received(listOf(Double.NaN, 0.0, 0.5, 1.0)))
    }

    // ---- the ring in the picture (Android) ---------------------------------------------------------------------

    private fun ring(cx: Double, cy: Double, r: Double) = EyepieceRing.Ring(cx, cy, r, 1.0, 100.0, 50.0, 0.5, 4.0 / 3)

    @Test fun ringTurnedUprightWithItsRadiusInPictureHeights() {
        val c = AspectRing.inPicture(ring(0.5, 0.5, 0.3), 1.0, 1.0, 90)
        assertEquals(0.5, c.centreX, eps); assertEquals(0.5, c.centreY, eps)
        assertEquals(0.3 * 0.75, c.radius, eps)   // the frame's height is the upright width (0.75 of its height)
        // Off-centre to the sensor's right: on a 90° sensor that is lower on the upright screen.
        val off = AspectRing.inPicture(ring(0.6, 0.45, 0.3), 1.0, 1.0, 90)
        assertEquals(0.55, off.centreX, eps); assertEquals(0.6, off.centreY, eps)
        val r270 = AspectRing.inPicture(ring(0.6, 0.45, 0.3), 1.0, 1.0, 270)
        assertEquals(0.45, r270.centreX, eps); assertEquals(0.4, r270.centreY, eps)
        val r0 = AspectRing.inPicture(ring(0.6, 0.45, 0.3), 1.0, 1.0, 0)
        assertEquals(0.6, r0.centreX, eps); assertEquals(0.3, r0.radius, eps)
    }

    @Test fun ringMappedToTheZoomOfThePhoto() {
        // Camera zoom 2 (the zoom-1 ring scaled about the centre) and in-app zoom 2 land in the same place.
        val camera = AspectRing.inPicture(ring(0.6, 0.5, 0.2), 2.0, 1.0, 90)
        val inApp = AspectRing.inPicture(ring(0.6, 0.5, 0.2), 1.0, 2.0, 90)
        assertEquals(0.5, camera.centreX, eps); assertEquals(0.7, camera.centreY, eps); assertEquals(0.3, camera.radius, eps)
        assertEquals(camera.centreX, inApp.centreX, eps); assertEquals(camera.centreY, inApp.centreY, eps)
        assertEquals(camera.radius, inApp.radius, eps)
        val sq = AspectCrop.eyepiece(camera.centreX, camera.centreY, camera.radius, AspectCrop.FRAME_ASPECT)
        assertEquals(0.6, sq.height, eps)
        assertTrue(camera.text.startsWith("centre 0.50,0.70"))
    }

    // ---- saved per mode and in configurations ----------------------------------------------------------------

    @Test fun cameraSettingsRoundTrip() {
        val s = CameraSettings(aspectRatio = AspectRatio.SIXTEEN_NINE)
        assertEquals("16:9", s.toMap()[AspectRatio.KEY])
        assertEquals(AspectRatio.SIXTEEN_NINE, CameraSettings.fromMap(s.toMap()).aspectRatio)
        // Build 13: absent in Scope (the default mode) = Auto; absent in No scope = 4:3; unknown = 4:3.
        assertEquals(AspectRatio.AUTO, CameraSettings.fromMap(emptyMap<String, Any>()).aspectRatio)
        assertEquals(AspectRatio.FOUR_THREE, CameraSettings.fromMap(mapOf(CameraMode.SETTINGS_KEY to "noScope")).aspectRatio)
        assertEquals(AspectRatio.FOUR_THREE, CameraSettings.fromMap(mapOf(AspectRatio.KEY to "5:4")).aspectRatio)
        assertEquals(listOf("aspect ratio 16:9"), s.hiddenChanges("Shoot", false).filter { it.startsWith("aspect") })
        assertTrue(CameraSettings().hiddenChanges("Shoot", false).none { it.startsWith("aspect") })
    }

    @Test fun eachModeKeepsItsOwnRatio() {
        val scope = CameraSettings(cameraMode = CameraMode.SCOPE, aspectRatio = AspectRatio.EYEPIECE_SQUARE)
        val noScopeKept = ScopeModeSettings.cameraSubset(CameraSettings(cameraMode = CameraMode.NO_SCOPE, aspectRatio = AspectRatio.THREE_TWO))
        val (entered, src) = ScopeModeSettings.onEntry(CameraMode.NO_SCOPE, scope, noScopeKept)
        assertEquals(ScopeModeSettings.Source.SAVED, src)
        assertEquals(AspectRatio.THREE_TWO, entered.aspectRatio)
        // No scope's first entry: the Photo default, 4:3.
        val (first, firstSrc) = ScopeModeSettings.onEntry(CameraMode.NO_SCOPE, scope, null)
        assertEquals(ScopeModeSettings.Source.PHOTO_DEFAULT, firstSrc)
        assertEquals(AspectRatio.FOUR_THREE, first.aspectRatio)
        // Settings kept before the ratio existed read as the mode's default (build 13: Scope Auto, No scope 4:3), never
        // the other mode's.
        val old = ScopeModeSettings.cameraSubset(CameraSettings()) - AspectRatio.KEY
        assertEquals(AspectRatio.AUTO, ScopeModeSettings.restore(scope, old, CameraMode.SCOPE).aspectRatio)
        assertEquals(AspectRatio.FOUR_THREE, ScopeModeSettings.restore(scope, old, CameraMode.NO_SCOPE).aspectRatio)
        // The stored JSON keeps it.
        val back = ScopeModeSettings.decode(ScopeModeSettings.encode(noScopeKept))!!
        assertEquals("3:2", back[AspectRatio.KEY])
        assertTrue(ScopeModeSettings.differencesFromPhoto(CameraSettings(cameraMode = CameraMode.NO_SCOPE, aspectRatio = AspectRatio.SQUARE))
            .contains("aspect ratio 1:1"))
        assertTrue(ScopeModeSettings.summary(CameraSettings(aspectRatio = AspectRatio.SQUARE)).endsWith("aspect ratio 1:1"))
        assertFalse(ScopeModeSettings.summary(CameraSettings()).contains("aspect"))
    }

    @Test fun configurationsStoreTheRatioOnlyWhenNotFourThree() {
        assertFalse(SetupsModel.configOf(CameraSettings()).containsKey(AspectRatio.KEY))
        assertEquals("16:9", SetupsModel.configOf(CameraSettings(aspectRatio = AspectRatio.SIXTEEN_NINE))[AspectRatio.KEY])
        // An older configuration (no ratio) compares equal at 4:3 and lists "aspectRatio" when the ratio differs.
        val older = SetupsModel.configOf(CameraSettings())
        assertTrue(SetupsModel.changes(CameraSettings(), older).isEmpty())
        assertEquals(listOf(AspectRatio.KEY), SetupsModel.changes(CameraSettings(aspectRatio = AspectRatio.SQUARE), older))
        val wide = SetupsModel.configOf(CameraSettings(aspectRatio = AspectRatio.SIXTEEN_NINE))
        assertEquals(listOf(AspectRatio.KEY), SetupsModel.changes(CameraSettings(), wide))
        assertTrue(SetupsModel.changes(CameraSettings(aspectRatio = AspectRatio.SIXTEEN_NINE), wide).isEmpty())
        // Loading: the configuration's ratio, none = its mode's default (build 13: Scope Auto, No scope 4:3).
        assertEquals(AspectRatio.AUTO, SetupsModel.apply(older, CameraSettings(aspectRatio = AspectRatio.SQUARE)).aspectRatio)
        val olderNoScope = SetupsModel.configOf(CameraSettings(cameraMode = CameraMode.NO_SCOPE, aspectRatio = AspectRatio.FOUR_THREE))
        assertEquals(AspectRatio.FOUR_THREE, SetupsModel.apply(olderNoScope, CameraSettings(aspectRatio = AspectRatio.SQUARE)).aspectRatio)
        assertEquals(AspectRatio.SIXTEEN_NINE, SetupsModel.apply(wide, CameraSettings()).aspectRatio)
    }

    // ---- the remote ----------------------------------------------------------------------------------------------

    @Test fun remoteCommand() {
        assertEquals(RemoteCommand.SetAspectRatio(AspectRatio.SIXTEEN_NINE), RemoteCommand.parse("""{"cmd":"aspectRatio","value":"16:9"}"""))
        assertEquals(RemoteCommand.SetAspectRatio(AspectRatio.EYEPIECE_SQUARE), RemoteCommand.parse("""{"cmd":"aspectRatio","value":"eyepiece"}"""))
        assertEquals("aspectRatio", RemoteCommand.SetAspectRatio(AspectRatio.SQUARE).logName())
        for (bad in listOf("""{"cmd":"aspectRatio","value":"5:4"}""", """{"cmd":"aspectRatio"}""", """{"cmd":"aspectRatio","value":3}""")) {
            try { RemoteCommand.parse(bad); org.junit.Assert.fail("expected a refusal for $bad") } catch (e: CommandError) {
                assertEquals("BAD_VALUE", e.code)
            }
        }
        assertEquals(MountingDecision.REFUSE, MountingRules.decide(RemoteCommand.SetAspectRatio(AspectRatio.SQUARE)))
    }

    // ---- log lines -----------------------------------------------------------------------------------------------

    @Test fun logLinesCarryTheIphoneWordsAndCodes() {
        assertEquals("aspect ratio: 4:3 -> 16:9 (asked by remote) [ASPECT_RATIO]",
            AspectRatioLog.changed(AspectRatio.FOUR_THREE, AspectRatio.SIXTEEN_NINE, "remote"))
        assertEquals("aspect ratio: Eyepiece square not offered in No scope, 1:1 used (asked by configuration) [ASPECT_RATIO]",
            AspectRatioLog.substituted(AspectRatio.EYEPIECE_SQUARE, AspectRatio.SQUARE, "noScope", "configuration"))
        val c = AspectCrop.centred(AspectRatio.SIXTEEN_NINE, 0.75)
        assertEquals("aspect ratio: photo cropped 16:9, 3024x4032 -> 2268x4032 at 378,0 (centred, hold 90°) [ASPECT_CROP]",
            AspectRatioLog.cropped(c, 3024, 4032, c.photoRect(3024, 4032)))
        val e = AspectCrop.eyepiece(0.5, 0.5, 0.6, 0.75)
        assertTrue(AspectRatioLog.cropped(e, 3024, 4032, e.photoRect(3024, 4032), "centre 0.50,0.50 r 0.60")
            .contains("around the eyepiece circle centre 0.50,0.50 r 0.60, clamped to the frame"))
        assertTrue(AspectRatioLog.failed(c, "out of memory").endsWith("saved whole: out of memory [ASPECT_CROP]"))
        assertTrue(AspectRatioLog.cropped(AspectCrop.eyepiece(null, null, null, 0.75), 10, 10, PhotoRect(0, 0, 10, 10))
            .contains("no eyepiece circle seen, frame centre"))
    }

    // Build 13 layout fixes: the label beside the choice and the note only while a crop is chosen, on both platforms, so
    // the Shoot More… card fits 320 dp with No scope's Full resolution row (AND-CARD-SHOOT-MORE-FULL-NOSCOPE).
    @Test fun noteOnlyWhileACropIsChosen() {
        val card = java.io.File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        org.junit.Assert.assertTrue(card.contains("if (shownRatio != AspectRatio.STANDARD) Note(stringResource(R.string.aspect_note))"))
        val panel = java.io.File("../../DigiScope/ControlPanel.swift").readText()
        org.junit.Assert.assertTrue(Regex("if current != \\.standard \\{\\s*Text\\(\"Photos only").containsMatchIn(panel))
    }
}
