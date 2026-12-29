// File: android/app/src/main/java/com/searchingfool/justscope/MoreCardSizing.kt
// Description: How the Colour and Shoot tabs' More… card is sized and placed (operator 2026-12-29: "for the more color
//              settings it opens not as an overlap slide out but it reduces the display image too tiny, which is
//              useless of course"). The card slides out OVER the bottom of the screen; the picture keeps its size:
//                - the normal control panel always stays in the screen's column, so the picture never changes size
//                  when the card opens or closes (pictureKept: within SLACK_DP);
//                - the card is anchored to the bottom of the screen content (the shutter row's bottom edge) and is at
//                  least as tall as the area it covers (tab row + panel + shutter row), so it covers that completely;
//                - it grows to fit its content up to a limit: phone 45 % of the screen height, tablet (smallest
//                  width 600 dp or more) 55 %; a controls column beside the picture (none on Android today; kept for
//                  parity with the iPad's wide layout) uses the column's free height;
//                - what it covers of the picture is pictureCover = max(0, card − covered area);
//                - sideways (wider than tall: a tablet on Android 16) the card is at most 560 dp wide, so it covers
//                  less of the picture.
//              The content scrolls inside the card only when it is taller than the limit; the self-check reports a
//              card that scrolls although its content fits, and one that resized the picture.
//              Pure Kotlin, tested on the JVM (MoreCardSizingTest). Same rule as the iPhone (DigiScope/MoreCardSizing.swift).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
// Created: 2026-12-25
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the card lies over the picture instead of taking the panel's place (the picture no
//               longer shrinks); covered area as the floor, pictureCover, pictureKept, pictureHeight, cardMaxWidth

package com.searchingfool.justscope

object MoreCardSizing {
    /** Share of the screen height the card may take on a phone. */
    const val PHONE_FRACTION = 0.45f
    /** Share of the screen height the card may take on a tablet. */
    const val TABLET_FRACTION = 0.55f
    /** Smallest screen width (dp) from which the screen counts as a tablet. */
    const val TABLET_MIN_WIDTH_DP = 600
    /** The normal control panel's least height (dp): the limit is never smaller. */
    const val PANEL_DP = 136f
    /** Rounding slack (dp) before content counts as clipped, or the picture as resized. */
    const val SLACK_DP = 1f
    /** The card's widest (dp) when the screen is wider than tall. */
    const val SIDEWAYS_MAX_WIDTH_DP = 560f

    fun isTablet(smallestWidthDp: Int): Boolean = smallestWidthDp >= TABLET_MIN_WIDTH_DP

    /**
     * The most the card may take (dp). [columnFreeDp]: the free height of a controls column beside the picture, when
     * there is one (it is then the whole limit); otherwise a share of [screenHeightDp].
     */
    fun limit(screenHeightDp: Float, tablet: Boolean, columnFreeDp: Float? = null): Float {
        if (columnFreeDp != null) return maxOf(columnFreeDp, PANEL_DP)
        if (screenHeightDp <= 0f) return PANEL_DP
        return maxOf(screenHeightDp * (if (tablet) TABLET_FRACTION else PHONE_FRACTION), PANEL_DP)
    }

    /**
     * The card's height (dp): its content's natural height within [covered, limit], where [covered] is the height of
     * the area the card lies over (tab row + panel + shutter row), so that area is always hidden completely. Before the
     * content is measured ([natural] 0) the card is [covered] tall.
     */
    fun cardHeight(natural: Float, covered: Float, limit: Float): Float {
        if (natural <= 0f) return covered
        return maxOf(covered, minOf(natural, maxOf(limit, covered)))
    }

    /** How much of the picture (dp, from its bottom) the card lies over: what it reaches above the covered area. */
    fun pictureCover(card: Float, covered: Float): Float = maxOf(0f, card - covered)

    /**
     * The picture's height (dp) in the screen's column: what the column's fixed rows ([fixedDp]: top bar, readout,
     * tab row, panel, shutter row) leave of [availableDp]. The More… card is not one of those rows.
     */
    fun pictureHeight(availableDp: Float, fixedDp: Float): Float = maxOf(0f, availableDp - fixedDp)

    /** The self-check: the picture with the card open is the size it was just before (within [SLACK_DP] each way). */
    fun pictureKept(beforeW: Float, beforeH: Float, openW: Float, openH: Float): Boolean =
        kotlin.math.abs(openW - beforeW) <= SLACK_DP && kotlin.math.abs(openH - beforeH) <= SLACK_DP

    /** The card's width (dp): the whole width upright; at most [SIDEWAYS_MAX_WIDTH_DP] when wider than tall. */
    fun cardMaxWidth(screenWidthDp: Float, screenHeightDp: Float): Float =
        if (screenWidthDp > screenHeightDp) minOf(screenWidthDp, SIDEWAYS_MAX_WIDTH_DP) else screenWidthDp

    /** True when the content is taller than the card (it scrolls inside it). */
    fun scrolls(natural: Float, card: Float): Boolean = natural > card + SLACK_DP

    /** True when the content fits within the limit, so it must not scroll. */
    fun shouldFit(natural: Float, limit: Float): Boolean = natural <= limit + SLACK_DP

    /** The self-check: a card that scrolls although its content fits the limit is a layout fault. */
    fun clipped(natural: Float, card: Float, limit: Float): Boolean = shouldFit(natural, limit) && scrolls(natural, card)
}
