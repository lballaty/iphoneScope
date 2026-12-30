// File: android/app/src/main/java/com/searchingfool/justscope/LogScreen.kt
// Description: "View the log" (⋯ menu, as the iPhone's DiagnosticsSend.view): what Send diagnostics would send,
//              readable before sending: the summary, then the app's log lines, oldest first, scrolled to the
//              newest. Only the last LogText.MAX_LINES lines are shown so a long log stays quick to open. Read off
//              the main thread; a log that cannot be read says so with its log reference.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-integration)
// Created: 2026-12-25
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): reads all three log parts, oldest first (app-log.2, .1, app-log)

package com.searchingfool.justscope

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

object LogText {
    const val MAX_LINES = 2000

    /** The last [max] lines of the files, oldest file first (the rotated app-log.2 and app-log.1 before app-log). */
    fun lastLines(files: List<File>, max: Int = MAX_LINES): List<String> {
        val all = ArrayList<String>()
        files.filter { it.isFile }.forEach { f -> f.useLines { seq -> seq.forEach { all += it } } }
        return if (all.size > max) all.subList(all.size - max, all.size).toList() else all
    }
}

@Composable
fun LogScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    var lines by remember { mutableStateOf<List<String>?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    val list = rememberLazyListState()
    BackHandler(onBack = onClose)
    LaunchedEffect(Unit) {
        DiagnosticsLog.info("diagnostics.view_log", mapOf("action" to "opened"))
        try {
            val dir = File(context.filesDir, "diagnostics")
            val loaded = withContext(Dispatchers.IO) {
                // The heading in the app's language; the record below is technical (it is what is sent to us).
                listOf(context.getString(R.string.log_technical_note), "") +
                    DiagnosticsSend.summary(context).trimEnd().lines().drop(2) + "" +
                    LogText.lastLines(LogRotation.namesOldestFirst().map { File(dir, it) })
            }
            lines = loaded
            DiagnosticsLog.info("diagnostics.view_log", mapOf("action" to "shown", "lines" to loaded.size))
            if (loaded.isNotEmpty()) list.scrollToItem(loaded.size - 1)
        } catch (e: Exception) {
            val ref = DiagnosticsLog.error("diagnostics.view_log_failed", mapOf("code" to "LOG_UNREADABLE"), e)
            error = context.getString(R.string.log_unreadable, ref)
        }
    }
    Column(Modifier.fillMaxSize().background(th.background).systemBarsPadding().testTag("log-screen")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.view_log), color = th.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            Text(stringResource(R.string.close), color = th.action, fontSize = 15.sp,
                modifier = Modifier.clickable(onClick = onClose).padding(8.dp).testTag("log-close"))
        }
        val shown = lines
        when {
            error != null -> Text(error!!, color = th.text, fontSize = 13.sp, modifier = Modifier.padding(12.dp).testTag("log-error"))
            shown == null -> Text(stringResource(R.string.log_loading), color = th.text, fontSize = 13.sp, modifier = Modifier.padding(12.dp))
            else -> LazyColumn(state = list, modifier = Modifier.fillMaxSize().padding(horizontal = 8.dp).testTag("log-lines")) {
                items(shown) { line ->
                    Text(line, color = th.dim, fontSize = 10.sp, fontFamily = FontFamily.Monospace,
                        modifier = Modifier.padding(vertical = 1.dp))
                }
            }
        }
    }
}
