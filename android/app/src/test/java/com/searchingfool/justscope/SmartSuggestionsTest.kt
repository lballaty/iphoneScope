// File: android/app/src/test/java/com/searchingfool/justscope/SmartSuggestionsTest.kt
// Description: Smart suggestions (SmartSuggestions.kt, plan E29, Design/Smart-Suggestions.md): the same cases as the
//              iPhone's Tools/SmartSuggestions/SmartSuggestionsCheck: each rule triggers on its values and not on the near
//              miss; the priority order; very shaky suppresses everything; the 3 s hold; the 3-minute gap, the 10-minute
//              per kind and the session quiet after × in that mode (another mode can still show); nothing while busy,
//              mounting, unseen or in the first 5 s; a shown chip ends on a shot, on timeout, when its situation ends and
//              when excluded; turned-off kinds and their stored form; the hand-held shutter; the device test's fixed
//              measurements; every kind has English and Czech texts that fit two lines in the chip at 320 dp; and the
//              wiring (twice-a-second step from the analysis callback, shimmer always null on Android, the menu row).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
// Created: 2026-12-31
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): No telescope (the iPhone's "MARK: No telescope" block): the watch's
//               truth table, the rule's order (before very shaky), the chip at about 20 s through the engine, its texts
//               and wiring; very shaky now leaves noTelescope only

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.math.abs

class SmartSuggestionsTest {
    private val none = emptySet<Suggestion>()
    private val held = 1.0      // not-still share: hand-held
    private val still = 0.0     // mounted
    private val single = SuggestionInputs(mode = ShootMode.SINGLE, mean = 0.4, clipped = 0.0)

    private fun kind(s: SuggestionInputs, share: Double?, shimmer: Double? = null, off: Set<Suggestion> = none) =
        SmartSuggestions.applicable(s, share, shimmer, off)

    /** Steps the engine every 0.5 s from [from] to [to] (inclusive) and returns the events with their times. */
    private fun run(e: SuggestionEngine, s: SuggestionInputs, from: Double, to: Double, enabled: Boolean = true,
                    off: Set<Suggestion> = none): List<Pair<Double, SuggestionEvent>> {
        val out = mutableListOf<Pair<Double, SuggestionEvent>>()
        var t = from
        while (t <= to + 1e-9) {
            e.step(t, s, enabled, off).forEach { out += t to it }
            t += SmartSuggestions.TICK
        }
        return out
    }

    private fun shownAt(events: List<Pair<Double, SuggestionEvent>>) = events.filter { it.second is SuggestionEvent.Shown }.map { it.first }

    // ---- each rule and its near miss --------------------------------------------------------------------------

    @Test fun power() {
        val stack = single.copy(mode = ShootMode.STACK, batteryUnplugged = 20)
        assertEquals(Suggestion.POWER to SuggestionAction.POWER_SAVER, kind(stack, still))
        assertNull(kind(stack.copy(batteryUnplugged = 21), still))
        assertNull(kind(stack.copy(batteryUnplugged = null), still))           // charging
        assertEquals(Suggestion.POWER, kind(stack.copy(batteryUnplugged = 80, hot = true), still)?.first)
        assertEquals(Suggestion.POWER, kind(stack.copy(batteryUnplugged = 80, lowPowerMode = true), still)?.first)
        assertNull(kind(stack.copy(powerSaverOn = true), still))
        // Only in a heavy mode: Stack, Lucky, Video, a Long exposure or a bracket.
        assertNull(kind(stack.copy(mode = ShootMode.SINGLE), still))
        assertEquals(Suggestion.POWER, kind(stack.copy(mode = ShootMode.VIDEO), held)?.first)
        assertEquals(Suggestion.POWER, kind(stack.copy(mode = ShootMode.SINGLE, bracketOn = true), still)?.first)
        assertEquals(Suggestion.POWER, kind(stack.copy(mode = ShootMode.SINGLE, autoExposure = false, exposure = 4.0, deviceMaxExposure = 1.0), still)?.first)
    }

    @Test fun handheldShake() {
        val lucky = single.copy(mode = ShootMode.LUCKY)
        assertEquals(Suggestion.HANDHELD_SHAKE to SuggestionAction.BURST, kind(lucky, held))
        assertNull(kind(lucky, 0.59))                                           // under the hand-held share
        assertNull(kind(lucky.copy(remotePressRecent = true), held))          // a remote press: not held
        // Stack whose frames will blur: measured 100 px/s × 1/60 s = 1.67 px ≥ 1.5; 80 px/s = 1.33 px is not.
        val stack = single.copy(mode = ShootMode.STACK, pictureSpeed = 100.0, exposure = 1.0 / 60)
        assertEquals(Suggestion.HANDHELD_SHAKE, kind(stack, held)?.first)
        assertNull(kind(stack.copy(pictureSpeed = 80.0), held))
        // … or at high magnification.
        assertEquals(Suggestion.HANDHELD_SHAKE, kind(stack.copy(pictureSpeed = 80.0, zoom = 3.0), held)?.first)
        // Single at 1/15 s or slower that will blur (unmeasured picture: the slow shutter decides).
        assertEquals(Suggestion.HANDHELD_SHAKE, kind(single.copy(exposure = 1.0 / 15, autoExposure = false), held)?.first)
        assertNull(kind(single.copy(exposure = 1.0 / 16, autoExposure = false), held))
        // Never in Video.
        assertNull(kind(single.copy(mode = ShootMode.VIDEO, exposure = 1.0 / 15, autoExposure = false), held))
    }

    @Test fun lowLightHandheld() {
        val dim = single.copy(iso = 1600.0, exposure = 1.0 / 30)
        assertEquals(Suggestion.LOW_LIGHT_HANDHELD to SuggestionAction.ISO_AUTO, kind(dim, held))
        // Near misses: the shutter already at the hand-held one (1/60 s unmeasured); ISO just under dark; ISO Auto on.
        assertNull(kind(dim.copy(exposure = 1.0 / 60), held))
        assertNull(kind(dim.copy(iso = 1599.0), held))
        assertNull(kind(dim.copy(isoAuto = true), held))
        assertNull(kind(dim, still)?.takeIf { it.first == Suggestion.LOW_LIGHT_HANDHELD })
        // Measured: 100 px/s wants 1/250 s, so 1/125 s is too slow.
        assertEquals(Suggestion.LOW_LIGHT_HANDHELD, kind(dim.copy(exposure = 1.0 / 125, pictureSpeed = 100.0), held)?.first)
        assertNull(kind(dim.copy(exposure = 1.0 / 250, pictureSpeed = 100.0), held))
    }

    @Test fun lowLightMounted() {
        assertEquals(Suggestion.LOW_LIGHT_MOUNTED to SuggestionAction.STACK, kind(single.copy(mean = 0.11), still))
        assertNull(kind(single.copy(mean = 0.12), still))
        assertEquals(Suggestion.LOW_LIGHT_MOUNTED to SuggestionAction.STACK, kind(single.copy(mode = ShootMode.BURST, mean = 0.11), still))
        // Very dark in Stack 12 → a 50-frame stack; not at the very-dark line, nor in a long stack already.
        val stack = single.copy(mode = ShootMode.STACK, mean = 0.05)
        assertEquals(Suggestion.LOW_LIGHT_MOUNTED to SuggestionAction.LONG_STACK, kind(stack, still))
        assertNull(kind(stack.copy(mean = 0.06), still))
        assertNull(kind(stack.copy(stackFrames = 50), still))
        assertEquals(SuggestionAction.LONG_STACK, kind(stack.copy(mean = 0.4, iso = 2850.0, maxISO = 3000.0), still)?.second)
        // A remote press in the last 10 s counts as mounted.
        assertEquals(Suggestion.LOW_LIGHT_MOUNTED, kind(single.copy(mean = 0.11, remotePressRecent = true), null)?.first)
        assertNull(kind(single.copy(mean = 0.11), null))                       // window not full: nothing decided
    }

    @Test fun shimmer() {
        val s = single.copy(zoom = 3.0)
        assertEquals(Suggestion.SHIMMER to SuggestionAction.LUCKY, kind(s, still, shimmer = 0.5))
        assertNull(kind(s, still, shimmer = 0.49))
        assertNull(kind(s.copy(zoom = 2.9), still, shimmer = 0.8))
        assertEquals(Suggestion.SHIMMER, kind(s.copy(zoom = 1.0, ringFound = true), still, shimmer = 0.8)?.first)
        assertNull(kind(s.copy(zoom = 1.0, ringFound = true, scope = false), still, shimmer = 0.8))
        assertNull(kind(s.copy(luckyOffered = false), still, shimmer = 0.8))
        assertNull(kind(s, held, shimmer = 0.8))
        // Android feeds no shimmer: null never fires.
        assertNull(kind(s, still, shimmer = null))
    }

    @Test fun backlit() {
        val b = single.copy(mode = ShootMode.BURST, clipped = 0.03, mean = 0.3)
        assertEquals(Suggestion.BACKLIT to SuggestionAction.PROTECT_HIGHLIGHTS, kind(b, held))
        assertNull(kind(b.copy(clipped = 0.02), held))
        assertNull(kind(b.copy(mean = 0.35), held))
        assertNull(kind(b.copy(meteringHighlights = true), held))
        assertNull(kind(b.copy(autoExposure = false), held))
        // On a still mount in Single: a 3-photo bracket instead; with a bracket already on, nothing.
        assertEquals(Suggestion.BACKLIT to SuggestionAction.BRACKET, kind(b.copy(mode = ShootMode.SINGLE), still))
        assertNull(kind(b.copy(mode = ShootMode.SINGLE, bracketOn = true), still))
        assertEquals(SuggestionAction.PROTECT_HIGHLIGHTS, kind(b.copy(mode = ShootMode.SINGLE), held)?.second)
    }

    // ---- priority and very shaky -------------------------------------------------------------------------------

    @Test fun priorityOrder() {
        // power > handheldShake
        val lucky = single.copy(mode = ShootMode.LUCKY, batteryUnplugged = 10)
        assertEquals(Suggestion.POWER, kind(lucky, held)?.first)
        assertEquals(Suggestion.HANDHELD_SHAKE, kind(lucky, held, off = setOf(Suggestion.POWER))?.first)
        // handheldShake > lowLightHandheld > backlit
        val slow = single.copy(exposure = 1.0 / 15, mean = 0.1, clipped = 0.05)
        assertEquals(Suggestion.HANDHELD_SHAKE, kind(slow, held)?.first)
        assertEquals(Suggestion.LOW_LIGHT_HANDHELD, kind(slow, held, off = setOf(Suggestion.HANDHELD_SHAKE))?.first)
        assertEquals(Suggestion.BACKLIT, kind(slow, held, off = setOf(Suggestion.HANDHELD_SHAKE, Suggestion.LOW_LIGHT_HANDHELD))?.first)
        // lowLightMounted > backlit
        val dimStill = single.copy(mean = 0.1, clipped = 0.05)
        assertEquals(Suggestion.LOW_LIGHT_MOUNTED, kind(dimStill, still)?.first)
        assertEquals(Suggestion.BACKLIT, kind(dimStill, still, off = setOf(Suggestion.LOW_LIGHT_MOUNTED))?.first)
        // shimmer > backlit
        val shimmering = single.copy(zoom = 4.0, mean = 0.3, clipped = 0.05)
        assertEquals(Suggestion.SHIMMER, kind(shimmering, still, shimmer = 0.8)?.first)
        assertEquals(Suggestion.BACKLIT, kind(shimmering, still, shimmer = 0.8, off = setOf(Suggestion.SHIMMER))?.first)
        assertNull(kind(shimmering, still, shimmer = 0.8, off = Suggestion.entries.toSet()))
        // The order of the enum is the order of importance, except noTelescope (appended last, as on the iPhone; judged
        // right after power).
        assertEquals(listOf("power", "handheldShake", "lowLightHandheld", "lowLightMounted", "shimmer", "backlit", "noTelescope"),
            Suggestion.entries.map { it.key })
    }

    @Test fun veryShakySuppressesEverything() {
        val all = single.copy(mode = ShootMode.LUCKY, batteryUnplugged = 5, clipped = 0.05, mean = 0.1)
        assertTrue(kind(all, held) != null)
        assertNull(kind(all.copy(veryShaky = true), held))
        // Since 2027-01-01 only noTelescope is judged while very shaky (as on the iPhone); power stays suppressed.
        assertEquals(Suggestion.NO_TELESCOPE, kind(all.copy(veryShaky = true, noTelescopeFor = 17.0), held)?.first)
        val e = SuggestionEngine()
        val events = run(e, all.copy(veryShaky = true), 0.0, 20.0)
        assertTrue(shownAt(events).isEmpty())
        val sup = events.map { it.second }.filterIsInstance<SuggestionEvent.Suppressed>()
        assertEquals("logged once", 1, sup.size)
        assertEquals("veryShaky", sup[0].reason)
        assertNull(sup[0].kind)
    }

    // ---- timing ------------------------------------------------------------------------------------------------

    private val powerScene = single.copy(mode = ShootMode.STACK, batteryUnplugged = 15)

    @Test fun holdsThreeSeconds() {
        val e = SuggestionEngine()
        assertTrue(shownAt(run(e, powerScene, 0.0, 2.5)).isEmpty())
        assertEquals(listOf(3.0), shownAt(run(e, powerScene, 3.0, 3.0)))
        // A brief break restarts the hold.
        val f = SuggestionEngine()
        run(f, powerScene, 0.0, 2.5)
        run(f, powerScene.copy(batteryUnplugged = 50), 3.0, 3.0)
        assertEquals(listOf(6.5), shownAt(run(f, powerScene, 3.5, 7.0)))
        // Hand-held needs its 5 s window (8 samples) first, then the hold: the window fills at 3.5 s, shown at 6.5 s.
        val g = SuggestionEngine()
        assertEquals(listOf(6.5), shownAt(run(g, single.copy(mode = ShootMode.LUCKY, sensorStill = false), 0.0, 7.0)))
    }

    @Test fun gapPerKindAndSessionQuiet() {
        val e = SuggestionEngine()
        assertEquals(listOf(3.0), shownAt(run(e, powerScene, 0.0, 3.0)))
        // Times out at 15 s; another kind (backlit) then waits for the 3-minute gap.
        val backlit = single.copy(mode = ShootMode.BURST, clipped = 0.05, mean = 0.3)
        val ev = run(e, backlit, 3.5, 200.0)
        val ended = ev.map { it.second }.filterIsInstance<SuggestionEvent.Ended>().first()
        assertEquals(SuggestionAnswer.GONE, ended.answer)   // the situation changed at 3.5 s
        assertEquals(listOf(183.0), shownAt(ev))
        assertTrue(ev.any { (it.second as? SuggestionEvent.Suppressed)?.reason == "anotherWithin3min" })
        // The same kind again within 10 minutes: suppressed even after the gap.
        val f = SuggestionEngine()
        run(f, powerScene, 0.0, 15.0)                                           // shown at 3, timeout at 15
        val again = run(f, powerScene, 15.5, 700.0)
        assertTrue(again.any { (it.second as? SuggestionEvent.Suppressed)?.reason == "sameKindWithin10min" })
        assertEquals(603.0, shownAt(again).first(), 1e-9)
    }

    @Test fun timeoutAfterTwelveSeconds() {
        val e = SuggestionEngine()
        val ev = run(e, powerScene, 0.0, 16.0)
        val end = ev.single { it.second is SuggestionEvent.Ended }
        assertEquals(15.0, end.first, 1e-9)
        assertEquals(SuggestionAnswer.TIMEOUT, (end.second as SuggestionEvent.Ended).answer)
        assertEquals(12.0, (end.second as SuggestionEvent.Ended).after, 1e-9)
    }

    @Test fun dismissIsQuietForTheSessionInThatMode() {
        val e = SuggestionEngine()
        run(e, powerScene, 0.0, 3.0)
        val ended = e.answer(SuggestionAnswer.DISMISS, Suggestion.POWER, 4.0)!!
        assertEquals(SuggestionAnswer.DISMISS, ended.answer)
        assertEquals(1.0, ended.after, 1e-9)
        assertNull(e.shown)
        // A late tap on a chip that is gone does nothing.
        assertNull(e.answer(SuggestionAnswer.ACCEPT, Suggestion.POWER, 5.0))
        // Long after the rate limits, still quiet in Stack …
        val later = run(e, powerScene, 1000.0, 1010.0)
        assertTrue(shownAt(later).isEmpty())
        assertTrue(later.any { (it.second as? SuggestionEvent.Suppressed)?.reason == "dismissedThisSession" })
        // … but Lucky (another mode, also heavy) can still show it: the rule has held since 1000 s, so at once.
        assertEquals(listOf(1011.0), shownAt(run(e, powerScene.copy(mode = ShootMode.LUCKY), 1011.0, 1015.0)))
    }

    @Test fun neverWhileBusyMountingUnseenOrStarting() {
        for (s in listOf(powerScene.copy(busy = true), powerScene.copy(mounting = true), powerScene.copy(unseen = true))) {
            assertTrue(shownAt(run(SuggestionEngine(), s, 0.0, 30.0)).isEmpty())
        }
        assertTrue(shownAt(run(SuggestionEngine(), powerScene, 0.0, 30.0, enabled = false)).isEmpty())
        assertTrue(shownAt(run(SuggestionEngine(), powerScene, 0.0, 30.0, off = setOf(Suggestion.POWER))).isEmpty())
        // The first 5 s after the camera starts: the hold starts at 5 s, the chip at 8 s.
        val e = SuggestionEngine().apply { startedAt = 0.0 }
        assertEquals(listOf(8.0), shownAt(run(e, powerScene, 0.0, 9.0)))
    }

    @Test fun shownChipEnds() {
        fun shownEngine() = SuggestionEngine().also { run(it, powerScene, 0.0, 3.0); assertTrue(it.shown != null) }
        fun endOf(e: SuggestionEngine, s: SuggestionInputs, enabled: Boolean = true, off: Set<Suggestion> = none) =
            (e.step(4.0, s, enabled, off).single() as SuggestionEvent.Ended).answer
        assertEquals(SuggestionAnswer.SHOOTING, endOf(shownEngine(), powerScene.copy(busy = true)))
        assertEquals(SuggestionAnswer.GONE, endOf(shownEngine(), powerScene.copy(batteryUnplugged = 60)))
        assertEquals(SuggestionAnswer.EXCLUDED, endOf(shownEngine(), powerScene.copy(mounting = true)))
        assertEquals(SuggestionAnswer.EXCLUDED, endOf(shownEngine(), powerScene.copy(unseen = true)))
        assertEquals(SuggestionAnswer.EXCLUDED, endOf(shownEngine(), powerScene, enabled = false))
        assertEquals(SuggestionAnswer.EXCLUDED, endOf(shownEngine(), powerScene, off = setOf(Suggestion.POWER)))
        // While it stays, a step reports nothing.
        assertTrue(shownEngine().step(4.0, powerScene, true, none).isEmpty())
    }

    @Test fun forceShowsAtOnceAndIsRateLimited() {
        val e = SuggestionEngine()
        val chip = ShownSuggestion(Suggestion.BACKLIT, SuggestionAction.PROTECT_HIGHLIGHTS, "burst", 10.0, 1.0, null, false, false, null, null, "x")
        assertEquals(SuggestionEvent.Shown(chip), e.force(chip))
        assertEquals(chip, e.shown)
        assertEquals(10.0, e.lastShownAt!!, 1e-9)
    }

    // ---- stored form, hand-held shutter, texts -----------------------------------------------------------------

    @Test fun turnedOffKindsAndTheirStoredForm() {
        assertEquals("backlit,power", SmartSuggestions.stored(setOf(Suggestion.POWER, Suggestion.BACKLIT)))
        assertEquals(setOf(Suggestion.POWER, Suggestion.BACKLIT), SmartSuggestions.off("backlit,power,comet,,"))
        assertEquals(emptySet<Suggestion>(), SmartSuggestions.off(""))
        val all = Suggestion.entries.toSet()
        assertEquals(all, SmartSuggestions.off(SmartSuggestions.stored(all)))
        assertEquals("suggestionsEnabled", SmartSuggestions.ENABLED_KEY)
        assertEquals("suggestionsTurnedOff", SmartSuggestions.OFF_KEY)
    }

    @Test fun handheldShutter() {
        assertEquals(1.0 / 250, SmartSuggestions.handheldShutter(100.0), 1e-12)
        assertEquals(1.0 / 30, SmartSuggestions.handheldShutter(10.0), 1e-12)
        assertEquals(1.0 / 60, SmartSuggestions.handheldShutter(null), 1e-12)
        assertEquals(1.0 / 60, SmartSuggestions.handheldShutter(0.0), 1e-12)
        assertEquals(1.0 / 500, SmartSuggestions.handheldShutter(5000.0), 1e-12)
        assertEquals(1.0 / 125, SmartSuggestions.handheldShutter(50.0), 1e-12)   // 1/100 s rounds down to 1/125
        assertEquals("1/125 s", SmartSuggestions.shutterText(1.0 / 125))
        assertEquals("4×", SmartSuggestions.zoomText(4.0))
        assertEquals("2.5×", SmartSuggestions.zoomText(2.5))
    }

    @Test fun timingAndThresholdsAsTheIphone() {
        assertEquals(0.5, SmartSuggestions.TICK, 0.0); assertEquals(3.0, SmartSuggestions.HOLD, 0.0)
        assertEquals(5.0, SmartSuggestions.WINDOW, 0.0); assertEquals(180.0, SmartSuggestions.GAP, 0.0)
        assertEquals(600.0, SmartSuggestions.PER_KIND, 0.0); assertEquals(12.0, SmartSuggestions.SHOW_FOR, 0.0)
        assertEquals(5.0, SmartSuggestions.START_QUIET, 0.0)
        assertEquals(Tips.DARK_ISO.toDouble(), SmartSuggestions.DARK_ISO, 0.0)
        assertEquals(Tips.DARK_MEAN, SmartSuggestions.DARK_MEAN, 0.0)
        assertEquals(Tips.CLIPPED_SHARE, SmartSuggestions.CLIPPED_SHARE, 0.0)
        assertEquals(Tips.HOLD_MS / 1000.0, SmartSuggestions.HOLD, 0.0)
    }

    @Test fun chipTextsWithTheRealValue() {
        fun chip(k: Suggestion, a: SuggestionAction, mode: String = "single", battery: Int? = null, hot: Boolean = false,
                 shutter: Double? = null, zoom: Double = 1.0) = ShownSuggestion(k, a, mode, 0.0, zoom, battery, false, hot, shutter, null, "")
        val battery = chip(Suggestion.POWER, SuggestionAction.POWER_SAVER, battery = 15, hot = true)
        assertEquals(ChipText.POWER_BATTERY, SmartSuggestions.chipText(battery))
        assertEquals(15, SmartSuggestions.chipArg(battery))
        assertEquals(ChipText.POWER_HOT, SmartSuggestions.chipText(chip(Suggestion.POWER, SuggestionAction.POWER_SAVER, battery = 50, hot = true)))
        assertEquals(ChipText.POWER_LOW, SmartSuggestions.chipText(chip(Suggestion.POWER, SuggestionAction.POWER_SAVER)))
        assertEquals(ChipText.SHAKE_LUCKY, SmartSuggestions.chipText(chip(Suggestion.HANDHELD_SHAKE, SuggestionAction.BURST, mode = "lucky")))
        assertEquals(ChipText.SHAKE_OTHER, SmartSuggestions.chipText(chip(Suggestion.HANDHELD_SHAKE, SuggestionAction.BURST, mode = "stack")))
        assertEquals("1/125 s", SmartSuggestions.chipArg(chip(Suggestion.LOW_LIGHT_HANDHELD, SuggestionAction.ISO_AUTO, shutter = 1.0 / 125)))
        assertEquals(ChipText.LOW_MOUNTED_LONG, SmartSuggestions.chipText(chip(Suggestion.LOW_LIGHT_MOUNTED, SuggestionAction.LONG_STACK)))
        assertEquals("4×", SmartSuggestions.chipArg(chip(Suggestion.SHIMMER, SuggestionAction.LUCKY, zoom = 4.0)))
        assertEquals(ChipText.BACKLIT_BRACKET, SmartSuggestions.chipText(chip(Suggestion.BACKLIT, SuggestionAction.BRACKET)))
        // The engine fills in the suggested shutter for the ISO Auto chip.
        val e = SuggestionEngine()
        val ev = run(e, single.copy(iso = 1600.0, exposure = 1.0 / 30, pictureSpeed = 100.0, sensorStill = false), 0.0, 7.0)
        val shown = ev.map { it.second }.filterIsInstance<SuggestionEvent.Shown>().single().chip
        assertEquals(Suggestion.LOW_LIGHT_HANDHELD, shown.kind)
        assertEquals(1.0 / 250, shown.shutter!!, 1e-12)
    }

    @Test fun detailNamesTheMeasuredValues() {
        val d = SmartSuggestions.detail(single.copy(mode = ShootMode.STACK, iso = 1600.0, maxISO = 3200.0, mean = 0.1,
            pictureSpeed = 100.0, exposure = 1.0 / 60, batteryUnplugged = 15), 0.7, null)
        for (part in listOf("mode stack 12", "hand-held 70 % not still of 5 s", "shutter 1/60 s auto", "ISO 1600 of 3200",
            "mean 0.100", "picture 100 px/s blur 1.67 px", "shimmer n/a px", "battery 15 %", "saver off", "bracket off"))
            assertTrue("$part in $d", part in d)
        assertTrue("charging" in SmartSuggestions.detail(single, null, null))
        assertTrue("hand-held n/a" in SmartSuggestions.detail(single, null, null))
    }

    @Test fun fakeInputsTriggerTheirKind() {
        val live = SuggestionInputs(mode = ShootMode.VIDEO)
        for (k in Suggestion.entries) {
            val s = SmartSuggestions.fakeInputs(k, live)
            val ev = run(SuggestionEngine(), s, 0.0, 8.0)
            val shown = ev.map { it.second }.filterIsInstance<SuggestionEvent.Shown>()
            assertEquals("fake $k", listOf(k), shown.map { it.chip.kind })
        }
        // Busy stays the live one: nothing while shooting.
        assertTrue(shownAt(run(SuggestionEngine(), SmartSuggestions.fakeInputs(Suggestion.BACKLIT, live.copy(busy = true)), 0.0, 8.0)).isEmpty())
    }

    // ---- No telescope (operator 2027-01-01; the iPhone's SmartSuggestionsCheck "MARK: No telescope") ---------------

    /** Steps a watch twice a second from [from] to [to] with the same values; returns the last reading. */
    private fun watch(w: NoTelescopeWatch, from: Double, to: Double, scope: Boolean = true, ring: Boolean = false, zoom: Double = 1.0,
                      mean: Double? = 0.45, finder: Boolean? = true): NoTelescopeWatch.Reading {
        var last = NoTelescopeWatch.Reading(0.0, null)
        var t = from
        while (t <= to + 1e-9) {
            last = w.step(t, scope, ring, zoom, mean, finder)
            t += 0.5
        }
        return last
    }

    @Test fun noTelescopeWatchTruthTable() {
        val nt1 = NoTelescopeWatch()
        val day = watch(nt1, 0.0, 20.0)
        assertTrue("no telescope, daylight, Scope, no ring, 1×: counts 20 s ($day)", abs(day.seconds - 20) < 0.01 && day.share == 1.0)
        assertTrue("… which passes the rule's 17 s", day.seconds >= SmartSuggestions.NO_TELESCOPE_HOLD)
        assertEquals("", nt1.why)
        val nt2 = NoTelescopeWatch()
        val night = watch(nt2, 0.0, 30.0, mean = 0.05)
        assertTrue("night sky (mean 0.05 under DARK_MEAN): never counts (${nt2.why})", night.seconds == 0.0 && nt2.why.startsWith("dark"))
        assertEquals("dark (mean at most 0.12)", nt2.why)
        val nt3 = NoTelescopeWatch()
        val zoomedScope = watch(nt3, 0.0, 30.0, zoom = 3.0, finder = false)
        assertTrue("telescope zoomed in (3×): never counts (${nt3.why})", zoomedScope.seconds == 0.0 && nt3.why.startsWith("zoom"))
        assertEquals("zoom over 1.2×", nt3.why)
        val nt3b = NoTelescopeWatch()
        val arcAt1 = watch(nt3b, 0.0, 30.0, finder = false)
        assertTrue("at 1× the finder saying 'only N° seen': never passes ($arcAt1)", arcAt1.seconds == 0.0 && arcAt1.share == 0.0)
        val nt4 = NoTelescopeWatch()
        watch(nt4, 0.0, 5.0)
        watch(nt4, 5.5, 6.0, ring = true)
        val afterRing = watch(nt4, 6.5, 40.0)
        assertTrue("a ring seen once in this stay in Scope: never counts again (${nt4.why})", afterRing.seconds == 0.0 && nt4.ringSeenInScope)
        assertEquals("an eyepiece circle was seen in this stay in Scope", nt4.why)
        watch(nt4, 40.5, 41.0, scope = false)
        val backInScope = watch(nt4, 41.5, 62.0)
        assertTrue("… until Scope is entered again ($backInScope)", backInScope.seconds >= SmartSuggestions.NO_TELESCOPE_HOLD)
        val nt5 = NoTelescopeWatch()
        val noScope = watch(nt5, 0.0, 30.0, scope = false)
        assertTrue("No scope: never counts", noScope.seconds == 0.0 && nt5.why == "not in Scope")
        val nt6 = NoTelescopeWatch()
        watch(nt6, 0.0, 15.0)
        watch(nt6, 15.5, 15.5, mean = 0.05)
        val broken = watch(nt6, 16.0, 30.0)
        assertTrue("the count starts again when a condition breaks ($broken)", broken.seconds < SmartSuggestions.NO_TELESCOPE_HOLD && broken.seconds > 0)
        // Mixed finder reasons: 9 in 10 say no dark surround still counts; half does not.
        val nt7 = NoTelescopeWatch()
        var t = 0.0
        var last7 = NoTelescopeWatch.Reading(0.0, null)
        while (t <= 25) { last7 = nt7.step(t, true, false, 1.0, 0.45, (t * 2).toInt() % 10 != 0); t += 0.5 }
        assertTrue("mixed finder reasons (9 in 10): still counts ($last7)", last7.seconds >= SmartSuggestions.NO_TELESCOPE_HOLD)
        val nt8 = NoTelescopeWatch()
        t = 0.0
        var last8 = NoTelescopeWatch.Reading(0.0, null)
        while (t <= 25) { last8 = nt8.step(t, true, false, 1.0, 0.45, (t * 2).toInt() % 2 == 0); t += 0.5 }
        assertEquals("half the readings other reasons: does not pass ($last8)", 0.0, last8.seconds, 0.0)
        val nt9 = NoTelescopeWatch()
        val noReadings = watch(nt9, 0.0, 30.0, finder = null)
        assertEquals("no fresh finder readings: does not pass", 0.0, noReadings.seconds, 0.0)
        assertNull(noReadings.share)
        val nt10 = NoTelescopeWatch()
        watch(nt10, 0.0, 30.0, mean = null)
        assertEquals("no brightness reading", nt10.why)
    }

    @Test fun noTelescopeRuleOrder() {
        val ntIn = single.copy(scope = true, noTelescopeFor = 17.0, noTelescopeShare = 1.0)
        assertEquals("Scope + 17 s -> noTelescope, action No scope", Suggestion.NO_TELESCOPE to SuggestionAction.NO_SCOPE, kind(ntIn, still))
        assertNull("16.5 s -> nothing yet", kind(ntIn.copy(noTelescopeFor = 16.5), still))
        assertEquals("very shaky still suggests No scope", Suggestion.NO_TELESCOPE, kind(ntIn.copy(veryShaky = true), still)?.first)
        assertNull("in No scope never", kind(ntIn.copy(scope = false), still))
        val ntLucky = ntIn.copy(mode = ShootMode.LUCKY)
        assertEquals("before handheldShake", Suggestion.NO_TELESCOPE, kind(ntLucky, held)?.first)
        assertEquals("turned off -> the next kind", Suggestion.HANDHELD_SHAKE, kind(ntLucky, held, off = setOf(Suggestion.NO_TELESCOPE))?.first)
        assertEquals("power stays first", Suggestion.POWER, kind(ntIn.copy(mode = ShootMode.STACK, batteryUnplugged = 10), still)?.first)
        // The thresholds as the iPhone.
        assertEquals(17.0, SmartSuggestions.NO_TELESCOPE_HOLD, 0.0); assertEquals(1.2, SmartSuggestions.NO_TELESCOPE_MAX_ZOOM, 0.0)
        assertEquals(0.8, SmartSuggestions.NO_TELESCOPE_SHARE_NEEDED, 0.0); assertEquals(20, SmartSuggestions.NO_TELESCOPE_MIN_READINGS)
        // The detail line names the time and the finder's share in Scope only.
        val d = SmartSuggestions.detail(ntIn, 0.0, null)
        assertTrue(d, "no telescope 17 s" in d && "finder 100 %" in d)
        assertTrue("no telescope" !in SmartSuggestions.detail(ntIn.copy(scope = false), 0.0, null))
        assertTrue("finder n/a" in SmartSuggestions.detail(single, 0.0, null))
    }

    @Test fun noTelescopeChipThroughTheEngineAtAbout20s() {
        // The watch's 17 s plus the engine's 3 s hold = the chip at about 20 s from entering Scope.
        val engine = SuggestionEngine()
        val w = NoTelescopeWatch()
        var shownAt: Double? = null
        var t = 0.0
        while (t <= 40 && shownAt == null) {
            val r = w.step(t, true, false, 1.0, single.mean, true)
            val s = single.copy(scope = true, noTelescopeFor = r.seconds, noTelescopeShare = r.share)
            for (e in engine.step(t, s, true, none)) if (e is SuggestionEvent.Shown && e.chip.kind == Suggestion.NO_TELESCOPE) shownAt = t
            t += 0.5
        }
        assertTrue("the No telescope chip appears at about 20 s (within 25 s): $shownAt", (shownAt ?: 99.0) in 19.5..25.0)
        assertEquals(ChipText.NO_TELESCOPE, SmartSuggestions.chipText(engine.shown!!))
        assertNull(SmartSuggestions.chipArg(engine.shown!!))
        // Its texts, English and Czech (the iPhone's wording).
        assertEquals("No telescope seen: focus is fixed at infinity.", en["suggest_no_telescope"])
        assertEquals("Switch to No scope", en["suggest_action_no_scope"])
        assertEquals("Dalekohled není vidět: ostření je pevně na nekonečnu.", cs["suggest_no_telescope"])
        assertEquals("Bez dalekohledu", cs["suggest_action_no_scope"])
        assertTrue(en.getValue("suggest_why_no_telescope").startsWith("Suggested because for about 20 seconds"))
        assertTrue(cs.getValue("suggest_why_no_telescope").startsWith("Navrženo, protože asi 20 sekund"))
        // Stored and read back in the "don't suggest again" list.
        assertEquals(setOf(Suggestion.NO_TELESCOPE), SmartSuggestions.off(SmartSuggestions.stored(setOf(Suggestion.NO_TELESCOPE))))
        assertEquals(Suggestion.NO_TELESCOPE, Suggestion.of("noTelescope"))
    }

    @Test fun noTelescopeWiring() {
        val c = File("src/main/java/com/searchingfool/justscope/CameraController.kt").readText()
        // The watch stepped with the rules, the finder's reading fresh for 1.5 s, the two log lines, the action.
        // A telescope is "seen" at 3 circles in the finder's last 10 readings (one stray circle on a desk is not one).
        assertTrue("noTelescopeWatch.step(now, real.scope, ringFinderConfirmed, real.zoom, real.mean, finder)" in c)
        assertTrue("Integer.bitCount(ringFinderHits and 0x3FF) >= NoTelescopeWatch.RING_HITS_NEEDED" in c)
        assertEquals(3, NoTelescopeWatch.RING_HITS_NEEDED)
        assertTrue("nowMs - it.first <= 1500L" in c)
        assertTrue("[NO_TELESCOPE_WATCH]" in c && "[RING_REASONS]" in c)
        assertTrue("ringFinderNoTelescope = now to found.saysNoTelescope" in c)
        assertTrue("SuggestionAction.NO_SCOPE -> setCameraMode(CameraMode.NO_SCOPE, src)" in c)
    }

    @Test fun noGyroscopeDecidesNeitherHandheldNorMounted() {
        val lucky = single.copy(mode = ShootMode.LUCKY, sensorStill = false, sensorKnown = false)
        assertTrue(shownAt(run(SuggestionEngine(), lucky, 0.0, 20.0)).isEmpty())
        // Rules that need no motion still work.
        assertEquals(listOf(3.0), shownAt(run(SuggestionEngine(), powerScene.copy(sensorKnown = false), 0.0, 4.0)))
    }

    // ---- strings: every kind in English and Czech, two lines at 320 dp -------------------------------------------

    private fun strings(path: String): Map<String, String> {
        val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(path))
        val nodes = doc.getElementsByTagName("string")
        return (0 until nodes.length).associate { val n = nodes.item(it); n.attributes.getNamedItem("name").nodeValue to n.textContent }
    }

    private val en by lazy { strings("src/main/res/values/strings_suggestions.xml") }
    private val cs by lazy { strings("src/main/res/values-cs/strings_suggestions.xml") }

    @Test fun everyKindHasEnglishAndCzechTexts() {
        val names = ChipText.entries.map { it.res } + SuggestionAction.entries.map { SmartSuggestions.actionRes(it) } +
            Suggestion.entries.map { SmartSuggestions.whyRes(it) } +
            listOf("suggestions", "menu_hints", "suggest_chip", "suggest_dismiss", "suggest_never", "suggest_ok")
        for (n in names) {
            assertTrue("$n missing in English", !en[n].isNullOrBlank())
            assertTrue("$n missing in Czech", !cs[n].isNullOrBlank())
        }
        for (k in Suggestion.entries) assertTrue("$k has no reason text", SmartSuggestions.texts(k).isNotEmpty())
        assertEquals("Suggestions", en["suggestions"]); assertEquals("Návrhy", cs["suggestions"])
        assertEquals("Don\\'t suggest this again", en["suggest_never"]);   // the resource's escaped apostrophe assertEquals("Tento návrh už nenabízet", cs["suggest_never"])
        assertEquals("Not now", en["suggest_dismiss"]); assertEquals("Teď ne", cs["suggest_dismiss"])
        assertEquals("Hand-held: Lucky needs a steady mount. Burst keeps the sharpest.", en["suggest_shake_lucky"])
        assertEquals("Dim and hand-held: %1\$s with ISO Auto keeps it sharp.", en["suggest_low_handheld"])
        assertEquals("Baterie %1\$d %%: úspora energie ji prodlouží.", cs["suggest_power_battery"])
        // The chip draws each through its R.string (SuggestionChip.kt), the same names as SmartSuggestions.
        val chipSrc = File("src/main/java/com/searchingfool/justscope/SuggestionChip.kt").readText()
        for (t in ChipText.entries) assertTrue("ChipText.$t", "ChipText.${t.name} -> R.string.${t.res}" in chipSrc)
        for (a in SuggestionAction.entries) assertTrue("action $a", "SuggestionAction.${a.name} -> R.string.${SmartSuggestions.actionRes(a)}" in chipSrc)
        for (k in Suggestion.entries) assertTrue("why $k", "Suggestion.${k.name} -> R.string.${SmartSuggestions.whyRes(k)}" in chipSrc)
        for (tag in listOf("suggestion-chip", "suggestion-text", "suggestion-action", "suggestion-dismiss", "suggestion-card",
            "suggestion-never", "suggestion-ok", "\"suggest.chip_drawn\""))
            assertTrue("chip has $tag", tag in chipSrc)
    }

    /**
     * Width of one character at 1 sp, from Roboto Regular's advance widths rounded up by class (the JVM test classpath
     * has no font metrics): narrow ".,:;'ilj!" 0.25 em, "frt-()/" and space 0.34, "mwMW" 0.88, other capitals 0.68,
     * digits 0.57, "×%" 0.75, other letters (Czech accents included) 0.55.
     */
    private fun charEm(ch: Char): Double = when {
        ch in ".,:;'ilj!|" -> 0.25
        ch in "frt-()/ " -> 0.34
        ch in "mwMW" -> 0.88
        ch.isUpperCase() -> 0.68
        ch.isDigit() -> 0.57
        ch in "×%" -> 0.75
        else -> 0.55
    }

    /** Lines a text takes at 13 sp in [widthDp], greedy word wrap, with a 5 % margin on the width. */
    private fun lines(text: String, widthDp: Double): Int {
        fun w(s: String) = s.sumOf { charEm(it) * 13 } / 0.95
        var n = 1
        var line = ""
        for (word in text.split(' ')) {
            val next = if (line.isEmpty()) word else "$line $word"
            if (w(next) <= widthDp || line.isEmpty()) line = next else { n++; line = word }
        }
        return n
    }

    @Test fun textsFitTwoLinesAt320dp() {
        // A 320 dp picture: the chip 8 dp from each side (304 dp), the text 10 dp inside each edge.
        val textWidth = minOf(SUGGESTION_CHIP_MAX_DP, 320 - 16) - 20.0
        val samples = mapOf("%1\$d" to "20", "%1\$s" to "1/125 s", "%%" to "%")
        for ((lang, map) in listOf("en" to en, "cs" to cs)) for (t in ChipText.entries) {
            var text = map.getValue(t.res)
            samples.forEach { (k, v) -> text = text.replace(k, v) }
            if (t == ChipText.SHIMMER) text = map.getValue(t.res).replace("%1\$s", "40×")
            val n = lines(text, textWidth)
            assertTrue("$lang ${t.res} takes $n lines at 320 dp: $text", n <= 2)
        }
        // The action labels stay on one line beside the × in the chip's button row.
        for ((lang, map) in listOf("en" to en, "cs" to cs)) for (a in SuggestionAction.entries) {
            val label = map.getValue(SmartSuggestions.actionRes(a))
            assertEquals("$lang $label", 1, lines(label, textWidth - 44 - 20 - 16))
        }
    }

    // ---- wiring ------------------------------------------------------------------------------------------------

    @Test fun wiredWithoutNewPerFrameWork() {
        val c = File("src/main/java/com/searchingfool/justscope/CameraController.kt").readText()
        // Driven from the analysis callback's existing twice-a-second checks, on the main thread.
        assertTrue("suggestTickDue(now)" in c)
        assertTrue("mainHandler.post { suggestStep() }" in c)
        // No shimmer measure on Android: the input is always null (android/PARITY.md).
        assertTrue("shimmer = null" in c)
        for (event in listOf("suggest.shown", "suggest.answer", "suggest.suppressed", "suggest.forced", "suggestions.switched", "suggestion.turned_off"))
            assertTrue("log $event", "\"$event\"" in c)
        assertTrue("source \"suggestion\"", "val src = \"suggestion\"" in c)
        // The ⋯ menu: Tips and Suggestions side by side on their page under Screen and power, drawn by the camera screen.
        assertEquals(listOf("menu-tips", "menu-suggestions"), MenuGroups.rows(MenuPage.HINTS, false, true, AppLanguage.SUPPORTED))
        assertEquals(listOf("menu", "menu-screen-power", "menu-hints", "menu-suggestions"), MenuGroups.path("menu-suggestions"))
        val screen = File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        assertTrue("tag == \"menu-suggestions\"" in screen && "c.setSuggestions(" in screen && "SuggestionChip(" in screen)
        assertTrue("MenuPage.HINTS -> stringResource(R.string.menu_hints)" in screen)
    }
}
