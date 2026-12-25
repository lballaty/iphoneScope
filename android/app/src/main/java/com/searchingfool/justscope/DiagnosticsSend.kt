// File: android/app/src/main/java/com/searchingfool/justscope/DiagnosticsSend.kt
// Description: "Send diagnostics" (counterpart of the iPhone app's DiagnosticsSend.swift): hands the diagnostics
//              log (current and previous file) and the camera report to Android's share sheet, so the tester can
//              send them by e-mail, WhatsApp or any other app. A short summary (app version, phone, Android version,
//              session) goes in the message text. Files are shared read-only through a FileProvider; nothing
//              leaves the phone unless the user picks an app and sends.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import java.io.File

object DiagnosticsSend {
    /** The message's text, in the app's language (the attached log stays a technical record). */
    fun summary(context: Context): String = buildString {
        appendLine(context.getString(R.string.diag_mail_ask))
        appendLine()
        appendLine("justScope ${BuildConfig.VERSION_NAME} (Android)")
        appendLine(context.getString(R.string.diag_mail_phone, "${Build.MANUFACTURER} ${Build.MODEL}", Build.VERSION.RELEASE, Build.VERSION.SDK_INT))
        appendLine(context.getString(R.string.diag_mail_session, DiagnosticsLog.sessionId))
    }

    /** Builds the share intent; returns null (and logs) if there is nothing to send. */
    fun intent(context: Context): Intent? {
        CameraReport.write(context)
        val dir = File(context.filesDir, "diagnostics")
        val files = listOf("app-log.jsonl", "app-log.1.jsonl", CameraReport.FILE_NAME)
            .map { File(dir, it) }.filter { it.isFile && it.length() > 0 }
        if (files.isEmpty()) {
            DiagnosticsLog.error("diagnostics.nothing_to_send", mapOf("code" to "DIAGNOSTICS_EMPTY"))
            return null
        }
        val authority = context.packageName + ".files"
        val uris = ArrayList<Uri>(files.map { FileProvider.getUriForFile(context, authority, it) })
        DiagnosticsLog.info("diagnostics.send", mapOf("files" to files.joinToString { it.name }, "bytes" to files.sumOf { it.length() }))
        val send = Intent(Intent.ACTION_SEND_MULTIPLE).apply {
            type = "application/octet-stream"
            putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
            putExtra(Intent.EXTRA_SUBJECT, context.getString(R.string.diag_mail_subject))
            putExtra(Intent.EXTRA_TEXT, summary(context))
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
}
