// File: android/app/src/test/java/com/searchingfool/justscope/MountTest.kt
// Description: Mounting in the presets (release plan J4, Mount.kt; the iPhone's MountPresetsCheck cases): the values and
//              their modes, the ready-made scenes' mounts, a configuration's mount when none is stored (Scope → Scope,
//              No scope → Handheld), the current mount across a switch and back, the shutter hold's list with the current
//              mount's presets first (ten at most), the migration and its counts, the log lines; and in SetupsModel:
//              saving records the mount, saving over keeps a fitting one, the editor refuses the other mode's mounts,
//              the mount is never "changed", it survives the JSON file, and files without it still read.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J4)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MountTest {
    private val scopeCfg: Map<String, Any> = mapOf(CameraMode.SETTINGS_KEY to "scope")
    private val noScopeCfg: Map<String, Any> = mapOf(CameraMode.SETTINGS_KEY to "noScope")

    @Test fun valuesAndModes() {
        assertEquals(listOf("scope", "tripod", "handheld", "adapter"), Mount.entries.map { it.key })
        assertEquals(CameraMode.SCOPE, Mount.ADAPTER.mode)
        assertEquals(CameraMode.NO_SCOPE, Mount.TRIPOD.mode)
        assertNull(Mount.of("rail"))
        assertEquals(Mount.HANDHELD, Mount.defaultFor(CameraMode.NO_SCOPE))
        assertEquals(Mount.entries.toSet(), Mount.EDITOR_ORDER.toSet())
    }

    @Test fun everyReadyMadeHasAFittingMount() {
        for (id in ReadyMade.STORED.keys) {
            val m = MountRules.READY_MADE[id]
            assertTrue("ready-made $id has a mount", m != null)
            val mode = if (id in ReadyMade.NO_SCOPE_SCENE_IDS) CameraMode.NO_SCOPE else CameraMode.SCOPE
            assertEquals("ready-made $id", mode, m!!.mode)
        }
        assertEquals(Mount.TRIPOD, MountRules.READY_MADE["nsNight"])
    }

    @Test fun effectiveMountMigratesOnRead() {
        assertEquals(Mount.SCOPE, MountRules.effective(null, CameraMode.SCOPE, null))
        assertEquals(Mount.HANDHELD, MountRules.effective(null, CameraMode.NO_SCOPE, null))
        assertEquals(Mount.TRIPOD, MountRules.effective(null, CameraMode.NO_SCOPE, "nsAurora"))
        assertEquals(Mount.ADAPTER, MountRules.effective("adapter", CameraMode.SCOPE, "moon"))
        assertEquals("other mode's stored mount not trusted", Mount.SCOPE, MountRules.effective("tripod", CameraMode.SCOPE, null))
    }

    @Test fun currentMountAcrossASwitch() {
        assertEquals(Mount.SCOPE, MountRules.current(null, CameraMode.SCOPE))
        assertEquals(Mount.TRIPOD, MountRules.current("tripod", CameraMode.NO_SCOPE))
        assertEquals(Mount.SCOPE, MountRules.current("tripod", CameraMode.SCOPE))
        assertEquals("back again", Mount.TRIPOD, MountRules.current("tripod", CameraMode.NO_SCOPE))
    }

    @Test fun holdListCurrentMountFirst() {
        val all = listOf("Moon", "Mine A", "Birds and wildlife", "Mine B", "Pinned C")
        val ready = mapOf("Moon" to "moon", "Birds and wildlife" to "birds")
        val mounts = mapOf("Moon" to Mount.SCOPE, "Mine A" to Mount.ADAPTER, "Birds and wildlife" to Mount.SCOPE,
            "Mine B" to Mount.ADAPTER, "Pinned C" to Mount.SCOPE)
        val adapter = MountRules.presets(listOf("Pinned C"), listOf("Mine B", "Moon"), all, ready, mounts, Mount.ADAPTER)
        assertEquals(listOf("Mine B", "Pinned C", "Moon", "Birds and wildlife"), adapter.map { it.name })
        val scope = MountRules.presets(listOf("Pinned C"), listOf("Mine B", "Moon"), all, ready, mounts, Mount.SCOPE)
        assertEquals(listOf("Pinned C", "Moon", "Birds and wildlife", "Mine B"), scope.map { it.name })
        val many = (0 until 14).map { "N$it" }
        val mm = many.withIndex().associate { (i, n) -> n to if (i % 2 == 0) Mount.TRIPOD else Mount.HANDHELD }
        val list = MountRules.presets(emptyList(), many, many, emptyMap(), mm, Mount.HANDHELD)
        assertEquals(QuickSettings.PRESET_MAX, list.size)
        assertTrue(list.take(7).all { mm[it.name] == Mount.HANDHELD })
        assertEquals(Mount.TRIPOD, mm[list[7].name])
    }

    @Test fun migrationCounts() {
        val (out, c) = MountRules.migrated(listOf(
            MountRules.Entry(null, CameraMode.SCOPE, null), MountRules.Entry(null, CameraMode.NO_SCOPE, null),
            MountRules.Entry(null, CameraMode.NO_SCOPE, "nsAurora"), MountRules.Entry("adapter", CameraMode.SCOPE, null),
            MountRules.Entry(null, CameraMode.SCOPE, "moon")))
        assertEquals(listOf(Mount.SCOPE, Mount.HANDHELD, Mount.TRIPOD, Mount.ADAPTER, Mount.SCOPE), out)
        assertEquals(Triple(2, 2, 1), Triple(c.fromMode, c.fromReadyMade, c.kept))
        val line = MountLog.migration(c)
        assertTrue(line, line.contains("[MOUNT_MIGRATION] v1") && line.contains("tripod=1") && line.contains("2 from their mode"))
        assertEquals("mount: [MOUNT_SET] handheld -> tripod by=configuration ‹text 1› mode=noScope",
            MountLog.loaded("‹text 1›", Mount.TRIPOD, Mount.HANDHELD, CameraMode.NO_SCOPE))
    }

    @Test fun modelMigratesOnceAndKeepsEverythingElse() {
        val m = SetupsModel(configs = linkedMapOf("A" to scopeCfg, "B" to noScopeCfg, "Night (no scope)" to noScopeCfg),
            readyMade = mapOf("Night (no scope)" to "nsNight"))
        val (next, counts) = m.withMounts()!!
        assertEquals("scope", next.configs.getValue("A")[Mount.KEY])
        assertEquals("handheld", next.configs.getValue("B")[Mount.KEY])
        assertEquals("tripod", next.configs.getValue("Night (no scope)")[Mount.KEY])
        assertEquals(1, counts.fromReadyMade)
        assertEquals(listOf("A", "B", "Night (no scope)"), next.configs.keys.toList())
        assertNull("runs once", next.withMounts())
    }

    @Test fun saveRecordsTheCurrentMountAndSaveHereKeepsAFittingOne() {
        val s = CameraSettings(cameraMode = CameraMode.NO_SCOPE)
        val m = SetupsModel(mount = "tripod").saveNew("Mine", s)
        assertEquals("tripod", m.configs.getValue("Mine")[Mount.KEY])
        // Its own mount stays when it fits the mode it is saved in again.
        val edited = m.withConfigMount("Mine", Mount.HANDHELD)!!.copy(mount = "tripod")
        assertEquals("handheld", edited.saveHere("Mine", s).configs.getValue("Mine")[Mount.KEY])
        // Saved over in the other mode: the current mount of that mode.
        assertEquals("scope", edited.saveHere("Mine", s.copy(cameraMode = CameraMode.SCOPE)).configs.getValue("Mine")[Mount.KEY])
    }

    @Test fun editorRefusesTheOtherModesMountsAndPassesTheInUseOnesOn() {
        val m = SetupsModel(configs = linkedMapOf("A" to scopeCfg, "B" to noScopeCfg), configInUse = "A")
        assertNull(m.withConfigMount("A", Mount.TRIPOD))
        assertNull(m.withConfigMount("Missing", Mount.SCOPE))
        val a = m.withConfigMount("A", Mount.ADAPTER)!!
        assertEquals(Mount.ADAPTER, a.mountOf("A"))
        assertEquals("the configuration in use: current mount follows", "adapter", a.mount)
        val b = m.withConfigMount("B", Mount.TRIPOD)!!
        assertNull("not in use: current mount unchanged", b.mount)
    }

    @Test fun mountIsNeverAChangedSettingAndNeverReachesTheSettings() {
        val s = CameraSettings()
        val c = SetupsModel.configOf(s) + (Mount.KEY to "adapter")
        assertFalse(Mount.KEY in SetupsModel.changes(s, c))
        assertEquals(s, SetupsModel.apply(c, s))
    }

    @Test fun holdListUsesTheModelsCurrentMount() {
        val m = SetupsModel(configs = linkedMapOf("A" to scopeCfg + (Mount.KEY to "scope"), "B" to scopeCfg + (Mount.KEY to "adapter")),
            recent = listOf("A", "B"), mount = "adapter")
        assertEquals(listOf("B", "A"), m.presetList(CameraMode.SCOPE).map { it.name })
        assertEquals(listOf("A", "B"), m.copy(mount = null).presetList(CameraMode.SCOPE).map { it.name })
    }

    @Test fun jsonRoundTripAndOldFiles() {
        val m = SetupsModel(configs = linkedMapOf("A" to scopeCfg + (Mount.KEY to "adapter")), mount = "adapter", mountsTagged = true)
        val back = SetupsStore.parse(m.toJson())
        assertEquals("adapter", back.mount)
        assertTrue(back.mountsTagged)
        assertEquals(Mount.ADAPTER, back.mountOf("A"))
        val old = SetupsStore.parse(SetupsModel(configs = linkedMapOf("A" to scopeCfg)).toJson())
        assertNull(old.mount)
        assertFalse(old.mountsTagged)
        assertEquals(Mount.SCOPE, old.mountOf("A"))
    }
}
