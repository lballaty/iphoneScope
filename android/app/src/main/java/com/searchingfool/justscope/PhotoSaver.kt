// File: android/app/src/main/java/com/searchingfool/justscope/PhotoSaver.kt
// Description: Saves a JPEG to the phone's gallery (Pictures/justScope) through MediaStore. The entry is
//              written as pending and only published once all bytes are in, so a failed save never leaves a
//              broken photo behind. Returns the saved item's URI or throws; the caller logs and shows errors.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import android.os.Environment
import android.provider.MediaStore
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object PhotoSaver {
    fun fileName(now: Date = Date()): String =
        "justScope_" + SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(now) + ".jpg"

    /**
     * Software zoom for cameras with no zoom of their own: keeps the centre 1/zoom of the photo, turned upright
     * (the JPEG's orientation tag is applied to the pixels, since re-encoding drops the tag).
     */
    fun centreCrop(jpeg: ByteArray, zoom: Float): ByteArray {
        val orientation = ExifInterface(ByteArrayInputStream(jpeg))
            .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        val src = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) ?: throw IOException("could not read the photo to zoom it")
        val w = (src.width / zoom).toInt().coerceAtLeast(1); val h = (src.height / zoom).toInt().coerceAtLeast(1)
        val m = Matrix().apply {
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> postRotate(270f)
            }
        }
        val cropped = Bitmap.createBitmap(src, (src.width - w) / 2, (src.height - h) / 2, w, h, m, true)
        return ByteArrayOutputStream().also { cropped.compress(Bitmap.CompressFormat.JPEG, 95, it) }.toByteArray()
    }

    fun saveJpeg(context: Context, bytes: ByteArray, name: String = fileName()): Uri {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/justScope")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = resolver.insert(collection, values) ?: throw IOException("gallery refused a new photo entry")
        try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) } ?: throw IOException("could not open the photo for writing")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }
}
