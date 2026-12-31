// File: android/app/src/main/java/com/searchingfool/justscope/Tiff16.kt
// Description: A small baseline TIFF writer and reader for 16-bit RGB images (the dark-frame master,
//              DarkFrames.kt), the format the iPhone app keeps its master in (Core Image writeTIFFRepresentation,
//              format RGBA16, which for an opaque image writes 3 samples of 16 bits, uncompressed, one strip).
//              Written here: byte order 'II' (little-endian; the iPhone's Core Image writes 'MM', both are baseline
//              TIFF), the 8-byte header, the pixel data at offset 8 (R G B per pixel, rows top first), then one IFD
//              with ImageWidth, ImageLength, BitsPerSample 16,16,16, Compression 1 (none), PhotometricInterpretation
//              2 (RGB), FillOrder 1, StripOffsets 8, Orientation 1, SamplesPerPixel 3, RowsPerStrip = height,
//              StripByteCounts, PlanarConfiguration 1, ResolutionUnit 2, SampleFormat 1,1,1 (unsigned): the iPhone's
//              tags except its ICC profile (the samples are linear light, which only this app reads).
//              Read: 'II' or 'MM', uncompressed, 16 bits a sample, 3 or 4 samples a pixel (a 4th, alpha, is
//              dropped), interleaved, any number of strips. Anything else is refused with the reason.
//              Pure Kotlin (java.io only), unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import java.io.ByteArrayOutputStream
import java.io.OutputStream

object Tiff16 {
    /** A decoded image: [w] x [h] pixels, [rgb16] R G B samples (0..65535 as unsigned shorts), rows top first. */
    class Image(val w: Int, val h: Int, val rgb16: ShortArray)

    /** The file cannot be read as a 16-bit RGB TIFF; [message] says why (for the log). */
    class Unreadable(message: String) : Exception(message)

    // Tag numbers.
    const val IMAGE_WIDTH = 256
    const val IMAGE_LENGTH = 257
    const val BITS_PER_SAMPLE = 258
    const val COMPRESSION = 259
    const val PHOTOMETRIC = 262
    const val FILL_ORDER = 266
    const val STRIP_OFFSETS = 273
    const val ORIENTATION = 274
    const val SAMPLES_PER_PIXEL = 277
    const val ROWS_PER_STRIP = 278
    const val STRIP_BYTE_COUNTS = 279
    const val PLANAR_CONFIGURATION = 284
    const val RESOLUTION_UNIT = 296
    const val SAMPLE_FORMAT = 339

    private const val SHORT = 3
    private const val LONG = 4

    /**
     * Writes a [w] x [h] RGB image whose sample i (0 until w x h x 3, R G B per pixel, rows top first) is
     * [sample](i), 0..65535. [bigEndian]: 'MM' instead of 'II' (for tests of the reader).
     */
    fun write(out: OutputStream, w: Int, h: Int, bigEndian: Boolean = false, orientation: Int = 1, sample: (Int) -> Int) {
        require(w > 0 && h > 0) { "image size $w x $h" }
        val dataBytes = w.toLong() * h * 6
        require(dataBytes + 8 + 256 < 0xFFFFFFFFL) { "image $w x $h too large for one TIFF" }
        val ifdOffset = 8 + dataBytes            // even: 6 bytes a pixel
        val entries = 14
        val arraysOffset = ifdOffset + 2 + entries * 12 + 4
        val b = Bytes(bigEndian)
        b.raw(if (bigEndian) 'M'.code else 'I'.code); b.raw(if (bigEndian) 'M'.code else 'I'.code)
        b.u16(42); b.u32(ifdOffset)
        out.write(b.take())
        // Pixel data, in chunks.
        val n = w * h * 3
        val chunk = ByteArray(minOf(n, 32768) * 2)
        var i = 0
        while (i < n) {
            val m = minOf(n - i, chunk.size / 2)
            for (k in 0 until m) {
                val v = sample(i + k)
                require(v in 0..65535) { "sample ${i + k} = $v is outside 0..65535" }
                if (bigEndian) { chunk[2 * k] = (v shr 8).toByte(); chunk[2 * k + 1] = v.toByte() }
                else { chunk[2 * k] = v.toByte(); chunk[2 * k + 1] = (v shr 8).toByte() }
            }
            out.write(chunk, 0, m * 2)
            i += m
        }
        // The IFD (entries in tag order), then the two 3-value arrays it points to.
        fun sizeEntry(tag: Int, v: Int) = if (v <= 0xFFFF) b.entry(tag, SHORT, 1, v.toLong()) else b.entry(tag, LONG, 1, v.toLong())
        b.u16(entries)
        sizeEntry(IMAGE_WIDTH, w)
        sizeEntry(IMAGE_LENGTH, h)
        b.entry(BITS_PER_SAMPLE, SHORT, 3, arraysOffset)
        b.entry(COMPRESSION, SHORT, 1, 1)
        b.entry(PHOTOMETRIC, SHORT, 1, 2)
        b.entry(FILL_ORDER, SHORT, 1, 1)
        b.entry(STRIP_OFFSETS, LONG, 1, 8)
        // EXIF/TIFF orientation 1..8 (Stack's TIFF carries its photo's, J15); 1 for the dark-frame master.
        b.entry(ORIENTATION, SHORT, 1, orientation.coerceIn(1, 8).toLong())
        b.entry(SAMPLES_PER_PIXEL, SHORT, 1, 3)
        sizeEntry(ROWS_PER_STRIP, h)
        b.entry(STRIP_BYTE_COUNTS, LONG, 1, dataBytes)
        b.entry(PLANAR_CONFIGURATION, SHORT, 1, 1)
        b.entry(RESOLUTION_UNIT, SHORT, 1, 2)
        b.entry(SAMPLE_FORMAT, SHORT, 3, arraysOffset + 6)
        b.u32(0)                                  // no next IFD
        repeat(3) { b.u16(16) }                   // BitsPerSample
        repeat(3) { b.u16(1) }                    // SampleFormat: unsigned integer
        out.write(b.take())
    }

    /** The whole file as bytes (tests, small images). */
    fun encode(w: Int, h: Int, rgb16: ShortArray, bigEndian: Boolean = false): ByteArray {
        require(rgb16.size == w * h * 3) { "${rgb16.size} samples do not fit $w x $h RGB" }
        val out = ByteArrayOutputStream(w * h * 6 + 256)
        write(out, w, h, bigEndian) { rgb16[it].toInt() and 0xFFFF }
        return out.toByteArray()
    }

    /** Decodes a 16-bit RGB TIFF; throws [Unreadable] with the reason otherwise. */
    fun read(bytes: ByteArray): Image {
        if (bytes.size < 8) throw Unreadable("file too short (${bytes.size} bytes)")
        val big = when {
            bytes[0] == 'I'.code.toByte() && bytes[1] == 'I'.code.toByte() -> false
            bytes[0] == 'M'.code.toByte() && bytes[1] == 'M'.code.toByte() -> true
            else -> throw Unreadable("not a TIFF (no II or MM byte order)")
        }
        val r = Reader(bytes, big)
        if (r.u16(2) != 42) throw Unreadable("not a TIFF (magic number ${r.u16(2)})")
        val ifd = r.u32(4)
        if (ifd < 8 || ifd + 2 > bytes.size) throw Unreadable("IFD offset $ifd outside the file")
        val count = r.u16(ifd.toInt())
        if (ifd + 2 + count * 12L > bytes.size) throw Unreadable("IFD of $count entries runs past the end of the file")
        val tags = HashMap<Int, LongArray>()
        for (e in 0 until count) {
            val at = ifd.toInt() + 2 + e * 12
            val tag = r.u16(at); val type = r.u16(at + 2); val n = r.u32(at + 4)
            val size = when (type) { SHORT -> 2; LONG -> 4; else -> continue }   // other types are not needed here
            if (n <= 0 || n > 1_000_000) continue
            val base = if (size * n <= 4) (at + 8).toLong() else r.u32(at + 8)
            if (base + size * n > bytes.size) throw Unreadable("tag $tag values outside the file")
            tags[tag] = LongArray(n.toInt()) { k ->
                val p = (base + k * size).toInt()
                if (size == 2) r.u16(p).toLong() else r.u32(p)
            }
        }
        fun one(tag: Int, name: String) = tags[tag]?.firstOrNull() ?: throw Unreadable("$name (tag $tag) missing")
        val w = one(IMAGE_WIDTH, "ImageWidth").toInt(); val h = one(IMAGE_LENGTH, "ImageLength").toInt()
        if (w <= 0 || h <= 0 || w.toLong() * h > 200_000_000L) throw Unreadable("image size $w x $h")
        val compression = tags[COMPRESSION]?.firstOrNull() ?: 1
        if (compression != 1L) throw Unreadable("compressed (Compression $compression); only uncompressed is read")
        val photometric = one(PHOTOMETRIC, "PhotometricInterpretation")
        if (photometric != 2L) throw Unreadable("not RGB (PhotometricInterpretation $photometric)")
        val spp = (tags[SAMPLES_PER_PIXEL]?.firstOrNull() ?: 1).toInt()
        if (spp != 3 && spp != 4) throw Unreadable("$spp samples a pixel; 3 (RGB) or 4 (RGBA) are read")
        val bits = tags[BITS_PER_SAMPLE] ?: throw Unreadable("BitsPerSample (tag 258) missing")
        if (bits.any { it != 16L }) throw Unreadable("BitsPerSample ${bits.joinToString(",")}; only 16 is read")
        val planar = tags[PLANAR_CONFIGURATION]?.firstOrNull() ?: 1
        if (planar != 1L) throw Unreadable("planar samples (PlanarConfiguration $planar); only interleaved is read")
        val format = tags[SAMPLE_FORMAT]
        if (format != null && format.any { it != 1L }) throw Unreadable("SampleFormat ${format.joinToString(",")}; only unsigned is read")
        val offsets = tags[STRIP_OFFSETS] ?: throw Unreadable("StripOffsets (tag 273) missing")
        val counts = tags[STRIP_BYTE_COUNTS] ?: throw Unreadable("StripByteCounts (tag 279) missing")
        if (offsets.size != counts.size) throw Unreadable("${offsets.size} strip offsets but ${counts.size} byte counts")
        val need = w.toLong() * h * spp * 2
        if (counts.sum() < need) throw Unreadable("strips hold ${counts.sum()} bytes, the image needs $need")
        // Strips are consecutive rows; walk them as one stream of samples.
        val out = ShortArray(w * h * 3)
        var sampleIndex = 0L                      // index into the file's samples (spp a pixel)
        val total = w.toLong() * h * spp
        for (s in offsets.indices) {
            val off = offsets[s]; val len = counts[s]
            if (off < 0 || off + len > bytes.size) throw Unreadable("strip $s outside the file")
            var p = off.toInt()
            val end = (off + len).toInt()
            while (p + 1 < end && sampleIndex < total) {
                val c = (sampleIndex % spp).toInt()
                if (c < 3) out[((sampleIndex / spp) * 3 + c).toInt()] = r.u16(p).toShort()
                sampleIndex++; p += 2
            }
        }
        return Image(w, h, out)
    }

    private class Reader(val b: ByteArray, val big: Boolean) {
        fun u8(p: Int) = b[p].toInt() and 0xFF
        fun u16(p: Int) = if (big) (u8(p) shl 8) or u8(p + 1) else u8(p) or (u8(p + 1) shl 8)
        fun u32(p: Int): Long = if (big) (u16(p).toLong() shl 16) or u16(p + 2).toLong() else u16(p).toLong() or (u16(p + 2).toLong() shl 16)
    }

    private class Bytes(val big: Boolean) {
        private val o = ByteArrayOutputStream()
        fun raw(v: Int) = o.write(v)
        fun u16(v: Int) { if (big) { o.write(v shr 8); o.write(v) } else { o.write(v); o.write(v shr 8) } }
        fun u32(v: Long) {
            val x = v.toInt()
            if (big) { u16(x ushr 16); u16(x and 0xFFFF) } else { u16(x and 0xFFFF); u16(x ushr 16) }
        }
        /** One 12-byte IFD entry; a single SHORT value sits in the first two bytes of the value field. */
        fun entry(tag: Int, type: Int, count: Int, value: Long) {
            u16(tag); u16(type); u32(count.toLong())
            if (type == SHORT && count == 1) { u16(value.toInt()); u16(0) } else u32(value)
        }
        fun take(): ByteArray = o.toByteArray().also { o.reset() }
    }
}
