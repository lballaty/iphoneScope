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
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): the log goes as one zip (justscope-logs.zip: the three parts oldest first and the kept
//               problem logs under kept/), about 20 to 1 for this text; logs.kept_sent; on the return from the share
//               sheet the camera screen asks whether to delete the kept problem logs (pendingKeptPrompt); the zip is
//               made on its own thread, not the screen's
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               log archive): the zip's archive/ folder (pinned compressed parts, then the newest within 15 MB) and
//               log-index.json; offering the zip marks its pins sent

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
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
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
    /** The one zip with every log part and the kept problem logs, rebuilt at each send. */
    const val LOG_ZIP = "justscope-logs.zip"

    /**
     * Kept snapshots included in the share just offered (0: none). Android's share sheet does not say whether anything
     * was sent, so the camera screen asks "Delete the kept problem logs now?" when the app is back on screen, then clears it.
     */
    val pendingKeptPrompt = kotlinx.coroutines.flow.MutableStateFlow(0)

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
        // Archived (compressed) parts first (every pinned one, then the newest within 15 MB) and log-index.json, then the raw
        // parts oldest first (LogArchive.kt).
        val archivedParts = DiagnosticsLog.archiveForSending(dir)
        val parts = archivedParts + DiagnosticsLog.logParts(dir).filter { it.length() > 0 }
        val keptDirs = KeptLogs.snapshots(dir)
        val raw = parts.sumOf { it.length() } + keptDirs.sumOf { KeptLogs.sizeOf(it) }
        val zip = File(dir, LOG_ZIP)
        try {
            if (parts.isEmpty() && keptDirs.isEmpty()) zip.delete() else LogZip.write(zip, parts, keptDirs, dir)
        } catch (e: Exception) {
            DiagnosticsLog.error("diagnostics.zip_failed", mapOf("code" to "DIAGNOSTICS_ZIP_FAILED"), e)
            zip.delete()
        }
        val files = listOf(zip, File(dir, CameraReport.FILE_NAME), noteFile).filter { it.isFile && it.length() > 0 }
        if (files.none { it.name != DiagnosticsNote.FILE_NAME }) {
            DiagnosticsLog.error("diagnostics.nothing_to_send", mapOf("code" to "DIAGNOSTICS_EMPTY"))
            return null
        }
        val authority = context.packageName + ".files"
        val uris = ArrayList<Uri>(files.map { FileProvider.getUriForFile(context, authority, it) })
        DiagnosticsLog.info("diagnostics.send", mapOf("files" to files.joinToString { it.name }, "bytes" to files.sumOf { it.length() },
            "logParts" to parts.joinToString { it.name }, "logBytes" to raw, "zipBytes" to (if (zip.isFile) zip.length() else 0L),
            "keptSnapshots" to keptDirs.size, "noteCharacters" to text.length))
        // Android's share sheet does not say whether anything went: offering the package counts as sending its pins.
        if (archivedParts.isNotEmpty()) DiagnosticsLog.markPinsSent()
        if (keptDirs.isNotEmpty()) {
            DiagnosticsLog.info("logs.kept_sent", mapOf("count" to keptDirs.size, "bytes" to keptDirs.sumOf { KeptLogs.sizeOf(it) },
                "line" to "problem logs offered to the share sheet: ${keptDirs.size} kept snapshot(s)"))
            pendingKeptPrompt.value = keptDirs.size
        }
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
        Column(Modifier.padding(16.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(th.panel)
            .semantics { testTagsAsResourceId = true }.verticalScroll(androidx.compose.foundation.rememberScrollState())
            .padding(16.dp).testTag("diagnostics-note-screen")) {
            Text(stringResource(R.string.send_diagnostics), color = th.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.diag_note_label), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(top = 12.dp))
            OutlinedTextField(note, { note = it }, Modifier.fillMaxWidth().heightIn(min = 120.dp).padding(top = 4.dp).testTag("diagnostics-note"),
                colors = OutlinedTextFieldDefaults.colors(focusedTextColor = th.text, unfocusedTextColor = th.text,
                    cursorColor = th.action, focusedBorderColor = th.action))
            Text(stringResource(R.string.diag_note_footer, DiagnosticsNote.SUPPORT_ADDRESS), color = th.dim, fontSize = 12.sp,
                modifier = Modifier.padding(top = 8.dp))
            // Buttons below the box (the title above them would not fit beside them at 320 dp in Czech).
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                NoteButton(stringResource(R.string.cancel), "diagnostics-cancel", th.text) {
                    DiagnosticsLog.info("diagnostics.note_screen", mapOf("action" to "cancelled"))
                    onClose()
                }
                Spacer(Modifier.weight(1f))
                NoteButton(stringResource(R.string.diag_note_send), "diagnostics-send", th.action) {
                    DiagnosticsLog.info("diagnostics.note_screen", mapOf("action" to "send", "noteCharacters" to DiagnosticsNote.clean(note).length))
                    onClose()
                    // The zip (three log parts and up to 30 MB of kept problem logs) is made off the screen's thread,
                    // so a large one never freezes it; the share sheet opens on the main thread when it is ready.
                    val text = note
                    Thread({
                        val i = DiagnosticsSend.intent(context, text)
                        android.os.Handler(android.os.Looper.getMainLooper()).post {
                            i?.let { share ->
                                runCatching { context.startActivity(share) }.onFailure {
                                    DiagnosticsLog.error("diagnostics.share_failed", mapOf("code" to "DIAGNOSTICS_SHARE_FAILED"), it)
                                }
                            }
                        }
                    }, "justScope-diagnostics-zip").start()
                }
            }
        }
    }
}

/**
 * ⋯ → Problem logs kept (N): what they are, then Send diagnostics / Delete / Keep. Delete is the user's yes
 * (KeptLogs.Confirmation); Keep and dismissing change nothing.
 */
@Composable
fun KeptLogsDialog(onSend: () -> Unit, onClose: () -> Unit) {
    val count by DiagnosticsLog.keptCount.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { DiagnosticsLog.info("logs.kept_dialog", mapOf("action" to "shown", "count" to count)) }
    androidx.compose.material3.AlertDialog(onDismissRequest = {
        DiagnosticsLog.info("logs.kept_dialog", mapOf("action" to "dismissed")); onClose()
    }, modifier = Modifier.testTag("kept-dialog"),
        title = { Text(pluralStringResource(R.plurals.kept_logs_title, count, count)) },
        text = { Text(stringResource(R.string.kept_logs_explain)) },
        confirmButton = {
            Row {
                androidx.compose.material3.TextButton(onClick = {
                    DiagnosticsLog.info("logs.kept_dialog", mapOf("action" to "delete"))
                    DiagnosticsLog.deleteKept(KeptLogs.Confirmation.userSaidDelete(), "menu")
                    onClose()
                }, modifier = Modifier.testTag("kept-delete")) { Text(stringResource(R.string.delete).trimEnd('…'), color = th.error) }
                androidx.compose.material3.TextButton(onClick = {
                    DiagnosticsLog.info("logs.kept_dialog", mapOf("action" to "send")); onSend()
                }, modifier = Modifier.testTag("kept-send")) { Text(stringResource(R.string.send_diagnostics)) }
            }
        },
        dismissButton = {
            androidx.compose.material3.TextButton(onClick = {
                DiagnosticsLog.info("logs.kept_dialog", mapOf("action" to "keep")); onClose()
            }, modifier = Modifier.testTag("kept-keep")) { Text(stringResource(R.string.kept_logs_keep)) }
        })
}

/** Back from the share sheet that included [count] kept snapshots: "Delete the kept problem logs now?" Delete / Keep. */
@Composable
fun KeptLogsAfterSendDialog(count: Int, onClose: () -> Unit) {
    LaunchedEffect(Unit) { DiagnosticsLog.info("logs.kept_after_send", mapOf("action" to "asked", "count" to count)) }
    androidx.compose.material3.AlertDialog(onDismissRequest = {
        DiagnosticsLog.info("logs.kept_after_send", mapOf("action" to "dismissed")); onClose()
    }, modifier = Modifier.testTag("kept-after-send"),
        title = { Text(stringResource(R.string.kept_logs_after_send)) },
        text = { Text(stringResource(R.string.kept_logs_after_send_explain)) },
        confirmButton = {
            androidx.compose.material3.TextButton(onClick = {
                DiagnosticsLog.info("logs.kept_after_send", mapOf("action" to "delete"))
                DiagnosticsLog.deleteKept(KeptLogs.Confirmation.userSaidDelete(), "after send")
                onClose()
            }, modifier = Modifier.testTag("kept-after-delete")) { Text(stringResource(R.string.delete).trimEnd('…'), color = th.error) }
        },
        dismissButton = {
            androidx.compose.material3.TextButton(onClick = {
                DiagnosticsLog.info("logs.kept_after_send", mapOf("action" to "keep")); onClose()
            }, modifier = Modifier.testTag("kept-after-keep")) { Text(stringResource(R.string.kept_logs_keep)) }
        })
}

@Composable
private fun NoteButton(label: String, tag: String, colour: Color, onClick: () -> Unit) {
    Text(label, color = colour, fontSize = 15.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable(onClick = onClick).padding(horizontal = 8.dp, vertical = 8.dp).testTag(tag))
}
