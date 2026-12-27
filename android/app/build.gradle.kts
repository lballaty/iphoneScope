// File: android/app/build.gradle.kts
// Description: Build for the justScope Android camera app. Native Kotlin, Camera2 for full manual
//              control (focus distance, ISO, shutter, white-balance lock), Jetpack Compose for the UI.
//              minSdk 30 (Android 11) because the app relies on CONTROL_ZOOM_RATIO; every supported
//              Google Pixel runs Android 11 or later.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               android040): 0.4.0 (versionCode 400) for the GitHub tester APK on branch release/android040; the
//               Google Play line (release/build11, feat/playaab) stays 1.0.0 (10000), above it

import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.searchingfool.justscope"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.searchingfool.justscope"
        minSdk = 30
        targetSdk = 36
        // versionCode = major × 10000 + minor × 100 + patch (1.0.0 → 10000). Google Play and the GitHub APKs share one
        // number line: every earlier GitHub APK (0.3.0 was 4) is lower, and later builds from either place stay in order.
        versionCode = 400
        versionName = "0.4.0"
        // Exact source revision for About and the log (as the iPhone's stamp-build.sh); "unknown" without git.
        buildConfigField("String", "GIT_REVISION", "\"${gitRevision()}\"")
    }

    // Tester builds are signed with one permanent key, so every new version installs over the previous one.
    // The key and its passwords live outside the repo (~/.android/justscope-signing.properties); without that file
    // the release build is left unsigned and cannot be installed.
    val signingFile = File(System.getProperty("user.home"), ".android/justscope-signing.properties")
    signingConfigs {
        if (signingFile.exists()) {
            create("release") {
                val p = Properties().apply { signingFile.inputStream().use { load(it) } }
                storeFile = File(p.getProperty("storeFile"))
                storePassword = p.getProperty("storePassword")
                keyAlias = p.getProperty("keyAlias")
                keyPassword = p.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (signingFile.exists()) signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    testOptions {
        unitTests.isReturnDefaultValues = true
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(composeBom)
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.exifinterface:exifinterface:1.3.7")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    // QR code of the address on the "Remote from a computer" sheet (encoder only; Apache 2.0, no Android parts).
    implementation("com.google.zxing:core:3.5.3")
    // Review's Info map (the iPhone uses MapKit): OpenStreetMap tiles, Apache 2.0, no API key (ReviewMap.kt).
    implementation("org.osmdroid:osmdroid-android:6.1.20")

    testImplementation("junit:junit:4.13.2")
    // Real org.json for unit tests (Android's copy is a stub off-device): camera profiles are parsed with it.
    testImplementation("org.json:json:20240303")
}

/**
 * `git rev-parse --short=12 HEAD`, with "-dirty" when the source has uncommitted changes (as the iPhone's About).
 * Never fails the build: without git or outside a checkout it returns "unknown" and says so in the build output.
 */
fun gitRevision(): String = try {
    fun git(vararg args: String): Pair<Int, String> {
        val p = ProcessBuilder(listOf("git", "-C", rootDir.path) + args).redirectErrorStream(true).start()
        val out = p.inputStream.bufferedReader().readText().trim()
        return p.waitFor() to out
    }
    val (code, head) = git("rev-parse", "--short=12", "HEAD")
    if (code != 0 || head.isEmpty()) throw IllegalStateException(head.ifEmpty { "git exit $code" })
    val (statusCode, status) = git("status", "--porcelain", "--untracked-files=normal")
    if (statusCode == 0 && status.isNotEmpty()) "$head-dirty" else head
} catch (e: Exception) {
    logger.warn("justScope: build revision unknown (${e.message}); About will show \"unknown\"")
    "unknown"
}
