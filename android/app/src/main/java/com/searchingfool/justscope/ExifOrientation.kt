// File: android/app/src/main/java/com/searchingfool/justscope/ExifOrientation.kt
// Description: Reads and sets a JPEG's EXIF orientation tag in memory, before the photo is first written, so Flip
//              picture costs no second write of the file (review E13 2026-12-27: ExifInterface.saveAttributes() rewrote
//              every flipped photo once more). The tag's two bytes are changed in a copy of the array; nothing else
//              moves. Only an existing tag can be changed this way (camera and app JPEGs carry one); without it the
//              caller falls back to ExifInterface and logs that.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
// Created: 2026-12-29

package com.searchingfool.justscope

object ExifOrientation {
    private const val TAG_ORIENTATION = 0x0112
    private const val TYPE_SHORT = 3

    /** Where the orientation value's two bytes are, and the byte order. Null: no Exif orientation tag found. */
    private class Spot(val at: Int, val bigEndian: Boolean)

    private fun u16(b: ByteArray, i: Int, big: Boolean): Int =
        if (big) ((b[i].toInt() and 0xFF) shl 8) or (b[i + 1].toInt() and 0xFF)
        else ((b[i + 1].toInt() and 0xFF) shl 8) or (b[i].toInt() and 0xFF)

    private fun u32(b: ByteArray, i: Int, big: Boolean): Long =
        if (big) (u16(b, i, true).toLong() shl 16) or u16(b, i + 2, true).toLong()
        else (u16(b, i + 2, false).toLong() shl 16) or u16(b, i, false).toLong()

    /** The orientation tag in IFD0 of the first Exif APP1 segment, before the image data (SOS). */
    private fun find(jpeg: ByteArray): Spot? {
        if (jpeg.size < 4 || (jpeg[0].toInt() and 0xFF) != 0xFF || (jpeg[1].toInt() and 0xFF) != 0xD8) return null
        var p = 2
        while (p + 4 <= jpeg.size) {
            if ((jpeg[p].toInt() and 0xFF) != 0xFF) return null
            val marker = jpeg[p + 1].toInt() and 0xFF
            if (marker == 0xFF) { p++; continue }            // fill byte
            if (marker == 0xDA || marker == 0xD9) return null // image data or end: no Exif before it
            val len = u16(jpeg, p + 2, true)
            if (len < 2 || p + 2 + len > jpeg.size) return null
            val seg = p + 4
            if (marker == 0xE1 && len >= 16 && String(jpeg, seg, 6, Charsets.ISO_8859_1) == "Exif\u0000\u0000") {
                val tiff = seg + 6
                val big = when (String(jpeg, tiff, 2, Charsets.ISO_8859_1)) { "MM" -> true; "II" -> false; else -> return null }
                if (u16(jpeg, tiff + 2, big) != 42) return null
                val ifd = tiff + u32(jpeg, tiff + 4, big).toInt()
                val end = p + 2 + len
                if (ifd < tiff || ifd + 2 > end) return null
                val count = u16(jpeg, ifd, big)
                for (k in 0 until count) {
                    val e = ifd + 2 + k * 12
                    if (e + 12 > end) return null
                    if (u16(jpeg, e, big) == TAG_ORIENTATION) {
                        if (u16(jpeg, e + 2, big) != TYPE_SHORT || u32(jpeg, e + 4, big) != 1L) return null
                        return Spot(e + 8, big)
                    }
                }
                return null
            }
            p += 2 + len
        }
        return null
    }

    /** The EXIF orientation (1–8), or null when the JPEG carries no orientation tag. */
    fun read(jpeg: ByteArray): Int? = find(jpeg)?.let { u16(jpeg, it.at, it.bigEndian) }

    /** A copy of [jpeg] with orientation [value], or null when it has no orientation tag to change. */
    fun with(jpeg: ByteArray, value: Int): ByteArray? {
        val s = find(jpeg) ?: return null
        val out = jpeg.copyOf()
        val hi = ((value shr 8) and 0xFF).toByte(); val lo = (value and 0xFF).toByte()
        if (s.bigEndian) { out[s.at] = hi; out[s.at + 1] = lo } else { out[s.at] = lo; out[s.at + 1] = hi }
        return out
    }
}
