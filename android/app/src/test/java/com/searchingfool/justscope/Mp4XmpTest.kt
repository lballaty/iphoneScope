// File: android/app/src/test/java/com/searchingfool/justscope/Mp4XmpTest.kt
// Description: Tests for Mp4Xmp: the XMP uuid box is appended to a tiny synthetic MP4 (ftyp + moov + mdat built
//              here), the boxes still walk to the end of the file, the packet reads back exactly (accents
//              included), the boxes before it are byte-for-byte unchanged, and rewriting replaces the old packet.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-video)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.ByteBuffer

class Mp4XmpTest {
    private fun box(type: String, payload: ByteArray, large: Boolean = false, sizeZero: Boolean = false): ByteArray {
        val header = if (large) 16 else 8
        val size = header + payload.size
        val b = ByteBuffer.allocate(size)
        when {
            sizeZero -> b.putInt(0).put(type.toByteArray(Charsets.ISO_8859_1))
            large -> b.putInt(1).put(type.toByteArray(Charsets.ISO_8859_1)).putLong(size.toLong())
            else -> b.putInt(size).put(type.toByteArray(Charsets.ISO_8859_1))
        }
        return b.put(payload).array()
    }

    /** ftyp + mdat + moov (moov at the end, as Android's recorders write it), with an mvhd inside moov. */
    private fun tinyMp4(largeMdat: Boolean = false, lastSizeZero: Boolean = false): ByteArray {
        val ftyp = box("ftyp", "isom\u0000\u0000\u0002\u0000isomiso2avc1mp41".toByteArray(Charsets.ISO_8859_1))
        val mdat = box("mdat", ByteArray(100) { it.toByte() }, large = largeMdat)
        val moov = box("moov", box("mvhd", ByteArray(100)), sizeZero = lastSizeZero)
        return ftyp + mdat + moov
    }

    private fun temp(bytes: ByteArray): File = File.createTempFile("mp4xmp", ".mp4").apply { writeBytes(bytes); deleteOnExit() }

    private fun <T> rw(f: File, block: (java.nio.channels.FileChannel) -> T): T =
        RandomAccessFile(f, "rw").use { raf -> block(raf.channel) }

    private val packet = Captions.xmp("justScope · Video · Framing \"Zábradlí\" · zoom 2.0×", "{\"app\":\"justScope\",\"a\":\"<&>\"}",
        listOf("aimHeadingDeg" to "123.4", "aimElevationDeg" to "12.5"))

    @Test fun appendsXmpBoxThatWalksAndReadsBack() {
        val original = tinyMp4()
        val f = temp(original)
        val r = rw(f) { Mp4Xmp.write(it, it, packet) }
        assertEquals(3, r.boxesBefore)
        val bytes = f.readBytes()
        assertEquals(r.fileBytes, bytes.size.toLong())
        // Everything before the new box is unchanged (no offsets moved).
        assertArrayEquals(original, bytes.copyOfRange(0, original.size))
        val boxes = rw(f) { Mp4Xmp.boxes(it) }
        assertEquals(listOf("ftyp", "mdat", "moov", "uuid"), boxes.map { it.type })
        assertEquals(bytes.size.toLong(), boxes.last().end)
        assertTrue(boxes.last().isXmp)
        // UUID bytes as Adobe specifies them, right after the header.
        assertEquals("BE7ACFCB97A942E89C71999491E3AFAC", bytes.copyOfRange(original.size + 8, original.size + 24)
            .joinToString("") { "%02X".format(it) })
        assertEquals(packet, rw(f) { Mp4Xmp.read(it) })
        assertTrue(packet.contains("Zábradlí"))
        assertTrue(packet.contains("<justscope:aimHeadingDeg>123.4</justscope:aimHeadingDeg>"))
    }

    @Test fun rewritingReplacesTheLastXmpBox() {
        val original = tinyMp4()
        val f = temp(original)
        rw(f) { Mp4Xmp.write(it, it, packet) }
        val second = Captions.xmp("second", null)
        val r = rw(f) { Mp4Xmp.write(it, it, second) }
        assertEquals(1, r.oldXmpCut)
        val boxes = rw(f) { Mp4Xmp.boxes(it) }
        assertEquals(listOf("ftyp", "mdat", "moov", "uuid"), boxes.map { it.type })
        assertEquals(second, rw(f) { Mp4Xmp.read(it) })
    }

    @Test fun anOlderXmpBoxInTheMiddleBecomesFree() {
        val mid = Mp4Xmp.xmpBox("old")
        val f = temp(tinyMp4().let { it.copyOfRange(0, it.size) }.let { b ->
            // ftyp + mdat, then the old XMP box, then moov
            val ftypMdat = b.copyOfRange(0, b.size - (8 + 108)); val moov = b.copyOfRange(b.size - (8 + 108), b.size)
            ftypMdat + mid + moov
        })
        val r = rw(f) { Mp4Xmp.write(it, it, packet) }
        assertEquals(1, r.oldXmpFreed)
        val boxes = rw(f) { Mp4Xmp.boxes(it) }
        assertEquals(listOf("ftyp", "mdat", "free", "moov", "uuid"), boxes.map { it.type })
        assertEquals(packet, rw(f) { Mp4Xmp.read(it) })
    }

    @Test fun largeSizeMdatAndSizeZeroLastBox() {
        val f = temp(tinyMp4(largeMdat = true, lastSizeZero = true))
        rw(f) { Mp4Xmp.write(it, it, packet) }
        val boxes = rw(f) { Mp4Xmp.boxes(it) }
        assertEquals(listOf("ftyp", "mdat", "moov", "uuid"), boxes.map { it.type })
        assertEquals(16, boxes[1].headerSize)
        assertEquals(8, boxes[2].headerSize)   // the size-0 moov now has its real size
        assertEquals(packet, rw(f) { Mp4Xmp.read(it) })
    }

    @Test fun brokenFilesAreNotTouched() {
        val truncated = tinyMp4().let { it.copyOfRange(0, it.size - 10) }
        val f = temp(truncated)
        try { rw(f) { Mp4Xmp.write(it, it, packet) }; fail("a box past the end must be refused") } catch (_: IOException) {}
        assertArrayEquals(truncated, f.readBytes())
        val noMoov = temp(box("ftyp", ByteArray(8)) + box("mdat", ByteArray(4)))
        try { rw(noMoov) { Mp4Xmp.write(it, it, packet) }; fail("no moov must be refused") } catch (_: IOException) {}
    }
}
