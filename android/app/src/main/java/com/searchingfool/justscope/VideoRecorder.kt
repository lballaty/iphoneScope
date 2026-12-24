// File: android/app/src/main/java/com/searchingfool/justscope/VideoRecorder.kt
// Description: Video mode (counterpart of the iPhone app's VideoRecorder.swift): records the camera to an MP4 in
//              the gallery (Movies/justScope) with MediaRecorder reading from a camera surface. No sound (the app
//              has no microphone permission), 30 frames a second, at most 1920 px wide, upright via the
//              orientation hint. The gallery entry is written as pending and published on stop; a failed
//              recording is deleted rather than left broken. Size choice is pure (unit-tested).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.media.MediaRecorder
import android.net.Uri
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.util.Size
import android.view.Surface
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object VideoSize {
    /** Largest 4:3 size up to 1920 wide (matches the picture on screen), else the largest 16:9 up to 1920 wide. */
    fun choose(sizes: List<Pair<Int, Int>>): Pair<Int, Int>? {
        val fit = sizes.filter { it.first <= 1920 && it.second <= 1920 }
        fun ratio(r: Double) = fit.filter { kotlin.math.abs(it.first.toDouble() / it.second - r) < 0.02 }.maxByOrNull { it.first * it.second }
        return ratio(4.0 / 3) ?: ratio(16.0 / 9) ?: fit.maxByOrNull { it.first * it.second }
    }
}

class VideoRecorder(private val context: Context) {
    private var recorder: MediaRecorder? = null
    private var pfd: ParcelFileDescriptor? = null
    var uri: Uri? = null
        private set
    var surface: Surface? = null
        private set
    var startedAt = 0L
        private set

    /** Prepares a recording; the returned surface must be added to the camera session before [start]. */
    /** [position]: "Record location and direction" at the start of recording (written as the MP4's location). */
    fun prepare(size: Size, orientation: Int, position: GeoPosition? = null): Surface {
        val name = "justScope_" + SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date()) + ".mp4"
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/justScope")
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val u = context.contentResolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new video entry")
        uri = u
        val fd = context.contentResolver.openFileDescriptor(u, "w") ?: throw IOException("could not open the video for writing")
        pfd = fd
        val r = MediaRecorder(context)
        r.setVideoSource(MediaRecorder.VideoSource.SURFACE)
        r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        r.setOutputFile(fd.fileDescriptor)
        r.setVideoEncoder(MediaRecorder.VideoEncoder.H264)
        r.setVideoSize(size.width, size.height)
        r.setVideoFrameRate(30)
        r.setVideoEncodingBitRate((size.width * size.height * 30 * 0.2).toInt().coerceIn(4_000_000, 20_000_000))
        r.setOrientationHint(orientation)
        position?.let { r.setLocation(it.latitude.toFloat(), it.longitude.toFloat()) }
        r.prepare()
        recorder = r
        return r.surface.also { surface = it }
    }

    fun start() {
        recorder?.start()
        startedAt = android.os.SystemClock.elapsedRealtime()
    }

    /** Stops and publishes the video. Returns its gallery address, or throws (and deletes the entry) on failure. */
    fun stop(): Uri {
        val u = uri ?: throw IOException("no recording")
        try {
            recorder?.stop()
            val values = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
            context.contentResolver.update(u, values, null, null)
            return u
        } catch (e: Exception) {
            runCatching { context.contentResolver.delete(u, null, null) }
            throw e
        } finally {
            release()
        }
    }

    /** Abandons a prepared or running recording and removes its gallery entry. */
    fun cancel() {
        runCatching { recorder?.stop() }
        uri?.let { u -> runCatching { context.contentResolver.delete(u, null, null) } }
        release()
    }

    private fun release() {
        runCatching { recorder?.release() }
        runCatching { pfd?.close() }
        recorder = null; pfd = null; surface = null; uri = null
    }
}
