// File: android/app/src/main/java/com/searchingfool/justscope/PhotoSaver.kt
// Description: Saves a JPEG to the phone's gallery through MediaStore, in the album folder PhotoNaming chooses
//              (Pictures/justScope, or Pictures/justScope – <session>), under the name PhotoNaming gives. The entry is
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
// AndroidX's ExifInterface: the platform one on older Android drops newer GPS tags (GPSHPositioningError).
import androidx.exifinterface.media.ExifInterface
import android.net.Uri
import android.os.Build
import java.io.ByteArrayInputStream
import java.io.File
import android.os.Environment
import android.provider.MediaStore
import java.io.IOException

object PhotoSaver {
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
        val src = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) ?: throw IOException("could not read the photo")
        return processBitmap(cacheDir, src, jpeg, softwareZoom, adjust, darkLevel)
    }

    /**
     * Same as [process] for a picture already decoded or built (a stack): [src] in the camera's layout, [exifFrom]
     * the JPEG whose orientation and camera details apply. [src] is recycled.
     */
    fun processBitmap(cacheDir: File, src: Bitmap, exifFrom: ByteArray, softwareZoom: Float, adjust: Adjustments, darkLevel: Float): ByteArray {
        val exif = ExifInterface(ByteArrayInputStream(exifFrom))
        val orientation = exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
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

    /** Grey copy of a JPEG decoded at 1/[sample] size (camera layout), for sharpness and alignment. */
    fun decodeGrey(jpeg: ByteArray, sample: Int): Triple<IntArray, Int, Int> {
        val b = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: throw IOException("could not read a frame")
        val px = IntArray(b.width * b.height)
        b.getPixels(px, 0, b.width, 0, 0, b.width, b.height)
        val out = Triple(IntArray(px.size) { Stacker.grey(px[it]) }, b.width, b.height)
        b.recycle()
        return out
    }

    /** Grey copy of the centre [size] x [size] region at 1/[sample], for fine alignment. */
    fun decodeGreyCentre(jpeg: ByteArray, sample: Int, size: Int): Triple<IntArray, Int, Int> {
        val dec = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            android.graphics.BitmapRegionDecoder.newInstance(jpeg, 0, jpeg.size)
        } else {
            DiagnosticsLog.info("photo.region_decoder", mapOf("api" to Build.VERSION.SDK_INT, "path" to "legacy"))
            android.graphics.BitmapRegionDecoder.newInstance(jpeg, 0, jpeg.size, false)
        } ?: throw IOException("could not read a frame")
        try {
            val s = minOf(size * sample, dec.width, dec.height)
            val l = (dec.width - s) / 2; val t = (dec.height - s) / 2
            val b = dec.decodeRegion(android.graphics.Rect(l, t, l + s, t + s), BitmapFactory.Options().apply { inSampleSize = sample })
            val px = IntArray(b.width * b.height)
            b.getPixels(px, 0, b.width, 0, 0, b.width, b.height)
            val out = Triple(IntArray(px.size) { Stacker.grey(px[it]) }, b.width, b.height)
            b.recycle()
            return out
        } finally {
            dec.recycle()
        }
    }

    /**
     * Writes into a saved photo, in place: the setup caption (ImageDescription, shown by gallery apps) and every
     * setting in full (UserComment) when [caption] is given, and the location and direction ([geo]: standard EXIF
     * GPS tags plus the detail in XMP) when given. The pixels are not re-encoded.
     */
    fun writeMetadata(context: Context, uri: Uri, caption: String?, fullJson: String?, geo: CaptureGeo?) {
        val gps = geo?.exifTags().orEmpty()
        context.contentResolver.openFileDescriptor(uri, "rw")?.use { pfd ->
            val exif = ExifInterface(pfd.fileDescriptor)
            // EXIF text fields are ASCII: plain-letter versions there; the exact (UTF-8) text goes into XMP.
            if (caption != null) exif.setAttribute(ExifInterface.TAG_IMAGE_DESCRIPTION, Captions.ascii(caption))
            if (fullJson != null) exif.setAttribute(ExifInterface.TAG_USER_COMMENT, Captions.asciiJson(fullJson))
            gps.forEach { (tag, value) -> exif.setAttribute(tag, value) }
            exif.saveAttributes()
        } ?: throw IOException("could not open the photo to add its caption")
        // Then the exact text as UTF-8 XMP, written into the file directly.
        val geoFields = geo?.fields().orEmpty()
        if (caption == null && fullJson == null && geoFields.isEmpty()) return
        val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: throw IOException("could not read the photo back")
        val withXmp = Captions.insertXmp(bytes, Captions.xmp(caption, fullJson, geoFields))
        context.contentResolver.openOutputStream(uri, "wt")?.use { it.write(withXmp) } ?: throw IOException("could not write the caption")
    }

    /**
     * Flip picture (FlipMode.kt, plan E13): [bytes] with the flip composed into their EXIF orientation, before the
     * first write (review E13 2026-12-27: the old way rewrote the whole file once more with saveAttributes()). The tag's
     * two bytes change in memory, nothing else (ExifOrientation). Null when there's nothing to do or no tag to change
     * (then [applyFlipAfterWrite] runs, logged).
     */
    private fun flippedBytes(bytes: ByteArray, flip: FlipMode, name: String): ByteArray? {
        if (flip == FlipMode.OFF) return null
        val was = ExifOrientation.read(bytes) ?: return null
        val now = flip.composeExif(was)
        val out = ExifOrientation.with(bytes, now) ?: return null
        DiagnosticsLog.info("flip.photo", mapOf("name" to name, "from" to was, "to" to now, "mode" to flip.key, "how" to "first write",
            "line" to "flip: photo $name orientation $was -> $now (${flip.key}, EXIF only, in the first write)"))
        return out
    }

    /** Fallback for a JPEG without an orientation tag: ExifInterface adds it (a second write of the file, logged). */
    private fun applyFlipAfterWrite(context: Context, uri: Uri, name: String, flip: FlipMode) {
        try {
            context.contentResolver.openFileDescriptor(uri, "rw")?.use { pfd ->
                val exif = ExifInterface(pfd.fileDescriptor)
                val was = exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
                val now = flip.composeExif(was)
                exif.setAttribute(ExifInterface.TAG_ORIENTATION, now.toString())
                exif.saveAttributes()
                DiagnosticsLog.info("flip.photo", mapOf("name" to name, "from" to was, "to" to now, "mode" to flip.key, "how" to "rewrite",
                    "line" to "flip: photo $name orientation $was -> $now (${flip.key}, EXIF only; no tag in the camera's file, so written a second time)"))
            }
        } catch (e: Exception) {
            DiagnosticsLog.warn("flip.photo_failed", mapOf("name" to name, "mode" to flip.key, "error" to (e.message ?: e.javaClass.simpleName),
                "line" to "flip: photo $name kept unflipped: ${e.message ?: e.javaClass.simpleName}"))
        }
    }

    /**
     * Saves [bytes] as [name] (PhotoNaming.next(…) + ".jpg") in the current album folder, with Flip picture [flip]: the
     * mode taken when the shutter was pressed and carried with the shot (review E13 2026-12-27), never read at save time.
     * Every photo goes through here, so Single, Burst, Stack, Lucky and the remote's copies all follow it.
     */
    fun saveJpeg(context: Context, bytes: ByteArray, name: String, flip: FlipMode): Uri {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            put(MediaStore.Images.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_PICTURES))
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = resolver.insert(collection, values) ?: throw IOException("gallery refused a new photo entry")
        try {
            val flipped = flippedBytes(bytes, flip, name)
            resolver.openOutputStream(uri)?.use { it.write(flipped ?: bytes) } ?: throw IOException("could not open the photo for writing")
            if (flipped == null && flip != FlipMode.OFF) applyFlipAfterWrite(context, uri, name, flip)
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    /**
     * Grey copy (0..255) of the [size] × [size] region at 1/[sample] centred on ([cx], [cy]) full-resolution pixels,
     * kept inside the photo: Stack's sharpness and fine alignment inside the eyepiece circle (plan B6, 2026-12-27).
     * Returns the grey values, their width and height, and the region's top-left corner in full-resolution pixels.
     * Android 11 has no newInstance(byte[], int, int): the older call is used there (logged).
     */
    fun decodeGreyRegion(jpeg: ByteArray, sample: Int, size: Int, cx: Double, cy: Double): GreyRegion {
        val dec = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
            android.graphics.BitmapRegionDecoder.newInstance(jpeg, 0, jpeg.size)
        } else {
            DiagnosticsLog.info("photo.region_decoder", mapOf("api" to android.os.Build.VERSION.SDK_INT, "path" to "legacy"))
            @Suppress("DEPRECATION")
            android.graphics.BitmapRegionDecoder.newInstance(jpeg, 0, jpeg.size, false)
        } ?: throw IOException("could not read a frame")
        try {
            val s = minOf(size * sample, dec.width, dec.height)
            val l = (cx - s / 2.0).toInt().coerceIn(0, dec.width - s); val t = (cy - s / 2.0).toInt().coerceIn(0, dec.height - s)
            val b = dec.decodeRegion(android.graphics.Rect(l, t, l + s, t + s), BitmapFactory.Options().apply { inSampleSize = sample })
            val px = IntArray(b.width * b.height)
            b.getPixels(px, 0, b.width, 0, 0, b.width, b.height)
            val out = GreyRegion(IntArray(px.size) { Stacker.grey(px[it]) }, b.width, b.height, l, t)
            b.recycle()
            return out
        } finally {
            dec.recycle()
        }
    }

    /** A decoded grey region: [g] ([w] × [h], 0..255) whose top-left is ([left], [top]) in full-resolution pixels. */
    class GreyRegion(val g: IntArray, val w: Int, val h: Int, val left: Int, val top: Int)
}
