// File: android/app/src/test/java/com/searchingfool/justscope/FlipModeTest.kt
// Description: Flip picture (FlipMode.kt, plan E13) in all four modes, the same cases as the iPhone's FlipModeCheck:
//              points round-trip; a tap on the flipped canvas reaches the camera's own point; the preview and the overlay
//              canvas put a feature at the same place on screen (with the loupe's zoom and shift); all eight EXIF
//              orientations compose with the flip; the drift heading is turned to the side shown; the eyepiece hint names
//              the side shown and keeps the turn that moves the real image; the strings and the menu page exist.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
// Created: 2026-12-27

package com.searchingfool.justscope

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FlipModeTest {
    private val pts = listOf(0.1f to 0.2f, 0.5f to 0.5f, 0.9f to 0.35f, 0f to 1f)

    @Test fun pointsRoundTrip() {
        for (m in FlipMode.entries) for ((u, v) in pts) {
            val (a, b) = m.unflipped(u, v); val (c, d) = m.unflipped(a, b)
            assertEquals("$m", u, c, 1e-6f); assertEquals("$m", v, d, 1e-6f)
        }
    }

    /** Screen x of picture point p: the preview (graphicsLayer scale s·f about the centre, then the shift) and the
     *  overlay canvas (drawn unflipped with the view mapping, then flipped by its own graphicsLayer). */
    @Test fun previewAndOverlayAgree() {
        val w = 1000f; val s = 2.5f; val cx = 0.3f
        for (m in FlipMode.entries) for ((p, _) in pts) {
            val f = m.scaleX
            val t = -(cx - 0.5f) * w * s * f
            val preview = 0.5f * w + t + s * f * (p - 0.5f) * w
            val canvasUnflipped = 0.5f * w + s * (p - cx) * w
            val overlay = 0.5f * w + f * (canvasUnflipped - 0.5f * w)
            assertEquals("$m p=$p", preview, overlay, 1e-3f)
        }
    }

    /**
     * Review E13 2026-12-27: the loupe's mini-map (LoupeOverview) draws in the frames' own coordinates and now takes the
     * picture's graphicsLayer flip about its centre, so its area box sits where the shown picture's loupe area is and
     * moves the same way when the loupe is dragged.
     */
    @Test fun loupeOverviewAreaFollowsTheShownPicture() {
        val side = 54f
        for (m in FlipMode.entries) for (cx in listOf(0.2f, 0.5f, 0.8f)) {
            val drawn = cx * side                                        // area centre drawn unflipped
            val onScreen = side / 2 + m.scaleX * (drawn - side / 2)      // after the mini-map's flip about its centre
            val shown = m.unflipped(cx, 0.5f).first * side               // where the shown picture has that area
            assertEquals("$m cx=$cx", shown, onScreen, 1e-3f)
            // A drag that moves the camera-picture area right moves both the same way on screen.
            val onScreen2 = side / 2 + m.scaleX * ((cx + 0.1f) * side - side / 2)
            val shown2 = m.unflipped(cx + 0.1f, 0.5f).first * side
            assertEquals("$m drag", shown2 - shown, onScreen2 - onScreen, 1e-3f)
        }
    }

    /** A tap at screen point S on the flipped canvas arrives at local point flip(S); the preview shows that camera point
     *  at S. */
    @Test fun tapReachesTheCameraPoint() {
        for (m in FlipMode.entries) for ((u, v) in pts) {
            val local = m.unflipped(u, v)
            val shownAt = m.unflipped(local.first, local.second)
            assertEquals(u, shownAt.first, 1e-6f); assertEquals(v, shownAt.second, 1e-6f)
        }
    }

    @Test fun exifComposition() {
        assertEquals(6, FlipMode.OFF.composeExif(6))
        assertEquals(5, FlipMode.MIRROR.composeExif(6))      // a portrait photo mirrored left–right
        assertEquals(8, FlipMode.TURNED_ROUND.composeExif(6))
        assertEquals(7, FlipMode.UPSIDE_DOWN.composeExif(6))
        assertEquals(2, FlipMode.MIRROR.composeExif(1))
        assertEquals(4, FlipMode.UPSIDE_DOWN.composeExif(1))
        assertEquals(3, FlipMode.TURNED_ROUND.composeExif(1))
        for (m in FlipMode.entries) for (o in 1..8) {
            val c = m.composeExif(o)
            assertTrue("$m $o -> $c", c in 1..8)
            assertEquals("$m twice on $o", o, m.composeExif(c))
        }
    }

    @Test fun driftHeadingShown() {
        assertEquals(30, FlipMode.OFF.shownDegrees(30))
        assertEquals(150, FlipMode.MIRROR.shownDegrees(30))
        assertEquals(330, FlipMode.UPSIDE_DOWN.shownDegrees(30))
        assertEquals(210, FlipMode.TURNED_ROUND.shownDegrees(30))
    }

    @Test fun eyepieceHint() {
        assertEquals(FlipMode.Hint(FlipMode.Black.LEFT, false), FlipMode.OFF.hint(EyepieceRing.Side.RIGHT))
        assertEquals(FlipMode.Hint(FlipMode.Black.RIGHT, true), FlipMode.OFF.hint(EyepieceRing.Side.LEFT))
        assertEquals(FlipMode.Hint(FlipMode.Black.RIGHT, false), FlipMode.MIRROR.hint(EyepieceRing.Side.RIGHT))
        assertEquals(FlipMode.Hint(FlipMode.Black.LEFT, true), FlipMode.MIRROR.hint(EyepieceRing.Side.LEFT))
        assertEquals(FlipMode.Hint(FlipMode.Black.BOTTOM, null), FlipMode.UPSIDE_DOWN.hint(EyepieceRing.Side.LOW))
        assertEquals(FlipMode.Hint(FlipMode.Black.LEFT, false), FlipMode.UPSIDE_DOWN.hint(EyepieceRing.Side.RIGHT))
        val en = File("src/main/res/values/strings_camera_extras.xml").readText()
        val cs = File("src/main/res/values-cs/strings_camera_extras.xml").readText()
        for (name in listOf("ring_black_left_cw", "ring_black_right_acw", "flip_picture", "flip_mirror", "flip_upside_down", "flip_turned_round")) {
            assertTrue("en $name", "name=\"$name\"" in en); assertTrue("cs $name", "name=\"$name\"" in cs)
        }
    }

    /** Review E13 2026-12-27: the flip can't change in the middle of a shot, a series or a save (as the iPhone). */
    @Test fun flipRefusedWhileBusy() {
        fun r(recording: Boolean = false, capturing: Boolean = false, pending: Int = 0, repeating: Boolean = false,
              countdown: Boolean = false, astro: Boolean = false) =
            FlipMode.busyReason(recording, capturing, pending, repeating, countdown, astro)
        assertEquals(null, r())
        assertEquals("recording video", r(recording = true))
        assertEquals("Repeat is running", r(repeating = true))        // between Repeat shots nothing else is busy
        assertEquals("taking photos", r(capturing = true))
        assertEquals("taking photos", r(astro = true))
        assertEquals("the timer is running", r(countdown = true))
        assertEquals("photos are still being saved", r(pending = 1))
        val en = File("src/main/res/values/strings_camera_extras.xml").readText()
        val cs = File("src/main/res/values-cs/strings_camera_extras.xml").readText()
        assertTrue("name=\"flip_refused\"" in en && "name=\"flip_refused\"" in cs)
    }

    /**
     * Review E13 2026-12-27: the short names beside the ⋯ row's arrow fit its 96 dp cap at 14 sp in English and Czech
     * (about 7.5 dp a character for this font at 14 sp: 12 characters at most), so none is cut off at 320 dp.
     */
    @Test fun shortNamesFitBesideTheArrow() {
        for (lang in listOf("values", "values-cs")) {
            val xml = File("src/main/res/$lang/strings_camera_extras.xml").readText()
            for (name in listOf("flip_short_mirror", "flip_short_upside_down", "flip_short_turned_round")) {
                val v = Regex("name=\"$name\">([^<]*)<").find(xml)?.groupValues?.get(1)
                assertTrue("$lang $name present", v != null)
                assertTrue("$lang $name '$v' fits 96 dp", v!!.length <= 12)
            }
        }
    }

    @Test fun keysAndMenu() {
        for (m in FlipMode.entries) assertEquals(m, FlipMode.of(m.key))
        assertEquals(FlipMode.OFF, FlipMode.of("nonsense"))
        assertEquals(FlipMode.entries.map { "flip-${it.key}" }, MenuGroups.rows(MenuPage.FLIP, false, true, AppLanguage.SUPPORTED))
        assertTrue(MenuPage.FLIP.tag in MenuGroups.rows(MenuPage.SCREEN_POWER, false, true, AppLanguage.SUPPORTED))
        val page = File("src/main/assets/remote/index.html").readText()
        assertTrue("the remote page flips its picture", "function applyFlip()" in page && "ringBlackLeftCw" in page)
    }
}
