// File: android/app/src/main/java/com/searchingfool/justscope/StackTiff.kt
// Description: Stack with "RAW (DNG) too" on (J15, Design/RAW-And-High-Resolution.md): the combined result saved as a
//              16-bit TIFF next to the stack photo (Pictures/justScope, "<stack name>_16bit.tif"), straight from the stack's
//              linear-light sums (StackAccumulator.linearSample) encoded with the sRGB curve, so the precision averaging
//              adds (about log2(N)/2 bits in the shadows) is kept instead of being cut to 8 bits. Orientation from the
//              stack's reference frame, with Flip picture composed in, as a TIFF tag (no pixel rotation). Uncompressed
//              (Tiff16's baseline writer): ~6 bytes a pixel. A failure never touches the stack photo (already saved).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): also the long stack's and Long exposure's running mean (RunningMean.linearSample)

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import java.io.IOException
import kotlin.math.pow
import kotlin.math.roundToInt

object StackTiff {
    /** Linear light 0..1 (clamped) to a 16-bit sRGB-encoded sample. */
    fun encode16(linear: Double): Int {
        val l = linear.coerceIn(0.0, 1.0)
        val e = if (l <= 0.0031308) 12.92 * l else 1.055 * l.pow(1 / 2.4) - 0.055
        return (e * 65535).roundToInt().coerceIn(0, 65535)
    }

    /** Writes [acc]'s average as "<baseName>_16bit.tif"; returns the gallery entry and its size in bytes. */
    fun save(context: Context, acc: StackAccumulator, baseName: String, exifOrientation: Int): Pair<Uri, Long> =
        save(context, acc.w, acc.h, baseName, exifOrientation) { acc.linearSample(it) }

    /** Writes the long stack's running mean (long stack and Long exposure, build 13) as "<baseName>_16bit.tif". */
    fun save(context: Context, mean: RunningMean, baseName: String, exifOrientation: Int): Pair<Uri, Long> =
        save(context, mean.w, mean.h, baseName, exifOrientation) { mean.linearSample(it) }

    /** [linear]: sample i (R G B per pixel, rows top first) in linear light 0..1. */
    fun save(context: Context, w: Int, h: Int, baseName: String, exifOrientation: Int, linear: (Int) -> Double): Pair<Uri, Long> {
        val name = "${baseName}_16bit.tif"
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/tiff")
            put(MediaStore.Images.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_PICTURES))
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new TIFF entry")
        try {
            // The buffered stream is the one closed (and so flushed) by use.
            resolver.openOutputStream(uri)?.buffered(1 shl 16)?.use { out ->
                Tiff16.write(out, w, h, orientation = exifOrientation) { encode16(linear(it)) }
            } ?: throw IOException("could not open the TIFF for writing")
            values.clear(); values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri to (w.toLong() * h * 6 + 256)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }
}
