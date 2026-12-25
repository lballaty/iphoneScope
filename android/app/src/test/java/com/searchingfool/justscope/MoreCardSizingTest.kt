// File: android/app/src/test/java/com/searchingfool/justscope/MoreCardSizingTest.kt
// Description: The More… card's sizing rule (MoreCardSizing) at the screens the operator uses: a 320 x 693 dp phone
//              (Display Zoom size, the hardest case), 390 x 844 dp, and an 800 x 1280 dp tablet upright and sideways.
//              Content heights are the Colour card (5 sliders, note, Done: about 300 dp) and a long Shoot card
//              (Stack with dark frames in Czech: about 520 dp).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
// Created: 2026-12-25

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
}
