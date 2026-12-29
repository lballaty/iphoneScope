// File: android/app/src/main/java/com/searchingfool/justscope/PublisherLinks.kt
// Description: The publisher's applications page, opened from the "SearchingFool Publishing" notice in About and at
//              the end of the manual. The operator, verbatim (2026-12-29): "the searching fooll publishing notices in
//              about and intros in the apps should show the link to the searching fool publishing applications pages".
//              Address confirmed by SearchingFool Publishing (2026-12-29): their applications index, which lists
//              justScope and links to the other apps. The live site, never the test site. One constant, so a change is
//              one line; the iPhone app has the same constant (DigiScope/PublisherLinks.swift) and its Mac check fails
//              when the copies differ. Opens in the browser (ACTION_VIEW); with no browser on the phone it says so
//              instead of crashing. Each opening logs the screen name only. PublisherLinksTest checks the address and
//              the request.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, publisherlink)
// Created: 2026-12-29

package com.searchingfool.justscope

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast

object PublisherLinks {
    /** SearchingFool Publishing's applications page (lists justScope and links to the other apps). */
    const val appsPage = "https://searchingfool.com/apps/"

    /** What opening a page asks Android for: a browser view, started from any screen. Pure, so it is unit-tested. */
    data class ViewRequest(val action: String, val category: String, val url: String, val flags: Int)

    fun viewRequest(url: String = appsPage) =
        ViewRequest(Intent.ACTION_VIEW, Intent.CATEGORY_BROWSABLE, url, Intent.FLAG_ACTIVITY_NEW_TASK)

    fun intent(request: ViewRequest): Intent =
        Intent(request.action, Uri.parse(request.url)).addCategory(request.category).addFlags(request.flags)

    /** Opens the page in the browser; [screen] ("about", "manual") is all that is logged. False when it could not. */
    fun open(context: Context, screen: String): Boolean {
        DiagnosticsLog.info("publisher.page_open", mapOf("screen" to screen))
        return try {
            context.startActivity(intent(viewRequest()))
            true
        } catch (e: ActivityNotFoundException) {
            DiagnosticsLog.warn("publisher.no_browser", mapOf("screen" to screen))
            Toast.makeText(context, R.string.publisher_no_browser, Toast.LENGTH_LONG).show()
            false
        } catch (e: RuntimeException) {
            DiagnosticsLog.warn("publisher.open_failed", mapOf("screen" to screen, "message" to e.message))
            false
        }
    }
}
