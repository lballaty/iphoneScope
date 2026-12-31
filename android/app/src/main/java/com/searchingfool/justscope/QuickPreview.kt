// File: android/app/src/main/java/com/searchingfool/justscope/QuickPreview.kt
// Description: Quick preview of the shot (release plan J5, Design/Shutter-Delay.md): the thumbnail next to the shutter
//              shows the photo as soon as the camera hands over its JPEG, instead of after it has been adjusted, cropped
//              and saved (0.7-2 s later on the iPhone 12 at night). Decoded on its own thread, never the camera's or the
//              save thread: the JPEG's own EXIF thumbnail when it has one (a few ms), else the JPEG at a power-of-two
//              fraction (sampleSize, pure and JVM-tested), turned upright by its EXIF orientation. The saved photo's
//              thumbnail replaces it (shown wins: QuickPreview.shows). One decode per photo, ~160 px: no per-frame cost.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
// Created: 2026-12-30

package com.searchingfool.justscope

object QuickPreview {
    /** The thumbnail's long side in pixels (the slot is 48 dp; 160 px covers 3x screens). */
    const val TARGET_PX = 160

    /** BitmapFactory's inSampleSize for a [width] x [height] JPEG: the largest power of two keeping the short side >= [target]. */
    fun sampleSize(width: Int, height: Int, target: Int = TARGET_PX): Int {
        if (width <= 0 || height <= 0 || target <= 0) return 1
        var s = 1
        while (minOf(width, height) / (s * 2) >= target) s *= 2
        return s
    }

    /**
     * Whether the thumbnail shows the quick preview: a preview exists, and either it is newer than the last saved photo
     * ([previewSeq] > [savedSeq]) or the saved photo's own thumbnail is not loaded yet.
     */
    fun shows(hasPreview: Boolean, previewSeq: Int, savedSeq: Int, savedThumbLoaded: Boolean): Boolean =
        hasPreview && (previewSeq > savedSeq || !savedThumbLoaded)

    /** Decodes the preview (any thread but the camera's). Returns the bitmap and how ("exif thumbnail" / "sampled 1/N"). */
    fun decode(bytes: ByteArray): Pair<android.graphics.Bitmap, String>? {
        val exif = try { androidx.exifinterface.media.ExifInterface(java.io.ByteArrayInputStream(bytes)) } catch (e: Exception) { null }
        val degrees = exif?.rotationDegrees ?: 0
        var bmp = exif?.thumbnailBitmap
        var how = "exif thumbnail"
        if (bmp == null) {
            val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            val n = sampleSize(bounds.outWidth, bounds.outHeight)
            bmp = android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size,
                android.graphics.BitmapFactory.Options().apply { inSampleSize = n }) ?: return null
            how = "sampled 1/$n"
        }
        if (degrees != 0) {
            val m = android.graphics.Matrix().apply { postRotate(degrees.toFloat()) }
            bmp = android.graphics.Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
        }
        return bmp to how
    }
}
