// File: android/app/src/main/java/com/searchingfool/justscope/VideoRecorder.kt
// Description: Video mode (counterpart of the iPhone app's VideoRecorder.swift): records the camera to an MP4 in
//              the gallery (Movies/justScope) with MediaRecorder reading from a surface. No sound (the app
//              has no microphone permission), 30 frames a second, at most 1920 px wide, upright via the
//              orientation hint. With picture adjustments on, the camera draws into a GPU step (VideoGl) that
//              adjusts every frame and passes it on to the recorder; if that step cannot be set up the video is
//              recorded directly (unadjusted) and the reason logged. After recording, before the video is
//              published, [stop]'s hook writes the setup record and location (CaptureMetadata → Mp4Xmp). The
//              frames and frame rate actually in the file are measured and logged. The gallery entry is written
//              as pending and published on stop; a failed recording is deleted rather than left broken.
//              Size choice is pure (unit-tested).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.graphics.SurfaceTexture
import android.hardware.camera2.params.StreamConfigurationMap
import android.media.MediaMetadataRetriever
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.os.SystemClock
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

    /** Sizes both the recorder and the GPU step (a SurfaceTexture) can take; the recorder's own list if none. */
    fun recordable(recorder: List<Pair<Int, Int>>, texture: List<Pair<Int, Int>>): List<Pair<Int, Int>> =
        recorder.filter { it in texture }.ifEmpty { recorder }

    fun recordable(map: StreamConfigurationMap): List<Pair<Int, Int>> = recordable(
        map.getOutputSizes(MediaRecorder::class.java).map { it.width to it.height },
        map.getOutputSizes(SurfaceTexture::class.java).orEmpty().map { it.width to it.height })
}

class VideoRecorder(private val context: Context) {
    private var recorder: MediaRecorder? = null
    private var pfd: ParcelFileDescriptor? = null
    private var gl: VideoGl? = null
    var uri: Uri? = null
        private set
    /** The surface the camera draws into: the GPU step's input with adjustments on, else the recorder's own. */
    var surface: Surface? = null
        private set
    var startedAt = 0L
        private set
    /** Where and which way at the start of the recording (written into the video by [stop]'s hook). */
    var geo: CaptureGeo? = null
        private set
    /** True while the frames go through the GPU adjustments. */
    val adjusting get() = gl != null
    private var size: Size? = null

    /**
     * Prepares a recording; the returned surface must be added to the camera session before [start].
     * [position]: "Record location and direction" at the start of recording (written as the MP4's ©xyz location).
     * [adjust]: picture adjustments for every frame (null or neutral: recorded directly). [darkLevel]: the picture's
     * dark level for Haze, read on the GPU thread twice a second. [geo]: kept as [geo] for the record after stopping.
     */
    fun prepare(size: Size, orientation: Int, position: GeoPosition? = null, adjust: Adjustments? = null,
                darkLevel: () -> Float = { 0f }, geo: CaptureGeo? = null): Surface {
        this.geo = geo
        this.size = size
        val name = PhotoNaming.next(context, ShootMode.VIDEO) + ".mp4"
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_MOVIES))
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val u = context.contentResolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new video entry")
        uri = u
        val fd = context.contentResolver.openFileDescriptor(u, "w") ?: throw IOException("could not open the video for writing")
        pfd = fd
        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(context)
        } else {
            DiagnosticsLog.info("video.recorder", mapOf("api" to Build.VERSION.SDK_INT, "path" to "legacy"))
            MediaRecorder()
        }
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
        val direct = r.surface
        if (adjust == null || adjust.isNeutral) {
            DiagnosticsLog.info("video.path", mapOf("path" to "direct", "why" to "no adjustments", "size" to "${size.width}x${size.height}"))
            return direct.also { surface = it }
        }
        return try {
            val g = VideoGl.start(direct, size.width, size.height, adjust, darkLevel)
            gl = g
            DiagnosticsLog.info("video.path", mapOf("path" to "gpu", "size" to "${size.width}x${size.height}", "setupMs" to g.setupMs,
                "renderer" to g.renderer, "adjustments" to adjust.toString()))
            g.inputSurface.also { surface = it }
        } catch (e: Throwable) {
            // As on the iPhone, a video without adjustments rather than no video.
            DiagnosticsLog.error("video.gpu_setup_failed", mapOf("size" to "${size.width}x${size.height}", "fallback" to "direct, unadjusted"), e)
            direct.also { surface = it }
        }
    }

    fun start() {
        recorder?.start()
        startedAt = SystemClock.elapsedRealtime()
    }

    /**
     * Stops and publishes the video. Returns its gallery address, or throws (and deletes the entry) on failure.
     * [beforePublish] runs once the file is complete and before it appears in the gallery (for the setup record);
     * a failure there is logged and the video is still saved.
     */
    fun stop(beforePublish: ((Uri) -> Unit)? = null): Uri {
        val u = uri ?: throw IOException("no recording")
        try {
            gl?.stopFrames()
            recorder?.stop()
            gl?.let { DiagnosticsLog.info("video.gpu_frames", it.stats.summary()) }
            runCatching { pfd?.close() }; pfd = null
            logFile(u)
            if (beforePublish != null) try {
                beforePublish(u)
            } catch (e: Exception) {
                DiagnosticsLog.error("video.record_failed", emptyMap(), e)
            }
            val values = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
            context.contentResolver.update(u, values, null, null)
            return u
        } catch (e: Exception) {
            gl?.let { DiagnosticsLog.warn("video.gpu_frames", it.stats.summary()) }
            runCatching { context.contentResolver.delete(u, null, null) }
            throw e
        } finally {
            release()
        }
    }

    /** What the finished file holds: frames, length, frame rate, bytes (both paths, so they can be compared). */
    private fun logFile(u: Uri) {
        try {
            val mmr = MediaMetadataRetriever()
            try {
                mmr.setDataSource(context, u)
                val frames = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)?.toLongOrNull()
                val ms = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                val bytes = context.contentResolver.openFileDescriptor(u, "r")?.use { it.statSize }
                val fps = if (frames != null && ms != null && ms > 0) Math.round(frames * 10000.0 / ms) / 10.0 else null
                // A 30 fps recording that held fewer frames than its length allows lost frames somewhere.
                val expected = ms?.let { Math.round(it * 30 / 1000.0) }
                DiagnosticsLog.info("video.file", mapOf("path" to if (gl != null) "gpu" else "direct", "size" to size?.toString(),
                    "frames" to frames, "ms" to ms, "fps" to fps, "framesShort" to if (frames != null && expected != null) (expected - frames).coerceAtLeast(0) else null,
                    "bytes" to bytes))
            } finally {
                mmr.release()
            }
        } catch (e: Exception) {
            DiagnosticsLog.warn("video.file_unreadable", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }

    /** Abandons a prepared or running recording and removes its gallery entry. */
    fun cancel() {
        gl?.stopFrames()
        runCatching { recorder?.stop() }
        uri?.let { u -> runCatching { context.contentResolver.delete(u, null, null) } }
        release()
    }

    private fun release() {
        runCatching { recorder?.release() }
        runCatching { pfd?.close() }
        runCatching { gl?.release() }
        recorder = null; pfd = null; surface = null; uri = null; gl = null
    }
}
