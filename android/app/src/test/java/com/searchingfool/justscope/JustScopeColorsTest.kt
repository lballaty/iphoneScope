// File: android/app/src/test/java/com/searchingfool/justscope/JustScopeColorsTest.kt
// Description: Regression test for the operator's 2026-12-25 report that blue on the dark screens was hard to read:
//              the action colour must keep at least 7:1 contrast (WCAG AAA) on black and on the dark panels, and the
//              app must use its own colour scheme (no Compose default purple).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, contrast)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class JustScopeColorsTest {
    @Test fun actionColourReadsOnDarkScreens() {
        val onBlack = JustScopeColors.contrast(JustScopeColors.ACTION_ARGB, 0xFF000000)
        val onPanel = JustScopeColors.contrast(JustScopeColors.ACTION_ARGB, JustScopeColors.PANEL_ARGB)
        assertTrue("on black $onBlack", onBlack >= 7.0)
        assertTrue("on panel $onPanel", onPanel >= 7.0)
        // iOS's default dark-mode blue fails the same bar on the panels (why the operator found it hard to read).
        assertTrue(JustScopeColors.contrast(0xFF0A84FF, JustScopeColors.PANEL_ARGB) < 7.0)
    }

    @Test fun appUsesItsOwnTheme() {
        val main = File("src/main/java/com/searchingfool/justscope/MainActivity.kt").readText()
        // Since themes (Design/Themes.md): the theme in use, whose Material scheme is built from its roles (ThemeUi.kt).
        assertTrue("MainActivity must wrap its content in ScopeTheme(theme)", "ScopeTheme(theme)" in main)
        val ui = File("src/main/java/com/searchingfool/justscope/ThemeUi.kt").readText()
        assertTrue("ScopeTheme must use the theme's Material scheme", "MaterialTheme(colorScheme = materialScheme(p)" in ui)
    }
}
