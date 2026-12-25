// File: android/app/src/test/java/com/searchingfool/justscope/LastPhotoRestoreTest.kt
// Description: Regression for the empty thumbnail after a restart (Review unreachable until the next photo): the
//              restore query reads the app's own folder newest first, and a photo taken meanwhile is never replaced.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-integration)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LastPhotoRestoreTest {
    @Test fun queryReadsTheAppsOwnFolderNewestFirst() {
        assertEquals("relative_path LIKE ?", LastPhotoRestore.SELECTION)
        assertArrayEquals(arrayOf("Pictures/justScope%"), LastPhotoRestore.selectionArgs())
        assertEquals("date_added DESC", LastPhotoRestore.SORT_ORDER)
    }

    @Test fun aPhotoTakenMeanwhileWins() {
        assertEquals("taken", LastPhotoRestore.pick("taken", "restored"))
        assertEquals("restored", LastPhotoRestore.pick(null, "restored"))
        assertNull(LastPhotoRestore.pick<String>(null, null))
    }
}
