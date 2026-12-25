// File: android/app/src/main/java/com/searchingfool/justscope/RepeatRun.kt
// Description: Repeat (interval shooting, counterpart of the iPhone app's RepeatRun.swift): takes a series in the
//              current mode at a regular interval, for a nest, a feeder, changing light or the Moon rising.
//              RepeatPlan holds the settings (every 1 s – 60 min; stop after a number of photos and/or a length
//              of time, at least one always on so a series cannot run forever; stop at a battery level; make a
//              timelapse at 10/15/30 photos a second). decide() says, at any moment, whether to shoot now, wait,
//              or stop and why. Shots are planned on a fixed grid from the start (start + k x interval); a shot
//              that runs long makes the next one follow as soon as it can. Pure Kotlin, unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

data class RepeatPlan(
    val everySeconds: Int = 10,
    /** Stop after this many photos (0 = no count limit). */
    val stopAfterShots: Int = 30,
    /** Stop after this many minutes (0 = no time limit). */
    val stopAfterMinutes: Int = 0,
    /** Stop when the battery falls to this percentage (0 = off). */
    val stopAtBattery: Int = 0,
    val timelapse: Boolean = false,
    val timelapseFps: Int = 15,
    /** Star trails (iPhone StarTrails.swift): the series is also lightened into one photo; the timelapse shows it grow. */
    val trails: Boolean = false,
) {
    /** At least one stop condition is always on. */
    fun normalised(): RepeatPlan {
        val p = copy(everySeconds = everySeconds.coerceIn(1, 3600), stopAfterShots = stopAfterShots.coerceIn(0, 9999),
            stopAfterMinutes = stopAfterMinutes.coerceIn(0, 24 * 60),
            stopAtBattery = if (stopAtBattery in BATTERY_CHOICES) stopAtBattery else 0,
            timelapseFps = if (timelapseFps in FPS_CHOICES) timelapseFps else 15)
        return if (p.stopAfterShots == 0 && p.stopAfterMinutes == 0) p.copy(stopAfterShots = 30) else p
    }

    companion object {
        val EVERY_CHOICES = listOf(1, 2, 5, 10, 30, 60, 300, 900)
        val BATTERY_CHOICES = listOf(0, 10, 20, 30, 50)
        val FPS_CHOICES = listOf(10, 15, 30)
        /** The iPhone's ranges (RepeatRun.swift): custom interval, photo count, minutes. */
        val EVERY_RANGE = 1..3600
        val COUNT_RANGE = 2..9999
        val MINUTES_RANGE = 1..600

        /** Custom interval steps, as the iPhone: 1 s below 1 min, 10 s below 10 min, then 1 min. */
        fun step(seconds: Int, up: Boolean): Int {
            val size = if (seconds < 60 || (!up && seconds == 60)) 1 else if (seconds < 600 || (!up && seconds == 600)) 10 else 60
            return (if (up) seconds + size else seconds - size).coerceIn(EVERY_RANGE)
        }

        /** Photo count steps: 1, or 10 from 100 (iPhone Stepper). */
        fun countStep(n: Int, up: Boolean): Int = (if (up) n + (if (n >= 100) 10 else 1) else n - (if (n > 100) 10 else 1)).coerceIn(COUNT_RANGE)

        /** Minutes steps: 1, or 10 from 60 (iPhone Stepper). */
        fun minutesStep(n: Int, up: Boolean): Int = (if (up) n + (if (n >= 60) 10 else 1) else n - (if (n > 60) 10 else 1)).coerceIn(MINUTES_RANGE)

        /** "45 s", "1 min", "2 min 30 s", "1 h 5 min" (iPhone RepeatSettings.duration). */
        fun durationText(seconds: Int): String {
            val h = seconds / 3600; val m = (seconds % 3600) / 60; val s = seconds % 60
            return when {
                h > 0 -> if (m > 0) "$h h $m min" else "$h h"
                m > 0 -> if (s > 0) "$m min $s s" else "$m min"
                else -> "$s s"
            }
        }
    }
}

enum class RepeatStop { SHOTS, TIME, BATTERY, USER, INTERRUPTED }

sealed class RepeatStep {
    object ShootNow : RepeatStep()
    data class Wait(val millis: Long) : RepeatStep()
    data class Stop(val reason: RepeatStop) : RepeatStep()
}

object RepeatRules {
    /**
     * What to do at [nowMs], for a run started at [startMs] that has taken [taken] shots, with the camera phone's
     * battery at [batteryPct] (−1 if unknown) and whether a shot is still in progress ([busy]).
     */
    fun decide(plan: RepeatPlan, startMs: Long, nowMs: Long, taken: Int, batteryPct: Int, busy: Boolean): RepeatStep {
        val p = plan.normalised()
        if (p.stopAfterShots > 0 && taken >= p.stopAfterShots) return RepeatStep.Stop(RepeatStop.SHOTS)
        if (p.stopAfterMinutes > 0 && nowMs - startMs >= p.stopAfterMinutes * 60_000L) return RepeatStep.Stop(RepeatStop.TIME)
        if (p.stopAtBattery > 0 && batteryPct in 0..p.stopAtBattery) return RepeatStep.Stop(RepeatStop.BATTERY)
        val due = startMs + taken * p.everySeconds * 1000L
        if (busy) return RepeatStep.Wait(200)
        return if (nowMs >= due) RepeatStep.ShootNow else RepeatStep.Wait(due - nowMs)
    }

    /** Seconds until the next shot, for the status line. */
    fun secondsToNext(plan: RepeatPlan, startMs: Long, nowMs: Long, taken: Int): Long =
        maxOf(0L, (startMs + taken * plan.normalised().everySeconds * 1000L - nowMs + 999) / 1000)
}
