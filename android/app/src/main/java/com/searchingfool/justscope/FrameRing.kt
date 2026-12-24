// File: android/app/src/main/java/com/searchingfool/justscope/FrameRing.kt
// Description: Live-frame shooting (counterpart of the iPhone app's FrameBurst.swift):
//              - pre-capture: while on (0.5–2 s), the last moments of the live picture are kept in memory, 10 frames
//                a second, and a press saves them with the shot, so a take-off just before the press is not missed;
//              - high-speed burst: Burst takes its frames from the live stream (every frame, ~30 a second, at the
//                live frames' resolution) instead of full-size photos, then ranks and keeps them like Burst.
//              Frames are copied out of the camera's buffers as NV21 (the camera's small pool must never run dry)
//              and turned into upright JPEGs only when saved. yuvToNv21 is pure (unit-tested).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.ExifInterface
import android.media.Image
import java.io.ByteArrayOutputStream
import java.io.File

/** One copied live frame. */
class LiveFrame(val nv21: ByteArray, val w: Int, val h: Int, val atMs: Long, val rotation: Float)

object Yuv {
    /**
     * YUV_420_888 planes → NV21 (Y, then V/U interleaved). [y], [u], [v] are the planes' bytes from their start,
     * with the given row and pixel strides.
     */
    fun yuvToNv21(y: ByteArray, u: ByteArray, v: ByteArray, w: Int, h: Int, yRowStride: Int, uvRowStride: Int, uvPixelStride: Int): ByteArray {
        val out = ByteArray(w * h * 3 / 2)
        var o = 0
        for (r in 0 until h) { System.arraycopy(y, r * yRowStride, out, o, w); o += w }
        for (r in 0 until h / 2) for (c in 0 until w / 2) {
            val i = r * uvRowStride + c * uvPixelStride
            out[o++] = v[i]; out[o++] = u[i]
        }
        return out
    }

    fun fromImage(img: Image): ByteArray {
        // From the start of each plane: the analysis has usually read the brightness plane already, and a
        // duplicate keeps that read position (found in testing: the copied pictures came out black).
        fun bytes(p: Image.Plane) = p.buffer.duplicate().also { it.rewind() }.let { b -> ByteArray(b.remaining()).also { b.get(it) } }
        val p = img.planes
        // Rows can stop short of the stride on the last line; pad so indexing by stride stays in range.
        fun padded(b: ByteArray, need: Int) = if (b.size >= need) b else b.copyOf(need)
        val y = padded(bytes(p[0]), p[0].rowStride * img.height)
        val uvNeed = p[1].rowStride * (img.height / 2)
        return yuvToNv21(y, padded(bytes(p[1]), uvNeed), padded(bytes(p[2]), uvNeed), img.width, img.height,
            p[0].rowStride, p[1].rowStride, p[1].pixelStride)
    }

    /** An upright-tagged JPEG of a live frame (EXIF orientation from the sensor), for the normal save path. */
    fun toJpeg(f: LiveFrame, orientation: Int, cacheDir: File): ByteArray {
        val out = ByteArrayOutputStream()
        YuvImage(f.nv21, ImageFormat.NV21, f.w, f.h, null).compressToJpeg(Rect(0, 0, f.w, f.h), 92, out)
        val tmp = File.createTempFile("justscope-live-", ".jpg", cacheDir)
        try {
            tmp.writeBytes(out.toByteArray())
            ExifInterface(tmp.absolutePath).apply {
                setAttribute(ExifInterface.TAG_ORIENTATION, RawSaver.exifOrientation(orientation).toString())
                saveAttributes()
            }
            return tmp.readBytes()
        } finally {
            tmp.delete()
        }
    }
}

/** The pre-capture ring: the last [seconds] of live frames at 10 a second. Thread-safe. */
class PreCaptureRing {
    private val frames = ArrayDeque<LiveFrame>()
    private var lastAddMs = 0L

    @Synchronized fun wants(nowMs: Long, seconds: Float) = seconds > 0f && nowMs - lastAddMs >= 100

    @Synchronized fun add(f: LiveFrame, seconds: Float) {
        lastAddMs = f.atMs
        frames.addLast(f)
        while (frames.isNotEmpty() && f.atMs - frames.first().atMs > seconds * 1000) frames.removeFirst()
    }

    /** Frames taken before [beforeMs], oldest first; the ring is emptied. */
    @Synchronized fun take(beforeMs: Long): List<LiveFrame> = frames.filter { it.atMs < beforeMs }.also { frames.clear() }

    @Synchronized fun clear() = frames.clear()
}
