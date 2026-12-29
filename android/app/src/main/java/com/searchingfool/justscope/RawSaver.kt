// File: android/app/src/main/java/com/searchingfool/justscope/RawSaver.kt
// Description: "RAW (DNG) too": writes the camera's RAW frame as a DNG file next to the photo (Pictures/justScope),
//              with Android's DngCreator, using the capture result of the same exposure so the file carries the
//              right colour matrices, exposure and orientation. As on the iPhone, RAW is the full, unzoomed,
//              unprocessed frame: picture adjustments and zoom do not apply to it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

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
