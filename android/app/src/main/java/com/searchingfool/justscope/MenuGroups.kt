// File: android/app/src/main/java/com/searchingfool/justscope/MenuGroups.kt
// Description: What the camera screen's ⋯ menu shows on each of its pages (the iPhone's build 9 MenuGroups): eight rows
//              on the first page, so the whole menu fits a 320 dp phone in Czech without scrolling (sixteen rows ran
//              below the fold, Android layout matrix 2026-12-26). A row ending in › opens a page in the same menu;
//              the page's first row "‹ <name>" goes back.
//                ⋯   Grid · Exposure warnings · Night theme (red) · Appearance… · Screen and power › ·
//                    Names and albums… · Language › (Android 13 and later) · About and diagnostics ›
//                Screen and power   Screen off · Field power saver · Power saver setting › (Off / Automatic /
//                                   Always on, build 11) · Drift arrow · Tips and suggestions › (Tips · Suggestions,
//                                   E29) · Flip picture › (E13) · Bright view › (hidden while the power saver is on)
//                About and diagnostics   About justScope · Manual · Send diagnostics · Send feedback · View the log ·
//                                        Remote from a computer (and, while problem logs are kept, "Problem logs
//                                        kept (N) – send or delete" after Send diagnostics)
//              Rows are named by their test tags; CameraScreen.kt draws each tag. Pure Kotlin, JVM-tested by
//              MenuGroupsTest (every former row still reachable, every page within MAX_ROWS). The emulator tools
//              (android/tools/emulator_ui_test.py MENU_PATH) reach a row through the same pages.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, android-menu-groups)
// Created: 2026-12-26
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): No scope's "Front/back tilt" row (menu-level-pitch) right after Level, shown only while the
//               level is on (it is part of the level; hidden otherwise, as Bright view while the power saver is on)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): "Calibrate scope level" (menu-calibrate-level) first on the first page, Scope only
//               feat/loglonger): menu-kept row on About and diagnostics while problem logs are kept
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): "Zebra level ›" (menu-zebra) after Exposure warnings: 100 / 98 / 95 / 90 %
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): "Tips and suggestions ›" (menu-hints) in place of the Tips row,
//               with Tips and the new Suggestions switch: Screen and power was at its ten-row budget with the level rows,
//               so a Suggestions row beside Tips would have run below the fold at 320 dp in Czech

package com.searchingfool.justscope

/** A page of the ⋯ menu. [tag] is the test tag of the row that opens it (MAIN: the ⋯ button); [logName] is logged. */
enum class MenuPage(val tag: String, val parent: MenuPage?, val logName: String) {
    MAIN("menu", null, "main"),
    SCREEN_POWER("menu-screen-power", MAIN, "screen_power"),
    POWER_AUTO("menu-power-auto", SCREEN_POWER, "power_auto"),
    BRIGHT("menu-bright", SCREEN_POWER, "bright"),
    FLIP("menu-flip", SCREEN_POWER, "flip"),
    HINTS("menu-hints", SCREEN_POWER, "hints"),
    ZEBRA("menu-zebra", MAIN, "zebra"),
    LANGUAGE("menu-language", MAIN, "language"),
    ABOUT_DIAGNOSTICS("menu-about-diagnostics", MAIN, "about_diagnostics"),
}

object MenuGroups {
    /** The first row of every page but the first: "‹ <page name>", back to the page it came from. */
    const val BACK_TAG = "menu-back"

    // The room below ⋯ on the narrowest phone tested (320 x 693 dp, the iPhone's Display Zoom size; Android's
    // phone320 form factor is taller): Material menu rows are 48 dp, the menu keeps 48 dp from the window's edge and
    // has 8 dp padding above and below; ⋯ sits under the status bar in the 44 dp top bar (about 100 dp down).
    const val ROW_DP = 48
    const val PHONE_HEIGHT_DP = 693
    const val MENU_TOP_DP = 100
    const val EDGE_MARGIN_DP = 48
    const val PADDING_DP = 16

    /** Rows one page may show (the back row counted), keeping one row spare for a Czech label wrapping onto two lines. */
    val MAX_ROWS: Int = (PHONE_HEIGHT_DP - MENU_TOP_DP - EDGE_MARGIN_DP - PADDING_DP) / ROW_DP - 1

    /** Power saver setting rows (FieldPowerMode: off, automatic, on). */
    fun powerModeTag(mode: FieldPowerMode) = "power-mode-${mode.key}"

    /** Bright view rows (0 = Off … CameraSettings.BRIGHT_MAX). */
    fun brightTag(stops: Int) = "bright-$stops"

    /** Flip picture rows (FlipMode.kt, plan E13). */
    fun flipTag(mode: FlipMode) = "flip-${mode.key}"

    /** Zebra level rows (ZebraLevel.CHOICES: 100, 98, 95, 90 %). */
    fun zebraTag(level: Int) = "zebra-$level"

    /** Language rows: null = the phone's language. */
    fun languageTag(code: String?) = "language-${code ?: "phone"}"

    /**
     * The rows of [page] in order, by test tag (the back row not included). [saverOn]: the field power saver is on
     * (Bright view is hidden then). [canChooseLanguage]: Android 13 and later. [languages]: AppLanguage.SUPPORTED.
     */
    fun rows(page: MenuPage, saverOn: Boolean, canChooseLanguage: Boolean, languages: List<String>, showsLevel: Boolean = false,
             levelOn: Boolean = true, showsCalibrateLevel: Boolean = false, keptLogs: Int = 0): List<String> = when (page) {
        // "Calibrate scope level" first, Scope only ([showsCalibrateLevel], operator 2026-12-30: "calibration should be
        // quickly available from main menu"): nine rows, within MAX_ROWS.
        MenuPage.MAIN -> listOfNotNull(
            ScopeLevelCalibration.MENU_TAG.takeIf { showsCalibrateLevel },
            // Zebra level › (build 13, ZebraLevel.kt) right after the exposure warnings it sets: ten rows at most.
            "menu-grid", "menu-warnings", MenuPage.ZEBRA.tag, "menu-night", "menu-appearance",
            MenuPage.SCREEN_POWER.tag,
            "menu-names",
            MenuPage.LANGUAGE.tag.takeIf { canChooseLanguage },
            MenuPage.ABOUT_DIAGNOSTICS.tag,
        )
        // The drift arrow switch (Design/Night-and-Astro.md section 8) after the power rows, as the iPhone's.
        // E23: the level line's switch (both modes since 2026-12-30, [showsLevel]) follows the drift arrow's (that mode's own switch), then the level's
        // front/back tilt readout (operator 2026-12-30), only while the level is on ([levelOn]).
        MenuPage.SCREEN_POWER -> listOfNotNull("menu-screen-off", "menu-power-saver", MenuPage.POWER_AUTO.tag, "menu-drift",
            "menu-level".takeIf { showsLevel }, "menu-level-pitch".takeIf { showsLevel && levelOn }, MenuPage.HINTS.tag, MenuPage.FLIP.tag, MenuPage.BRIGHT.tag.takeIf { !saverOn })
        MenuPage.POWER_AUTO -> FieldPowerMode.entries.map(::powerModeTag)
        MenuPage.BRIGHT -> (0..CameraSettings.BRIGHT_MAX).map(::brightTag)
        MenuPage.FLIP -> FlipMode.entries.map(::flipTag)
        // The "!" tips (E16) and the smart-suggestion chips (E29) side by side.
        MenuPage.HINTS -> listOf("menu-tips", "menu-suggestions")
        MenuPage.ZEBRA -> ZebraLevel.CHOICES.map(::zebraTag)
        MenuPage.LANGUAGE -> listOf(languageTag(null)) + languages.map { languageTag(it) }
        // "Problem logs kept (N) – send or delete" right after Send diagnostics, only while snapshots are kept (KeptLogs.kt).
        MenuPage.ABOUT_DIAGNOSTICS -> listOfNotNull("menu-about", "menu-manual", "menu-diagnostics", "menu-kept".takeIf { keptLogs > 0 },
            "menu-feedback", "menu-log", "menu-remote")
    }

    /** Rows drawn on [page], the back row included. */
    fun shownRows(page: MenuPage, saverOn: Boolean, canChooseLanguage: Boolean, languages: List<String>,
                  showsLevel: Boolean = false, showsCalibrateLevel: Boolean = false, keptLogs: Int = 0): Int =
        rows(page, saverOn, canChooseLanguage, languages, showsLevel = showsLevel, showsCalibrateLevel = showsCalibrateLevel,
            keptLogs = keptLogs).size + (if (page == MenuPage.MAIN) 0 else 1)

    /** The page a row opens, or null for a row that acts. */
    fun pageOpenedBy(tag: String): MenuPage? = MenuPage.entries.firstOrNull { it != MenuPage.MAIN && it.tag == tag }

    /**
     * The taps from the closed menu to [tag]: "menu", then each page's opening row, then [tag] itself; null when the
     * row is on no page (with these conditions).
     */
    fun path(tag: String, saverOn: Boolean = false, canChooseLanguage: Boolean = true,
             languages: List<String> = AppLanguage.SUPPORTED, showsCalibrateLevel: Boolean = false): List<String>? {
        val page = MenuPage.entries.firstOrNull {
            tag in rows(it, saverOn, canChooseLanguage, languages, showsCalibrateLevel = showsCalibrateLevel)
        } ?: return null
        val chain = generateSequence(page) { it.parent }.toList().reversed()
        // Each page must be opened by a row its parent shows now (Bright view's page is closed while the saver is on).
        if (chain.drop(1).any { it.tag !in rows(it.parent!!, saverOn, canChooseLanguage, languages) }) return null
        return chain.map { it.tag } + tag
    }
}
