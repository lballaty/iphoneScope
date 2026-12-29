// File: android/app/src/test/java/com/searchingfool/justscope/MoreCardSizingTest.kt
// Description: The More… card's sizing rule (MoreCardSizing) at the screens the operator uses: a 320 x 693 dp phone
//              (Display Zoom size, the hardest case), 390 x 844 dp, and an 800 x 1280 dp tablet upright and sideways.
//              Content heights are the Colour card (5 sliders, note, Done: about 300 dp) and a long Shoot card
//              (Stack with dark frames in Czech: about 520 dp).
//              Since 2026-12-29 the card lies over the picture (operator: the shrinking picture was "useless"): the
//              picture's size is the same with the card open at 320 x 693, 411 x 891 dp and an 800 x 1280 dp tablet
//              (also 1280 x 800 sideways), the card covers the tab row, panel and shutter row completely, what it
//              covers of the picture stays within the limit, and the self-check catches a picture that was resized.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
// Created: 2026-12-25
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the overlay rule (covered area as floor, pictureCover, pictureKept, cardMaxWidth)

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MoreCardSizingTest {
    private val colour = 300f
    private val longShoot = 520f
    private val panel = MoreCardSizing.PANEL_DP

    @Test fun phone320x693_colourFitsWithoutScrolling() {
        val limit = MoreCardSizing.limit(693f, tablet = MoreCardSizing.isTablet(320))
        assertEquals(311.85f, limit, 0.01f)
        val card = MoreCardSizing.cardHeight(colour, panel, limit)
        assertEquals(colour, card, 0.01f)
        assertFalse(MoreCardSizing.scrolls(colour, card))
        assertFalse(MoreCardSizing.clipped(colour, card, limit))
        // The picture keeps more than half the screen.
        assertTrue(card <= 693f * 0.45f)
    }

    @Test fun phone320x693_longShootScrollsAtTheLimit() {
        val limit = MoreCardSizing.limit(693f, tablet = false)
        val card = MoreCardSizing.cardHeight(longShoot, panel, limit)
        assertEquals(limit, card, 0.01f)
        assertTrue(MoreCardSizing.scrolls(longShoot, card))
        assertFalse("too tall for the limit: scrolling is right, not a fault", MoreCardSizing.clipped(longShoot, card, limit))
    }

    @Test fun phone390x844() {
        val limit = MoreCardSizing.limit(844f, tablet = MoreCardSizing.isTablet(390))
        assertEquals(379.8f, limit, 0.01f)
        assertEquals(colour, MoreCardSizing.cardHeight(colour, panel, limit), 0.01f)
    }

    @Test fun tablet800x1280_uprightAndSideways() {
        assertTrue(MoreCardSizing.isTablet(800))
        val upright = MoreCardSizing.limit(1280f, tablet = true)
        assertEquals(704f, upright, 0.01f)
        assertFalse(MoreCardSizing.scrolls(longShoot, MoreCardSizing.cardHeight(longShoot, panel, upright)))
        // Sideways (smallest width still 800 dp): 800 dp high.
        val sideways = MoreCardSizing.limit(800f, tablet = true)
        assertEquals(440f, sideways, 0.01f)
        assertFalse(MoreCardSizing.scrolls(colour, MoreCardSizing.cardHeight(colour, panel, sideways)))
    }

    @Test fun controlsColumnUsesItsFreeHeight() {
        assertEquals(900f, MoreCardSizing.limit(800f, tablet = true, columnFreeDp = 900f), 0.01f)
        // Never below the normal panel.
        assertEquals(panel, MoreCardSizing.limit(800f, tablet = true, columnFreeDp = 40f), 0.01f)
    }

    @Test fun neverSmallerThanThePanel_andUnmeasuredKeepsThePanel() {
        assertEquals(panel, MoreCardSizing.cardHeight(80f, panel, 300f), 0.01f)
        assertEquals(panel, MoreCardSizing.cardHeight(0f, panel, 300f), 0.01f)
        assertEquals(panel, MoreCardSizing.limit(0f, tablet = false), 0.01f)
    }

    @Test fun selfCheckFlagsACardThatScrollsAlthoughItFits() {
        // The old fixed 136 dp card with the Colour content: content fits the limit, but the card is too small.
        assertTrue(MoreCardSizing.clipped(colour, panel, 311.85f))
        assertFalse(MoreCardSizing.clipped(colour, colour, 311.85f))
    }

    // ---- 2026-12-29: the card slides out over the picture; the picture keeps its size ----

    /** The column's rows on a phone (dp): top bar, readout above the covered area; tab row, panel, shutter row in it. */
    private val topBar = 44f
    private val readout = 22f
    private val covered = 40f + panel + 84f   // tab row + panel + shutter row: 260 dp

    /** Screen height minus the status and navigation bars (dp), as systemBarsPadding leaves it. */
    private fun available(screenH: Float) = screenH - 24f - 48f

    private fun checkPictureUnchanged(screenW: Float, screenH: Float, tablet: Boolean, content: Float) {
        val fixed = topBar + readout + covered
        val closed = MoreCardSizing.pictureHeight(available(screenH), fixed)
        // The card is not one of the column's rows: the picture is the same height with it open.
        val open = MoreCardSizing.pictureHeight(available(screenH), fixed)
        assertTrue(MoreCardSizing.pictureKept(screenW, closed, screenW, open))
        val limit = MoreCardSizing.limit(screenH, tablet)
        val card = MoreCardSizing.cardHeight(content, covered, limit)
        assertTrue("covers the tab row, panel and shutter row completely", card >= covered)
        assertTrue("never taller than the limit when that is above the covered area", card <= maxOf(limit, covered) + 0.01f)
        val cover = MoreCardSizing.pictureCover(card, covered)
        assertTrue("covers no more of the picture than the limit allows", cover <= maxOf(0f, limit - covered) + 0.01f)
        assertTrue("the picture stays partly in view above the card", cover < closed)
    }

    @Test fun overlay_phone320x693_pictureUnchanged() {
        checkPictureUnchanged(320f, 693f, MoreCardSizing.isTablet(320), colour)
        checkPictureUnchanged(320f, 693f, false, longShoot)
    }

    @Test fun overlay_phone411x891_pictureUnchanged() {
        checkPictureUnchanged(411f, 891f, MoreCardSizing.isTablet(411), colour)
        checkPictureUnchanged(411f, 891f, false, longShoot)
    }

    @Test fun overlay_tablet800x1280_and1280x800_pictureUnchanged() {
        checkPictureUnchanged(800f, 1280f, true, longShoot)
        checkPictureUnchanged(1280f, 800f, true, longShoot)
    }

    @Test fun overlay_coverIsLimited_phone320x693() {
        val limit = MoreCardSizing.limit(693f, tablet = false)   // 311.85 dp
        // The Colour card (300 dp) needs 40 dp above the covered area (260 dp).
        assertEquals(40f, MoreCardSizing.pictureCover(MoreCardSizing.cardHeight(colour, covered, limit), covered), 0.01f)
        // The long Shoot card stops at the limit: 51.85 dp over the picture, the rest scrolls.
        val card = MoreCardSizing.cardHeight(longShoot, covered, limit)
        assertEquals(limit, card, 0.01f)
        assertEquals(51.85f, MoreCardSizing.pictureCover(card, covered), 0.01f)
        assertTrue(MoreCardSizing.scrolls(longShoot, card))
    }

    @Test fun overlay_shortContentStillCoversTheWholeArea() {
        // Content shorter than the covered area: the card is the covered area's height, nothing of the picture covered.
        val card = MoreCardSizing.cardHeight(180f, covered, 311.85f)
        assertEquals(covered, card, 0.01f)
        assertEquals(0f, MoreCardSizing.pictureCover(card, covered), 0.01f)
        // Unmeasured: the covered area's height.
        assertEquals(covered, MoreCardSizing.cardHeight(0f, covered, 311.85f), 0.01f)
        // A covered area taller than the limit (a tall Focus panel): still covered completely.
        assertEquals(330f, MoreCardSizing.cardHeight(300f, 330f, 311.85f), 0.01f)
        assertFalse(MoreCardSizing.clipped(300f, 330f, 311.85f))
    }

    @Test fun overlay_selfCheckFailsAResizedPicture() {
        // The old layout at 320 x 693: the Colour card (300 dp) took the panel's place (136 dp), so the picture
        // lost 164 dp: the self-check must catch that.
        val fixedOld = topBar + readout + 40f + 84f
        val before = MoreCardSizing.pictureHeight(available(693f), fixedOld + panel)
        val shrunk = MoreCardSizing.pictureHeight(available(693f), fixedOld + colour)
        assertFalse(MoreCardSizing.pictureKept(320f, before, 320f, shrunk))
        // Within the 1 dp slack is kept (rounding); 1.5 dp is not; a width change is caught too.
        assertTrue(MoreCardSizing.pictureKept(320f, 400f, 320.5f, 400.9f))
        assertFalse(MoreCardSizing.pictureKept(320f, 400f, 320f, 401.5f))
        assertFalse(MoreCardSizing.pictureKept(320f, 400f, 300f, 400f))
    }

    @Test fun overlay_widthCappedOnlySideways() {
        assertEquals(320f, MoreCardSizing.cardMaxWidth(320f, 693f), 0.01f)
        assertEquals(800f, MoreCardSizing.cardMaxWidth(800f, 1280f), 0.01f)
        assertEquals(560f, MoreCardSizing.cardMaxWidth(1280f, 800f), 0.01f)
        assertEquals(500f, MoreCardSizing.cardMaxWidth(500f, 400f), 0.01f)
    }
}
