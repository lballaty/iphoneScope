// File: android/app/src/main/java/com/searchingfool/justscope/AboutScreen.kt
// Description: "About justScope" (⋯ menu): what the app is, its version, the phone and Android version, where to
//              report a problem or ask for a feature (GitHub Issues), and Send diagnostics. Counterpart of the
//              iPhone app's About screen.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private const val ISSUES_URL = "https://github.com/lballaty/iphoneScope/issues"

@Composable
fun AboutScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    Column(Modifier.fillMaxSize().background(Color(0xFF111113)).systemBarsPadding().verticalScroll(rememberScrollState())
        .padding(16.dp).testTag("about")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.about), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            AboutButton(stringResource(R.string.done), "about-done", onClose)
        }
        Text(stringResource(R.string.about_text), color = Color.White, fontSize = 14.sp, modifier = Modifier.padding(top = 12.dp))
        Text("justScope · SearchingFool Publishing", color = Color(0xFF8E8E93), fontSize = 13.sp, modifier = Modifier.padding(top = 12.dp))
        Text(stringResource(R.string.version_line, BuildConfig.VERSION_NAME, BuildConfig.VERSION_CODE), color = Color.White, fontSize = 14.sp,
            modifier = Modifier.padding(top = 4.dp).testTag("about-version"))
        Text("${Build.MANUFACTURER} ${Build.MODEL} · Android ${Build.VERSION.RELEASE}", color = Color(0xFF8E8E93), fontSize = 13.sp)
        Text(stringResource(R.string.report_problem), color = Color.White, fontSize = 14.sp, modifier = Modifier.padding(top = 16.dp))
        AboutButton(ISSUES_URL.removePrefix("https://"), "about-issues") {
            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(ISSUES_URL))) }
                .onFailure { DiagnosticsLog.warn("about.open_issues_failed", mapOf("message" to it.message)) }
        }
        AboutButton(stringResource(R.string.send_diagnostics), "about-diagnostics") {
            DiagnosticsSend.intent(context)?.let { runCatching { context.startActivity(it) } }
        }
    }
}

@Composable
private fun AboutButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = Color.White, fontSize = 13.sp,
        modifier = Modifier.padding(top = 8.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Color(0xFF8E8E93), RoundedCornerShape(8.dp))
            .clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 6.dp).testTag(tag))
}
