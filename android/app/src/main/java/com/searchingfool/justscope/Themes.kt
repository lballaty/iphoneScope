// File: android/app/src/main/java/com/searchingfool/justscope/Themes.kt
// Description: Colour themes (Design/Themes.md, the same values and rules as the iPhone's Themes.swift): the roles a
//              theme sets, the four ready-made themes (Standard, High contrast, Daylight, Night), up to five of the
//              user's own, the readability guard (WCAG contrast, 4.5:1 for every pair the design names), which theme is
//              in use (Night is the old night mode: CameraSettings.nightMode on = Night, off = CameraSettings.themeId,
//              the last non-Night theme), and what loading a configuration does to the theme. Plain Kotlin and org.json
//              only, so the JVM unit tests check it. Applying a theme to the screens is ThemeUi.kt; storing the user's
//              own themes is ThemeStore in ThemeUi.kt; the Appearance screen is AppearanceScreen.kt.
//              Night dim text is #E0564A (lead's decision 2026-12-25: the design's #A02018 is 2.7:1 on black, below 4.5).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): ThemeGood, the derived "good" colour (the outline of the Scope / No scope part that is on,
//               and a level reading), the same rule as the iPhone's ThemeGood; sent to the browser remote as roles.good

package com.searchingfool.justscope

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.floor
import kotlin.math.pow

/** An opaque sRGB colour, 0xFFRRGGBB. */
@JvmInline
value class ThemeColor(val argb: Long) {
    val hex: String get() = "#%06X".format(argb and 0xFFFFFF)
    val r: Int get() = ((argb shr 16) and 0xFF).toInt()
    val g: Int get() = ((argb shr 8) and 0xFF).toInt()
    val b: Int get() = (argb and 0xFF).toInt()

    /** WCAG 2 relative luminance. */
    val luminance: Double get() {
        fun lin(v: Int): Double { val c = v / 255.0; return if (c <= 0.03928) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /** Hue (0…360), saturation and value (0…1). */
    fun toHsv(): FloatArray {
        val rf = r / 255f; val gf = g / 255f; val bf = b / 255f
        val max = maxOf(rf, gf, bf); val min = minOf(rf, gf, bf); val d = max - min
        val h = when {
            d == 0f -> 0f
            max == rf -> 60f * (((gf - bf) / d) % 6f)
            max == gf -> 60f * ((bf - rf) / d + 2f)
            else -> 60f * ((rf - gf) / d + 4f)
        }.let { if (it < 0) it + 360f else it }
        return floatArrayOf(h, if (max == 0f) 0f else d / max, max)
    }

    /** Mixed toward [other] by [t] (0…1). */
    fun mix(other: ThemeColor, t: Double): ThemeColor {
        fun m(a: Int, b: Int) = (a + (b - a) * t).let { Math.round(it).toLong().coerceIn(0, 255) }
        return ThemeColor((0xFFL shl 24) or (m(r, other.r) shl 16) or (m(g, other.g) shl 8) or m(b, other.b))
    }

    companion object {
        /** "#RRGGBB" or "RRGGBB" (any case); null when it is not a colour. */
        fun parse(text: String?): ThemeColor? {
            var s = text?.trim()?.uppercase() ?: return null
            if (s.startsWith("#")) s = s.substring(1)
            if (s.length != 6) return null
            val v = s.toLongOrNull(16) ?: return null
            return ThemeColor(0xFF000000L or v)
        }

        fun of(hex: String): ThemeColor = parse(hex) ?: ThemeColor(0xFF000000L)

        /** WCAG contrast ratio (1…21). */
        fun contrast(a: ThemeColor, b: ThemeColor): Double {
            val la = a.luminance; val lb = b.luminance
            return (maxOf(la, lb) + 0.05) / (minOf(la, lb) + 0.05)
        }

        /** From hue (0…360), saturation and value (0…1): the editor's colour picker. */
        fun fromHsv(h: Float, s: Float, v: Float): ThemeColor {
            val hh = ((h % 360f) + 360f) % 360f / 60f
            val c = v * s; val x = c * (1 - kotlin.math.abs(hh % 2 - 1)); val m = v - c
            val (r, g, b) = when (hh.toInt()) {
                0 -> Triple(c, x, 0f); 1 -> Triple(x, c, 0f); 2 -> Triple(0f, c, x)
                3 -> Triple(0f, x, c); 4 -> Triple(x, 0f, c); else -> Triple(c, 0f, x)
            }
            fun ch(f: Float) = Math.round((f + m) * 255).toLong().coerceIn(0, 255)
            return ThemeColor((0xFFL shl 24) or (ch(r) shl 16) or (ch(g) shl 8) or ch(b))
        }

        val BLACK = ThemeColor(0xFF000000L)
        val WHITE = ThemeColor(0xFFFFFFFFL)
    }
}

/** What a theme sets (Design/Themes.md, "Roles"). */
enum class ThemeRole(val key: String) {
    BACKGROUND("background"), PANEL("panel"), TEXT("text"), DIM_TEXT("dimText"), ACTION("action"), ON("on"),
    WARNING("warning"), ERROR("error");

    companion object { fun of(key: String) = entries.firstOrNull { it.key == key } }
}

data class ThemeRoles(
    val background: ThemeColor, val panel: ThemeColor, val text: ThemeColor, val dimText: ThemeColor,
    val action: ThemeColor, val on: ThemeColor, val warning: ThemeColor, val error: ThemeColor,
) {
    operator fun get(role: ThemeRole): ThemeColor = when (role) {
        ThemeRole.BACKGROUND -> background; ThemeRole.PANEL -> panel; ThemeRole.TEXT -> text; ThemeRole.DIM_TEXT -> dimText
        ThemeRole.ACTION -> action; ThemeRole.ON -> on; ThemeRole.WARNING -> warning; ThemeRole.ERROR -> error
    }

    fun with(role: ThemeRole, c: ThemeColor): ThemeRoles = when (role) {
        ThemeRole.BACKGROUND -> copy(background = c); ThemeRole.PANEL -> copy(panel = c); ThemeRole.TEXT -> copy(text = c)
        ThemeRole.DIM_TEXT -> copy(dimText = c); ThemeRole.ACTION -> copy(action = c); ThemeRole.ON -> copy(on = c)
        ThemeRole.WARNING -> copy(warning = c); ThemeRole.ERROR -> copy(error = c)
    }

    /** Text drawn on a filled [fill] (a button in the action colour, a lit "on" tile): black or white, whichever reads. */
    fun contentOn(fill: ThemeColor): ThemeColor =
        if (ThemeColor.contrast(ThemeColor.BLACK, fill) >= ThemeColor.contrast(ThemeColor.WHITE, fill)) ThemeColor.BLACK else ThemeColor.WHITE

    fun toJson(): JSONObject = JSONObject().also { o -> ThemeRole.entries.forEach { o.put(it.key, this[it].hex) } }

    companion object {
        fun fromJson(o: JSONObject?, fallback: ThemeRoles): ThemeRoles {
            var r = fallback
            if (o != null) ThemeRole.entries.forEach { role -> ThemeColor.parse(o.optString(role.key, ""))?.let { r = r.with(role, it) } }
            return r
        }
    }
}

/** A theme: a ready-made one (fixed id) or one of the user's own ("custom-…"). */
data class ThemeDefinition(
    val id: String,
    val name: String,
    val roles: ThemeRoles,
    /** 100, 115 or 130 (%). */
    val textSize: Int = 100,
    /** High contrast: bold text and outlined panels and actions. */
    val bold: Boolean = false,
) {
    val isReadyMade: Boolean get() = ThemeCatalog.readyMade(id) != null
    val isNight: Boolean get() = id == ThemeCatalog.NIGHT
    /** A light background (Daylight): the screens use light system bars. */
    val isLight: Boolean get() = roles.background.luminance > 0.5

    /** For the log: the ready-made id, or "custom n" (never the user's own name). */
    fun logName(customIndex: Int?): String = if (isReadyMade) id else "custom ${(customIndex ?: 0) + 1}"

    fun toJson(): JSONObject = JSONObject().put("id", id).put("name", name).put("roles", roles.toJson())
        .put("textSize", textSize).put("bold", bold)

    companion object {
        val TEXT_SIZES = listOf(100, 115, 130)

        fun fromJson(o: JSONObject): ThemeDefinition? {
            val id = o.optString("id", "").ifBlank { return null }
            val size = o.optInt("textSize", 100).let { if (it in TEXT_SIZES) it else 100 }
            return ThemeDefinition(id, o.optString("name", ""), ThemeRoles.fromJson(o.optJSONObject("roles"), ThemeCatalog.standard.roles),
                size, o.optBoolean("bold", false))
        }
    }
}

object ThemeCatalog {
    const val STANDARD = "standard"
    const val HIGH_CONTRAST = "highContrast"
    const val DAYLIGHT = "daylight"
    const val NIGHT = "night"
    /** At most this many of the user's own. */
    const val MAX_CUSTOM = 5

    private fun roles(bg: String, panel: String, text: String, dim: String, action: String, on: String, warn: String, err: String) =
        ThemeRoles(ThemeColor.of(bg), ThemeColor.of(panel), ThemeColor.of(text), ThemeColor.of(dim), ThemeColor.of(action),
            ThemeColor.of(on), ThemeColor.of(warn), ThemeColor.of(err))

    val standard = ThemeDefinition(STANDARD, "Standard",
        roles("#000000", "#1C1C1E", "#FFFFFF", "#B8B8C0", "#7CB4FF", "#FFCC00", "#FF9F0A", "#FF6961"))
    val highContrast = ThemeDefinition(HIGH_CONTRAST, "High contrast",
        roles("#000000", "#000000", "#FFFFFF", "#FFFFFF", "#FFFFFF", "#FFE000", "#FF9F0A", "#FF6961"), textSize = 115, bold = true)
    val daylight = ThemeDefinition(DAYLIGHT, "Daylight",
        roles("#F2F2F7", "#FFFFFF", "#000000", "#3A3A3C", "#0040C0", "#B85C00", "#A04000", "#C00000"))
    /**
     * Red on black. On the camera screen the red night filter is drawn over it as well (as before themes), which tints
     * the controls and the screen only, never the saved photos. Panel: black (the design names none). Dim text #E0564A
     * (the lead's decision; the design's #A02018 is 2.7:1 on black).
     */
    val night = ThemeDefinition(NIGHT, "Night",
        roles("#000000", "#000000", "#FF3B30", "#E0564A", "#FF453A", "#FF6A50", "#FF453A", "#FF453A"))

    val readyMade = listOf(standard, highContrast, daylight, night)

    fun readyMade(id: String): ThemeDefinition? = readyMade.firstOrNull { it.id == id }

    /** The editor's suggested swatches (the ready-made themes' colours and a few more), the same on both phones. */
    val SUGGESTED: List<ThemeColor> = listOf(
        "#000000", "#1C1C1E", "#3A3A3C", "#B8B8C0", "#F2F2F7", "#FFFFFF",
        "#7CB4FF", "#0040C0", "#64D2FF", "#30D158", "#FFCC00", "#FFE000",
        "#B85C00", "#FF9F0A", "#FF6961", "#C00000", "#FF3B30", "#E0564A",
    ).map(ThemeColor::of)
}

/**
 * "Good": the outline of the part of a two-way choice that is on (Scope / No scope, operator 2026-12-30: "highlight the
 * outline of the button that is on with a green line so it is clear that one is active") and a level reading (the level
 * line and the front/back tilt within 1°). Worked out from the theme, the same as the iPhone's ThemeGood: green on a
 * dark theme, a darker green on a light one, and the theme's On colour in Night (green would be wrong under the red
 * night look) or wherever the green would not stand out (under 3:1, WCAG's minimum for a control's outline, against the
 * theme's panel or background, e.g. a user's own green theme).
 */
object ThemeGood {
    val ON_DARK = ThemeColor.of("#30D158")
    val ON_LIGHT = ThemeColor.of("#1E7B34")
    /** WCAG 2.1 1.4.11: a control's outline or a graphic must reach 3:1 against what is next to it. */
    const val MINIMUM = 3.0

    fun color(theme: ThemeDefinition): ThemeColor {
        val r = theme.roles
        if (theme.isNight) return r.on
        val green = if (theme.isLight) ON_LIGHT else ON_DARK
        val stands = ThemeColor.contrast(green, r.panel) >= MINIMUM && ThemeColor.contrast(green, r.background) >= MINIMUM
        return if (stands) green else r.on
    }
}

/**
 * The readability guard: every pair the screens draw as text must reach 4.5:1 (WCAG AA). Eleven pairs since every
 * screen follows the theme (Design/Themes.md, iPhone b13f24c): the design's first five plus dim text, action, warning
 * and error on the background and warning and error on the panel. "On" is drawn as text only on panels.
 */
object ThemeGuard {
    const val MINIMUM = 4.5

    enum class Pair(val fg: ThemeRole, val bg: ThemeRole, val english: String) {
        TEXT_ON_BACKGROUND(ThemeRole.TEXT, ThemeRole.BACKGROUND, "Text on background"),
        TEXT_ON_PANEL(ThemeRole.TEXT, ThemeRole.PANEL, "Text on panel"),
        DIM_TEXT_ON_BACKGROUND(ThemeRole.DIM_TEXT, ThemeRole.BACKGROUND, "Dim text on background"),
        DIM_TEXT_ON_PANEL(ThemeRole.DIM_TEXT, ThemeRole.PANEL, "Dim text on panel"),
        ACTION_ON_BACKGROUND(ThemeRole.ACTION, ThemeRole.BACKGROUND, "Action on background"),
        ACTION_ON_PANEL(ThemeRole.ACTION, ThemeRole.PANEL, "Action on panel"),
        ON_ON_PANEL(ThemeRole.ON, ThemeRole.PANEL, "On on panel"),
        WARNING_ON_BACKGROUND(ThemeRole.WARNING, ThemeRole.BACKGROUND, "Warning on background"),
        WARNING_ON_PANEL(ThemeRole.WARNING, ThemeRole.PANEL, "Warning on panel"),
        ERROR_ON_BACKGROUND(ThemeRole.ERROR, ThemeRole.BACKGROUND, "Error on background"),
        ERROR_ON_PANEL(ThemeRole.ERROR, ThemeRole.PANEL, "Error on panel"),
    }

    /** Chips over the live picture are the panel at this opacity (text on them is checked over black and white). */
    const val CHIP_ALPHA = 0.9

    data class Result(val pair: Pair, val ratio: Double) {
        val passes: Boolean get() = ratio >= MINIMUM
    }

    /** Ratios rounded down to one decimal, so "4.5" is never shown for a failing 4.46. */
    fun results(r: ThemeRoles): List<Result> = Pair.entries.map { p ->
        Result(p, floor(ThemeColor.contrast(r[p.fg], r[p.bg]) * 10) / 10)
    }

    /** The pairs below 4.5:1 (empty: the theme may be saved). */
    fun failures(r: ThemeRoles): List<Result> = results(r).filter { !it.passes }

    /** "Action on panel 3.1:1 — needs 4.5", in English (the log; the screen builds its own translated line). */
    fun englishRefusal(f: Result): String = "%s %.1f:1 — needs 4.5".format(java.util.Locale.US, f.pair.english, f.ratio)
}

/** The user's own themes, as stored on the device (not in photos). The chosen theme is CameraSettings.themeId. */
data class ThemeLibrary(val custom: List<ThemeDefinition> = emptyList()) {
    val all: List<ThemeDefinition> get() = ThemeCatalog.readyMade + custom

    fun theme(id: String): ThemeDefinition? = all.firstOrNull { it.id == id }

    /** The theme in use when Night is off (Standard when the stored one has gone, or is Night itself). */
    fun chosen(themeId: String): ThemeDefinition = theme(themeId)?.takeIf { !it.isNight } ?: ThemeCatalog.standard

    /** Night on: Night; off: the chosen theme. */
    fun inUse(night: Boolean, themeId: String): ThemeDefinition = if (night) ThemeCatalog.night else chosen(themeId)

    fun customIndex(id: String): Int? = custom.indexOfFirst { it.id == id }.takeIf { it >= 0 }

    fun logName(t: ThemeDefinition): String = t.logName(customIndex(t.id))

    sealed class Problem {
        object TooMany : Problem()
        data class Unreadable(val failures: List<ThemeGuard.Result>) : Problem()
        object InUse : Problem()
        object ReadyMade : Problem()
        object EmptyName : Problem()
    }

    /** A new theme copying [source]; null at five. */
    fun newTheme(source: ThemeDefinition, name: String, id: String): ThemeDefinition? =
        if (custom.size >= ThemeCatalog.MAX_CUSTOM) null else source.copy(id = id, name = name)

    /** Saves a new or changed theme of the user's own; refuses an unreadable one or a sixth. */
    fun save(t: ThemeDefinition): Pair<ThemeLibrary, Problem?> {
        if (t.isReadyMade) return this to Problem.ReadyMade
        if (t.name.isBlank()) return this to Problem.EmptyName
        val bad = ThemeGuard.failures(t.roles)
        if (bad.isNotEmpty()) return this to Problem.Unreadable(bad)
        val i = customIndex(t.id)
        if (i != null) return copy(custom = custom.toMutableList().also { it[i] = t }) to null
        if (custom.size >= ThemeCatalog.MAX_CUSTOM) return this to Problem.TooMany
        return copy(custom = custom + t) to null
    }

    /** Deletes one of the user's own; never a ready-made one or the one in use (nor the chosen one under Night). */
    fun delete(id: String, night: Boolean, themeId: String): Pair<ThemeLibrary, Problem?> {
        if (ThemeCatalog.readyMade(id) != null) return this to Problem.ReadyMade
        if (inUse(night, themeId).id == id || themeId == id) return this to Problem.InUse
        return copy(custom = custom.filter { it.id != id }) to null
    }

    fun toJson(): JSONObject = JSONObject().put("custom", JSONArray(custom.map { it.toJson() }))

    companion object {
        const val STORAGE_KEY = "themes.v1"

        /** Reads stored themes; anything unreadable is dropped (never more than five, never a ready-made id). */
        fun fromJson(text: String?): ThemeLibrary {
            if (text.isNullOrBlank()) return ThemeLibrary()
            return try {
                val arr = JSONObject(text).optJSONArray("custom") ?: JSONArray()
                val list = (0 until arr.length()).mapNotNull { arr.optJSONObject(it)?.let(ThemeDefinition::fromJson) }
                    .filter { !it.isReadyMade }.distinctBy { it.id }.take(ThemeCatalog.MAX_CUSTOM)
                ThemeLibrary(list)
            } catch (e: org.json.JSONException) {
                ThemeLibrary()
            }
        }
    }
}

/**
 * Night is the old night mode (Design/Themes.md: it replaces the separate switch). The stored night-mode setting,
 * configurations' night mode, the remote command and the "night mode on/off" logs stay as they were and mean "Night in
 * use"; CameraSettings.themeId is the last non-Night theme. These rules say what each change does.
 */
object ThemeNight {
    /** Choosing a theme in Appearance: Night turns night mode on (the chosen theme is kept for later); any other theme
     *  becomes the chosen one and turns night mode off. Returns (night, themeId). */
    fun choose(id: String, lib: ThemeLibrary, themeId: String): Pair<Boolean, String> {
        if (id == ThemeCatalog.NIGHT) return true to themeId
        return false to (if (lib.theme(id) != null) id else themeId)
    }

    /** The hold on ⋯ (and ⋯ → Night): Night ↔ the last non-Night theme. */
    fun toggled(night: Boolean): Boolean = !night
}

/**
 * The theme as the browser remote gets it with the state (RemoteBridge): the theme in use (id, name, every role colour,
 * derived "on action" / "on on" text, text size, bold, light) and the list of themes the page can choose from.
 */
object ThemeRemote {
    fun json(inUse: ThemeDefinition, lib: ThemeLibrary, name: (ThemeDefinition) -> String): JSONObject {
        val r = inUse.roles
        val roles = r.toJson().put("onAction", r.contentOn(r.action).hex).put("onOn", r.contentOn(r.on).hex)
            .put("onError", r.contentOn(r.error).hex).put("onWarning", r.contentOn(r.warning).hex)
            .put("panel2", r.panel.mix(r.text, 0.12).hex)
            // The green outline of the Scope / No scope part that is on (ThemeGood; the page's --good).
            .put("good", ThemeGood.color(inUse).hex)
        return JSONObject().put("id", inUse.id).put("name", name(inUse)).put("roles", roles).put("textSize", inUse.textSize)
            .put("bold", inUse.bold).put("light", inUse.isLight)
            .put("list", JSONArray(lib.all.map { JSONObject().put("id", it.id).put("name", name(it)) }))
    }
}

/**
 * A configuration carries its night mode and theme ("Appearance"; CameraSettings.themeId). Loading one: its night mode
 * on → Night (as night mode did); off → the theme it carries, or (older configurations, or a theme since deleted) the
 * theme in use before.
 */
object ThemeCarry {
    data class Outcome(val night: Boolean, val themeId: String, val changed: Boolean)

    fun load(configNight: Boolean, carriedId: String?, night: Boolean, themeId: String, lib: ThemeLibrary): Outcome {
        val before = lib.inUse(night, themeId).id
        val chosen = carriedId?.takeIf { lib.theme(it)?.isNight == false } ?: themeId
        val now = lib.inUse(configNight, chosen).id
        return Outcome(configNight, chosen, now != before)
    }
}
