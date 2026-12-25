// File: android/app/src/main/java/com/searchingfool/justscope/LastPhotoRestore.kt
// Description: After a restart the camera screen's last-photo thumbnail shows the newest justScope photo again, so
//              Review (opened only from that thumbnail) is reachable without first taking a photo. Before this the
//              thumbnail was empty after every restart and Review could not be opened at all until the next photo
//              (emulator run 2026-12-25: "filter kept across a restart" could not open Review). The query reads the
//              app's own folder Pictures/justScope (readable without any permission), images only as Review, newest
//              first, one row. The pure parts (query and which photo wins) are JVM-tested (LastPhotoRestoreTest);
//              CameraController runs it off the main thread once per start and logs last_photo.restored.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-integration)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.content.ContentResolver
import android.content.ContentUris
import android.net.Uri
import android.os.Bundle
import android.provider.MediaStore

object LastPhotoRestore {
    /** MediaStore columns, as literals so the JVM test reads real values. */
    const val COL_ID = "_id"
    const val COL_RELATIVE_PATH = "relative_path"
    const val COL_DATE_ADDED = "date_added"

    const val SELECTION = "$COL_RELATIVE_PATH LIKE ?"
    const val SORT_ORDER = "$COL_DATE_ADDED DESC"
    fun selectionArgs(): Array<String> = arrayOf(ReviewSource.ALBUM_PATH.trimEnd('/') + "%")

    /** The thumbnail to show: a photo taken while the query ran always wins over the restored one. */
    fun <T> pick(current: T?, restored: T?): T? = current ?: restored

    /** The newest justScope image, or null when the folder has none the app can read. */
    fun newest(resolver: ContentResolver): Uri? {
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        val args = Bundle().apply {
            putString(ContentResolver.QUERY_ARG_SQL_SELECTION, SELECTION)
            putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, selectionArgs())
            putString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER, SORT_ORDER)
            putInt(ContentResolver.QUERY_ARG_LIMIT, 1)
        }
        resolver.query(collection, arrayOf(COL_ID), args, null)?.use { c ->
            if (c.moveToFirst()) return ContentUris.withAppendedId(collection, c.getLong(0))
        }
        return null
    }
}
