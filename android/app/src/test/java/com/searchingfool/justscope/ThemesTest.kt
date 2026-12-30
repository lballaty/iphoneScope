// File: android/app/src/test/java/com/searchingfool/justscope/ThemesTest.kt
// Description: Themes (Design/Themes.md, Themes.kt), the same checks as the iPhone's ThemesCheck: the WCAG contrast
//              formula, the readability guard per pair (and the refusal naming the pair), the ready-made themes' values
//              and the contrast of every pair each one uses on screen, the five-theme limit, delete rules, Night as the
//              old night mode (stored settings, the ⋯ toggle), configurations carrying a theme, JSON round trip, and the
//              Appearance strings in both languages.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): ThemeGood (the green outline of the Scope / No scope part that is on, a level reading) per
//               ready-made theme, its 3:1 against panel and background, the fallback to On, and the remote's --good

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class ThemesTest {
    private fun c(hex: String) = ThemeColor.of(hex)

    @Test fun contrastFormula() {
        assertEquals(21.0, ThemeColor.contrast(ThemeColor.BLACK, ThemeColor.WHITE), 0.01)
        assertEquals(1.0, ThemeColor.contrast(c("#777777"), c("#777777")), 0.001)
        // WebAIM reference: #767676 on white is 4.54:1.
        assertEquals(4.54, ThemeColor.contrast(c("#767676"), ThemeColor.WHITE), 0.01)
        assertEquals(ThemeColor.contrast(c("#123456"), c("#ABCDEF")), ThemeColor.contrast(c("#ABCDEF"), c("#123456")), 1e-9)
    }

    @Test fun parsingAndHsv() {
        assertEquals("#7CB4FF", ThemeColor.parse("7cb4ff")!!.hex)
        assertEquals("#7CB4FF", ThemeColor.parse(" #7CB4FF ")!!.hex)
        assertNull(ThemeColor.parse("#12345"))
        assertNull(ThemeColor.parse("#GGGGGG"))
        for (hex in listOf("#7CB4FF", "#FF3B30", "#000000", "#FFFFFF", "#B85C00", "#3A3A3C")) {
            val h = c(hex).toHsv()
            assertEquals(hex, ThemeColor.fromHsv(h[0], h[1], h[2]).hex)
        }
    }

    @Test fun readyMadeValuesAsDesigned() {
        val s = ThemeCatalog.standard.roles
        assertEquals(listOf("#000000", "#1C1C1E", "#FFFFFF", "#B8B8C0", "#7CB4FF", "#FFCC00", "#FF9F0A", "#FF6961"),
            ThemeRole.entries.map { s[it].hex })
        val d = ThemeCatalog.daylight.roles
        assertEquals(listOf("#F2F2F7", "#FFFFFF", "#000000", "#3A3A3C", "#0040C0", "#B85C00", "#A04000", "#C00000"),
            ThemeRole.entries.map { d[it].hex })
        val n = ThemeCatalog.night.roles
        assertEquals("#FF3B30", n.text.hex); assertEquals("#FF453A", n.action.hex); assertEquals("#FF6A50", n.on.hex)
        // The lead's decision (2026-12-25): the design's dim #A02018 is 2.7:1 on black, so Night's dim text is #E0564A.
        assertEquals("#E0564A", n.dimText.hex)
        assertTrue(ThemeColor.contrast(c("#A02018"), ThemeColor.BLACK) < 4.5)
        val hc = ThemeCatalog.highContrast
        assertEquals(115, hc.textSize); assertTrue(hc.bold); assertEquals("#FFE000", hc.roles.on.hex)
        assertEquals(listOf("standard", "highContrast", "daylight", "night"), ThemeCatalog.readyMade.map { it.id })
        assertTrue(ThemeCatalog.daylight.isLight); assertFalse(ThemeCatalog.standard.isLight)
    }

    /** Every ready-made theme passes the guard, and every pair its screens draw reaches 4.5:1. */
    @Test fun readyMadeThemesReadOnEveryUsedPair() {
        assertEquals("the guard's eleven pairs (Design/Themes.md, iPhone b13f24c)", 11, ThemeGuard.Pair.entries.size)
        for (t in ThemeCatalog.readyMade) {
            // All eleven guarded pairs.
            ThemeGuard.results(t.roles).forEach { assertTrue("${t.id}: ${it.pair.english} ${it.ratio}", it.passes) }
            val r = t.roles
            // Black or white text on a filled On / Action / Warning / Error (chosen segment, ARMED, REC, Repeat line…).
            listOf(r.on, r.action, r.warning, r.error).forEach { fill ->
                val ratio = ThemeColor.contrast(r.contentOn(fill), fill)
                assertTrue("${t.id}: ink on ${fill.hex} ${"%.2f".format(ratio)}", ratio >= 4.5)
            }
            // Chips over the live picture: Panel at 90 %, Text on it, over a black and over a white picture.
            for (picture in listOf(ThemeColor.BLACK, ThemeColor.WHITE)) {
                val chip = picture.mix(r.panel, ThemeGuard.CHIP_ALPHA)
                val ratio = ThemeColor.contrast(r.text, chip)
                assertTrue("${t.id}: text on a chip over ${picture.hex} ${"%.2f".format(ratio)}", ratio >= 4.5)
            }
        }
        // Why On is drawn as text only on panels: Daylight's On on its background is 4.1:1.
        assertTrue(ThemeColor.contrast(ThemeCatalog.daylight.roles.on, ThemeCatalog.daylight.roles.background) < 4.5)
    }

    @Test fun guardRefusesAndNamesThePair() {
        val bad = ThemeCatalog.standard.roles.copy(action = c("#3A3A3C"))
        val fails = ThemeGuard.failures(bad)
        assertEquals(listOf(ThemeGuard.Pair.ACTION_ON_BACKGROUND, ThemeGuard.Pair.ACTION_ON_PANEL), fails.map { it.pair })
        assertTrue(ThemeGuard.englishRefusal(fails[1]), ThemeGuard.englishRefusal(fails[1]).matches(Regex("Action on panel \\d\\.\\d:1 — needs 4\\.5")))
        // Rounded down: a 4.46 is shown as 4.4, never 4.5.
        val r = ThemeGuard.results(ThemeCatalog.standard.roles.copy(dimText = c("#767676"), panel = ThemeColor.WHITE, text = ThemeColor.BLACK,
            action = ThemeColor.BLACK, on = ThemeColor.BLACK, background = ThemeColor.WHITE))
        assertEquals(4.5, r.first { it.pair == ThemeGuard.Pair.DIM_TEXT_ON_PANEL }.ratio, 1e-9)
        val lib = ThemeLibrary()
        val t = ThemeDefinition("custom-1", "Mine", bad)
        val (after, problem) = lib.save(t)
        assertTrue(problem is ThemeLibrary.Problem.Unreadable)
        assertEquals(lib, after)
    }

    @Test fun fiveOwnThemesAtMostAndDeleteRules() {
        var lib = ThemeLibrary()
        for (i in 1..5) {
            val t = lib.newTheme(ThemeCatalog.standard, "T$i", "custom-$i")!!
            val (next, p) = lib.save(t); assertNull(p); lib = next
        }
        assertNull(lib.newTheme(ThemeCatalog.standard, "T6", "custom-6"))
        assertTrue(lib.save(ThemeDefinition("custom-6", "T6", ThemeCatalog.standard.roles)).second is ThemeLibrary.Problem.TooMany)
        // Changing one of the five is still allowed.
        assertNull(lib.save(lib.custom[0].copy(name = "Renamed")).second)
        assertTrue(lib.save(ThemeCatalog.standard).second is ThemeLibrary.Problem.ReadyMade)
        assertTrue(lib.save(ThemeDefinition("custom-9", " ", ThemeCatalog.standard.roles)).second is ThemeLibrary.Problem.EmptyName)
        // Deleting: never a ready-made one, never the one in use (nor the chosen one while Night is on).
        assertTrue(lib.delete(ThemeCatalog.DAYLIGHT, false, ThemeCatalog.STANDARD).second is ThemeLibrary.Problem.ReadyMade)
        assertTrue(lib.delete("custom-2", false, "custom-2").second is ThemeLibrary.Problem.InUse)
        assertTrue(lib.delete("custom-2", true, "custom-2").second is ThemeLibrary.Problem.InUse)
        val (after, p) = lib.delete("custom-3", false, ThemeCatalog.STANDARD)
        assertNull(p); assertEquals(4, after.custom.size); assertNull(after.theme("custom-3"))
        assertEquals("custom 2", lib.logName(lib.custom[1])); assertEquals("daylight", lib.logName(ThemeCatalog.daylight))
    }

    @Test fun nightIsTheOldNightMode() {
        // An install from before themes: night mode on = Night in use; the theme for Night off is Standard.
        val old = CameraSettings.fromMap(mapOf("nightMode" to true))
        assertEquals(ThemeCatalog.STANDARD, old.themeId)
        val lib = ThemeLibrary()
        assertEquals(ThemeCatalog.NIGHT, lib.inUse(old.nightMode, old.themeId).id)
        assertEquals(ThemeCatalog.STANDARD, lib.inUse(false, old.themeId).id)
        // A stored "night" as the chosen theme is not kept (the chosen theme is never Night).
        assertEquals(ThemeCatalog.STANDARD, CameraSettings.fromMap(mapOf("themeId" to "night")).themeId)
        // Choosing Night keeps the chosen theme for later; choosing another one turns Night off.
        assertEquals(true to ThemeCatalog.DAYLIGHT, ThemeNight.choose(ThemeCatalog.NIGHT, lib, ThemeCatalog.DAYLIGHT))
        assertEquals(false to ThemeCatalog.HIGH_CONTRAST, ThemeNight.choose(ThemeCatalog.HIGH_CONTRAST, lib, ThemeCatalog.DAYLIGHT))
        assertEquals(false to ThemeCatalog.DAYLIGHT, ThemeNight.choose("custom-gone", lib, ThemeCatalog.DAYLIGHT))
        // The ⋯ hold: Night <-> the last non-Night theme.
        assertTrue(ThemeNight.toggled(false)); assertFalse(ThemeNight.toggled(true))
        assertEquals(ThemeCatalog.DAYLIGHT, lib.inUse(ThemeNight.toggled(true), ThemeCatalog.DAYLIGHT).id)
        // A deleted custom theme as the chosen one falls back to Standard.
        assertEquals(ThemeCatalog.STANDARD, lib.inUse(false, "custom-gone").id)
    }

    @Test fun configurationsCarryTheTheme() {
        val lib = ThemeLibrary(listOf(ThemeDefinition("custom-1", "Mine", ThemeCatalog.daylight.roles)))
        // Stars (night mode on) → Night; the theme in use before is kept for later.
        val stars = ThemeCarry.load(true, null, false, ThemeCatalog.DAYLIGHT, lib)
        assertEquals(ThemeCarry.Outcome(true, ThemeCatalog.DAYLIGHT, true), stars)
        // A day configuration carrying High contrast.
        assertEquals(ThemeCarry.Outcome(false, ThemeCatalog.HIGH_CONTRAST, true),
            ThemeCarry.load(false, ThemeCatalog.HIGH_CONTRAST, true, ThemeCatalog.STANDARD, lib))
        // An older configuration (no theme) with night off, loaded under Night: back to the theme before Night.
        assertEquals(ThemeCarry.Outcome(false, "custom-1", true), ThemeCarry.load(false, null, true, "custom-1", lib))
        // A carried theme since deleted: the theme in use stays; nothing changes.
        assertEquals(ThemeCarry.Outcome(false, ThemeCatalog.STANDARD, false), ThemeCarry.load(false, "custom-9", false, ThemeCatalog.STANDARD, lib))
        // A configuration saves the theme with the other settings ("Appearance"), not per phone.
        val cfg = SetupsModel.configOf(CameraSettings(themeId = ThemeCatalog.DAYLIGHT))
        assertEquals(ThemeCatalog.DAYLIGHT, cfg["themeId"])
        assertEquals(ThemeCatalog.DAYLIGHT, SetupsModel.apply(cfg, CameraSettings()).themeId)
        // The ready-made Stars and Night scene configurations switch to Night (as night mode did).
        val night = SetupsModel.nightConfigs(CameraSettings()).toMap()
        assertEquals(true, night["Stars"]!!["nightMode"]); assertEquals(true, night["Night scene"]!!["nightMode"])
    }

    @Test fun jsonRoundTrip() {
        val mine = ThemeDefinition("custom-7", "Moje „noc“", ThemeCatalog.night.roles.copy(panel = c("#200000")), 130, true)
        val lib = ThemeLibrary(listOf(mine))
        assertEquals(lib, ThemeLibrary.fromJson(lib.toJson().toString()))
        assertEquals(ThemeLibrary(), ThemeLibrary.fromJson("not json"))
        assertEquals(ThemeLibrary(), ThemeLibrary.fromJson(null))
        // A ready-made id or a bad text size in storage is not taken over.
        val sneaky = """{"custom":[{"id":"night","name":"x","roles":{}},{"id":"custom-2","name":"y","roles":{"text":"#123"},"textSize":999}]}"""
        val read = ThemeLibrary.fromJson(sneaky)
        assertEquals(listOf("custom-2"), read.custom.map { it.id })
        assertEquals(100, read.custom[0].textSize)
        assertEquals("#FFFFFF", read.custom[0].roles.text.hex)   // a broken colour keeps Standard's
    }

    /** The browser remote follows the phone's theme and can choose one (state.theme, command "theme"). */
    @Test fun remoteGetsTheThemeAndCanChooseOne() {
        val lib = ThemeLibrary(listOf(ThemeDefinition("custom-1", "Mine", ThemeCatalog.daylight.roles)))
        val o = ThemeRemote.json(ThemeCatalog.daylight, lib) { if (it.isReadyMade) it.id.uppercase() else it.name }
        assertEquals("daylight", o.getString("id")); assertEquals("DAYLIGHT", o.getString("name")); assertTrue(o.getBoolean("light"))
        val roles = o.getJSONObject("roles")
        assertEquals("#F2F2F7", roles.getString("background")); assertEquals("#0040C0", roles.getString("action"))
        // Text on a filled action / "on" tile: white on Daylight's dark blue and dark amber.
        assertEquals("#FFFFFF", roles.getString("onAction")); assertEquals("#FFFFFF", roles.getString("onOn"))
        assertEquals(listOf("standard", "highContrast", "daylight", "night", "custom-1"),
            (0 until o.getJSONArray("list").length()).map { o.getJSONArray("list").getJSONObject(it).getString("id") })
        assertEquals(RemoteCommand.SetTheme("night"), RemoteCommand.parse("""{"cmd":"theme","id":"night"}"""))
        assertEquals(RemoteCommand.SetTheme("custom-1735123456789"), RemoteCommand.parse("""{"cmd":"theme","id":"custom-1735123456789"}"""))
        for (bad in listOf("""{"cmd":"theme"}""", """{"cmd":"theme","id":"<b>"}""", """{"cmd":"theme","id":5}""")) {
            try { RemoteCommand.parse(bad); org.junit.Assert.fail(bad) } catch (e: CommandError) { assertEquals("BAD_VALUE", e.code) }
        }
        val page = File("src/main/assets/remote/index.html").readText()
        assertTrue("the page applies the phone's theme", "applyTheme(s.theme)" in page && "id=\"themeSel\"" in page)
        assertTrue("the page sends the choice", "cmd({ cmd: \"theme\", id: e.target.value })" in page)
        val bridge = File("src/main/java/com/searchingfool/justscope/RemoteBridge.kt").readText()
        assertTrue("the state carries the theme", "o.put(\"theme\", ThemeRemote.json(" in bridge)
    }

    /**
     * "Good" (ThemeGood, operator 2026-12-30: the outline of the Scope / No scope part that is on, and a level reading):
     * the same values as the iPhone's ThemesCheck, and it stands out (3:1, WCAG 1.4.11) against panel and background.
     */
    @Test fun goodColourPerThemeAndReadable() {
        assertEquals("#30D158", ThemeGood.color(ThemeCatalog.standard).hex)
        assertEquals("#30D158", ThemeGood.color(ThemeCatalog.highContrast).hex)
        assertEquals("#1E7B34", ThemeGood.color(ThemeCatalog.daylight).hex)
        assertEquals("Night keeps its On colour (no green under the red look)", "#FF6A50", ThemeGood.color(ThemeCatalog.night).hex)
        for (t in ThemeCatalog.readyMade) {
            val g = ThemeGood.color(t)
            assertTrue("${t.id} good on panel", ThemeColor.contrast(g, t.roles.panel) >= ThemeGood.MINIMUM)
            assertTrue("${t.id} good on background", ThemeColor.contrast(g, t.roles.background) >= ThemeGood.MINIMUM)
        }
        // A user's own green theme: the green would not stand out on it, so On is used.
        val green = ThemeDefinition("custom-1", "Green", ThemeCatalog.standard.roles.copy(background = c("#30D158"), panel = c("#2EC955")))
        assertEquals(green.roles.on.hex, ThemeGood.color(green).hex)
        // The browser remote gets it with the theme and draws the switch's outline with it.
        assertEquals("#1E7B34", ThemeRemote.json(ThemeCatalog.daylight, ThemeLibrary()) { it.id }.getJSONObject("roles").getString("good"))
        val page = File("src/main/assets/remote/index.html").readText()
        assertTrue("the page maps good to --good", "good: \"--good\"" in page && "var(--good)" in page)
    }

    @Test fun appearanceIsInTheMenuAndBothLanguages() {
        val screen = File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        assertTrue("⋯ → Appearance", "menu-appearance" in screen && "AppearanceScreen(controller)" in screen)
        assertTrue("the ⋯ hold toggles Night", "c.toggleNightMode(\"screen\")" in screen)
        val cs = File("src/main/res/values-cs/strings_themes.xml").readText()
        assertTrue("Vzhled" in cs && "Noční" in cs && "potřeba 4,5" in cs)
        assertNotNull(Regex("""name="theme_refused">%1\${'$'}s %2\${'$'}s:1""").find(File("src/main/res/values/strings_themes.xml").readText()))
    }
}
