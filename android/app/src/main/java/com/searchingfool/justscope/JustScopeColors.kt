// File: android/app/src/main/java/com/searchingfool/justscope/JustScopeColors.kt
// Description: The Standard theme's action and panel colours as numbers, and the WCAG contrast formula on ARGB numbers
//              (operator 2026-12-25: "the blue on dark background is hard to see and read"; action #7CB4FF). Since
//              themes (Design/Themes.md) the colours on screen come from the theme in use (ThemeUi.kt `th`); these
//              constants read the Standard theme so JustScopeColorsTest keeps guarding the 2026-12-25 fix.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, contrast)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               android-themes): the fixed Material scheme gave way to ScopeTheme (ThemeUi.kt)

package com.searchingfool.justscope

object JustScopeColors {
    val ACTION_ARGB: Long = ThemeCatalog.standard.roles.action.argb
    val PANEL_ARGB: Long = ThemeCatalog.standard.roles.panel.argb

    /** WCAG 2 contrast ratio of two opaque ARGB colours (1…21). */
    fun contrast(a: Long, b: Long): Double = ThemeColor.contrast(ThemeColor(a or 0xFF000000L), ThemeColor(b or 0xFF000000L))
}
