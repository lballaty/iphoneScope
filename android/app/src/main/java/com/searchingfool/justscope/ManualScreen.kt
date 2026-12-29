// File: android/app/src/main/java/com/searchingfool/justscope/ManualScreen.kt
// Description: The user manual inside the app (⋯ → Manual), offline: the same HTML files that go to the tester's
//              folder for reading on a computer (assets/manual/manual-cs.html and manual-en.html). Opens in the
//              app's language; a button switches between Czech and English. Links to outside pages open in the
//              browser; the manual itself never loads anything from the internet.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               publisherlink): the closing SearchingFool Publishing link opens through PublisherLinks.open

package com.searchingfool.justscope

import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView

object Manual {
    /** The manual page in [language], showing the Android parts, opened at section [anchor] (an id in the HTML). */
    fun asset(language: String, anchor: String? = null) =
        "file:///android_asset/manual/manual-${if (language == "cs") "cs" else "en"}.html?p=android" + (anchor?.let { "#$it" } ?: "")

    // Sections the app's "?" buttons open (ids in manual-cs.html and manual-en.html; keep them in step).
    const val FIRST_PHOTO = "p-prvni-fotka"
    const val FOCUS = "ref-ostreni"
    const val EXPOSURE = "ref-expozice"
    const val COLOUR = "ref-barva"
    const val ZOOM = "ref-zoom"
    const val SHOOT = "ref-foceni"
    const val REPEAT = "p-serie"
    const val TRIGGER = "p-cekani"
    const val LUCKY = "p-mesic"
    const val STARS = "p-hvezdy"
    const val SCOPE_FOCUS = "p-ostreni-dalekohledu"
    const val SETUPS = "p-sestavy"
    const val LOCATION = "p-poloha"
    const val REVIEW = "p-kontrola"
    const val WARNINGS = "ref-upozorneni"
    const val DIAGNOSTICS = "p-problem"
    const val REMOTE = "p-pocitac"
    /** Press and hold: the shortcuts (Design/Press-And-Hold.md), linked from the tab references. */
    const val HOLD = "podrzeni"
    val ALL = listOf(FIRST_PHOTO, FOCUS, EXPOSURE, COLOUR, ZOOM, SHOOT, REPEAT, TRIGGER, LUCKY, STARS, SCOPE_FOCUS,
        SETUPS, LOCATION, REVIEW, WARNINGS, DIAGNOSTICS, REMOTE, HOLD)
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
fun ManualScreen(anchor: String? = null, onClose: () -> Unit) {
    val appLanguage = LocalConfiguration.current.locales[0].language
    var language by remember { mutableStateOf(if (appLanguage == "cs") "cs" else "en") }
    BackHandler(onBack = onClose)
    // The chrome (title, language, Done) follows the theme; the manual's pages keep their own dark style.
    Column(Modifier.fillMaxSize().background(th.background).systemBarsPadding().testTag("manual")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.manual_title), color = th.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            ManualButton(if (language == "cs") "English" else "Česky", "manual-language") {
                language = if (language == "cs") "en" else "cs"
                DiagnosticsLog.info("manual.language", mapOf("language" to language))
            }
            ManualButton(stringResource(R.string.done), "manual-done", onClose)
        }
        AndroidView(
            factory = { ctx ->
                WebView(ctx).apply {
                    // The manual's own script: search and the Android/iPhone switch. It is a local file; nothing is
                    // loaded from the internet (outside links open in the browser, below).
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    settings.blockNetworkLoads = true
                    settings.allowFileAccess = false
                    settings.allowContentAccess = false
                    setBackgroundColor(android.graphics.Color.parseColor("#111113")) // fixed colour: the manual pages' own dark background (manual-*.html), shown before the page loads
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                            val url = request.url
                            if (url.scheme == "file") return false   // the manual's own pages and anchors
                            // The publisher line at the end: logged, and a phone without a browser is told so.
                            if (url.toString() == PublisherLinks.appsPage) { PublisherLinks.open(ctx, "manual"); return true }
                            // Outside links open in the browser, never inside the manual.
                            runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, url).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                                .onFailure { DiagnosticsLog.warn("manual.link_failed", mapOf("message" to it.message)) }
                            return true
                        }
                        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: android.webkit.WebResourceError) {
                            if (request.isForMainFrame) DiagnosticsLog.warn("manual.load_failed",
                                mapOf("url" to request.url.toString(), "code" to error.errorCode, "message" to error.description?.toString()))
                        }
                    }
                }
            },
            update = { web ->
                val page = Manual.asset(language)
                if (web.url?.substringBefore('#') != page) {
                    web.loadUrl(Manual.asset(language, anchor))
                    DiagnosticsLog.info("manual.open", mapOf("language" to language, "section" to anchor))
                }
            },
            modifier = Modifier.weight(1f).fillMaxWidth().testTag("manual-text"),
        )
    }
}

@Composable
private fun ManualButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = th.action, fontSize = 13.sp,
        modifier = Modifier.padding(start = 8.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, th.dim, RoundedCornerShape(8.dp))
            .clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 6.dp).testTag(tag))
}
