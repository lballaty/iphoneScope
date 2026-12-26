// File: android/app/src/main/java/com/searchingfool/justscope/AppLanguage.kt
// Description: One language choice for everything the person sees (operator 2026-12-25: "if a person chooses czech
//              or english then everything they see needs to be in that language", other than the product and
//              company names). The choice is the app's language: the phone's language by default, or English /
//              Čeština chosen in ⋯ → Language (Android's per-app language, Android 13 and later; the same setting as
//              Settings › Apps › justScope › Language). The remote page on the computer and the manual follow it.
//              Also turns an error's cause into words in that language (Android's own error texts are English).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-language)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt):
//               German and Portuguese (Portugal) as machine drafts (Design/German-Glossary.md, Design/Portuguese-Glossary.md)

package com.searchingfool.justscope

import android.app.LocaleManager
import android.content.Context
import android.os.Build
import android.os.LocaleList
import java.io.IOException

object AppLanguage {
    /** The languages the app speaks, as locale tags (German and Portuguese (Portugal) are machine drafts awaiting a
     *  native review; src/test/resources/translation-status.txt). */
    val SUPPORTED = listOf("en", "cs", "de", "pt-PT")

    /** Whether the app can choose its own language (per-app language: Android 13 and later). */
    val canChoose: Boolean get() = Build.VERSION.SDK_INT >= 33

    /** "en", "cs", "de" or "pt": the language everything is shown in now (the remote page's key). */
    fun current(context: Context): String = of(context.resources.configuration.locales[0]?.toLanguageTag())

    /** The page/manual key for a locale tag or language code: Portuguese only for Portugal (pt-PT; Brazilian
     *  Portuguese is not translated and stays English, as Android's resources do for it). */
    fun of(tag: String?): String {
        val t = tag?.replace('_', '-') ?: return "en"
        return when {
            t == "cs" || t.startsWith("cs-") -> "cs"
            t == "de" || t.startsWith("de-") -> "de"
            t.equals("pt-PT", ignoreCase = true) || t.startsWith("pt-PT-", ignoreCase = true) -> "pt"
            else -> "en"
        }
    }

    /** The locale tag (one of [SUPPORTED]) for a page key from [of]. */
    fun tagOf(key: String): String = if (key == "pt") "pt-PT" else key

    /** The person's choice: a tag from [SUPPORTED], or null = follow the phone's language. */
    fun chosen(context: Context): String? {
        if (!canChoose) return null
        val l = context.getSystemService(LocaleManager::class.java)?.applicationLocales
        return if (l == null || l.isEmpty) null else tagOf(of(l[0].toLanguageTag()))
    }

    /** Sets the app's language ([language] null = the phone's language). The screens follow at once. */
    fun choose(context: Context, language: String?) {
        if (!canChoose) return
        val lm = context.getSystemService(LocaleManager::class.java) ?: return
        lm.applicationLocales = if (language == null) LocaleList.getEmptyLocaleList() else LocaleList.forLanguageTags(language)
        DiagnosticsLog.info("language.chosen", mapOf("language" to (language ?: "phone")))
    }

    /** Which words to use for an error's cause (a string resource); the technical text stays in the log. */
    fun causeRes(t: Throwable): Int {
        val text = (t.message ?: "") + " " + (t.cause?.message ?: "")
        return when {
            t is OutOfMemoryError -> R.string.cause_memory
            "ENOSPC" in text || "No space" in text -> R.string.cause_storage_full
            t is SecurityException -> R.string.cause_permission
            t is android.hardware.camera2.CameraAccessException || "camera closed" in text || "CameraDevice" in text -> R.string.cause_camera
            t is IOException -> R.string.cause_write
            else -> R.string.cause_unexpected
        }
    }

    /** An error's cause in the app's language. */
    fun cause(context: Context, t: Throwable): String = context.getString(causeRes(t))
}
