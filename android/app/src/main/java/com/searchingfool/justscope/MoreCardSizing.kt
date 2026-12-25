// File: android/app/src/main/java/com/searchingfool/justscope/MoreCardSizing.kt
// Description: How tall the Colour and Shoot tabs' More… card is (operator 2026-12-25 on the iPad: "compressed into a
//              tiny window that scrolls … make sure it works better on ipads and on iphone and on android"). The card
//              takes the control panel's place, never the picture's (operator 2026-12-18: tools must not cover the
//              picture), and grows to fit its content up to a limit:
//                - phone: 45 % of the screen height (the picture above shrinks while the card is open, stays whole,
//                  and comes back on Done);
//                - tablet (smallest width 600 dp or more): 55 % of the screen height;
//                - a controls column beside the picture (none on Android today; kept for parity with the iPad's wide
//                  layout): the column's free height.
//              Never smaller than the normal panel (136 dp). The content scrolls inside the card only when it is
//              taller than the limit; the self-check reports a card that scrolls although its content fits.
//              Pure Kotlin, tested on the JVM (MoreCardSizingTest). Same rule as the iPhone (DigiScope/MoreCardSizing.swift).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
// Created: 2026-12-25

package com.searchingfool.justscope

object MoreCardSizing {
    /** Share of the screen height the card may take on a phone. */
    const val PHONE_FRACTION = 0.45f
    /** Share of the screen height the card may take on a tablet. */
    const val TABLET_FRACTION = 0.55f
    /** Smallest screen width (dp) from which the screen counts as a tablet. */
    const val TABLET_MIN_WIDTH_DP = 600
    /** The normal control panel's height (dp): the card is never smaller. */
    const val PANEL_DP = 136f
    /** Rounding slack (dp) before content counts as clipped. */
    const val SLACK_DP = 1f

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

    /** The card's height (dp): its content's natural height within [tabArea, limit]; [tabArea] before it is measured. */
    fun cardHeight(natural: Float, tabArea: Float, limit: Float): Float {
        if (natural <= 0f) return tabArea
        return maxOf(tabArea, minOf(natural, maxOf(limit, tabArea)))
    }

    /** True when the content is taller than the card (it scrolls inside it). */
    fun scrolls(natural: Float, card: Float): Boolean = natural > card + SLACK_DP

    /** True when the content fits within the limit, so it must not scroll. */
    fun shouldFit(natural: Float, limit: Float): Boolean = natural <= limit + SLACK_DP

    /** The self-check: a card that scrolls although its content fits the limit is a layout fault. */
    fun clipped(natural: Float, card: Float, limit: Float): Boolean = shouldFit(natural, limit) && scrolls(natural, card)
}
