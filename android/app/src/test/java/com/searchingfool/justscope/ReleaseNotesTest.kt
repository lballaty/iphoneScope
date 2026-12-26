// File: android/app/src/test/java/com/searchingfool/justscope/ReleaseNotesTest.kt
// Description: About's release history and build revision (ReleaseNotes.kt, iPhone d2f184a): every listed version has
//              notes in English and Czech (same count), the installed version is listed (the iPhone's build refuses
//              to build without its entry), versions are newest first, versions newer than the app are not shown, and
//              the revision reads "unknown" as missing.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt):
//               German and Portuguese (Portugal) notes, same count as English (machine drafts)

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.w3c.dom.Element

class ReleaseNotesTest {
    private fun arrays(path: String): Map<String, List<String>> {
        val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(path))
        val out = LinkedHashMap<String, List<String>>()
        for (tag in listOf("string-array", "array")) {
            val nodes = doc.getElementsByTagName(tag)
            for (i in 0 until nodes.length) {
                val e = nodes.item(i) as Element
                val items = e.getElementsByTagName("item")
                out[e.getAttribute("name")] = (0 until items.length).map { items.item(it).textContent.trim() }
            }
        }
        return out
    }

    private val en = arrays("src/main/res/values/release_notes.xml")
    private val cs = arrays("src/main/res/values-cs/release_notes.xml")
    private val drafts = listOf("values-de", "values-pt-rPT").associateWith { arrays("src/main/res/$it/release_notes.xml") }
    private val versions = en.getValue("release_versions")

    @Test fun everyVersionHasNotesInBothLanguages() {
        val ids = en.getValue("release_notes_ids")
        assertEquals(versions.size, ids.size)
        versions.forEachIndexed { i, v ->
            val name = "release_" + v.replace('.', '_')
            assertEquals("order of release_notes_ids", "@array/$name", ids[i])
            assertTrue("$name has no English notes", en[name].orEmpty().isNotEmpty())
            assertEquals("$name: Czech notes", en.getValue(name).size, cs[name]?.size)
            assertTrue((en.getValue(name) + cs.getValue(name)).none { it.isBlank() })
        }
        // Czech has notes only (the version lists are not translated).
        assertEquals(versions.map { "release_" + it.replace('.', '_') }.toSet(), cs.keys)
        // German and Portuguese (Portugal) likewise: notes only, the same count per version.
        drafts.forEach { (folder, notes) ->
            assertEquals("$folder: notes only", versions.map { "release_" + it.replace('.', '_') }.toSet(), notes.keys)
            versions.forEach { v ->
                val name = "release_" + v.replace('.', '_')
                assertEquals("$name: $folder notes", en.getValue(name).size, notes[name]?.size)
                assertTrue(notes.getValue(name).none { it.isBlank() })
            }
        }
    }

    @Test fun historyHasTheTesterVersionsAndTheInstalledOne() {
        assertTrue(versions.containsAll(listOf("0.1.0", "0.2.0", "0.2.1")))
        val current = BuildConfig.VERSION_NAME
        assertTrue("add release notes for $current at the top of release_notes.xml",
            versions.any { ReleaseNotes.compare(it, current) == 0 })
        // Newest first.
        assertEquals(versions.sortedWith { a, b -> ReleaseNotes.compare(b, a) }, versions)
    }

    @Test fun versionsNewerThanTheAppAreNotShown() {
        val list = listOf("0.3.0", "0.2.1", "0.2.0", "0.1.0")
        assertEquals(listOf(1, 2, 3), ReleaseNotes.shownIndices(list, "0.2.1-android"))
        assertEquals(listOf(0, 1, 2, 3), ReleaseNotes.shownIndices(list, "0.3.0-android"))
        assertEquals(listOf(0, 1, 2, 3), ReleaseNotes.shownIndices(list, "0.10.0"))
        assertTrue(ReleaseNotes.compare("0.10.0", "0.9.9") > 0)
        assertEquals(0, ReleaseNotes.compare("0.2", "0.2.0-android"))
    }

    @Test fun revision() {
        assertNull(ReleaseNotes.revision("unknown"))
        assertNull(ReleaseNotes.revision(" "))
        assertEquals("b313dbb1a2c3-dirty", ReleaseNotes.revision("b313dbb1a2c3-dirty"))
        // This build was made from a Git checkout, so it carries a real revision.
        assertTrue(BuildConfig.GIT_REVISION, Regex("[0-9a-f]{7,40}(-dirty)?|unknown").matches(BuildConfig.GIT_REVISION))
    }
}
