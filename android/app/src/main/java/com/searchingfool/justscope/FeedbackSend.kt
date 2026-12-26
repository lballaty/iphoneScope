// File: android/app/src/main/java/com/searchingfool/justscope/FeedbackSend.kt
// Description: "Send feedback" (build 10; counterpart of the iPhone app's FeedbackMail.swift and FeedbackSend.swift;
//              operator 2026-12-26: "a way for users to ask for enhancements and send feedback ... in the apps via
//              email similar to how we do the diagnostics"). From the ⋯ menu and About, next to Send diagnostics: a
//              dialog asks what it is (Idea, Problem or Praise, one choice) with an optional note; Send then opens an
//              e-mail to justScope support (DiagnosticsNote.SUPPORT_ADDRESS) with the subject "justScope idea" /
//              "justScope problem" / "justScope feedback" and a body of the note, then the kind, app version and
//              build, and phone. E-mail apps are asked first (mailto:); when none is installed, the share sheet
//              opens with the same text. Nothing is attached (no log, no file, no photo).
//              Logged always: feedback.screen (shown / kind / send / cancelled), feedback.sent (via e-mail or share
//              sheet) and feedback.share_failed (code FEEDBACK_SHARE_FAILED). The note's words are never logged,
//              only its length.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, send-feedback)
// Created: 2026-12-26

package com.searchingfool.justscope

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

/** What the person wants to tell us; the dialog's first question. */
enum class FeedbackKind(val key: String, val subjectWord: String, val bodyName: String) {
    IDEA("idea", "idea", "Idea"),
    PROBLEM("problem", "problem", "Problem"),
    // Praise is sent as "feedback" (the spec agreed with the controller, 2026-12-26).
    PRAISE("praise", "feedback", "Praise"),
}

/** Pure parts of Send feedback (JVM-tested by FeedbackNoteTest); the same texts as the iPhone's FeedbackMail. */
object FeedbackNote {
    fun clean(note: String): String = note.trim()

    /** "justScope idea", "justScope problem", "justScope feedback": fixed English, so support can sort its mail. */
    fun subject(kind: FeedbackKind): String = "justScope ${kind.subjectWord}"

    /** The note (or "(no note)"), then below a rule the kind, the App line and the Device line. */
    fun body(kind: FeedbackKind, note: String, appVersion: String, device: String): String =
        "${clean(note).ifEmpty { "(no note)" }}\n\n---\njustScope feedback: ${kind.bodyName}\nApp: $appVersion\nDevice: $device"

    /** For the log: the kind and the note's length, never its words. */
    fun logDetails(kind: FeedbackKind, note: String): Map<String, Any?> =
        mapOf("kind" to kind.key, "noteCharacters" to clean(note).length)
}

object FeedbackSend {
    /** "0.3.0 (12), revision abc1234": the version and build as About shows them, with the revision diagnostics sends. */
    private fun appVersion(): String =
        "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}) (Android), revision ${ReleaseNotes.revision() ?: "unknown"}"

    /** "Google Pixel 7, Android 15 (SDK 35)": the phone line of the diagnostics message, in English. */
    private fun device(): String = "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})"

    /** Opens an e-mail to support (or, with no e-mail app, the share sheet). Nothing is attached. */
    fun send(context: Context, kind: FeedbackKind, note: String) {
        val subject = FeedbackNote.subject(kind)
        val body = FeedbackNote.body(kind, note, appVersion(), device())
        val mail = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")).apply {
            putExtra(Intent.EXTRA_EMAIL, arrayOf(DiagnosticsNote.SUPPORT_ADDRESS))
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, body)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            context.startActivity(mail)
            DiagnosticsLog.info("feedback.sent", FeedbackNote.logDetails(kind, note) + mapOf("via" to "email", "code" to "FEEDBACK_EMAIL_OPENED"))
            return
        } catch (e: ActivityNotFoundException) {
            DiagnosticsLog.info("feedback.no_email_app", mapOf("code" to "FEEDBACK_NO_EMAIL_APP"))
        } catch (e: Exception) {
            DiagnosticsLog.error("feedback.email_failed", mapOf("code" to "FEEDBACK_EMAIL_FAILED"), e)
        }
        val share = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_EMAIL, arrayOf(DiagnosticsNote.SUPPORT_ADDRESS))
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, "To: ${DiagnosticsNote.SUPPORT_ADDRESS}\n\n$body")
        }
        try {
            context.startActivity(Intent.createChooser(share, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            DiagnosticsLog.info("feedback.sent", FeedbackNote.logDetails(kind, note) + mapOf("via" to "share", "code" to "FEEDBACK_SHARE_OPENED"))
        } catch (e: Exception) {
            DiagnosticsLog.error("feedback.share_failed", mapOf("code" to "FEEDBACK_SHARE_FAILED"), e)
        }
    }
}

/**
 * Send feedback (iPhone FeedbackSheet): Idea / Problem / Praise (one choice, required), an optional note, Cancel and
 * Send. [from] names the button that opened it (log): "menu" or "about".
 */
@Composable
fun FeedbackDialog(from: String, onClose: () -> Unit) {
    val context = LocalContext.current
    var kind by remember { mutableStateOf<FeedbackKind?>(null) }
    var note by remember { mutableStateOf("") }
    LaunchedEffect(Unit) { DiagnosticsLog.info("feedback.screen", mapOf("action" to "shown", "from" to from, "code" to "FEEDBACK_SHOWN")) }
    val cancel = {
        DiagnosticsLog.info("feedback.screen", mapOf("action" to "cancelled", "code" to "FEEDBACK_CANCELLED"))
        onClose()
    }
    Dialog(onDismissRequest = cancel, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        Column(Modifier.padding(16.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(th.panel)
            .semantics { testTagsAsResourceId = true }.verticalScroll(rememberScrollState())
            .padding(16.dp).testTag("feedback-screen")) {
            Text(stringResource(R.string.send_feedback), color = th.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.feedback_kind_label), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(top = 12.dp))
            listOf(FeedbackKind.IDEA to R.string.feedback_idea, FeedbackKind.PROBLEM to R.string.feedback_problem,
                FeedbackKind.PRAISE to R.string.feedback_praise).forEach { (k, label) ->
                val chosen = kind == k
                Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.RadioButton) {
                        kind = k
                        DiagnosticsLog.info("feedback.screen", mapOf("action" to "kind", "kind" to k.key, "code" to "FEEDBACK_KIND"))
                    }
                    .semantics { selected = chosen }.padding(horizontal = 8.dp).testTag("feedback-kind-${k.key}"),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(if (chosen) "●" else "○", color = if (chosen) th.action else th.dim, fontSize = 16.sp)
                    Spacer(Modifier.width(10.dp))
                    Text(stringResource(label), color = th.text, fontSize = 15.sp)
                }
            }
            Text(stringResource(R.string.feedback_note_label), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(top = 12.dp))
            OutlinedTextField(note, { note = it }, Modifier.fillMaxWidth().heightIn(min = 100.dp).padding(top = 4.dp).testTag("feedback-note"),
                colors = OutlinedTextFieldDefaults.colors(focusedTextColor = th.text, unfocusedTextColor = th.text,
                    cursorColor = th.action, focusedBorderColor = th.action))
            Text(stringResource(R.string.feedback_footer, DiagnosticsNote.SUPPORT_ADDRESS), color = th.dim, fontSize = 12.sp,
                modifier = Modifier.padding(top = 8.dp))
            // Buttons below the box, as the diagnostics note (the title would not fit beside them at 320 dp in Czech).
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                FeedbackButton(stringResource(R.string.cancel), "feedback-cancel", th.text, enabled = true, onClick = cancel)
                Spacer(Modifier.weight(1f))
                FeedbackButton(stringResource(R.string.diag_note_send), "feedback-send", th.action, enabled = kind != null) {
                    val k = kind ?: return@FeedbackButton
                    DiagnosticsLog.info("feedback.screen", mapOf("action" to "send", "code" to "FEEDBACK_SEND") + FeedbackNote.logDetails(k, note))
                    onClose()
                    FeedbackSend.send(context, k, note)
                }
            }
        }
    }
}

@Composable
private fun FeedbackButton(label: String, tag: String, colour: Color, enabled: Boolean, onClick: () -> Unit) {
    Text(label, color = if (enabled) colour else th.dim, fontSize = 15.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 8.dp).testTag(tag))
}
