// File: android/app/src/test/java/com/searchingfool/justscope/KeptLogsTest.kt
// Description: Kept problem logs (KeptLogs.kt, feat/loglonger; operator 2026-12-30: "the logs don't get overwritten till
//              they're sent or user says go ahead and delete them"), on real files in a temporary folder: a snapshot copies
//              the previous and live parts with its reasons, lines go into it for 10 min, anomalies in that window join
//              it (window at most 30 min from the start), rotation leaves kept/ alone, at the cap no new snapshot is made
//              and nothing is deleted (said once), and deleteAll deletes nothing without the user's confirmation.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class KeptLogsTest {
    @get:Rule val tmp = TemporaryFolder()
    private val t0 = 1_798_000_000_000L

    private fun diagnostics(): File = tmp.newFolder().also {
        File(it, "app-log.2.jsonl").writeText("oldest\n")
        File(it, "app-log.1.jsonl").writeText("previous\n")
        File(it, "app-log.jsonl").writeText("live\n")
    }

    @Test fun snapshotCopiesPreviousAndLiveAndKeepsTheAftermath() {
        val d = diagnostics()
        val k = KeptLogs(d)
        val o = k.anomaly("battery-fast", "the battery fell fast", "75 % to 65 %", t0)
        assertTrue(o is KeptLogs.Outcome.Created)
        val snap = KeptLogs.snapshots(d).single()
        assertEquals(listOf("app-log.1.jsonl", "app-log.jsonl", "reasons.txt"), snap.list()!!.sorted())
        assertTrue(snap.name.endsWith("-battery-fast"))
        assertTrue(File(snap, "reasons.txt").readText().contains("battery-fast: the battery fell fast – 75 % to 65 %"))
        k.lineWritten("after 1", t0 + 1000)
        k.lineWritten("after 2", t0 + 599_000)
        val closed = k.lineWritten("after window", t0 + 600_000)
        assertEquals(snap.name, closed!!.first)
        assertEquals(listOf("after 1", "after 2"), File(snap, KeptLogs.AFTER).readLines())
        // Rotation never touches kept/.
        LogRotation.rotate(d); LogRotation.rotate(d); LogRotation.rotate(d)
        assertEquals(1, KeptLogs.snapshots(d).size)
    }

    @Test fun anomaliesInTheWindowJoinOneSnapshot() {
        val d = diagnostics()
        val k = KeptLogs(d)
        k.anomaly("error", "an error line", "e1", t0)
        assertTrue(k.anomaly("self-check", "a self-check failed", "s1", t0 + 300_000) is KeptLogs.Outcome.Joined)
        // Each join extends the window to 10 min after it, at most 30 min from the start.
        assertTrue(k.anomaly("error", "an error line", "e2", t0 + 850_000) is KeptLogs.Outcome.Joined)
        assertTrue(k.anomaly("error", "an error line", "e3", t0 + 1_400_000) is KeptLogs.Outcome.Joined)
        assertEquals(1, KeptLogs.snapshots(d).size)
        assertEquals(4, File(KeptLogs.snapshots(d).single(), "reasons.txt").readLines().size)
        assertTrue("past 30 min: a new snapshot", k.anomaly("error", "an error line", "e4", t0 + 1_800_000) is KeptLogs.Outcome.Created)
        assertEquals(2, KeptLogs.snapshots(d).size)
    }

    @Test fun atTheCapNothingNewAndNothingDeleted() {
        val d = diagnostics()
        val k = KeptLogs(d, cap = 20)
        assertTrue(k.anomaly("error", "an error line", "e1", t0) is KeptLogs.Outcome.Created)
        val first = k.anomaly("error", "an error line", "e2", t0 + 700_000)
        assertEquals(KeptLogs.Outcome.AtCap(true, KeptLogs.totalBytes(d)), first)
        val second = k.anomaly("error", "an error line", "e3", t0 + 1_400_000)
        assertTrue(second is KeptLogs.Outcome.AtCap && !second.firstTime)
        assertEquals("the old snapshot is still there", 1, KeptLogs.snapshots(d).size)
    }

    @Test fun deleteOnlyWithTheUsersYes() {
        val d = diagnostics()
        val k = KeptLogs(d)
        k.anomaly("error", "an error line", "e1", t0)
        k.anomaly("crash", "x", "y", t0 + 700_000)
        assertEquals(2, KeptLogs.snapshots(d).size)
        assertEquals(0 to 0L, k.deleteAll(null))
        assertEquals(2, KeptLogs.snapshots(d).size)
        val (count, bytes) = k.deleteAll(KeptLogs.Confirmation.userSaidDelete())
        assertEquals(2, count)
        assertTrue(bytes > 0)
        assertTrue(KeptLogs.snapshots(d).isEmpty())
        // The log parts themselves are untouched.
        assertEquals("live\n", File(d, "app-log.jsonl").readText())
    }
}
