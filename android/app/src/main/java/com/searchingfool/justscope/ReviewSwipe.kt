// File: android/app/src/main/java/com/searchingfool/justscope/ReviewSwipe.kt
// Description: When a swipe on the fitted photo in Review moves to the next or previous photo, and how far the photo
//              follows the finger: port of the iPhone's DigiScope/Review/ReviewSwipe.swift (operator 2026-12-26), same
//              thresholds in dp for the iPhone's points. A mostly sideways swipe (1.5 times wider than tall) of at least
//              50 dp, or a quick flick that would carry 120 dp, moves one photo: left for the next, right for the
//              previous. The photo follows a sideways drag, held back to a quarter past the first or last photo. Pure
//              Kotlin, JVM-tested by ReviewSwipeTest; ReviewRoot.kt reads the finger.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import kotlin.math.abs

object ReviewSwipe {
    const val DISTANCE_DP = 50f
    const val FLICK_DP = 120f
    /** Where a flick would carry: the drag plus this many seconds at the release speed (SwiftUI's predicted end
     *  translation has no Android counterpart; a quarter second keeps a 20 dp flick at about 400 dp/s, Android's own
     *  minimum fling speed, reaching the iPhone's 120). */
    const val PREDICT_S = 0.25f

    /** The predicted end of a drag [t] (dp) released at [velocity] (dp/s). */
    fun predicted(t: Float, velocity: Float): Float = t + velocity * PREDICT_S

    /** −1 previous, +1 next, 0 no move; [tx], [ty] the drag and [px] the predicted end across, all in dp. */
    fun step(tx: Float, ty: Float, px: Float): Int {
        if (abs(tx) <= abs(ty) * 1.5f) return 0
        val reach = if (abs(tx) >= DISTANCE_DP) tx else if (abs(px) >= FLICK_DP && px * tx > 0) px else 0f
        return if (reach < 0) 1 else if (reach > 0) -1 else 0
    }

    /** How far the photo follows the finger: only for a sideways drag, and held back at the first or last photo. */
    fun follow(tx: Float, ty: Float, atFirst: Boolean, atLast: Boolean): Float {
        if (abs(tx) <= abs(ty)) return 0f
        val blocked = (tx > 0 && atFirst) || (tx < 0 && atLast)
        return if (blocked) tx * 0.25f else tx
    }
}
