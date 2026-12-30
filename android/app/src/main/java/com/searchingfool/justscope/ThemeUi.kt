// File: android/app/src/main/java/com/searchingfool/justscope/ThemeUi.kt
// Description: Applies the theme in use (Themes.kt) to every screen: ScopePalette holds the role colours as Compose
//              colours (plus what is derived from them: text on a filled action or "on" tile, a second panel shade,
//              High contrast's outline), LocalPalette hands it down, `th` reads it in any composable, and ScopeTheme
//              wraps the app in it with the matching Material colour scheme (dialogs, menus, switches, sliders) and the
//              theme's text size (100/115/130 %) and weight (bold for High contrast). Screens never use fixed colour
//              literals (FixedColoursTest); they ask `th` for a role. ThemeStore keeps the user's own themes on the
//              device (SharedPreferences, never in photos).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): `th.good` (ThemeGood: the outline of the Scope / No scope part that is on, a level reading)

package com.searchingfool.justscope

import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp

/** The theme in use as Compose colours. */
@Immutable
data class ScopePalette(val theme: ThemeDefinition) {
    private val r = theme.roles
    val background = r.background.compose
    val panel = r.panel.compose
    /** A second panel shade (chips, unselected segments, input fields): the panel moved 12 % toward the text. */
    val panel2 = r.panel.mix(r.text, 0.12).compose
    val text = r.text.compose
    val dim = r.dimText.compose
    val action = r.action.compose
    /** Text on a filled action-coloured button or line. */
    val onAction = r.contentOn(r.action).compose
    val on = r.on.compose
    /** Text or a symbol on a lit "on" tile (a locked indicator, the chosen segment). */
    val onOn = r.contentOn(r.on).compose
    val warning = r.warning.compose
    val error = r.error.compose
    /** Green (ThemeGood): the outline of the part of a two-way choice that is on, and a level reading (within 1°). */
    val good = ThemeGood.color(theme).compose
    /** Text on a filled error-coloured badge. */
    val onError = r.contentOn(r.error).compose
    /** Text on a filled warning-coloured badge. */
    val onWarning = r.contentOn(r.warning).compose
    /** Lines between rows and the edges of inputs. */
    val line = r.dimText.mix(r.panel, 0.5).compose
    /** High contrast: panels and actions are outlined. */
    val outlined = theme.bold
    val panelBorder: BorderStroke? = if (theme.bold) BorderStroke(1.dp, text) else null
    val isLight = theme.isLight
    val isNight = theme.isNight

    /** Anything with text over the live picture or a photo: the panel at 90 % (Design/Themes.md), so Text on it reads
     *  over a black and a white picture alike (ThemesTest checks both for every ready-made theme). */
    val chip = panel.copy(alpha = ThemeGuard.CHIP_ALPHA.toFloat())

    /** Black or white, whichever reads better on the filled colour [fill]. */
    fun ink(fill: Color): Color = r.contentOn(ThemeColor(fill.toArgb().toLong() and 0xFFFFFFFFL)).compose

    /** The background, see-through: a dimming layer with no text on it (behind a side panel, over a selected photo). */
    fun scrim(alpha: Float) = background.copy(alpha = alpha)

    companion object {
        val standard = ScopePalette(ThemeCatalog.standard)
    }
}

val ThemeColor.compose: Color get() = Color(argb)

val LocalPalette = staticCompositionLocalOf { ScopePalette.standard }

/** The role colours of the theme in use. */
val th: ScopePalette
    @Composable @ReadOnlyComposable get() = LocalPalette.current

/** The Material colour scheme for a theme (dialogs, text buttons, switches, sliders, menus). */
fun materialScheme(p: ScopePalette) = if (p.isLight) lightColorScheme(
    primary = p.action, onPrimary = p.onAction, secondary = p.on, onSecondary = p.onOn,
    tertiary = p.action, onTertiary = p.onAction, background = p.background, onBackground = p.text,
    surface = p.panel, onSurface = p.text, surfaceVariant = p.panel2, onSurfaceVariant = p.dim,
    surfaceContainer = p.panel, surfaceContainerHigh = p.panel, surfaceContainerHighest = p.panel2,
    surfaceContainerLow = p.panel, outline = p.line, error = p.error, onError = p.onError,
) else darkColorScheme(
    primary = p.action, onPrimary = p.onAction, secondary = p.on, onSecondary = p.onOn,
    tertiary = p.action, onTertiary = p.onAction, background = p.background, onBackground = p.text,
    surface = p.panel, onSurface = p.text, surfaceVariant = p.panel2, onSurfaceVariant = p.dim,
    surfaceContainer = p.panel, surfaceContainerHigh = p.panel, surfaceContainerHighest = p.panel2,
    surfaceContainerLow = p.panel, outline = p.line, error = p.error, onError = p.onError,
)

/** Wraps [content] in the theme: role colours, Material scheme, text size and weight. */
@Composable
fun ScopeTheme(theme: ThemeDefinition, content: @Composable () -> Unit) {
    val p = ScopePalette(theme)
    val d = LocalDensity.current
    val base = MaterialTheme.typography
    val typography = if (!theme.bold) base else base.copy(
        bodyLarge = base.bodyLarge.copy(fontWeight = FontWeight.Bold), bodyMedium = base.bodyMedium.copy(fontWeight = FontWeight.Bold),
        bodySmall = base.bodySmall.copy(fontWeight = FontWeight.Bold), labelLarge = base.labelLarge.copy(fontWeight = FontWeight.Bold),
        labelMedium = base.labelMedium.copy(fontWeight = FontWeight.Bold), labelSmall = base.labelSmall.copy(fontWeight = FontWeight.Bold),
        titleMedium = base.titleMedium.copy(fontWeight = FontWeight.Bold), titleSmall = base.titleSmall.copy(fontWeight = FontWeight.Bold))
    CompositionLocalProvider(
        LocalPalette provides p,
        LocalDensity provides Density(d.density, d.fontScale * theme.textSize / 100f),
    ) {
        MaterialTheme(colorScheme = materialScheme(p), typography = typography, content = content)
    }
}

/** The user's own themes on the device (SharedPreferences "themes", key themes.v1), never in photos. */
object ThemeStore {
    private const val PREFS = "themes"

    fun load(context: Context): ThemeLibrary =
        ThemeLibrary.fromJson(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(ThemeLibrary.STORAGE_KEY, null))

    fun save(context: Context, lib: ThemeLibrary) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(ThemeLibrary.STORAGE_KEY, lib.toJson().toString()).apply()
    }
}
