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
import java.io.File
import android.os.Environment
import android.provider.MediaStore
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object PhotoSaver {
    fun fileName(now: Date = Date()): String =
        "justScope_" + SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(now) + ".jpg"

    /** EXIF details kept when a photo is re-encoded (camera, time, exposure, lens). Orientation is applied instead. */
    private val KEPT_TAGS = listOf(
        ExifInterface.TAG_MAKE, ExifInterface.TAG_MODEL, ExifInterface.TAG_DATETIME, ExifInterface.TAG_DATETIME_ORIGINAL,
        ExifInterface.TAG_DATETIME_DIGITIZED, ExifInterface.TAG_OFFSET_TIME, ExifInterface.TAG_OFFSET_TIME_ORIGINAL,
        ExifInterface.TAG_SUBSEC_TIME_ORIGINAL, ExifInterface.TAG_EXPOSURE_TIME, ExifInterface.TAG_F_NUMBER,
        ExifInterface.TAG_ISO_SPEED_RATINGS,ExifInterface.TAG_FOCAL_LENGTH, ExifInterface.TAG_FOCAL_LENGTH_IN_35MM_FILM,
        ExifInterface.TAG_EXPOSURE_BIAS_VALUE, ExifInterface.TAG_WHITE_BALANCE, ExifInterface.TAG_FLASH,
        ExifInterface.TAG_APERTURE_VALUE, ExifInterface.TAG_SHUTTER_SPEED_VALUE, ExifInterface.TAG_DIGITAL_ZOOM_RATIO,
    )

    /**
     * Turns the camera's JPEG into the saved photo: upright, cropped to the centre 1/[softwareZoom] (cameras with no
     * zoom of their own), with the picture adjustments applied; camera details kept. Returns [jpeg] unchanged when
     * there is nothing to do.
     */
    fun process(cacheDir: File, jpeg: ByteArray, softwareZoom: Float, adjust: Adjustments, darkLevel: Float): ByteArray {
        if (softwareZoom <= 1.01f && adjust.isNeutral) return jpeg
        val exif = ExifInterface(ByteArrayInputStream(jpeg))
        val orientation = exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        val opts = BitmapFactory.Options().apply { inMutable = false }
        val src = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size, opts) ?: throw IOException("could not read the photo")
        val z = softwareZoom.coerceAtLeast(1f)
        val w = (src.width / z).toInt().coerceAtLeast(1); val h = (src.height / z).toInt().coerceAtLeast(1)
        val m = Matrix().apply {
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> postRotate(270f)
            }
        }
        var bmp = Bitmap.createBitmap(src, (src.width - w) / 2, (src.height - h) / 2, w, h, m, true)
        if (bmp !== src) src.recycle()
        if (!adjust.isNeutral) {
            // At most one photo-sized pixel array plus one bitmap at a time (12 MP ≈ 50 MB each).
            val bw = bmp.width; val bh = bmp.height
            val px = IntArray(bw * bh)
            bmp.getPixels(px, 0, bw, 0, 0, bw, bh)
            bmp.recycle()
            PictureAdjust.applyInPlace(px, bw, bh, adjust, darkLevel)
            bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
            bmp.setPixels(px, 0, bw, 0, 0, bw, bh)
        }
        // Encode, then copy the camera details onto the new file.
        val tmp = File.createTempFile("justscope-", ".jpg", cacheDir)
        try {
            tmp.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 95, it) }
            bmp.recycle()
            val outExif = ExifInterface(tmp.absolutePath)
            KEPT_TAGS.forEach { t -> exif.getAttribute(t)?.let { outExif.setAttribute(t, it) } }
            outExif.setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL.toString())
            outExif.setAttribute(ExifInterface.TAG_SOFTWARE, "justScope Android ${BuildConfig.VERSION_NAME}")
            outExif.saveAttributes()
            return tmp.readBytes()
        } finally {
            tmp.delete()
        }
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
