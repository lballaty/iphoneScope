// File: android/app/src/test/java/com/searchingfool/justscope/PublisherLinksTest.kt
// Description: The publisher link (PublisherLinks.kt, operator 2026-12-29): the address is the confirmed applications
//              page, valid https on the live site; opening it asks Android for a browser view (ACTION_VIEW, browsable,
//              new task) of exactly that address; About and the manual use it; the manual pages and the iPhone app
//              hold the same address, so a change cannot leave a stale copy; the TalkBack label and the no-browser
//              message are in English and Czech.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, publisherlink)
// Created: 2026-12-29

package com.searchingfool.justscope

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.net.URI

class PublisherLinksTest {
    private fun src(path: String) = File(path).readText(Charsets.UTF_8)

    @Test fun addressIsTheConfirmedHttpsPage() {
        val uri = URI(PublisherLinks.appsPage)
        assertEquals("https", uri.scheme)
        assertEquals("searchingfool.com", uri.host)
        assertEquals("https://searchingfool.com/apps/", PublisherLinks.appsPage)
        assertTrue("no query or fragment", uri.query == null && uri.fragment == null)
        assertFalse("never the test site", uri.host.contains("staging") || uri.host.contains("test"))
    }

    @Test fun viewRequestOpensTheBrowserOnThePage() {
        val r = PublisherLinks.viewRequest()
        assertEquals(Intent.ACTION_VIEW, r.action)
        assertEquals("android.intent.action.VIEW", r.action)
        assertEquals(Intent.CATEGORY_BROWSABLE, r.category)
        assertEquals(PublisherLinks.appsPage, r.url)
        assertTrue("starts from any screen", r.flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)
    }

    @Test fun openingHandlesNoBrowserAndLogsTheScreenOnly() {
        val code = src("src/main/java/com/searchingfool/justscope/PublisherLinks.kt")
        assertTrue("catches a missing browser", code.contains("catch (e: ActivityNotFoundException)"))
        assertTrue("tells the user", code.contains("R.string.publisher_no_browser"))
        assertTrue("logs the screen only", code.contains("DiagnosticsLog.info(\"publisher.page_open\", mapOf(\"screen\" to screen))"))
    }

    @Test fun aboutAndManualUseIt() {
        val about = src("src/main/java/com/searchingfool/justscope/AboutScreen.kt")
        assertTrue(about.contains("PublisherLinks.open(context, \"about\")"))
        assertTrue("TalkBack label", about.contains("R.string.publisher_link_label"))
        assertTrue("link colour", about.contains("color = th.action") && about.contains("TextDecoration.Underline"))
        val manual = src("src/main/java/com/searchingfool/justscope/ManualScreen.kt")
        assertTrue(manual.contains("PublisherLinks.open(ctx, \"manual\")"))
    }

    @Test fun everyCopyOfTheAddressMatches() {
        for (lang in listOf("en", "cs")) {
            val html = src("src/main/assets/manual/manual-$lang.html")
            assertTrue("manual-$lang.html links the publisher page", html.contains("href=\"${PublisherLinks.appsPage}\""))
        }
        val ios = File("../../DigiScope/PublisherLinks.swift")
        if (ios.exists()) assertTrue("the iPhone app's address differs", ios.readText().contains("\"${PublisherLinks.appsPage}\""))
    }

    @Test fun stringsInEnglishAndCzech() {
        val en = src("src/main/res/values/strings.xml"); val cs = src("src/main/res/values-cs/strings.xml")
        assertTrue(en.contains(">SearchingFool Publishing, opens the website<"))
        assertTrue(cs.contains(">SearchingFool Publishing, otevře webovou stránku<"))
        for (name in listOf("publisher_link_label", "publisher_no_browser")) {
            assertTrue(en.contains("name=\"$name\"") && cs.contains("name=\"$name\""))
        }
    }
}
