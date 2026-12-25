// File: android/app/src/main/java/com/searchingfool/justscope/ReviewLoader.kt
// Description: Decodes saved photos for the camera screen's last-photo thumbnail and the Repeat timelapse: the
//              whole photo at a chosen size, or its centre at full resolution. (Moved out of the old last-photo
//              ReviewScreen.kt when the Review module, ReviewRoot.kt, replaced that screen.)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.net.Uri

object ReviewLoader {
    /** The whole photo, decoded at about [maxSide] pixels on its longer side. */
    fun fit(context: Context, uri: Uri, maxSide: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        return context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
    }

    /** The centre [w] x [h] pixels of the photo at full resolution (saved photos are upright). */
    fun centre(context: Context, uri: Uri, w: Int, h: Int): Bitmap? =
        context.contentResolver.openInputStream(uri)?.use { s ->
            val dec = BitmapRegionDecoder.newInstance(s) ?: return null
            try {
                val cw = minOf(w, dec.width); val ch = minOf(h, dec.height)
                val l = (dec.width - cw) / 2; val t = (dec.height - ch) / 2
                dec.decodeRegion(Rect(l, t, l + cw, t + ch), null)
            } finally {
                dec.recycle()
            }
        }
}
