// File: android/app/src/test/java/com/searchingfool/justscope/ExifOrientationTest.kt
// Description: Checks ExifOrientation (the in-memory EXIF orientation change Flip picture makes before a photo's first
//              write, review E13 2026-12-27): both byte orders, every orientation composed with every flip, only the
//              tag's two bytes changed, and no change (null) for a JPEG without the tag or for bytes that are not a JPEG.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
// Created: 2026-12-29

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream

class ExifOrientationTest {
    /** A minimal JPEG: SOI, an APP0, an Exif APP1 whose IFD0 has [entries] (tag, value) SHORTs, then SOS and EOI. */
    private fun jpeg(bigEndian: Boolean, entries: List<Pair<Int, Int>>): ByteArray {
        fun u16(v: Int) = if (bigEndian) byteArrayOf((v shr 8).toByte(), v.toByte()) else byteArrayOf(v.toByte(), (v shr 8).toByte())
        fun u32(v: Int) = if (bigEndian) byteArrayOf((v shr 24).toByte(), (v shr 16).toByte(), (v shr 8).toByte(), v.toByte())
            else byteArrayOf(v.toByte(), (v shr 8).toByte(), (v shr 16).toByte(), (v shr 24).toByte())
        val tiff = ByteArrayOutputStream().apply {
            write(if (bigEndian) "MM".toByteArray() else "II".toByteArray()); write(u16(42)); write(u32(8))
            write(u16(entries.size))
            for ((tag, value) in entries) { write(u16(tag)); write(u16(3)); write(u32(1)); write(u16(value)); write(u16(0)) }
            write(u32(0))
        }.toByteArray()
        val app1 = "Exif\u0000\u0000".toByteArray(Charsets.ISO_8859_1) + tiff
        return ByteArrayOutputStream().apply {
            write(byteArrayOf(0xFF.toByte(), 0xD8.toByte()))
            write(byteArrayOf(0xFF.toByte(), 0xE0.toByte(), 0, 4, 1, 2))                       // APP0, 2 bytes of payload
            write(byteArrayOf(0xFF.toByte(), 0xE1.toByte(), ((app1.size + 2) shr 8).toByte(), (app1.size + 2).toByte()))
            write(app1)
            write(byteArrayOf(0xFF.toByte(), 0xDA.toByte(), 0, 2, 0x55, 0x66, 0xFF.toByte(), 0xD9.toByte()))
        }.toByteArray()
    }

    @Test fun everyOrientationWithEveryFlipBothByteOrders() {
        for (big in listOf(true, false)) for (o in 1..8) for (f in FlipMode.entries) {
            val src = jpeg(big, listOf(0x010F to 7, 0x0112 to o, 0x0131 to 9))
            assertEquals(o, ExifOrientation.read(src))
            val want = f.composeExif(o)
            val out = ExifOrientation.with(src, want)!!
            assertEquals("big=$big o=$o $f", want, ExifOrientation.read(out))
            assertEquals(src.size, out.size)
            val changed = src.indices.count { src[it] != out[it] }
            assertTrue("only the tag's bytes change", changed <= 2)
            assertEquals("the source is untouched", o, ExifOrientation.read(src))
        }
    }

    @Test fun noTagOrNotAJpegChangesNothing() {
        val noTag = jpeg(true, listOf(0x010F to 7))
        assertNull(ExifOrientation.read(noTag))
        assertNull(ExifOrientation.with(noTag, 2))
        assertNull(ExifOrientation.read(byteArrayOf(1, 2, 3, 4, 5)))
        assertNull(ExifOrientation.read(ByteArray(0)))
        // A truncated Exif segment is not read past its end.
        val cut = jpeg(false, listOf(0x0112 to 6)).copyOf(20)
        assertNull(ExifOrientation.read(cut))
    }
}
