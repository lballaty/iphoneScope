// File: android/app/src/test/java/com/searchingfool/justscope/LanguageTest.kt
// Description: One language for everything the person sees (operator 2026-12-25): every English text has a Czech
//              twin and back (also the remote page's), errors carry a cause in words of the chosen language instead
//              of Android's English error text, the photo caption is built from the chosen language's words, and the
//              remote page starts in the phone's language with no switch of its own. Czech parity (operator
//              2026-12-25, "without drifting"): no Czech text still English, placeholders and plural forms as in
//              English, the remote page's T.cs complete and translated, every English manual section in Czech.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-language)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-parity): Czech parity checks
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt):
//               German (values-de, T.de) and Portuguese (Portugal: values-pt-rPT, T.pt) parity: complete, not English,
//               same placeholders and one/other plural forms. They are machine drafts: the review state is recorded in
//               src/test/resources/translation-status.txt and a draft is printed as a warning, not a failure.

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
        assertEquals("cs", AppLanguage.of("cs-CZ"))
        assertEquals("de", AppLanguage.of("de"))
        assertEquals("de", AppLanguage.of("de-AT"))
        assertEquals("pt", AppLanguage.of("pt-PT"))
        assertEquals("en", AppLanguage.of("pt-BR"))   // Brazilian Portuguese is not translated (plan of record)
        assertEquals("en", AppLanguage.of("pt"))
        assertEquals("en", AppLanguage.of("fr"))
        assertEquals("en", AppLanguage.of(null))
        assertEquals("pt-PT", AppLanguage.tagOf("pt"))
        assertEquals(listOf("en", "cs", "de", "pt-PT"), AppLanguage.SUPPORTED)
        // Every language the app offers has its resources, and Android's per-app language list names it.
        val config = File(res, "xml/locales_config.xml").readText()
        AppLanguage.SUPPORTED.forEach { tag ->
            assertTrue("locales_config.xml lacks $tag", config.contains("android:name=\"$tag\""))
            if (tag != "en") assertTrue("no ${folder(tag)}", File(res, folder(tag)).isDirectory)
        }
    }

    private fun folder(tag: String) = "values-" + tag.replace("-", "-r")

    // ---- Czech parity (operator 2026-12-25: "make sure our testing keeps it current and without drifting") ----
    // Each check below fails with the list of offenders. Deliberate exceptions go in
    // src/test/resources/czech-allowlist.txt ("surface<TAB>name<TAB>reason"), never by weakening a check.

    private data class Text(val name: String, val value: String)

    /** Every <string> and every <plurals> item of a values folder: "name" or "name#quantity" to its raw text. */
    private fun texts(dir: String): Map<String, String> {
        val out = linkedMapOf<String, String>()
        File(res, dir).listFiles { f -> f.name.endsWith(".xml") }!!.sortedBy { it.name }.forEach { f ->
            val xml = f.readText()
            Regex("""<string name="([^"]+)"(?![^>]*translatable="false")[^>]*>(.*?)</string>""", RegexOption.DOT_MATCHES_ALL)
                .findAll(xml).forEach { out[it.groupValues[1]] = it.groupValues[2] }
            Regex("""<plurals name="([^"]+)"[^>]*>(.*?)</plurals>""", RegexOption.DOT_MATCHES_ALL).findAll(xml).forEach { p ->
                Regex("""<item quantity="(\w+)">(.*?)</item>""", RegexOption.DOT_MATCHES_ALL).findAll(p.groupValues[2])
                    .forEach { out["${p.groupValues[1]}#${it.groupValues[1]}"] = it.groupValues[2] }
            }
            Regex("""<string-array name="([^"]+)"[^>]*>(.*?)</string-array>""", RegexOption.DOT_MATCHES_ALL).findAll(xml).forEach { a ->
                Regex("""<item>(.*?)</item>""", RegexOption.DOT_MATCHES_ALL).findAll(a.groupValues[2])
                    .forEachIndexed { i, it -> out["${a.groupValues[1]}[$i]"] = it.groupValues[1] }
            }
        }
        return out
    }

    private val allowlist: Set<String> by lazy {
        File("src/test/resources/czech-allowlist.txt").readLines().filter { it.isNotBlank() && !it.startsWith("#") }.map { line ->
            val parts = line.split("\t")
            assertTrue("czech-allowlist.txt: '$line' needs surface<TAB>name<TAB>reason", parts.size == 3 && parts[2].isNotBlank())
            "${parts[0]}\t${parts[1]}"
        }.toSet()
    }

    /** Words that read the same in Czech: product names, units, abbreviations the glossary keeps (Design/Czech-Glossary.md). */
    private val sameWords = setOf("justscope", "searchingfool", "publishing", "iso", "ev", "ae", "af", "wb", "raw", "dng", "hdr",
        "jpeg", "zoom", "peaking", "lucky", "video", "ok", "mac", "iphone", "ipad", "android", "pixel", "claude", "chatgpt",
        "fps", "mb", "gb", "kb", "px", "min", "max", "auto", "usb", "wi", "fi", "bluetooth", "http", "https", "mcp", "id", "gps")

    private fun hasOwnWords(s: String) = Regex("""[A-Za-zÀ-ž]{2,}""").findAll(s.replace(Regex("""%(\d+\$)?[sdf]|<[^>]+>|&\w+;|\$\{[^}]*}"""), " "))
        .any { it.value.lowercase() !in sameWords }

    /** The placeholders of an Android text, by position: %1$s, %2$d … (a lone %s/%d counts as position 1, 2 … in order). */
    private fun placeholders(s: String): Map<Int, Char> {
        var seq = 0
        return Regex("""%(?:(\d+)\$)?([sdf])""").findAll(s.replace("%%", "")).associate {
            seq++; (it.groupValues[1].toIntOrNull() ?: seq) to it.groupValues[2][0]
        }
    }

    @Test fun czechTextsAreTranslatedAndKeepTheirPlaceholders() {
        val en = texts("values").filterKeys { it != "app_name" }
        val cs = texts("values-cs")
        val same = en.filter { (k, v) -> cs[k] == v && hasOwnWords(v) && "android\t${k.substringBefore('#')}" !in allowlist }
            .map { (k, v) -> "$k = \"$v\"" }
        assertEquals("Czech still the same as English (translate, or allowlist with a reason)", emptyList<String>(), same)
        val badPlaceholders = cs.mapNotNull { (k, v) ->
            val twin = en[k] ?: en[k.substringBefore('#') + "#other"] ?: return@mapNotNull null
            val want = placeholders(twin); val got = placeholders(v)
            // A Czech "one" form may say the count as a word ("jedna fotka").
            val ok = got == want || (k.endsWith("#one") && got.all { (p, t) -> want[p] == t })
            if (ok) null else "$k: Czech $got, English $want"
        }
        assertEquals("placeholders differ between Czech and English", emptyList<String>(), badPlaceholders)
    }

    @Test fun countsHaveCzechPluralForms() {
        val enPlurals = texts("values").keys.filter { '#' in it }.map { it.substringBefore('#') }.toSet()
        val cs = texts("values-cs").keys
        val missing = enPlurals.flatMap { name -> listOf("one", "few", "many", "other").filter { "$name#$it" !in cs }.map { "$name#$it" } }
        assertEquals("quantity strings without Czech one/few/many/other forms", emptyList<String>(), missing)
    }

    /** The remote page's texts: path ("busy", "err.BUSY", "hold.zoom1") to its string literal, or "" for a function. */
    private fun remoteTexts(lang: String): Map<String, String> {
        val page = File("src/main/assets/remote/index.html").readText()
        val start = page.indexOf("const T = {")
        val blocks = mutableListOf<String>()
        // The language's own block at the top level of T ("\n  de: {"), not a key ending in it ("mode: {").
        val at = page.indexOf("\n  $lang: {", start)
        assertTrue("T.$lang not found in the remote page", at > 0)
        blocks += objectAt(page, at + lang.length + 5)
        Regex("""Object\.assign\(T\.$lang, \{""").findAll(page).forEach { blocks += objectAt(page, it.range.last) }
        val out = linkedMapOf<String, String>()
        blocks.forEach { collectKeys(it, "", out) }
        return out
    }

    /** The text of the object literal whose "{" is at [open], braces included, skipping strings and template literals. */
    private fun objectAt(s: String, open: Int): String {
        require(s[open] == '{') { "no object at $open" }
        var depth = 0; var i = open
        while (i < s.length) {
            when (val c = s[i]) {
                '/' -> i = skipComment(s, i)
                '"', '\'', '`' -> i = skipString(s, i, c)
                '{' -> depth++
                '}' -> { depth--; if (depth == 0) return s.substring(open, i + 1) }
            }
            i++
        }
        error("object at $open not closed")
    }

    /** Past a // or /* */ comment starting at [from] (the index of its last character); [from] itself when none. */
    private fun skipComment(s: String, from: Int): Int = when {
        s.startsWith("//", from) -> s.indexOf('\n', from).let { if (it < 0) s.length - 1 else it }
        s.startsWith("/*", from) -> s.indexOf("*/", from) + 1
        else -> from
    }

    private fun skipString(s: String, from: Int, quote: Char): Int {
        var i = from + 1
        while (s[i] != quote) { if (s[i] == '\\') i++; i++ }
        return i
    }

    /** Keys of an object literal (one level of nesting is followed: "err.BUSY"), with plain string values. */
    private fun collectKeys(obj: String, prefix: String, out: MutableMap<String, String>) {
        var i = 1; var depth = 0; var expectKey = true
        while (i < obj.length - 1) {
            val c = obj[i]
            when {
                c == '/' -> i = skipComment(obj, i)
                c == '"' || c == '\'' || c == '`' -> { i = skipString(obj, i, c); expectKey = false }
                c == '{' && depth == 0 -> { depth++ }
                c == '{' || c == '(' || c == '[' -> depth++
                c == '}' || c == ')' || c == ']' -> depth--
                c == ',' && depth == 0 -> expectKey = true
                expectKey && depth == 0 && (c.isLetter() || c == '_') -> {
                    val m = Regex("""^([A-Za-z_][A-Za-z0-9_]*)\s*:\s*""").find(obj.substring(i))
                    if (m != null) {
                        val key = prefix + m.groupValues[1]
                        val v = i + m.value.length
                        when (obj[v]) {
                            '"' -> { val end = skipString(obj, v, '"'); out[key] = obj.substring(v + 1, end); i = end }
                            '{' -> { val inner = objectAt(obj, v); collectKeys(inner, "$key.", out); i = v + inner.length - 1 }
                            else -> { out[key] = ""; i = v - 1 }
                        }
                        expectKey = false
                    }
                }
            }
            i++
        }
    }

    @Test fun remotePageCzechMatchesEnglish() {
        val en = remoteTexts("en"); val cs = remoteTexts("cs")
        assertTrue("the remote page's texts were not found (parser broken?)", en.size > 100)
        assertEquals("remote page keys missing in T.cs", emptySet<String>(), en.keys - cs.keys)
        assertEquals("remote page keys only in T.cs", emptySet<String>(), cs.keys - en.keys)
        val same = en.filter { (k, v) -> v.isNotEmpty() && cs[k] == v && hasOwnWords(v) && "remote\t$k" !in allowlist }
            .map { (k, v) -> "$k = \"$v\"" }
        assertEquals("remote page Czech still the same as English", emptyList<String>(), same)
        val badPlaceholders = en.filter { (k, v) -> v.isNotEmpty() && cs[k]?.isNotEmpty() == true &&
            Regex("""\$\{[^}]*}|%\w""").findAll(v).map { it.value }.toSet() != Regex("""\$\{[^}]*}|%\w""").findAll(cs[k]!!).map { it.value }.toSet() }
            .keys.toList()
        assertEquals("remote page placeholders differ", emptyList<String>(), badPlaceholders)
    }

    @Test fun manualSectionsExistInCzechAndAreCzech() {
        fun sections(lang: String) = Regex("""<section id="([^"]+)"[^>]*>(.*?)</section>""", RegexOption.DOT_MATCHES_ALL)
            .findAll(File("src/main/assets/manual/manual-$lang.html").readText()).associate {
                it.groupValues[1] to it.groupValues[2].replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim()
            }
        val en = sections("en"); val cs = sections("cs")
        assertTrue("no manual sections found (parser broken?)", en.size > 20)
        assertEquals("manual sections in English but not in Czech", emptySet<String>(), en.keys - cs.keys)
        val english = en.filter { (id, text) ->
            val c = cs[id] ?: return@filter false
            "manual\t$id" !in allowlist && text.length > 40 && (c == text || !Regex("[áčďéěíňóřšťúůýž]").containsMatchIn(c))
        }.keys.toList()
        assertEquals("manual sections whose Czech is still English", emptyList<String>(), english)
    }
    // ---- German and Portuguese (Portugal): machine drafts (plan of record: draft plus a native check per language) ----
    // Completeness, placeholders, plural forms and "not left in English" fail; "not yet reviewed" is only printed.
    // Exceptions: src/test/resources/german-allowlist.txt, portuguese-allowlist.txt (surface<TAB>name<TAB>reason).

    private class Draft(val tag: String, val folder: String, val page: String, val allowFile: String, val kept: Set<String>)

    private val drafts = listOf(
        Draft("de", "values-de", "de", "german-allowlist.txt", setOf("status", "info", "start", "stopp", "panel", "video",
            "fokus", "name", "film", "foto", "fotos", "text", "modus", "filter", "pause", "standard", "minus", "plus",
            "setup", "build", "timer", "jupiter", "mars", "saturn", "venus", "mf", "rec", "km", "original", "export",
            "live", "details", "format", "sensor", "display", "app", "apps", "intervall", "kamera", "position", "region",
            "radius", "test", "online", "offline", "adapter", "planet", "version", "revision", "vignette", "normal",
            "browser", "windows", "macos", "ref", "nw", "sw", "no", "so")),
        Draft("pt-PT", "values-pt-rPT", "pt", "portuguese-allowlist.txt", setOf("status", "info", "normal", "manual", "local",
            "total", "flash", "live", "online", "offline", "app", "apps", "radar", "original", "timelapse", "mf", "rec",
            "km", "browser", "windows", "macos", "ref", "ne", "se", "no", "so", "lunar", "zero")),
    )

    private fun draftAllowlist(d: Draft): Set<String> {
        val f = File("src/test/resources/${d.allowFile}")
        if (!f.isFile) return emptySet()
        return f.readLines().filter { it.isNotBlank() && !it.startsWith("#") }.map { line ->
            val parts = line.split("\t")
            assertTrue("${d.allowFile}: '$line' needs surface<TAB>name<TAB>reason", parts.size == 3 && parts[2].isNotBlank())
            "${parts[0]}\t${parts[1]}"
        }.toSet()
    }

    private fun ownWords(s: String, kept: Set<String>) = Regex("""[A-Za-zÀ-ž]{2,}""")
        .findAll(s.replace(Regex("""%(\d+\$)?[sdf]|<[^>]+>|&\w+;|\$\{[^}]*}"""), " "))
        .any { it.value.lowercase() !in sameWords && it.value.lowercase() !in kept }

    @Test fun draftLanguagesCoverEveryText() {
        val en = names("values") - "app_name"
        drafts.forEach { d ->
            val x = names(d.folder)
            assertEquals("missing in ${d.tag}", emptySet<String>(), en - x)
            assertEquals("only in ${d.tag}", emptySet<String>(), x - en)
        }
    }

    @Test fun draftLanguagesAreTranslatedWithEnglishPlaceholdersAndPlurals() {
        val en = texts("values").filterKeys { it != "app_name" }
        drafts.forEach { d ->
            val allow = draftAllowlist(d)
            val x = texts(d.folder)
            val same = en.filter { (k, v) -> x[k] == v && ownWords(v, d.kept) && "android\t${k.substringBefore('#')}" !in allow }
                .map { (k, v) -> "$k = \"$v\"" }
            assertEquals("${d.tag} still the same as English (translate, or allowlist with a reason)", emptyList<String>(), same)
            val bad = x.mapNotNull { (k, v) ->
                val twin = en[k] ?: en[k.substringBefore('#') + "#other"] ?: return@mapNotNull null
                val want = placeholders(twin); val got = placeholders(v)
                if (got == want || (k.endsWith("#one") && got.all { (p, t) -> want[p] == t })) null else "$k: ${d.tag} $got, English $want"
            }
            assertEquals("placeholders differ between ${d.tag} and English", emptyList<String>(), bad)
            val plurals = en.keys.filter { '#' in it }.map { it.substringBefore('#') }.toSet()
            val missing = plurals.flatMap { n -> listOf("one", "other").filter { "$n#$it" !in x }.map { "$n#$it" } }
            assertEquals("quantity strings without ${d.tag} one/other forms", emptyList<String>(), missing)
        }
    }

    @Test fun remotePageDraftLanguagesMatchEnglish() {
        val en = remoteTexts("en")
        drafts.forEach { d ->
            val allow = draftAllowlist(d)
            val x = remoteTexts(d.page)
            assertEquals("remote page keys missing in T.${d.page}", emptySet<String>(), en.keys - x.keys)
            assertEquals("remote page keys only in T.${d.page}", emptySet<String>(), x.keys - en.keys)
            val same = en.filter { (k, v) -> v.isNotEmpty() && x[k] == v && ownWords(v, d.kept) && "remote\t$k" !in allow }
                .map { (k, v) -> "$k = \"$v\"" }
            assertEquals("remote page ${d.tag} still the same as English", emptyList<String>(), same)
            val spec = Regex("""\$\{[^}]*}|%\w""")
            val bad = en.filter { (k, v) -> v.isNotEmpty() && x[k]?.isNotEmpty() == true &&
                spec.findAll(v).map { it.value }.toSet() != spec.findAll(x[k]!!).map { it.value }.toSet() }.keys.toList()
            assertEquals("remote page ${d.tag} placeholders differ", emptyList<String>(), bad)
        }
    }

    /** The review record: one line per language and surface, "draft" or "reviewed". Drafts are printed as warnings. */
    @Test fun translationStatusIsRecorded() {
        val lines = File("src/test/resources/translation-status.txt").readLines().filter { it.isNotBlank() && !it.startsWith("#") }
        val rows = lines.map { line ->
            val p = line.split("\t")
            assertTrue("translation-status.txt: '$line' needs language<TAB>surface<TAB>draft|reviewed<TAB>date<TAB>note",
                p.size == 5 && p[2] in setOf("draft", "reviewed") && Regex("""\d{4}-\d{2}-\d{2}""").matches(p[3]))
            Triple(p[0], p[1], p[2])
        }
        val surfaces = listOf("android", "remote")
        drafts.forEach { d ->
            surfaces.forEach { s -> assertTrue("translation-status.txt has no ${d.tag} $s line", rows.any { it.first == d.tag && it.second == s }) }
        }
        rows.filter { it.third == "draft" }.forEach { System.err.println("WARNING: ${it.first} ${it.second}: machine draft, needs native review") }
    }
}
