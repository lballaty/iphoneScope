// File: android/app/src/test/java/com/searchingfool/justscope/Tiff16Test.kt
// Description: Unit tests for the 16-bit RGB TIFF writer/reader: the file starts with II*\0, the IFD (read here
//              byte by byte, not with the reader under test) has the baseline tags with the right values, write ->
//              read gives the same samples in both byte orders, a file Core Image wrote on a Mac the way the
//              iPhone writes its master (RGBA16, 'MM', ICC profile; profile bytes zeroed here) is read, several
//              strips are read in order, and files that are not 16-bit uncompressed RGB are refused with a reason.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class Tiff16Test {
    private val w = 5; private val h = 3
    private val samples = ShortArray(w * h * 3) { (it * 4099 + 7).toShort() }   // all 16 bits used, unsigned > 32767 too

    private fun u16(b: ByteArray, p: Int) = (b[p].toInt() and 0xFF) or ((b[p + 1].toInt() and 0xFF) shl 8)
    private fun u32(b: ByteArray, p: Int) = u16(b, p).toLong() or (u16(b, p + 2).toLong() shl 16)

    /** The little-endian file's IFD as tag -> values, read here independently of Tiff16.read. */
    private fun tags(b: ByteArray): Map<Int, List<Long>> {
        val ifd = u32(b, 4).toInt()
        val out = LinkedHashMap<Int, List<Long>>()
        for (e in 0 until u16(b, ifd)) {
            val at = ifd + 2 + e * 12
            val type = u16(b, at + 2); val n = u32(b, at + 4).toInt()
            val size = if (type == 3) 2 else 4
            val base = if (size * n <= 4) at + 8 else u32(b, at + 8).toInt()
            out[u16(b, at)] = List(n) { k -> if (size == 2) u16(b, base + k * size).toLong() else u32(b, base + k * size) }
        }
        return out
    }

    @Test fun headerAndTags() {
        val b = Tiff16.encode(w, h, samples)
        assertArrayEquals(byteArrayOf(0x49, 0x49, 0x2A, 0x00), b.copyOfRange(0, 4))   // "II*\0"
        val t = tags(b)
        assertEquals("tags in ascending order", t.keys.sorted(), t.keys.toList())
        assertEquals(listOf(w.toLong()), t[Tiff16.IMAGE_WIDTH])
        assertEquals(listOf(h.toLong()), t[Tiff16.IMAGE_LENGTH])
        assertEquals(listOf(16L, 16L, 16L), t[Tiff16.BITS_PER_SAMPLE])
        assertEquals(listOf(1L), t[Tiff16.COMPRESSION])
        assertEquals(listOf(2L), t[Tiff16.PHOTOMETRIC])
        assertEquals(listOf(3L), t[Tiff16.SAMPLES_PER_PIXEL])
        assertEquals(listOf(8L), t[Tiff16.STRIP_OFFSETS])
        assertEquals(listOf(w * h * 6L), t[Tiff16.STRIP_BYTE_COUNTS])
        assertEquals(listOf(h.toLong()), t[Tiff16.ROWS_PER_STRIP])
        assertEquals(listOf(1L), t[Tiff16.PLANAR_CONFIGURATION])
        assertEquals(listOf(1L, 1L, 1L), t[Tiff16.SAMPLE_FORMAT])
        // The pixel data at the strip offset: first sample little-endian, last sample just before the IFD.
        assertEquals(samples[0].toInt() and 0xFFFF, u16(b, 8))
        assertEquals(samples.last().toInt() and 0xFFFF, u16(b, 8 + w * h * 6 - 2))
        assertEquals(8L + w * h * 6, u32(b, 4))
        assertEquals("header + data + IFD + 2 arrays", 8 + w * h * 6 + 2 + 14 * 12 + 4 + 12, b.size)
    }

    @Test fun roundTripBothByteOrders() {
        for (big in listOf(false, true)) {
            val b = Tiff16.encode(w, h, samples, bigEndian = big)
            if (big) assertArrayEquals(byteArrayOf(0x4D, 0x4D, 0x00, 0x2A), b.copyOfRange(0, 4))
            val img = Tiff16.read(b)
            assertEquals(w, img.w); assertEquals(h, img.h)
            assertArrayEquals("big endian $big", samples, img.rgb16)
        }
        // A width above 65535 takes a LONG entry.
        val wide = Tiff16.read(Tiff16.encode(70000, 1, ShortArray(70000 * 3) { it.toShort() }))
        assertEquals(70000, wide.w); assertEquals(1234.toShort(), wide.rgb16[1234])
    }

    /** Written on a Mac by CIContext.writeTIFFRepresentation(format: .RGBA16, colorSpace: linearSRGB), 3 x 2. */
    @Test fun readsACoreImageFile() {
        val head = ("4d4d002a00000038000b4e36ea60ffff03f3521ee678ffff07db5606e290ffff0bc359eedea8ffff0fab5dd6dac0ffff" +
            "139361bed6d8ffff00100100000300000001000300000101000300000001000200000102000300000004000000fe0103" +
            "00030000000100010000010600030000000100020000010a000300000001000100000111000400000001000000080112" +
            "00030000000100010000011500030000000100040000011600030000000100020000011700040000000100000030011c" +
            "000300000001000100000128000300000001000200000152000300000001000100000153000300000004000001068773" +
            "00070000023c0000010e0000000000100010001000100001000100010001")
        val bytes = ByteArray(head.length / 2) { head.substring(it * 2, it * 2 + 2).toInt(16).toByte() } + ByteArray(572)
        val img = Tiff16.read(bytes)
        assertEquals(3, img.w); assertEquals(2, img.h)
        // The Mac wrote pixel i as (1000 i + 11, 20022 + 1000 i, 60000 - 1000 i, alpha 65535); alpha dropped.
        for (i in 0 until 6) {
            assertEquals(1000 * i + 11, img.rgb16[i * 3].toInt() and 0xFFFF)
            assertEquals(20022 + 1000 * i, img.rgb16[i * 3 + 1].toInt() and 0xFFFF)
            assertEquals(60000 - 1000 * i, img.rgb16[i * 3 + 2].toInt() and 0xFFFF)
        }
    }

    @Test fun severalStripsAreReadInOrder() {
        // Rewrite our file into two strips: rows 0 and rows 1-2, the second stored first.
        val one = Tiff16.encode(w, h, samples)
        val row = w * 6
        val data = one.copyOfRange(8, 8 + h * row)
        val t = tags(one).toMutableMap()
        val out = java.io.ByteArrayOutputStream()
        fun le16(v: Int) { out.write(v); out.write(v shr 8) }
        fun le32(v: Long) { le16((v and 0xFFFF).toInt()); le16((v shr 16).toInt()) }
        out.write(one, 0, 4)
        val secondAt = 8L; val firstAt = 8L + 2 * row
        val ifd = 8L + h * row
        le32(ifd)
        out.write(data, row, 2 * row); out.write(data, 0, row)
        t[Tiff16.STRIP_OFFSETS] = listOf(firstAt, secondAt)
        t[Tiff16.STRIP_BYTE_COUNTS] = listOf(row.toLong(), 2L * row)
        t[Tiff16.ROWS_PER_STRIP] = listOf(1L)
        val arrays = ifd + 2 + t.size * 12 + 4
        var extra = arrays
        val tail = java.io.ByteArrayOutputStream()
        le16(t.size)
        for ((tag, v) in t.toSortedMap()) {
            val long = tag == Tiff16.STRIP_OFFSETS || tag == Tiff16.STRIP_BYTE_COUNTS
            le16(tag); le16(if (long) 4 else 3); le32(v.size.toLong())
            val size = if (long) 4 else 2
            if (size * v.size <= 4) { if (long) le32(v[0]) else { le16(v[0].toInt()); le16(0) } }
            else {
                le32(extra); extra += size * v.size
                for (x in v) if (long) { tail.write((x and 0xFF).toInt()); tail.write((x shr 8).toInt()); tail.write((x shr 16).toInt()); tail.write((x shr 24).toInt()) }
                else { tail.write(x.toInt()); tail.write(x.toInt() shr 8) }
            }
        }
        le32(0)
        out.write(tail.toByteArray())
        val img = Tiff16.read(out.toByteArray())
        assertArrayEquals(samples, img.rgb16)
    }

    @Test fun refusesWhatItCannotRead() {
        fun refused(b: ByteArray, why: String) {
            try { Tiff16.read(b); fail("read, expected refusal: $why") } catch (e: Tiff16.Unreadable) {
                assertTrue("${e.message} should mention $why", e.message!!.contains(why))
            }
        }
        refused(ByteArray(4), "too short")
        refused("GIF89a\u0000\u0000".toByteArray(), "no II or MM")
        val good = Tiff16.encode(w, h, samples)
        val ifd = u32(good, 4).toInt()
        fun patched(tag: Int, value: Int): ByteArray {
            val b = good.copyOf()
            for (e in 0 until u16(b, ifd)) {
                val at = ifd + 2 + e * 12
                if (u16(b, at) == tag) { b[at + 8] = value.toByte(); b[at + 9] = (value shr 8).toByte() }
            }
            return b
        }
        refused(patched(Tiff16.COMPRESSION, 5), "compressed")
        refused(patched(Tiff16.PHOTOMETRIC, 1), "not RGB")
        refused(patched(Tiff16.SAMPLES_PER_PIXEL, 1), "samples a pixel")
        refused(patched(Tiff16.PLANAR_CONFIGURATION, 2), "planar")
        // 8 bits a sample: patch the BitsPerSample array.
        val eight = good.copyOf()
        val bitsAt = u32(good, ifd + 2 + 2 * 12 + 8).toInt()   // BitsPerSample is the 3rd entry; its 3 values live here
        eight[bitsAt] = 8; eight[bitsAt + 2] = 8; eight[bitsAt + 4] = 8
        refused(eight, "BitsPerSample")
        refused(good.copyOf(50), "outside the file")                    // cut before the IFD
        refused(good.copyOf(100), "runs past the end")                  // cut inside the IFD
    }
}
