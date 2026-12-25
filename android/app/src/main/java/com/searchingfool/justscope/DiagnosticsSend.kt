// File: android/app/src/main/java/com/searchingfool/justscope/DiagnosticsSend.kt
// Description: "Send diagnostics" (counterpart of the iPhone app's DiagnosticsSend.swift and DiagnosticsNoteSheet.swift):
//              first a note screen with an optional "What happened, and roughly when?" box and Send (iPhone 97876a4),
//              then Android's share sheet with the diagnostics log (current and previous file), the camera report and,
//              when one was written, the note as note.txt, so the tester can send them by e-mail or any other app. The
//              message is addressed to justScope support (e-mail apps fill in the address) and carries the note and a
//              short summary (app version and build revision, phone, Android version, session). Files are shared
//              read-only through a FileProvider; nothing leaves the phone unless the user picks an app and sends.
//              The always-on log records only the note's length, never its words.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Claude Opus 5.5 (iphonescope lead-f11abb, android-photos): optional note first, note.txt,
//               support address, build revision

package com.searchingfool.justscope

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
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import java.io.File

/** Pure parts of the note step (JVM-tested by DiagnosticsNoteTest). */
object DiagnosticsNote {
    /** Where diagnostics go (the iPhone's DiagnosticsSupport.supportAddress). */
    const val SUPPORT_ADDRESS = "justscope@searchingfool.com"
    const val FILE_NAME = "note.txt"

    fun clean(note: String): String = note.trim()

    /** The message text: the note (or "(no note)") under its question, then the summary below a rule, as the iPhone's. */
    fun mailText(header: String, note: String, noNote: String, summary: String): String =
        "$header\n${clean(note).ifEmpty { noNote }}\n\n---\n$summary"

    /** For the summary: the note's length only (English, technical), as the iPhone's summary.txt line. */
    fun summaryLine(note: String): String {
        val n = clean(note)
        return if (n.isEmpty()) "User's note: none" else "User's note: in $FILE_NAME (${n.length} characters)"
    }
}

object DiagnosticsSend {
    /** App version and build revision, phone and Android version, session: in the app's language. */
    private fun details(context: Context): String = buildString {
        appendLine("justScope ${BuildConfig.VERSION_NAME} (Android), revision ${ReleaseNotes.revision() ?: "unknown"}")
        appendLine(context.getString(R.string.diag_mail_phone, "${Build.MANUFACTURER} ${Build.MODEL}", Build.VERSION.RELEASE, Build.VERSION.SDK_INT))
        appendLine(context.getString(R.string.diag_mail_session, DiagnosticsLog.sessionId))
    }

    /** The summary shown at the top of View the log (its first two lines are the request to the person). */
    fun summary(context: Context): String = buildString {
        appendLine(context.getString(R.string.diag_mail_ask))
        appendLine()
        append(details(context))
    }

    /**
     * Builds the share intent with the person's [note] (may be empty); returns null (and logs) if there is nothing to
     * send. The note is attached as note.txt only when there is one; an older note.txt is removed so it is never sent
     * again by mistake.
     */
    fun intent(context: Context, note: String = ""): Intent? {
        CameraReport.write(context)
        val dir = File(context.filesDir, "diagnostics")
        val text = DiagnosticsNote.clean(note)
        val noteFile = File(dir, DiagnosticsNote.FILE_NAME)
        try {
            if (text.isEmpty()) noteFile.delete() else { dir.mkdirs(); noteFile.writeText(text + "\n") }
        } catch (e: Exception) {
            DiagnosticsLog.error("diagnostics.note_not_written", mapOf("code" to "DIAGNOSTICS_NOTE_NOT_WRITTEN"), e)
        }
        val files = listOf("app-log.jsonl", "app-log.1.jsonl", CameraReport.FILE_NAME, DiagnosticsNote.FILE_NAME)
            .map { File(dir, it) }.filter { it.isFile && it.length() > 0 }
        if (files.none { it.name != DiagnosticsNote.FILE_NAME }) {
            DiagnosticsLog.error("diagnostics.nothing_to_send", mapOf("code" to "DIAGNOSTICS_EMPTY"))
            return null
        }
        val authority = context.packageName + ".files"
        val uris = ArrayList<Uri>(files.map { FileProvider.getUriForFile(context, authority, it) })
        DiagnosticsLog.info("diagnostics.send", mapOf("files" to files.joinToString { it.name }, "bytes" to files.sumOf { it.length() },
            "noteCharacters" to text.length))
        val body = DiagnosticsNote.mailText(context.getString(R.string.diag_mail_note_header), text,
            context.getString(R.string.diag_mail_no_note), details(context) + DiagnosticsNote.summaryLine(text) + "\n")
        val send = Intent(Intent.ACTION_SEND_MULTIPLE).apply {
            type = "application/octet-stream"
            putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
            putExtra(Intent.EXTRA_EMAIL, arrayOf(DiagnosticsNote.SUPPORT_ADDRESS))
            putExtra(Intent.EXTRA_SUBJECT, context.getString(R.string.diag_mail_subject))
            putExtra(Intent.EXTRA_TEXT, body)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
}

/**
 * Step 1 of Send diagnostics (iPhone DiagnosticsNoteSheet): an optional "What happened, and roughly when?" box, Cancel
 * and Send. Send opens the share sheet with the note; Cancel sends nothing. [from] names the button that opened it (log).
 */
@Composable
fun DiagnosticsNoteDialog(from: String, onClose: () -> Unit) {
    val context = LocalContext.current
    var note by remember { mutableStateOf("") }
    LaunchedEffect(Unit) { DiagnosticsLog.info("diagnostics.note_screen", mapOf("action" to "shown", "from" to from)) }
    Dialog(onDismissRequest = {
        DiagnosticsLog.info("diagnostics.note_screen", mapOf("action" to "cancelled"))
        onClose()
    }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        Column(Modifier.padding(16.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color(0xFF1C1C1E))
            .semantics { testTagsAsResourceId = true }.verticalScroll(androidx.compose.foundation.rememberScrollState())
            .padding(16.dp).testTag("diagnostics-note-screen")) {
            Text(stringResource(R.string.send_diagnostics), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.diag_note_label), color = Color(0xFF8E8E93), fontSize = 13.sp, modifier = Modifier.padding(top = 12.dp))
            OutlinedTextField(note, { note = it }, Modifier.fillMaxWidth().heightIn(min = 120.dp).padding(top = 4.dp).testTag("diagnostics-note"),
                colors = OutlinedTextFieldDefaults.colors(focusedTextColor = Color.White, unfocusedTextColor = Color.White,
                    cursorColor = ScopeYellow, focusedBorderColor = ScopeYellow))
            Text(stringResource(R.string.diag_note_footer, DiagnosticsNote.SUPPORT_ADDRESS), color = Color(0xFF8E8E93), fontSize = 12.sp,
                modifier = Modifier.padding(top = 8.dp))
            // Buttons below the box (the title above them would not fit beside them at 320 dp in Czech).
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                NoteButton(stringResource(R.string.cancel), "diagnostics-cancel", Color.White) {
                    DiagnosticsLog.info("diagnostics.note_screen", mapOf("action" to "cancelled"))
                    onClose()
                }
                Spacer(Modifier.weight(1f))
                NoteButton(stringResource(R.string.diag_note_send), "diagnostics-send", ScopeYellow) {
                    DiagnosticsLog.info("diagnostics.note_screen", mapOf("action" to "send", "noteCharacters" to DiagnosticsNote.clean(note).length))
                    onClose()
                    DiagnosticsSend.intent(context, note)?.let { i ->
                        runCatching { context.startActivity(i) }.onFailure {
                            DiagnosticsLog.error("diagnostics.share_failed", mapOf("code" to "DIAGNOSTICS_SHARE_FAILED"), it)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun NoteButton(label: String, tag: String, colour: Color, onClick: () -> Unit) {
    Text(label, color = colour, fontSize = 15.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable(onClick = onClick).padding(horizontal = 8.dp, vertical = 8.dp).testTag(tag))
}
