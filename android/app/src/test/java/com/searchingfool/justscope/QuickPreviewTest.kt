// File: android/app/src/test/java/com/searchingfool/justscope/QuickPreviewTest.kt
// Description: Unit tests for the quick preview's pure rules (QuickPreview.kt, release plan J5): the JPEG sample size that
//              keeps the thumbnail at least 160 px on its short side, and when the last-photo slot shows the preview
//              rather than the saved photo's thumbnail.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class QuickPreviewTest {
    @Test fun sampleSizeKeepsTheShortSideAtLeastTheTarget() {
        // 12 MP 4:3 (4032 x 3024): 3024 / 16 = 189 >= 160, / 32 = 94 < 160.
        assertEquals(16, QuickPreview.sampleSize(4032, 3024))
        assertEquals(16, QuickPreview.sampleSize(3024, 4032))   // portrait the same
        // 50 MP (8160 x 6120): 6120 / 32 = 191.
        assertEquals(32, QuickPreview.sampleSize(8160, 6120))
        // Already small: no sampling.
        assertEquals(1, QuickPreview.sampleSize(200, 150))
        assertEquals(1, QuickPreview.sampleSize(160, 160))
        assertEquals(2, QuickPreview.sampleSize(320, 320))
    }

    @Test fun sampleSizeSurvivesBadInput() {
        assertEquals(1, QuickPreview.sampleSize(0, 3000))
        assertEquals(1, QuickPreview.sampleSize(-1, -1))
        assertEquals(1, QuickPreview.sampleSize(4000, 3000, target = 0))
    }

    @Test fun previewShownWhileNewerThanTheSavedPhoto() {
        // Shot 3 taken, shot 2 is the last saved one (its thumbnail loaded): the preview of 3 shows.
        assertTrue(QuickPreview.shows(hasPreview = true, previewSeq = 3, savedSeq = 2, savedThumbLoaded = true))
        // Shot 3 saved but its thumbnail still loading: the preview (the same photo) stays.
        assertTrue(QuickPreview.shows(hasPreview = true, previewSeq = 3, savedSeq = 3, savedThumbLoaded = false))
        // Saved and loaded: the saved photo's own thumbnail.
        assertFalse(QuickPreview.shows(hasPreview = true, previewSeq = 3, savedSeq = 3, savedThumbLoaded = true))
        // No preview (Burst, Stack, video, or a failed decode): the saved thumbnail as before.
        assertFalse(QuickPreview.shows(hasPreview = false, previewSeq = 0, savedSeq = 0, savedThumbLoaded = false))
    }
}
