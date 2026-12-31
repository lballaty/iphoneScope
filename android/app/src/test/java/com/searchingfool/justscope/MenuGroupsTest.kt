// File: android/app/src/test/java/com/searchingfool/justscope/MenuGroupsTest.kt
// Description: Regression for the ⋯ menu running below the fold at 320 dp (sixteen rows, Android layout matrix
//              2026-12-26): every page of MenuGroups stays within MAX_ROWS in every state, the first page is the
//              iPhone's grouping, every row the menu had before is still reachable through the pages, no row is on two
//              pages, the camera screen draws every row and logs the menu, and both new page names exist in English
//              and Czech.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, android-menu-groups)
// Created: 2026-12-26
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): "Calibrate scope level" first on the first page in Scope only, within MAX_ROWS
//               feat/loglonger): the "Problem logs kept" row only while logs are kept, after Send diagnostics, in budget
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): Screen and power's "Tips and suggestions ›" page (Tips,
//               Suggestions), the page at exactly its budget with both level rows, the emulator tool's table

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class MenuGroupsTest {
    private val langs = AppLanguage.SUPPORTED
    private val states = listOf(false, true).flatMap { saver -> listOf(false, true).map { lang -> saver to lang } }

    // The rows the single long menu had up to f378093, by test tag (the choice rows included).
    private val former = listOf("menu-grid", "menu-warnings", "menu-night", "menu-appearance", "menu-power-saver", "menu-power-auto",
        "menu-bright", "menu-log", "menu-names", "menu-diagnostics", "menu-feedback", "menu-remote", "menu-manual",
        "menu-language", "menu-about", "menu-screen-off") +
        // "Auto power saver at" (power-auto-0 … -50) became the setting Off / Automatic / Always on in build 11.
        FieldPowerMode.entries.map { "power-mode-${it.key}" } + (0..CameraSettings.BRIGHT_MAX).map { "bright-$it" } +
        listOf("language-phone", "language-en", "language-cs")

    @Test fun budgetIsTheNarrowPhone() {
        // (693 - 100 - 48 - 16) / 48 = 11 rows of room, one kept spare for a two-line Czech label.
        assertEquals(10, MenuGroups.MAX_ROWS)
    }

    @Test fun everyPageFitsInEveryState() {
        for ((saver, lang) in states) for (page in MenuPage.entries) {
            val n = MenuGroups.shownRows(page, saver, lang, langs)
            assertTrue("$page shows $n rows (saver=$saver language=$lang), more than ${MenuGroups.MAX_ROWS}", n <= MenuGroups.MAX_ROWS)
            assertTrue("$page is empty", MenuGroups.rows(page, saver, lang, langs).isNotEmpty())
        }
    }

    @Test fun firstPageIsTheIphoneGrouping() {
        // Build 13: "Zebra level ›" after Exposure warnings.
        assertEquals(listOf("menu-grid", "menu-warnings", "menu-zebra", "menu-night", "menu-appearance", "menu-screen-power", "menu-names",
            "menu-language", "menu-about-diagnostics"), MenuGroups.rows(MenuPage.MAIN, false, true, langs))
        // Without the per-app language (Android 12 and older) the Language row is not there.
        assertEquals(8, MenuGroups.rows(MenuPage.MAIN, false, false, langs).size)
        assertEquals(listOf("zebra-100", "zebra-98", "zebra-95", "zebra-90"), MenuGroups.rows(MenuPage.ZEBRA, false, true, langs))
        // Scope with the calibration row: ten rows, the budget.
        assertTrue(MenuGroups.rows(MenuPage.MAIN, false, true, langs, showsCalibrateLevel = true).size <= MenuGroups.MAX_ROWS)
        // E29: Tips and Suggestions on their own page ("Tips and suggestions ›"), so Screen and power keeps its budget.
        assertEquals(listOf("menu-screen-off", "menu-power-saver", "menu-power-auto", "menu-drift", "menu-hints", "menu-flip", "menu-bright"),
            MenuGroups.rows(MenuPage.SCREEN_POWER, false, true, langs))
        assertEquals(listOf("menu-tips", "menu-suggestions"), MenuGroups.rows(MenuPage.HINTS, false, true, langs))
        // With both level rows (Level on): exactly the budget.
        assertEquals(MenuGroups.MAX_ROWS, MenuGroups.shownRows(MenuPage.SCREEN_POWER, false, true, langs, showsLevel = true))
        assertEquals(listOf("menu-about", "menu-manual", "menu-diagnostics", "menu-feedback", "menu-log", "menu-remote"),
            MenuGroups.rows(MenuPage.ABOUT_DIAGNOSTICS, false, true, langs))
    }

    @Test fun keptLogsRowOnlyWhileLogsAreKept() {
        assertTrue("menu-kept" !in MenuGroups.rows(MenuPage.ABOUT_DIAGNOSTICS, false, true, langs))
        val rows = MenuGroups.rows(MenuPage.ABOUT_DIAGNOSTICS, false, true, langs, keptLogs = 2)
        assertEquals("right after Send diagnostics", rows.indexOf("menu-diagnostics") + 1, rows.indexOf("menu-kept"))
        assertTrue(MenuGroups.shownRows(MenuPage.ABOUT_DIAGNOSTICS, true, true, langs, keptLogs = 2) <= MenuGroups.MAX_ROWS)
        val src = File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        assertTrue("the camera screen draws menu-kept", "tag == \"menu-kept\"" in src)
        for (res in listOf("src/main/res/values/strings.xml", "src/main/res/values-cs/strings.xml")) {
            val xml = File(res).readText()
            for (name in listOf("kept_logs_row", "kept_logs_title", "kept_logs_explain", "kept_logs_keep", "kept_logs_after_send"))
                assertTrue("$name missing in $res", "name=\"$name\"" in xml)
        }
    }

    @Test fun brightViewHiddenWhileTheSaverIsOn() {
        assertTrue("menu-bright" !in MenuGroups.rows(MenuPage.SCREEN_POWER, true, true, langs))
        assertNull(MenuGroups.path("bright-2", saverOn = true))
    }

    @Test fun everyFormerRowIsStillReachable() {
        for (tag in former) {
            val p = MenuGroups.path(tag)
            assertTrue("$tag is on no page", p != null)
            assertEquals("menu", p!!.first())
            assertEquals(tag, p.last())
            // Each step but the last opens a page whose rows hold the next step.
            for (i in 1 until p.size - 1) assertTrue("${p[i]} opens no page", MenuGroups.pageOpenedBy(p[i]) != null)
        }
        assertEquals(listOf("menu", "menu-about-diagnostics", "menu-feedback"), MenuGroups.path("menu-feedback"))
        assertEquals(listOf("menu", "menu-screen-power", "menu-power-auto", "power-mode-automatic"), MenuGroups.path("power-mode-automatic"))
    }

    @Test fun noRowOnTwoPages() {
        val all = MenuPage.entries.flatMap { MenuGroups.rows(it, false, true, langs) }
        assertEquals(all.groupBy { it }.filter { it.value.size > 1 }.keys.toString(), all.size, all.toSet().size)
        // Every page but the first is opened by exactly one row, on its parent page.
        for (page in MenuPage.entries.filter { it != MenuPage.MAIN }) {
            assertTrue("$page not opened from ${page.parent}", page.tag in MenuGroups.rows(page.parent!!, false, true, langs))
        }
    }

    @Test fun cameraScreenDrawsEveryRowAndLogsTheMenu() {
        val screen = File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        for (tag in listOf("menu-grid", "menu-warnings", "menu-night", "menu-appearance", "menu-names", "menu-screen-off",
            "menu-power-saver", "menu-drift", "menu-about", "menu-manual", "menu-diagnostics", "menu-feedback", "menu-log", "menu-remote")) {
            assertTrue("CameraScreen.kt does not draw $tag", "\"$tag\"" in screen)
        }
        for (prefix in listOf("power-mode-", "bright-", "language-", "flip-")) assertTrue(prefix, "tag.startsWith(\"$prefix\")" in screen)
        for (event in listOf("menu.shown", "menu.submenu", "menu.closed", "menu.page_fits", "menu.row_unknown")) {
            assertTrue("log $event", "\"$event\"" in screen)
        }
        assertTrue("the menu reads its own scroll range", "scrollState = menuScroll" in screen)
    }

    @Test fun emulatorToolsKnowThePages() {
        // android/tools/emulator_ui_test.py reaches rows through the pages by its MENU_ROW_PAGE table (the layout
        // matrix uses the same helper): it must name the same page for every row of the two group pages.
        val tool = File("../tools/emulator_ui_test.py").readText()
        for (page in listOf(MenuPage.SCREEN_POWER, MenuPage.ABOUT_DIAGNOSTICS)) for (row in MenuGroups.rows(page, false, true, langs)) {
            assertTrue("emulator_ui_test.py MENU_ROW_PAGE lacks \"$row\": \"${page.tag}\"", "\"$row\": \"${page.tag}\"" in tool)
        }
        for (row in MenuGroups.rows(MenuPage.HINTS, false, true, langs)) {
            assertTrue("emulator_ui_test.py MENU_ROW_PAGE lacks \"$row\": \"menu-hints\"", "\"$row\": \"menu-hints\"" in tool)
        }
        for (page in listOf(MenuPage.POWER_AUTO, MenuPage.BRIGHT, MenuPage.LANGUAGE, MenuPage.FLIP)) {
            val prefix = MenuGroups.rows(page, false, true, langs).first().substringBeforeLast("-") + "-"
            assertTrue("emulator_ui_test.py MENU_PREFIX_PAGE lacks \"$prefix\": \"${page.tag}\"", "\"$prefix\": \"${page.tag}\"" in tool)
        }
    }

    @Test fun calibrateScopeLevelFirstInScopeOnly() {
        // feat/scopelevelcal (operator 2026-12-30: "calibration should be quickly available from main menu").
        val scope = MenuGroups.rows(MenuPage.MAIN, false, true, langs, showsCalibrateLevel = ScopeLevelCalibration.offered(CameraMode.SCOPE))
        val noScope = MenuGroups.rows(MenuPage.MAIN, false, true, langs, showsCalibrateLevel = ScopeLevelCalibration.offered(CameraMode.NO_SCOPE))
        assertEquals(ScopeLevelCalibration.MENU_TAG, scope.first())
        assertTrue(ScopeLevelCalibration.MENU_TAG !in noScope)
        assertEquals(noScope.size + 1, scope.size)
        // Still within the narrow phone's budget, in every state, with the level rows too.
        for ((saver, lang) in states) for (page in MenuPage.entries) {
            val n = MenuGroups.shownRows(page, saver, lang, langs, showsLevel = true, showsCalibrateLevel = true)
            assertTrue("$page shows $n rows with Calibrate scope level", n <= MenuGroups.MAX_ROWS)
        }
        assertEquals(listOf("menu", ScopeLevelCalibration.MENU_TAG), MenuGroups.path(ScopeLevelCalibration.MENU_TAG, showsCalibrateLevel = true))
        assertNull(MenuGroups.path(ScopeLevelCalibration.MENU_TAG))
        // The screen draws it and starts the calibration; both languages name it.
        val screen = File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        assertTrue("tag == ScopeLevelCalibration.MENU_TAG" in screen && "c.startScopeLevelCalibration(" in screen)
        assertTrue("showsCalibrateLevel = ScopeLevelCalibration.offered(s.cameraMode)" in screen)
        val en = File("src/main/res/values/strings_scope_mode.xml").readText()
        val cs = File("src/main/res/values-cs/strings_scope_mode.xml").readText()
        assertTrue("<string name=\"menu_calibrate_level\">Calibrate scope level</string>" in en)
        assertTrue("<string name=\"menu_calibrate_level\">Kalibrovat náklon dalekohledu</string>" in cs)
    }

    @Test fun pageNamesInBothLanguages() {
        val en = File("src/main/res/values/strings.xml").readText()
        val cs = File("src/main/res/values-cs/strings.xml").readText()
        assertTrue("<string name=\"menu_screen_power\">Screen and power</string>" in en)
        assertTrue("<string name=\"menu_about_diagnostics\">About and diagnostics</string>" in en)
        assertTrue("<string name=\"menu_screen_power\">Displej a napájení</string>" in cs)
        assertTrue("<string name=\"menu_about_diagnostics\">O aplikaci a diagnostika</string>" in cs)
    }
}
