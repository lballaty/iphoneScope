// File: android/app/src/main/java/com/searchingfool/justscope/JustScopeColors.kt
// Description: The app's colour scheme for Material components (dialogs, text buttons, switches, sliders) so they read
//              on the app's black and dark-grey screens (operator 2026-12-25: "the blue on dark background is hard to
//              see and read"). Without a theme Compose used its default light scheme (purple on black). Action colour
//              #7CB4FF for things you tap (as the iPhone's tint and the manual's links); yellow stays "on / locked /
//              selected". contrast() is the WCAG formula, tested in JustScopeColorsTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, contrast)
// Created: 2026-12-25

package com.searchingfool.justscope

import androidx.compose.material3.darkColorScheme
import androidx.compose.ui.graphics.Color
import kotlin.math.pow

object JustScopeColors {
    const val ACTION_ARGB = 0xFF7CB4FF
    const val PANEL_ARGB = 0xFF1C1C1E
    val Action = Color(ACTION_ARGB)
    val Panel = Color(PANEL_ARGB)

    val scheme = darkColorScheme(
        primary = Action, onPrimary = Color.Black,
        secondary = ScopeYellow, onSecondary = Color.Black,
        tertiary = Action, onTertiary = Color.Black,
        background = Color.Black, onBackground = Color.White,
        surface = Panel, onSurface = Color.White,
        surfaceVariant = Color(0xFF2C2C2E), onSurfaceVariant = Color(0xFFD1D1D6),
        error = Color(0xFFFF6961), onError = Color.Black,
    )

    /** WCAG 2 contrast ratio of two opaque ARGB colours (1…21). */
    fun contrast(a: Long, b: Long): Double {
        fun lum(c: Long): Double {
            fun ch(v: Long): Double { val s = v / 255.0; return if (s <= 0.03928) s / 12.92 else ((s + 0.055) / 1.055).pow(2.4) }
            return 0.2126 * ch((c shr 16) and 0xFF) + 0.7152 * ch((c shr 8) and 0xFF) + 0.0722 * ch(c and 0xFF)
        }
        val (x, y) = lum(a) to lum(b)
        return (maxOf(x, y) + 0.05) / (minOf(x, y) + 0.05)
    }
}
