// File: android/app/src/main/java/com/searchingfool/justscope/PhotoSaver.kt
// Description: Saves a JPEG to the phone's gallery through MediaStore, in the album folder PhotoNaming chooses
//              (Pictures/justScope, or Pictures/justScope – <session>), under the name PhotoNaming gives. The entry is
//              written as pending and only published once all bytes are in, so a failed save never leaves a
//              broken photo behind. Returns the saved item's URI or throws; the caller logs and shows errors.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): photos' aspect ratio, cropped on the upright picture when saved (JPEG 95, camera EXIF
//               copied with the new pixel size, the setup record written after); the crop made per photo for its setup
//               record (cropOf); a whole-picture copy for a Repeat timelapse; a crop that fails saves the photo whole
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): every saved photo's way up logged from the bytes written ([PHOTO_ORIENTATION],
//               the iPhone's line)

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
    /**
     * EXIF details kept when a photo is re-encoded (camera, time, exposure, lens, and any position the camera wrote).
     * Orientation is applied instead; the pixel size is the new picture's. The app's own location, direction and setup
     * record are written after the save (writeMetadata), so a cropped photo gets them too.
     */
    private val KEPT_TAGS = listOf(
        ExifInterface.TAG_MAKE, ExifInterface.TAG_MODEL, ExifInterface.TAG_DATETIME, ExifInterface.TAG_DATETIME_ORIGINAL,
        ExifInterface.TAG_DATETIME_DIGITIZED, ExifInterface.TAG_OFFSET_TIME, ExifInterface.TAG_OFFSET_TIME_ORIGINAL,
        ExifInterface.TAG_SUBSEC_TIME_ORIGINAL, ExifInterface.TAG_EXPOSURE_TIME, ExifInterface.TAG_F_NUMBER,
        ExifInterface.TAG_ISO_SPEED_RATINGS,ExifInterface.TAG_FOCAL_LENGTH, ExifInterface.TAG_FOCAL_LENGTH_IN_35MM_FILM,
        ExifInterface.TAG_EXPOSURE_BIAS_VALUE, ExifInterface.TAG_WHITE_BALANCE, ExifInterface.TAG_FLASH,
        ExifInterface.TAG_APERTURE_VALUE, ExifInterface.TAG_SHUTTER_SPEED_VALUE, ExifInterface.TAG_DIGITAL_ZOOM_RATIO,
        // feat/aspectratio: a cropped photo keeps everything else the camera recorded too.
        ExifInterface.TAG_OFFSET_TIME_DIGITIZED, ExifInterface.TAG_SUBSEC_TIME, ExifInterface.TAG_SUBSEC_TIME_DIGITIZED,
        ExifInterface.TAG_LENS_MAKE, ExifInterface.TAG_LENS_MODEL, ExifInterface.TAG_LENS_SPECIFICATION,
        ExifInterface.TAG_METERING_MODE, ExifInterface.TAG_EXPOSURE_PROGRAM, ExifInterface.TAG_EXPOSURE_MODE,
        ExifInterface.TAG_SCENE_CAPTURE_TYPE, ExifInterface.TAG_LIGHT_SOURCE, ExifInterface.TAG_COLOR_SPACE,
        ExifInterface.TAG_BRIGHTNESS_VALUE, ExifInterface.TAG_MAX_APERTURE_VALUE,
        ExifInterface.TAG_GPS_VERSION_ID, ExifInterface.TAG_GPS_LATITUDE, ExifInterface.TAG_GPS_LATITUDE_REF,
        ExifInterface.TAG_GPS_LONGITUDE, ExifInterface.TAG_GPS_LONGITUDE_REF, ExifInterface.TAG_GPS_ALTITUDE,
        ExifInterface.TAG_GPS_ALTITUDE_REF, ExifInterface.TAG_GPS_TIMESTAMP, ExifInterface.TAG_GPS_DATESTAMP,
        ExifInterface.TAG_GPS_PROCESSING_METHOD, ExifInterface.TAG_GPS_IMG_DIRECTION, ExifInterface.TAG_GPS_IMG_DIRECTION_REF,
    )

    /**
     * Copies the camera details of [exif] onto the re-encoded JPEG file [path] ([width] x [height] px, upright): the kept
     * tags, orientation normal, the new pixel size and the app as the software. (Checked on a phone: ExifInterface
     * cannot write on the JVM test classpath, where android.util.Pair is a stub.)
     */
    fun copyMetadata(exif: ExifInterface, path: String, width: Int, height: Int, software: String) {
        val outExif = ExifInterface(path)
        KEPT_TAGS.forEach { t -> exif.getAttribute(t)?.let { outExif.setAttribute(t, it) } }
        outExif.setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL.toString())
        outExif.setAttribute(ExifInterface.TAG_SOFTWARE, software)
        outExif.setAttribute(ExifInterface.TAG_PIXEL_X_DIMENSION, width.toString())
        outExif.setAttribute(ExifInterface.TAG_PIXEL_Y_DIMENSION, height.toString())
        outExif.setAttribute(ExifInterface.TAG_IMAGE_WIDTH, width.toString())
        outExif.setAttribute(ExifInterface.TAG_IMAGE_LENGTH, height.toString())
        outExif.saveAttributes()
    }

    // ---- photos' aspect ratio (AspectRatio.kt, feat/aspectratio) ------------------------------------------------------

    /**
     * What a crop did to one photo, for its setup record (aspectRatio, cropRect, cropSource) and a Repeat timelapse
     * ([native]: the whole picture, at most 1920 px, when the caller asked for it).
     */
    class CropDone(val crop: AspectCrop, val rect: PhotoRect, val photoW: Int, val photoH: Int, val native: File?)

    /** Crops made, by their output bytes (weak: identity keys, dropped with the bytes) until saveJpeg names the photo. */
    private val doneByBytes = java.util.WeakHashMap<ByteArray, CropDone>()
    /** Crops of the photos saved lately, by URI (the setup record is written right after the save; 64 kept). */
    private val doneByUri = object : LinkedHashMap<String, CropDone>() {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, CropDone>?) = size > 64
    }

    /** The crop made for the saved photo [uri], or null when it was saved whole. */
    fun cropOf(uri: Uri): CropDone? = synchronized(doneByUri) { doneByUri[uri.toString()] }

    /** The longest side of a timelapse's whole-picture copy (the timelapse is never larger). */
    private const val NATIVE_LONG = 1920

    /**
     * Crops the upright [bmp] to [crop] (photos' aspect ratio, taken at the press). Returns the cropped picture ([bmp]
     * recycled) or [bmp] itself when nothing is cropped or the crop fails (logged: the photo is saved whole, never lost).
     * [nativeTo]: also write the whole picture there, at most 1920 px (a Repeat timelapse keeps the whole picture).
     */
    private fun cropped(bmp: Bitmap, crop: AspectCrop?, nativeTo: File?): Pair<Bitmap, CropDone?> {
        if (crop == null || crop.isWhole) return bmp to null
        return try {
            val native = nativeTo?.let { f -> writeNative(bmp, f); f }
            val r = crop.photoRect(bmp.width, bmp.height)
            if (r.width == bmp.width && r.height == bmp.height) return bmp to null
            val out = Bitmap.createBitmap(bmp, r.x, r.y, r.width, r.height)
            val done = CropDone(crop, r, bmp.width, bmp.height, native)
            DiagnosticsLog.info("aspect_ratio.crop", mapOf("code" to "ASPECT_CROP", "ratio" to crop.ratio.recordName,
                "cropRect" to AspectCrop.rectText(r), "cropSource" to crop.source, "photo" to "${bmp.width}x${bmp.height}",
                "clamped" to crop.clamped, "timelapseCopy" to (native != null),
                "line" to AspectRatioLog.cropped(crop, bmp.width, bmp.height, r)))
            if (out !== bmp) bmp.recycle()
            out to done
        } catch (e: Throwable) {   // OutOfMemoryError included: the photo is saved whole
            val why = e.message ?: e.javaClass.simpleName
            DiagnosticsLog.warn("aspect_ratio.crop_failed", mapOf("code" to "ASPECT_CROP", "ratio" to crop.ratio.recordName,
                "exception" to e.javaClass.simpleName, "message" to why, "line" to AspectRatioLog.failed(crop, why)))
            bmp to null
        }
    }

    /** The whole upright picture at most [NATIVE_LONG] px, JPEG 90, for a Repeat timelapse. */
    private fun writeNative(bmp: Bitmap, f: File) {
        val s = minOf(1f, NATIVE_LONG.toFloat() / maxOf(bmp.width, bmp.height))
        val small = if (s < 1f) Bitmap.createScaledBitmap(bmp, (bmp.width * s).toInt().coerceAtLeast(1), (bmp.height * s).toInt().coerceAtLeast(1), true) else bmp
        try {
            f.outputStream().use { small.compress(Bitmap.CompressFormat.JPEG, 90, it) }
        } finally {
            if (small !== bmp) small.recycle()
        }
    }

    /**
     * Turns the camera's JPEG into the saved photo: upright, cropped to the centre 1/[softwareZoom] (cameras with no
     * zoom of their own), with the picture adjustments applied, cropped to photos' aspect ratio [crop] (taken at the
     * press); camera details kept. Returns [jpeg] unchanged when there is nothing to do. [nativeTo]: see [cropped].
     */
    fun process(cacheDir: File, jpeg: ByteArray, softwareZoom: Float, adjust: Adjustments, darkLevel: Float,
                crop: AspectCrop? = null, nativeTo: File? = null): ByteArray {
        if (softwareZoom <= 1.01f && adjust.isNeutral && (crop == null || crop.isWhole)) return jpeg
        val src = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) ?: throw IOException("could not read the photo")
        return processBitmap(cacheDir, src, jpeg, softwareZoom, adjust, darkLevel, crop, nativeTo)
    }

    /**
     * Same as [process] for a picture already decoded or built (a stack): [src] in the camera's layout, [exifFrom]
     * the JPEG whose orientation and camera details apply. [src] is recycled.
     */
    fun processBitmap(cacheDir: File, src: Bitmap, exifFrom: ByteArray, softwareZoom: Float, adjust: Adjustments, darkLevel: Float,
                      crop: AspectCrop? = null, nativeTo: File? = null): ByteArray {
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
        // Photos' aspect ratio: last, on the upright adjusted picture (the live picture's space), so the timelapse's
        // whole-picture copy looks like the photos and the adjustments see the same picture as without a crop.
        val (afterCrop, cropDone) = cropped(bmp, crop, nativeTo)
        bmp = afterCrop
        // Encode (95: AspectCrop.ENCODE_QUALITY), then copy the camera details onto the new file.
        val tmp = File.createTempFile("justscope-", ".jpg", cacheDir)
        try {
            val outW = bmp.width; val outH = bmp.height
            tmp.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, AspectCrop.ENCODE_QUALITY, it) }
            bmp.recycle()
            copyMetadata(exif, tmp.absolutePath, outW, outH, "justScope Android ${BuildConfig.VERSION_NAME}")
            val out = tmp.readBytes()
            if (cropDone != null) synchronized(doneByBytes) { doneByBytes[out] = cropDone }
            return out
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
    /**
     * Build 13 phone hold (Design/Phone-Hold.md): the saved photo's way up, read from the bytes written, the iPhone's line
     * "photo orientation [PHOTO_ORIENTATION] name=… stored=4032x3024 exif=6 upright=3024x4032 portrait". Reads the header
     * only (bounds decode and the EXIF tag in memory). Never fails a save.
     */
    private fun logOrientation(bytes: ByteArray, name: String) {
        try {
            val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o)
            val line = PhotoOrientationLine.text(name, o.outWidth, o.outHeight, ExifOrientation.read(bytes) ?: 1)
            DiagnosticsLog.info("photo.orientation", mapOf("code" to "PHOTO_ORIENTATION", "line" to line))
        } catch (e: Exception) {
            DiagnosticsLog.warn("photo.orientation", mapOf("code" to "PHOTO_ORIENTATION", "exception" to e.javaClass.simpleName,
                "line" to "photo orientation [PHOTO_ORIENTATION] name=$name unreadable"))
        }
    }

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
            // Photos' aspect ratio: the crop made for these bytes now belongs to this photo (its setup record).
            synchronized(doneByBytes) { doneByBytes.remove(bytes) }?.let { d -> synchronized(doneByUri) { doneByUri[uri.toString()] = d } }
            logOrientation(flipped ?: bytes, name)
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
