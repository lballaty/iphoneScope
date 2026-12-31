// File: android/app/src/main/java/com/searchingfool/justscope/PreRollRecorder.kt
// Description: Video pre-roll on Android (J11, Design/Pre-Capture.md; the iPhone's segmented VideoRecorder): while armed the
//              camera draws into a MediaCodec H.264 encoder's input surface (through VideoGl when picture adjustments are
//              on, as the normal video), and a drain thread copies each encoded frame into an EncodedRing that keeps only
//              the last N seconds (key frame every second, 12 Mbit/s). A press opens the gallery entry and a MediaMuxer,
//              writes the kept groups and then every new frame; the stop closes the file (setup record hook, then
//              published) and the encoder carries on into a fresh ring, so pre-roll is armed again at once with no
//              camera session change. Grafika's CircularEncoder is the same idea (AOSP SurfaceTexture case study).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 13
//               integration): start takes the video settings' frame rate and bitrate (defaults: 30 fps, BIT_RATE)

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.util.Size
import android.view.Surface
import java.io.IOException

class PreRollRecorder(private val context: Context, val keepSeconds: Int) {
    private var codec: MediaCodec? = null
    private var gl: VideoGl? = null
    /** The surface the camera draws into. */
    var surface: Surface? = null
        private set
    @Volatile private var format: MediaFormat? = null
    private val ring = EncodedRing(keepSeconds.toDouble())
    private var drain: Thread? = null
    @Volatile private var running = false
    private val lock = Any()
    // The clip being written after a press (under lock).
    private var muxer: MediaMuxer? = null
    private var track = -1
    private var pfd: ParcelFileDescriptor? = null
    private var clipUri: Uri? = null
    private var clipFirstUs = -1L
    private var clipLastUs = -1L
    private var clipFrames = 0
    // Statistics since arming (drain thread writes, anyone reads).
    @Volatile var framesOut = 0L; private set
    @Volatile var bytesOut = 0L; private set
    @Volatile var keyFrames = 0L; private set
    val adjusting get() = gl != null
    val pressed get() = synchronized(lock) { muxer != null }

    /** Starts the encoder; the returned surface must be in the camera session (as the video surface). [fps] and
     *  [bitRate]: the video settings' rate and bitrate (VideoFormatRules; build 13 merge). */
    fun start(size: Size, adjust: Adjustments?, darkLevel: () -> Float, fps: Int = 30, bitRate: Int = PreRollRules.BIT_RATE): Surface {
        val fmt = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, size.width, size.height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, bitRate)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setFloat(MediaFormat.KEY_I_FRAME_INTERVAL, PreRollRules.SEGMENT_S.toFloat())
        }
        val c = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        c.configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        val input = c.createInputSurface()
        c.start()
        codec = c
        val s = if (adjust == null || adjust.isNeutral) input else try {
            VideoGl.start(input, size.width, size.height, adjust, darkLevel).also { gl = it }.inputSurface
        } catch (e: Throwable) {
            DiagnosticsLog.error("preroll.gpu_setup_failed", mapOf("size" to "${size.width}x${size.height}", "fallback" to "direct, unadjusted"), e)
            input
        }
        surface = s
        running = true
        drain = Thread({ drainLoop(c) }, "justScope-preroll").also { it.start() }
        return s
    }

    private fun drainLoop(c: MediaCodec) {
        val info = MediaCodec.BufferInfo()
        while (running) {
            val idx = try { c.dequeueOutputBuffer(info, 10_000) } catch (e: IllegalStateException) { break }
            when {
                idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> format = c.outputFormat
                idx >= 0 -> {
                    val buf = c.getOutputBuffer(idx)
                    val config = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                    if (buf == null || config || info.size <= 0) { c.releaseOutputBuffer(idx, false); continue }
                    val bytes = ByteArray(info.size)
                    buf.position(info.offset); buf.limit(info.offset + info.size); buf.get(bytes)
                    c.releaseOutputBuffer(idx, false)
                    val key = info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME != 0
                    framesOut++; bytesOut += info.size; if (key) keyFrames++
                    val sample = EncodedSample(bytes, info.presentationTimeUs, key, info.flags)
                    synchronized(lock) { if (muxer != null) write(sample) else ring.add(sample) }
                }
            }
        }
    }

    /** Under lock. */
    private fun write(s: EncodedSample) {
        val m = muxer ?: return
        val info = MediaCodec.BufferInfo().apply {
            set(0, s.data.size, s.ptsUs, if (s.key) MediaCodec.BUFFER_FLAG_KEY_FRAME else 0)
        }
        m.writeSampleData(track, java.nio.ByteBuffer.wrap(s.data), info)
        if (clipFirstUs < 0) clipFirstUs = s.ptsUs
        clipLastUs = maxOf(clipLastUs, s.ptsUs)
        clipFrames++
    }

    /** Seconds and bytes held now, and groups. */
    fun held() = ring.held()

    /**
     * The press: a pending gallery entry and a muxer get the kept groups, and every later frame until [stop]. Returns the
     * plan (on Android the clip starts at its first group's key frame: [PreRollRules.androidPreRollSeconds]).
     */
    fun press(name: String, orientation: Int, position: GeoPosition?): Pair<PreRollRules.SavePlan, Double> = synchronized(lock) {
        val fmt = format ?: throw IOException("the pre-roll encoder has produced nothing yet")
        val (plan, kept) = ring.press()
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, "$name.mp4")
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_MOVIES))
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val u = context.contentResolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new video entry")
        val fd = try {
            context.contentResolver.openFileDescriptor(u, "w") ?: throw IOException("could not open the video for writing")
        } catch (e: Exception) { runCatching { context.contentResolver.delete(u, null, null) }; throw e }
        val m = MediaMuxer(fd.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        m.setOrientationHint(orientation)
        position?.let { m.setLocation(it.latitude.toFloat(), it.longitude.toFloat()) }
        track = m.addTrack(fmt)
        m.start()
        clipUri = u; pfd = fd; muxer = m
        clipFirstUs = -1; clipLastUs = -1; clipFrames = 0
        kept.forEach { write(it) }
        plan to PreRollRules.androidPreRollSeconds(plan, plan.trimStart + plan.preRollSeconds)
    }

    data class Clip(val uri: Uri, val seconds: Double, val frames: Int, val fileMs: Long?, val fileFrames: Long?)

    /** The stop: closes and publishes the clip ([beforePublish] writes the setup record), then collects a new ring. */
    fun stop(beforePublish: ((Uri) -> Unit)?): Clip {
        val m: MediaMuxer; val u: Uri; val fd: ParcelFileDescriptor?; val seconds: Double; val frames: Int
        synchronized(lock) {
            m = muxer ?: throw IOException("no pre-roll clip")
            u = clipUri!!; fd = pfd
            seconds = if (clipFirstUs >= 0) (clipLastUs - clipFirstUs) / 1e6 + 1.0 / 30 else 0.0
            frames = clipFrames
            muxer = null; clipUri = null; pfd = null; track = -1
            ring.rearm()
        }
        // A key frame soon, so the new ring starts at once.
        runCatching { codec?.setParameters(Bundle().apply { putInt(MediaCodec.PARAMETER_KEY_REQUEST_SYNC_FRAME, 0) }) }
        try {
            m.stop()
        } catch (e: Exception) {
            runCatching { m.release() }; runCatching { fd?.close() }
            runCatching { context.contentResolver.delete(u, null, null) }
            throw e
        }
        m.release()
        runCatching { fd?.close() }
        var fileMs: Long? = null; var fileFrames: Long? = null
        runCatching {
            val mmr = MediaMetadataRetriever()
            try {
                mmr.setDataSource(context, u)
                fileMs = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                fileFrames = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)?.toLongOrNull()
            } finally { mmr.release() }
        }
        if (beforePublish != null) try { beforePublish(u) } catch (e: Exception) { DiagnosticsLog.error("video.record_failed", emptyMap(), e) }
        context.contentResolver.update(u, ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }, null, null)
        return Clip(u, seconds, frames, fileMs, fileFrames)
    }

    /** Disarm: stops the encoder; a clip still open is abandoned and its gallery entry removed. */
    fun release() {
        running = false
        runCatching { drain?.join(500) }
        gl?.stopFrames()
        synchronized(lock) {
            muxer?.let { runCatching { it.stop() }; runCatching { it.release() } }
            clipUri?.let { runCatching { context.contentResolver.delete(it, null, null) } }
            runCatching { pfd?.close() }
            muxer = null; clipUri = null; pfd = null
        }
        runCatching { codec?.stop() }
        runCatching { codec?.release() }
        runCatching { gl?.release() }
        codec = null; gl = null; surface = null; drain = null
    }
}
