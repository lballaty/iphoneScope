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
import android.os.Build

object ReviewLoader {
    /**
     * The whole photo, decoded at about [maxSide] pixels on its longer side, turned upright. Photos taken at 1x
     * without adjustments are saved as the camera wrote them, in the sensor's orientation with an EXIF rotation tag;
     * BitmapFactory ignores that tag, so a timelapse of them came out sideways (found 2026-12-24).
     */
    fun fit(context: Context, uri: Uri, maxSide: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        val bmp = context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) } ?: return null
        val orientation = try {
            context.contentResolver.openInputStream(uri)?.use {
                androidx.exifinterface.media.ExifInterface(it).getAttributeInt(
                    androidx.exifinterface.media.ExifInterface.TAG_ORIENTATION, androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL)
            } ?: androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL
        } catch (e: Exception) {
            DiagnosticsLog.warn("review.orientation_unreadable", mapOf("exception" to e.javaClass.simpleName))
            androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL
        }
        return upright(bmp, orientation)
    }

    /** Degrees to turn a picture clockwise for an EXIF orientation (1, 3, 6, 8; mirrored forms as their turn). */
    fun degreesFor(orientation: Int): Int = when (orientation) {
        3, 4 -> 180
        6, 5 -> 90
        8, 7 -> 270
        else -> 0
    }

    /** Width and height after turning a [w] x [h] picture upright for [orientation]. */
    fun uprightSize(w: Int, h: Int, orientation: Int): Pair<Int, Int> =
        if (degreesFor(orientation) % 180 == 90) Pair(h, w) else Pair(w, h)

    /**
     * The matrix that turns stored pixels upright for EXIF [orientation] 1–8, mirroring included (Flip picture writes
     * 2, 4, 5 and 7: review E13 2026-12-27). Null for 1. The turn first, then the left–right mirror
     * (ReviewGeometry.exifParts); Bitmap.createBitmap moves the result back to the origin.
     */
    fun orientationMatrix(orientation: Int): android.graphics.Matrix? {
        val (deg, mirror) = ReviewGeometry.exifParts(orientation)
        if (deg == 0 && !mirror) return null
        return android.graphics.Matrix().apply {
            if (deg != 0) postRotate(deg.toFloat())
            if (mirror) postScale(-1f, 1f)
        }
    }

    /** [bmp] upright for an EXIF [orientation], mirrored forms included (the same bitmap when nothing is needed). */
    fun upright(bmp: Bitmap, orientation: Int): Bitmap {
        val m = orientationMatrix(orientation) ?: return bmp
        val turned = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
        if (turned !== bmp) bmp.recycle()
        return turned
    }

    /** The EXIF orientation (1–8) of the photo [open] reads; 1 when it can't be read (logged). */
    fun readOrientation(open: () -> java.io.InputStream?): Int = try {
        open()?.use {
            androidx.exifinterface.media.ExifInterface(it).getAttributeInt(
                androidx.exifinterface.media.ExifInterface.TAG_ORIENTATION, androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL)
        } ?: androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL
    } catch (e: Exception) {
        DiagnosticsLog.warn("review.orientation_unreadable", mapOf("exception" to e.javaClass.simpleName))
        androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL
    }

    /** The centre [w] x [h] pixels of the photo at full resolution (saved photos are upright). */
    fun centre(context: Context, uri: Uri, w: Int, h: Int): Bitmap? =
        context.contentResolver.openInputStream(uri)?.use { s ->
            val dec = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                BitmapRegionDecoder.newInstance(s)
            } else {
                DiagnosticsLog.info("review.region_decoder", mapOf("api" to Build.VERSION.SDK_INT, "path" to "legacy"))
                BitmapRegionDecoder.newInstance(s, false)
            } ?: return null
            try {
                val cw = minOf(w, dec.width); val ch = minOf(h, dec.height)
                val l = (dec.width - cw) / 2; val t = (dec.height - ch) / 2
                dec.decodeRegion(Rect(l, t, l + cw, t + ch), null)
            } finally {
                dec.recycle()
            }
        }
}
