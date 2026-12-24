// File: android/app/src/main/java/com/searchingfool/justscope/Mp4Xmp.kt
// Description: Writes the setup record and the location/direction detail into a finished MP4 (videos and
//              timelapses) as an XMP packet in a top-level `uuid` box with Adobe's XMP UUID
//              BE7ACFCB-97A9-42E8-9C71-999491E3AFAC, which is where Adobe tools and exiftool read XMP in MP4.
//              The iPhone app writes the same record as QuickTime metadata items (SetupRecord.quickTimeMetadata,
//              CaptureGeo.quickTimeMetadata); Android's recorders have no field for it, so it is added after
//              recording. The box is appended at the end of the file: nothing before it moves, so the sample
//              offsets in moov stay valid. An older justScope XMP box is cut off (when last) or renamed `free`.
//              The packet is the same as in photos (Captions.xmp). Box walking is pure Kotlin on FileChannels,
//              unit-tested in Mp4XmpTest. CaptureMetadata.write sends photos to PhotoSaver and videos here.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-video)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.net.Uri
import android.os.SystemClock
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.channels.FileChannel

object Mp4Xmp {
    /** Adobe's XMP UUID for ISO base media files (XMP Specification Part 3, 1.1.4). */
    val XMP_UUID: ByteArray = byteArrayOf(
        0xBE.toByte(), 0x7A, 0xCF.toByte(), 0xCB.toByte(), 0x97.toByte(), 0xA9.toByte(), 0x42, 0xE8.toByte(),
        0x9C.toByte(), 0x71, 0x99.toByte(), 0x94.toByte(), 0x91.toByte(), 0xE3.toByte(), 0xAF.toByte(), 0xAC.toByte(),
    )

    /** One top-level box: [size] includes its header; [uuid] only for `uuid` boxes. */
    data class Box(val type: String, val offset: Long, val size: Long, val headerSize: Int, val uuid: ByteArray? = null) {
        val isXmp get() = type == "uuid" && uuid != null && uuid.contentEquals(XMP_UUID)
        val end get() = offset + size
    }

    data class Result(val boxesBefore: Int, val oldXmpCut: Int, val oldXmpFreed: Int, val boxBytes: Int, val fileBytes: Long)

    private fun readFully(ch: FileChannel, pos: Long, n: Int): ByteBuffer {
        val b = ByteBuffer.allocate(n)
        var p = pos
        while (b.hasRemaining()) {
            val r = ch.read(b, p)
            if (r < 0) throw IOException("MP4 ends inside a box header at $p")
            p += r
        }
        b.flip()
        return b
    }

    private fun writeFully(ch: FileChannel, pos: Long, b: ByteBuffer) {
        var p = pos
        while (b.hasRemaining()) p += ch.write(b, p)
    }

    /**
     * The top-level boxes of an MP4, walked to the end of the file. Throws if a box runs past the end, a size is
     * impossible, or bytes are left over: such a file is not touched. A last box of size 0 ("to the end of the
     * file") is returned with its real size and headerSize -1 so [write] can fix it.
     */
    fun boxes(ch: FileChannel): List<Box> {
        val len = ch.size()
        val out = mutableListOf<Box>()
        var pos = 0L
        while (pos < len) {
            if (len - pos < 8) throw IOException("MP4 has ${len - pos} stray bytes at the end")
            val h = readFully(ch, pos, 8)
            val size32 = h.int.toLong() and 0xFFFFFFFFL
            val type = String(ByteArray(4).also { h.get(it) }, Charsets.ISO_8859_1)
            var header = 8
            val size = when (size32) {
                0L -> { header = -1; len - pos }
                1L -> { header = 16; readFully(ch, pos + 8, 8).long }
                else -> size32
            }
            val hs = if (header < 0) 8 else header
            if (size < hs || pos + size > len) throw IOException("MP4 box '$type' at $pos has size $size, file is $len bytes")
            val uuid = if (type == "uuid" && size >= hs + 16) ByteArray(16).also { readFully(ch, pos + hs, 16).get(it) } else null
            out += Box(type, pos, size, header, uuid)
            pos += size
        }
        if (out.none { it.type == "moov" }) throw IOException("not a finished MP4 (no moov box)")
        return out
    }

    /** The XMP uuid box (header, UUID, packet) for [xmp]. */
    fun xmpBox(xmp: String): ByteArray {
        val payload = xmp.toByteArray(Charsets.UTF_8)
        val size = 8 + 16 + payload.size
        return ByteBuffer.allocate(size).putInt(size).put("uuid".toByteArray(Charsets.ISO_8859_1)).put(XMP_UUID).put(payload).array()
    }

    /**
     * Appends [xmp] as the file's XMP box. [read] and [write] may be the same channel (tests) or two channels on
     * one file descriptor (Android gives read-only and write-only channels for a content Uri).
     */
    fun write(read: FileChannel, write: FileChannel, xmp: String): Result {
        val found = boxes(read)
        var end = read.size()
        var cut = 0; var freed = 0
        // A last box that runs "to the end of the file" gets its real size, else the new box would be inside it.
        found.lastOrNull()?.takeIf { it.headerSize == -1 }?.let { last ->
            if (last.size > 0xFFFFFFFFL) throw IOException("MP4 last box '${last.type}' too large to size in place")
            writeFully(write, last.offset, ByteBuffer.allocate(4).putInt(last.size.toInt()).also { it.flip() })
        }
        // Old justScope XMP: the last one is cut off; any other is renamed `free` (nothing moves).
        found.asReversed().forEach { b ->
            if (!b.isXmp) return@forEach
            if (b.end == end) { end = b.offset; cut++ }
            else {
                val typeAt = b.offset + 4
                writeFully(write, typeAt, ByteBuffer.wrap("free".toByteArray(Charsets.ISO_8859_1)))
                freed++
            }
        }
        if (end < read.size()) write.truncate(end)
        val box = xmpBox(xmp)
        writeFully(write, end, ByteBuffer.wrap(box))
        write.force(true)
        return Result(found.size, cut, freed, box.size, end + box.size)
    }

    /** The packet in the file's XMP box (the last one), or null. */
    fun read(ch: FileChannel): String? {
        val b = boxes(ch).lastOrNull { it.isXmp } ?: return null
        val start = b.offset + (if (b.headerSize < 0) 8 else b.headerSize) + 16
        val n = (b.end - start).toInt()
        return String(readFully(ch, start, n).array(), Charsets.UTF_8)
    }

    /** Writes [xmp] into the MP4 at [uri] (the app's own pending or saved video). Logs sizes, never the text. */
    fun writeToUri(context: Context, uri: Uri, xmp: String): Result {
        val t0 = SystemClock.elapsedRealtime()
        try {
            val result = context.contentResolver.openFileDescriptor(uri, "rw")?.use { pfd ->
                // Neither stream is closed: closing them would close the descriptor that `use` closes.
                val reader = FileInputStream(pfd.fileDescriptor).channel
                val writer = FileOutputStream(pfd.fileDescriptor).channel
                write(reader, writer, xmp)
            } ?: throw IOException("could not open the video to add its record")
            DiagnosticsLog.info("video.xmp_written", mapOf("boxesBefore" to result.boxesBefore, "xmpBytes" to result.boxBytes,
                "oldCut" to result.oldXmpCut, "oldFreed" to result.oldXmpFreed, "fileBytes" to result.fileBytes,
                "ms" to SystemClock.elapsedRealtime() - t0))
            return result
        } catch (e: Exception) {
            DiagnosticsLog.error("video.xmp_failed", mapOf("ms" to SystemClock.elapsedRealtime() - t0), e)
            throw e
        }
    }
}

/**
 * Where a saved photo's or video's record goes: videos (MP4) get the XMP box, photos the EXIF + XMP of
 * PhotoSaver.writeMetadata. Same arguments as PhotoSaver.writeMetadata, so the controller's recordSetup can use it
 * for both.
 */
object CaptureMetadata {
    fun write(context: Context, uri: Uri, caption: String?, fullJson: String?, geo: CaptureGeo?) {
        val type = runCatching { context.contentResolver.getType(uri) }.getOrNull()
        if (type?.startsWith("video/") != true) {
            PhotoSaver.writeMetadata(context, uri, caption, fullJson, geo)
            return
        }
        val fields = geo?.fields().orEmpty()
        if (caption == null && fullJson == null && fields.isEmpty()) return
        Mp4Xmp.writeToUri(context, uri, Captions.xmp(caption, fullJson, fields))
    }
}
