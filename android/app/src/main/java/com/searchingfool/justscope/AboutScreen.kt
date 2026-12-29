// File: android/app/src/main/java/com/searchingfool/justscope/AboutScreen.kt
// Description: "About justScope" (⋯ menu): what the app is, its version and exact build revision, the release
//              history (Release notes), the phone and Android version, where to report a problem or ask for a feature
//              (GitHub Issues), and Send diagnostics (with its optional note first). Counterpart of the iPhone app's
//              About screen (feat/photonaming d2f184a, 97876a4).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): Send feedback next to Send diagnostics (FeedbackSend.kt)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               publisherlink): the SearchingFool Publishing line links to the publisher's applications page (PublisherLinks.kt)

package com.searchingfool.justscope

import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private const val ISSUES_URL = "https://github.com/lballaty/iphoneScope/issues"

@Composable
fun AboutScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    var notesOpen by remember { mutableStateOf(false) }
    var noteOpen by remember { mutableStateOf(false) }
    var feedbackOpen by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().background(th.background).systemBarsPadding().verticalScroll(rememberScrollState())
        .padding(16.dp).testTag("about")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.about), color = th.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            AboutButton(stringResource(R.string.done), "about-done", onClose)
        }
        Text(stringResource(R.string.about_text), color = th.text, fontSize = 14.sp, modifier = Modifier.padding(top = 12.dp))
        // The publisher's applications page (PublisherLinks.kt), in the browser: link colour, underlined, 48 dp tall.
        val publisherLabel = stringResource(R.string.publisher_link_label)
        Text("justScope · SearchingFool Publishing", color = th.action, fontSize = 13.sp, textDecoration = TextDecoration.Underline,
            modifier = Modifier.padding(top = 4.dp)
                .clickable(onClickLabel = publisherLabel, role = Role.Button) { PublisherLinks.open(context, "about") }
                .semantics { contentDescription = publisherLabel }
                .padding(vertical = 14.dp).testTag("about-publisher"))
        Text(stringResource(R.string.version_line, BuildConfig.VERSION_NAME, BuildConfig.VERSION_CODE), color = th.text, fontSize = 14.sp,
            modifier = Modifier.padding(top = 4.dp).testTag("about-version"))
        // The exact build (iPhone d2f184a): Git revision baked in at build time; "-dirty" = built with local changes.
        Text(stringResource(R.string.about_revision, ReleaseNotes.revision() ?: stringResource(R.string.about_revision_unknown)),
            color = th.text, fontSize = 14.sp, modifier = Modifier.testTag("about-revision"))
        Text("${Build.MANUFACTURER} ${Build.MODEL} · Android ${Build.VERSION.RELEASE}", color = th.dim, fontSize = 13.sp)
        Text(stringResource(R.string.about_quote), color = th.dim, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
        AboutButton(stringResource(R.string.release_notes) + if (notesOpen) "  ▾" else "  ▸", "about-release-notes") {
            notesOpen = !notesOpen
            DiagnosticsLog.info("about.release_notes", mapOf("open" to notesOpen))
        }
        if (notesOpen) ReleaseNotesList()
        Text(stringResource(R.string.report_problem), color = th.text, fontSize = 14.sp, modifier = Modifier.padding(top = 16.dp))
        AboutButton(ISSUES_URL.removePrefix("https://"), "about-issues") {
            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(ISSUES_URL))) }
                .onFailure { DiagnosticsLog.warn("about.open_issues_failed", mapOf("message" to it.message)) }
        }
        AboutButton(stringResource(R.string.send_diagnostics), "about-diagnostics") { noteOpen = true }
        AboutButton(stringResource(R.string.send_feedback), "about-feedback") { feedbackOpen = true }
    }
    if (noteOpen) DiagnosticsNoteDialog(from = "about") { noteOpen = false }
    if (feedbackOpen) FeedbackDialog(from = "about") { feedbackOpen = false }
}

/** Every release up to the installed one, newest first, in the app's language (as the iPhone's Release Notes list). */
@Composable
private fun ReleaseNotesList() {
    val context = LocalContext.current
    val releases = remember { ReleaseNotes.load(context) }
    Column(Modifier.padding(top = 8.dp).testTag("release-notes")) {
        if (releases.isEmpty()) Text(stringResource(R.string.release_notes_none), color = th.dim, fontSize = 13.sp)
        releases.forEach { r ->
            Text(r.version, color = th.text, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.padding(top = 8.dp).testTag("release-${r.version}"))
            r.notes.forEach { n -> Text("• $n", color = th.text, fontSize = 13.sp, modifier = Modifier.padding(top = 2.dp)) }
        }
    }
}

@Composable
private fun AboutButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = th.text, fontSize = 13.sp,
        modifier = Modifier.padding(top = 8.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, th.dim, RoundedCornerShape(8.dp))
            .clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 6.dp).testTag(tag))
}
