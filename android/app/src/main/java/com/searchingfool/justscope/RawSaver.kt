// File: android/app/src/main/java/com/searchingfool/justscope/RawSaver.kt
// Description: "RAW (DNG) too": writes the camera's RAW frame as a DNG file next to the photo (Pictures/justScope),
//              with Android's DngCreator, using the capture result of the same exposure so the file carries the
//              right colour matrices, exposure and orientation. As on the iPhone, RAW is the full, unzoomed,
//              unprocessed frame: picture adjustments and zoom do not apply to it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): Burst RAW: saveToFile (each frame's DNG to the cache as it arrives) and publish (a kept
//               photo's DNG into the gallery under the photo's name)

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.DngCreator
import android.media.ExifInterface
import android.media.Image
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import java.io.IOException

object RawSaver {
    fun exifOrientation(degrees: Int) = when (((degrees % 360) + 360) % 360) {
        90 -> ExifInterface.ORIENTATION_ROTATE_90
        180 -> ExifInterface.ORIENTATION_ROTATE_180
        270 -> ExifInterface.ORIENTATION_ROTATE_270
        else -> ExifInterface.ORIENTATION_NORMAL
    }

    /**
     * Burst RAW (build 13): writes [image] as a DNG to [file] (the app's cache), as it arrives, so the RAW reader's image
     * can be released at once; [publish] later moves a kept photo's DNG into the gallery. Closes nothing.
     */
    fun saveToFile(chars: CameraCharacteristics, result: CaptureResult, image: Image, orientation: Int, file: java.io.File,
                   position: GeoPosition? = null, flip: FlipMode = FlipMode.OFF): Long {
        try {
            DngCreator(chars, result).use { dng ->
                dng.setOrientation(flip.composeExif(exifOrientation(orientation)))
                position?.let { p ->
                    dng.setLocation(android.location.Location("justScope").apply {
                        latitude = p.latitude; longitude = p.longitude; time = p.timeMs; accuracy = p.horizontalAccuracyM.toFloat()
                    })
                }
                java.io.FileOutputStream(file).buffered(1 shl 16).use { dng.writeImage(it, image) }
            }
            return file.length()
        } catch (e: Exception) {
            file.delete()
            throw e
        }
    }

    /** Copies a burst DNG written by [saveToFile] into the gallery as [baseName].dng (its photo's name); deletes [file]. */
    fun publish(context: Context, file: java.io.File, baseName: String): Uri {
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "$baseName.dng")
            put(MediaStore.Images.Media.MIME_TYPE, "image/x-adobe-dng")
            put(MediaStore.Images.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_PICTURES))
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new RAW entry")
        try {
            resolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out, 1 shl 16) } }
                ?: throw IOException("could not open the RAW file")
            values.clear(); values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            file.delete()
            return uri
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    /** Writes [image] (RAW_SENSOR) as a DNG named [baseName].dng. Closes nothing: the caller closes the image. */
    fun save(context: Context, chars: CameraCharacteristics, result: CaptureResult, image: Image, orientation: Int, baseName: String,
             position: GeoPosition? = null, flip: FlipMode = FlipMode.OFF): Uri {
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "$baseName.dng")
            put(MediaStore.Images.Media.MIME_TYPE, "image/x-adobe-dng")
            put(MediaStore.Images.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_PICTURES))
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new RAW entry")
        try {
            DngCreator(chars, result).use { dng ->
                // Flip picture (FlipMode.kt): EXIF only, the mode taken at the press and carried with the shot.
                dng.setOrientation(flip.composeExif(exifOrientation(orientation)))
                // "Record location and direction": the DNG's own GPS position (DngCreator writes latitude,
                // longitude and the fix time; the processed partner carries the direction and detail).
                position?.let { p ->
                    dng.setLocation(android.location.Location("justScope").apply {
                        latitude = p.latitude; longitude = p.longitude; time = p.timeMs; accuracy = p.horizontalAccuracyM.toFloat()
                    })
                }
                resolver.openOutputStream(uri)?.use { dng.writeImage(it, image) } ?: throw IOException("could not open the RAW file")
            }
            values.clear(); values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }
}
