// File: android/app/src/main/java/com/searchingfool/justscope/TimelapseWriter.kt
// Description: Joins a Repeat series' photos into a timelapse video (counterpart of the iPhone app's
//              TimelapseWriter.swift), saved next to them in Movies/justScope. H.264 via MediaCodec, each photo
//              drawn onto the encoder's input surface scaled to fit (longer side at most 1920, even sizes), at
//              the chosen 10/15/30 photos a second. Runs on the save thread after the series' last photo is saved.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.graphics.Color
import android.graphics.Rect
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import java.io.IOException

object TimelapseWriter {
    /** Output size: the first photo's shape, longer side at most 1920, both sides even. */
    fun outputSize(w: Int, h: Int): Pair<Int, Int> {
        val s = minOf(1f, 1920f / maxOf(w, h))
        return Pair(((w * s).toInt() / 2) * 2, ((h * s).toInt() / 2) * 2)
    }

    /**
     * [position]: "Record location and direction" when the timelapse is made (written as the MP4's ©xyz location).
     * [beforePublish] runs once the file is complete and before it appears in the gallery (the setup record and
     * location detail, CaptureMetadata → Mp4Xmp); a failure there is logged and the timelapse is still saved.
     */
    fun write(context: Context, photos: List<Uri>, fps: Int, name: String, position: GeoPosition? = null,
              beforePublish: ((Uri) -> Unit)? = null): Uri {
        require(photos.size >= 2) { "a timelapse needs at least 2 photos" }
        val first = ReviewLoader.fit(context, photos[0], 1920) ?: throw IOException("could not read the first photo")
        val (w, h) = outputSize(first.width, first.height)
        first.recycle()
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_MOVIES))
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new video entry")
        val pfd = resolver.openFileDescriptor(uri, "w") ?: throw IOException("could not open the video for writing")
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, (w * h * fps * 0.25).toInt().coerceIn(2_000_000, 20_000_000))
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        val muxer = MediaMuxer(pfd.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        position?.let { muxer.setLocation(it.latitude.toFloat(), it.longitude.toFloat()) }
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val input = codec.createInputSurface()
            codec.start()
            var track = -1
            var written = 0L
            val info = MediaCodec.BufferInfo()
            fun drain(end: Boolean) {
                while (true) {
                    val i = codec.dequeueOutputBuffer(info, if (end) 10_000 else 0)
                    when {
                        i == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!end) return
                        i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> { track = muxer.addTrack(codec.outputFormat); muxer.start() }
                        i >= 0 -> {
                            val buf = codec.getOutputBuffer(i)!!
                            if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                            if (info.size > 0 && track >= 0) {
                                // Frames are drawn as fast as they load; their times are set here from the frame
                                // count (the encoder's default profile has no reordering, so output order = input order).
                                info.presentationTimeUs = written * 1_000_000L / fps
                                written++
                                muxer.writeSampleData(track, buf, info)
                            }
                            codec.releaseOutputBuffer(i, false)
                            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                        }
                    }
                }
            }
            photos.forEach { p ->
                val bmp = ReviewLoader.fit(context, p, 1920)
                val canvas = input.lockHardwareCanvas()
                try {
                    canvas.drawColor(Color.BLACK)
                    if (bmp != null) {
                        // Fit inside the frame, keeping the photo's shape.
                        val s = minOf(w.toFloat() / bmp.width, h.toFloat() / bmp.height)
                        val dw = (bmp.width * s).toInt(); val dh = (bmp.height * s).toInt()
                        canvas.drawBitmap(bmp, null, Rect((w - dw) / 2, (h - dh) / 2, (w + dw) / 2, (h + dh) / 2), null)
                    }
                } finally {
                    input.unlockCanvasAndPost(canvas)
                    bmp?.recycle()
                }
                drain(false)
                // Surface frames are stamped with the time they were posted; encoders drop frames that come much
                // faster than the stated frame rate, so they are posted at that rate.
                Thread.sleep(1000L / fps)
            }
            codec.signalEndOfInputStream()
            drain(true)
            if (written != photos.size.toLong()) {
                DiagnosticsLog.warn("timelapse.frames_mismatch", mapOf("photos" to photos.size, "frames" to written))
            }
            values.clear(); values.put(MediaStore.Video.Media.IS_PENDING, 0)
            muxer.stop()
            pfd.close()
            DiagnosticsLog.info("timelapse.file", mapOf("size" to "${w}x$h", "frames" to written, "fps" to fps,
                "bytes" to runCatching { resolver.openFileDescriptor(uri, "r")?.use { it.statSize } }.getOrNull()))
            if (beforePublish != null) try {
                beforePublish(uri)
            } catch (e: Exception) {
                DiagnosticsLog.error("timelapse.record_failed", emptyMap(), e)
            }
            resolver.update(uri, values, null, null)
            return uri
        } catch (e: Exception) {
            runCatching { pfd.close() }
            resolver.delete(uri, null, null)
            throw e
        } finally {
            runCatching { codec.stop() }; runCatching { codec.release() }; runCatching { muxer.release() }
        }
    }
}
