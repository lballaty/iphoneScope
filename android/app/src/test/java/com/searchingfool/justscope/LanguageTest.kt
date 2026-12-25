// File: android/app/src/test/java/com/searchingfool/justscope/LanguageTest.kt
// Description: One language for everything the person sees (operator 2026-12-25): every English text has a Czech
//              twin and back (also the remote page's), errors carry a cause in words of the chosen language instead
//              of Android's English error text, the photo caption is built from the chosen language's words, and the
//              remote page starts in the phone's language with no switch of its own.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-language)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.io.IOException

class LanguageTest {
    private val res = File("src/main/res")

    private fun names(dir: String): Set<String> = File(res, dir).listFiles { f -> f.name.endsWith(".xml") }!!.flatMap { f ->
        Regex("""<(string|plurals|string-array) name="([^"]+)"(?![^>]*translatable="false")""").findAll(f.readText()).map { it.groupValues[2] }.toList()
    }.toSet()

    @Test fun everyTextHasBothLanguages() {
        val en = names("values") - "app_name"   // the product name stays as it is
        val cs = names("values-cs")
        assertEquals("missing in Czech", emptySet<String>(), en - cs)
        assertEquals("missing in English", emptySet<String>(), cs - en)
    }

    @Test fun remotePageHasNoLanguageSwitchAndStartsInThePhonesLanguage() {
        val page = File("src/main/assets/remote/index.html").readText()
        assertFalse("the page must not have its own language button", "class=\"lang\"" in page)
        assertFalse("the page must not remember its own language", "js-lang" in page)
        assertTrue(page.contains("<html lang=\"en\">"))   // the phone replaces it with its language when serving
        assertTrue(page.contains("s.lang !== lang"))       // and follows a change on the phone
    }

    @Test fun errorCausesAreWordsNotAndroidsEnglish() {
        assertEquals(R.string.cause_storage_full, AppLanguage.causeRes(IOException("write failed: ENOSPC (No space left on device)")))
        assertEquals(R.string.cause_permission, AppLanguage.causeRes(SecurityException("Permission Denial: …")))
        assertEquals(R.string.cause_write, AppLanguage.causeRes(IOException("EIO")))
        assertEquals(R.string.cause_camera, AppLanguage.causeRes(IllegalStateException("camera closed")))
        assertEquals(R.string.cause_unexpected, AppLanguage.causeRes(RuntimeException("boom")))
        // No shown text (a string resource filled in) carries an exception's own English message any more; the log may.
        val shown = Regex("""(str|getString)\(R\.string\.[^\n]*\b[et]\.message""")
        val code = File("src/main/java/com/searchingfool/justscope").listFiles()!!.filter { it.name.endsWith(".kt") }
            .flatMap { f -> f.readLines().filter { shown.containsMatchIn(it) }.map { "${f.name}: ${it.trim()}" } }
        assertEquals(emptyList<String>(), code)
    }

    @Test fun captionUsesTheChosenLanguagesWords() {
        val cs = SetupCaption.Words("Skládání", "Sestava", "Konfigurace", "změněno", "zoom")
        assertEquals("justScope · Skládání · Sestava \"Zábradlí\" · Konfigurace \"Den\" (změněno) · zoom 2.0×",
            SetupCaption.caption(ShootMode.STACK, "Zábradlí", "Den", true, null, null, 2f, cs))
    }

    @Test fun languageCodes() {
        assertEquals("cs", AppLanguage.of("cs"))
        assertEquals("en", AppLanguage.of("de"))
        assertEquals("en", AppLanguage.of(null))
    }
}
