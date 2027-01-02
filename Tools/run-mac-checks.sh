#!/bin/zsh
# File: Tools/run-mac-checks.sh
# Description: Every self-contained Mac check in one run (no phone, no simulator, no signing): the log tests, each
#              measurement check built from the app's own source files, and the two connector suites. Each check
#              is built with the source list from its own header, run, and reported PASS or FAIL; the run fails if
#              any check fails or does not build. Checks that need real photos or material (SetupRecordCheck,
#              LuckyStackPrototype, SharpnessMeasures) and the photo generator (MakeTestPhotos) are not run here.
#              Usage (from anywhere): zsh Tools/run-mac-checks.sh [name …]   e.g. "FocusPeakingCheck LogTests"
#              Results: one line per check, then a summary; build and run output in a temporary folder (printed).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-16)
# Created: 2026-12-16
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, scope aim): ScopeAimCheck; ReviewTopBarCheck
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): MoreCardSizingCheck
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-parity): CzechParity
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): ReadyMadeCheck
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote): MacRemoteCheck
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold): ReviewFilterCheck, HoldRulesCheck
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes): ThemesCheck; HoldRulesCheck covers the part-2 holds
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, themes-everywhere): FixedColourCheck (no fixed colours on the screens outside its allowlist)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 9): ShownRawValue
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker): DriftArrowCheck
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, send-feedback): FeedbackMailCheck
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode): MountingModeCheck (fails when a capture path does not consult mounting mode)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, presethold): QuickSettingsCheck covers the shutter hold's presets (needs ReadyMadeConfigurations.swift)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery): RemoteBatteryCheck (battery rings on the remote, E5)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 regression fixes): DeviceTestScripts (lib.sh mounting_left_on)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 Repeat idle): RedrawRateWatchCheck (Repeat sheet drawn only when its values change)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, batch fixes): MountingTouchCommands (the touch test accepts the remote's live-picture commands, still fails camera changes)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, batch fixes): RepeatGuard (UI sweeps turn Repeat off before the shutter)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 knob taps): SwitchRows (panel switches toggle on a tap anywhere on the row)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, cameracontrol): CameraControlCheck (Camera Control button rules, E15)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, lightremote): LightRemoteCheck (older phones as the remote, E6)
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession): OneSession (one XCTest session per device, automation warm-up; test-onesession.sh)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/batterypackage): BatteryPolicyCheck (location modes, live-picture rate, still scene, cool-down)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, test strip contents): TestStripLayoutCheck (the test strip's field inside its own window)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E18): SessionLogCheck (Review's session log CSV and summary)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16): TipsCheck (the "!" tips' rules)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis): LiveLumaCheck (shared grey copy from the Y plane against Core Image; focus read back)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, motiondrift): MotionTriggerCheck (Armed does not fire on drift, light ramps or noise; fires on an object entering while drifting)
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13): FlipModeCheck
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopemode): ScopeModeCheck (E23 Scope / No scope rules, migration, presets per mode, lens choice; source scan)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopefocusinfinity): ScopeModeCheck also builds ScopeFocusRule.swift (Scope focus at infinity)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/noscopequality): ScopeModeCheck also builds ScopeModeSettings.swift (each mode its own settings, No scope photo quality)
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, publisherlink): PublisherLinksCheck (the publisher page address, About's link, and every copy of the address the same)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui): ScopePitchCheck (No scope front/back tilt) and TransferReminderRuleCheck (when the Photos are saved on reminder shows)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures): FullScreenGestureCheck (full-screen drags for exposure and shutter speed)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopelevelcal): ScopePitchCheck also builds CaptureGeo.swift and its sources (the scope's elevation after the quick level calibration)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/fsdragfix): FullScreenGestureCheck also compiles ExposureResponseSummary.swift
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio): AspectRatioCheck (photo aspect ratio: crops, mask, Eyepiece square, save-time only) and AspectCropFileCheck (real HEIC/JPEG crops keep EXIF, GPS, the setup record)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger): LibPull (lib.sh's pull joins the always-on log's three parts; test-lib-pull.sh)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6): VolumeHoldCheck (volume-up hold to lock)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J4): MountPresetsCheck (mount in the presets: values, migration, current mount, hold list order, source scan)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J7): WhiteBalancePresetCheck (white-balance presets: kelvin table, read-back, old settings, gain clamping)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket): MeteringCheck (metering choice, Protect highlights' loop, bracket plans, zebra levels, Review's blinking mask, bracket record; source scan)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings): VideoSettingsCheck (video format choice, fallbacks, bitrate, heat advice, frame stepping)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres): RawRulesCheck (RAW kinds, plan per mode and zoom, storage guard, 48 MP sizes, log lines; source scan) and StackTIFFCheck (Stack's 16-bit TIFF round trip)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a7ae900e54c0ea5b5): ShutterDelayCheck (SHUTTER_TIMING line, press asks the camera at once,
#               Shutter sound rules)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40): PreRollCheck (video pre-roll ring, trim and a real segmented encode + export; sharpest frame before the press)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a): SlowShutterCheck (slow shutter with a smooth live view, Long exposure, Auto ISO, J3/J14)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures): MergeExposuresCheck (before/after pictures in merge-out)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14): FocusBracketCheck; MergeExposuresCheck builds BracketMerge.swift (halo gate, Merge bracket section)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb): MacroCheck (Macro where possible and the autofocus range limit, J16/J17)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8): LiveCompositeCheck (watch a long exposure build up) and StretchCheck (stretch for star stacks)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes): FrameRateExposureCheck (frame-rate change safe with a custom exposure; the 2026-12-31 crash); PutBackKeys (check-putback-keys.py)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289): SmartSuggestionsCheck (E29 smart suggestions: each rule, the rate limits, the chip texts at 320 pt in EN/CS)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 cpu report): MainThreadLoadCheck (camera readouts paced, main-thread line) and ResourceReports (test-resource-reports.py: CPU use reports labelled apart from crashes)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a206325089ad82cf3): PhoneHoldCheck (phone hold per mode, flat cutoff, hysteresis, remote
#               turn and taps, dark master turned to the hold, Stack size check, Auto aspect); checks building
#               DarkFrames.swift or CaptureGeo.swift also build PhoneHold.swift
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 iPad run fixes): PresetListFitCheck (preset list no taller than the room above the shutter) and
#               ControlsLogCheck (test-check-controls-logs.py: missing remote lines explained by the remote's own log)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-afcdf55e167454309, hot-phone crash): OffMainUICheck (on-screen messages and published
#               values set on the main thread only; fails on the build 12 Stack cool-down crash pattern) and
#               SetupFocusLockCheck (a focus lock loaded on a camera that cannot hold a lens position is said, not failed)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): PanelSizingCheck (hidden panel copies drawn only when the sizing key changes, label
#               widths cached; iOS CPU report 2027-01-01) and GateVerdicts (test-gate-verdicts.sh: found state never
#               overwritten by a part, backup markers not settings, BLOCKED-HEAT verdict for capture parts)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate3): ReadoutLagCheck (live readouts follow the camera at 5 a second; a frozen panel is
#               reported by the [READOUT_LAG] self-check)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): CameraOnly (test-camera-only.sh: no part touches the remote in a
#               camera-only run) and OffLimits (test-off-limits.sh: off-limits and operator devices refused before a claim)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a08f7c27d5a372940): FocusWarningCheck (out-of-focus edge-width measure on synthetic sharp
#               and blurred pictures, the warning's rules); SmartSuggestionsCheck covers No telescope seen;
#               (photo-save deadlock): PhotoNamingLockCheck (no lock held across UserDefaults/notifications; fails on the
#               build 12 freeze with a timeout; source scan of every lock region in DigiScope/)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 13 archive stamp): ArchiveStamp (Tools/Release/check-archive-stamp.sh --self-test: an archive
#               without JustScopeBuildDate/JustScopeRevision, with a -dirty revision or a broken signature fails)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 13 log privacy): PhotoNameLogs (check-photo-name-logs.py: photo names reach the log only with the
#               session as ‹session›); RawRulesCheck also builds PhotoNamePattern.swift
ROOT="${0:A:h:h}"
cd "$ROOT" || exit 2
OUT="$(mktemp -d /tmp/justscope-mac-checks-XXXXXX)"
mkdir -p "$OUT/geocheck-out" "$OUT/edge-out" "$OUT/merge-out"
D=DigiScope
# PictureFilter.swift needs EdgeProtection.swift (edge protection, merged 2026-12-16): every check below that
# compiles the picture filter lists both.
# name | sources besides the check's own folder (app files) | extra arguments for the run
CHECKS=(
  "AstroMeasurements/DriftArrowCheck|$D/DriftArrow.swift $D/ImageMotionMeter.swift|"
  "AstroMeasurements/FocusAidCheck|Tools/AstroMeasurements/SyntheticFocusImage.swift $D/FocusMeter.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/FrameAlignment.swift $D/EyepieceRing.swift|"
  "AstroMeasurements/FocusHelperCheck|Tools/AstroMeasurements/SyntheticFocusImage.swift $D/FocusHelper.swift $D/FocusMeter.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/FrameAlignment.swift $D/EyepieceRing.swift|"
  "AstroMeasurements/LuckyImagingCheck|$D/LuckyImaging.swift $D/LuckyRunner.swift $D/PhotoStacker.swift $D/FrameAlignment.swift $D/EyepieceRing.swift|"
  "AstroMeasurements/NightViewCheck|$D/BrightView.swift $D/DarkFrames.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/FrameAlignment.swift $D/EyepieceRing.swift $D/PhoneHold.swift|"
  "AstroMeasurements/StarStackCheck|$D/StarStack.swift $D/DarkFrames.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/FrameAlignment.swift $D/EyepieceRing.swift $D/PhoneHold.swift|"
  "AstroMeasurements/TrailsCheck|$D/StarTrails.swift $D/StarStack.swift $D/DarkFrames.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/FrameAlignment.swift $D/EyepieceRing.swift $D/PhoneHold.swift|"
  "EdgeProtectionCheck|$D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/PhotoTools.swift|$OUT/edge-out"
  "ReviewMeasurements/EditPipelineCheck|$D/Review/PhotoEditPipeline.swift $D/Review/ReviewRenderer.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/CaptureGeo.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|"
  "ReviewMeasurements/StretchCheck|$D/Review/StretchMath.swift $D/Review/StretchPipeline.swift $D/Review/PhotoEditPipeline.swift $D/Review/ReviewRenderer.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/CaptureGeo.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|"
  "ReviewMeasurements/ReviewRoutingCheck|$D/Review/ReviewRouting.swift|"
  "ReviewMeasurements/ReviewTopBarCheck|$D/Review/ReviewTopBarCheck.swift|"
  "ReviewMeasurements/ReviewSwipeCheck|$D/Review/ReviewSwipe.swift|"
  "ReviewMeasurements/SessionLogCheck|$D/Review/SessionLog.swift|"
  "PictureChecks/FrameRateWatchCheck|$D/PictureChecks.swift|"
  "PowerSaver/PowerSaverPolicyCheck|$D/PowerSaverPolicy.swift|"
  "ReviewMeasurements/ReviewFilterCheck|$D/Review/ReviewFilter.swift|"
  "PhotoNaming/PhotoNameCheck|$D/PhotoNamePattern.swift|"
  "PhotoNaming/PhotoNamingLockCheck|$D/PhotoNameCounter.swift $D/PhotoNamePattern.swift|$D"
  "Feedback/FeedbackMailCheck|$D/FeedbackMail.swift|"
  "PublisherLinks/PublisherLinksCheck|$D/PublisherLinks.swift|$ROOT"
  "PinchControls/PinchMappingCheck|$D/PinchMapping.swift|"
  "PinchControls/HoldRulesCheck|$D/PressAndHold.swift|"
  "FullScreenGestures/FullScreenGestureCheck|$D/FullScreenGestureRules.swift $D/ExposureResponseSummary.swift|$D"
  "SlowShutter/SlowShutterCheck|$D/SlowShutterRules.swift $D/FullScreenGestureRules.swift|$D"
  "LiveComposite/LiveCompositeCheck|$D/LiveCompositeRules.swift $D/LiveCompositeRender.swift $D/StarStack.swift $D/DarkFrames.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/FrameAlignment.swift $D/EyepieceRing.swift $D/PhoneHold.swift|"
  "Macro/MacroCheck|$D/MacroRules.swift $D/ScopeMode.swift $D/QuickSettings.swift $D/ReadyMadeConfigurations.swift $D/MountingMode.swift $D/ScopeFocusRule.swift $D/ScopeModeSettings.swift|$D"
  "QuickSettings/QuickSettingsCheck|$D/QuickSettings.swift $D/ReadyMadeConfigurations.swift|"
  "ReadyMade/ReadyMadeCheck|$D/ReadyMadeConfigurations.swift|"
  "Tips/TipsCheck|$D/Tips.swift $D/PictureChecks.swift|"
  "Themes/ThemesCheck|$D/Themes.swift|"
  "Themes/FixedColourCheck||$D"
  "EyepieceRing/EyepieceRingCheck|$D/EyepieceRing.swift|"
  "FlipMode/FlipModeCheck|$D/FlipMode.swift $D/EyepieceRing.swift|"
  "LiveAnalysis/LiveLumaCheck|$D/LiveLuma.swift $D/EyepieceRing.swift $D/ExposureAnalysis.swift $D/SceneMotionDetector.swift $D/FocusMeter.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/FrameAlignment.swift|"
  "LiveAnalysis/MotionTriggerCheck|$D/SceneMotionDetector.swift $D/LiveLuma.swift|"
  "WhiteBalance/WhiteBalanceGainCheck|$D/WhiteBalanceGainLimits.swift|"
  "WhiteBalance/WhiteBalancePresetCheck|$D/WhiteBalancePreset.swift $D/WhiteBalanceGainLimits.swift|"
  "MoreCard/MoreCardSizingCheck|$D/MoreCardSizing.swift|"
  "SmartSuggestions/SmartSuggestionsCheck|$D/SmartSuggestions.swift|$ROOT"
  "FocusWarning/FocusWarningCheck|$D/FocusWarning.swift|"
  "ScopeAim/ScopeAimCheck|$D/CaptureGeo.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|"
  "Pairing/PairingCryptoCheck|$D/PairingCrypto.swift|"
  "Pairing/PairingHandshakeCheck|$D/PairingHandshake.swift $D/PairingCrypto.swift|"
  "Pairing/PairGroupCheck|$D/PairGroup.swift|"
  "StabilizeMeasurements/CaptureGeoCheck|$D/CaptureGeo.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|$OUT/geocheck-out"
  "StabilizeMeasurements/FocusPeakingCheck|$D/FocusPeaking.swift|"
  "StabilizeMeasurements/FrameBurstCheck|$D/FrameBurst.swift $D/CaptureGeo.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/DiagnosticsText.swift $D/ImageMotionMeter.swift $D/PhoneHold.swift|"
  "StabilizeMeasurements/ImageMotionMeterCheck|$D/ImageMotionMeter.swift|"
  "MacTests/MacRemoteCheck|$D/MacRemoteRules.swift|"
  "MacTests/RemoteBatteryCheck|$D/RemoteBattery.swift $D/MacRemoteRules.swift|"
  "MountingMode/MountingModeCheck|$D/MountingMode.swift|$D"
  "ScopeMode/ScopeModeCheck|$D/ScopeMode.swift $D/QuickSettings.swift $D/ReadyMadeConfigurations.swift $D/MountingMode.swift $D/ScopeFocusRule.swift $D/ScopeModeSettings.swift|$D"
  "ScopeMode/ScopePitchCheck|$D/ScopePitch.swift $D/ScopeMode.swift $D/QuickSettings.swift $D/ReadyMadeConfigurations.swift $D/MountingMode.swift $D/ScopeFocusRule.swift $D/ScopeModeSettings.swift $D/CaptureGeo.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|$D"
  "PhotoTransfer/TransferReminderRuleCheck|$D/TransferReminderRule.swift|$D"
  "CameraControl/CameraControlCheck|$D/CameraControlMapping.swift|"
  "VolumeHold/VolumeHoldCheck|$D/VolumeHold.swift|$D"
  "LightRemote/LightRemoteCheck|$D/LightRemote.swift|"
  "BatteryPolicy/BatteryPolicyCheck|$D/BatteryPolicy.swift|"
  "PreRoll/PreRollCheck|$D/PreRoll.swift $D/VideoRecorder.swift $D/VideoSettings.swift|"
  "RedrawRate/RedrawRateWatchCheck|$D/RedrawRateWatch.swift|$D"
  "MainThreadLoad/MainThreadLoadCheck|$D/MainThreadLoad.swift|$D"
  "PanelSizing/PanelSizingCheck|$D/PanelSizing.swift $D/RedrawRateWatch.swift|$D"
  "ReadoutLag/ReadoutLagCheck|$D/ReadoutLag.swift $D/MainThreadLoad.swift|$D"
  "OffMainUI/OffMainUICheck|$D/OffMainUI.swift|$D"
  "Setups/SetupFocusLockCheck|$D/SetupFocusLock.swift|$D"
  "TestStrip/TestStripLayoutCheck|$D/TestStripLayout.swift|$ROOT"
  "VideoSettings/VideoSettingsCheck|$D/VideoSettings.swift|"
  "VideoSettings/FrameRateExposureCheck|$D/FrameRateExposure.swift|$D"
  "ReviewMeasurements/VideoFrameCheck|$D/Review/VideoFrameRecord.swift $D/VideoSettings.swift $D/Review/ReviewFilter.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/CaptureGeo.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|"
  "AspectRatio/AspectRatioCheck|$D/AspectRatio.swift|$D"
  "Metering/MeteringCheck|$D/Metering.swift $D/Bracketing.swift $D/EyepieceRing.swift $D/ExposureAnalysis.swift $D/LiveLuma.swift $D/Review/BlownBlink.swift $D/SetupRecord.swift $D/CaptureGeo.swift $D/PhotoNamePattern.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|$D"
  "RawCapture/RawRulesCheck|$D/RawAndResolution.swift $D/PhotoNamePattern.swift|$D"
  "RawCapture/StackTIFFCheck|$D/StackTIFF.swift|"
  "ShutterDelay/ShutterDelayCheck|$D/ShutterDelay.swift|$D"
  "AspectRatio/AspectCropFileCheck|$D/AspectRatio.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/CaptureGeo.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/ImageMotionMeter.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|"
  "MountPresets/MountPresetsCheck|$D/MountRules.swift $D/ScopeMode.swift $D/QuickSettings.swift $D/ReadyMadeConfigurations.swift|$D"
  "FocusBracket/FocusBracketCheck|$D/FocusBracket.swift $D/Bracketing.swift $D/SetupRecord.swift $D/CaptureGeo.swift $D/PhotoNamePattern.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|"
  "MergeExposures/MergeExposuresCheck|$D/BracketMerge.swift $D/Bracketing.swift $D/Review/ExposureMerge.swift $D/Review/ExposureFusion.swift $D/SetupRecord.swift $D/PhotoNamePattern.swift $D/CaptureGeo.swift $D/ImageMotionMeter.swift $D/PhotoTools.swift $D/PictureFilter.swift $D/HazeFilter.swift $D/EdgeProtection.swift $D/DiagnosticsText.swift $D/PhoneHold.swift|$OUT/merge-out"
  "PhoneHold/PhoneHoldCheck|$D/PhoneHold.swift $D/DarkFrames.swift $D/LuckyImaging.swift $D/PhotoStacker.swift $D/FrameAlignment.swift $D/EyepieceRing.swift $D/AspectRatio.swift|$D"
  "PresetHold/PresetListFitCheck|$D/PresetListFit.swift|$D"
)
WANT=("$@")
wanted() { [[ ${#WANT} -eq 0 || ${WANT[(Ie)$1]} -gt 0 ]]; }
pass=0; fail=0; failed=()
report() { # name ok detail
  if [[ $2 == 1 ]]; then echo "PASS $1"; pass=$((pass + 1)); else echo "FAIL $1: $3"; fail=$((fail + 1)); failed+=($1); fi
}
for entry in $CHECKS; do
  parts=("${(@s:|:)entry}"); dir=${parts[1]}; name=${dir:t}
  wanted $name || continue
  bin="$OUT/$name"
  if ! xcrun swiftc -O -o "$bin" Tools/$dir/*.swift ${=parts[2]} > "$OUT/$name-build.log" 2>&1; then
    report $name 0 "did not build ($OUT/$name-build.log)"; continue
  fi
  if "$bin" ${=parts[3]} > "$OUT/$name.log" 2>&1; then report $name 1; else report $name 0 "exit $? ($OUT/$name.log)"; fi
done
for suite in "LogTests|Tools/LogTests/run.sh" "LocalConnector|Tools/LocalConnector/test.sh" "MacConnector|Tools/MacConnector/test.sh" \
             "DeviceTestScripts|Tools/DeviceTests/test-mounting-left-on.sh" \
             "MountingTouchCommands|Tools/DeviceTests/test-mounting-touch-commands.sh" \
             "DeviceLocks|Tools/DeviceTests/test-device-locks.sh" \
             "LibPull|Tools/DeviceTests/test-lib-pull.sh" \
             "OneSession|Tools/DeviceTests/test-onesession.sh" \
             "GateVerdicts|Tools/DeviceTests/test-gate-verdicts.sh" \
             "CameraOnly|Tools/DeviceTests/test-camera-only.sh" \
             "OffLimits|Tools/DeviceTests/test-off-limits.sh"; do
  parts=("${(@s:|:)suite}"); wanted ${parts[1]} || continue
  if zsh ${parts[2]} > "$OUT/${parts[1]}.log" 2>&1; then report ${parts[1]} 1; else report ${parts[1]} 0 "exit $? ($OUT/${parts[1]}.log)"; fi
done
# ArchiveStamp: the archive check every export/upload must pass finds a missing build stamp (the build 12 archive
# shipped without JustScopeBuildDate/JustScopeRevision, 2027-01-01; Tools/Release/README.md).
if wanted ArchiveStamp; then
  if zsh Tools/Release/check-archive-stamp.sh --self-test > "$OUT/ArchiveStamp.log" 2>&1; then report ArchiveStamp 1
  else report ArchiveStamp 0 "$(grep -m1 FAIL "$OUT/ArchiveStamp.log") ($OUT/ArchiveStamp.log)"; fi
fi
# PhotoNameLogs: no log line carries a photo name with the typed session name; every photo name reaches the log through
# PhotoNamePattern.logText (build 13: [PHOTO_SAVED] and [PHOTO_ORIENTATION] logged the full name, 2027-01-01).
if wanted PhotoNameLogs; then
  if python3 -I Tools/PhotoNaming/check-photo-name-logs.py "$ROOT" > "$OUT/PhotoNameLogs.log" 2>&1; then report PhotoNameLogs 1
  else report PhotoNameLogs 0 "$(grep -m1 FAIL "$OUT/PhotoNameLogs.log") ($OUT/PhotoNameLogs.log)"; fi
fi
# AppName: the Mac menu bar shows the localized CFBundleName, which once said DigiScope (2026-12-17). Every
# language of both app names must read justScope.
if wanted AppName; then
  names=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["strings"]
print(" ".join(l["stringUnit"]["value"] for k in ("CFBundleName","CFBundleDisplayName") for l in d[k]["localizations"].values()))' DigiScope/InfoPlist.xcstrings 2>&1)
  if [[ -n $names && -z ${${names//justScope/}// /} ]]; then report AppName 1
  else report AppName 0 "app names are '$names', not all justScope (DigiScope/InfoPlist.xcstrings)"; fi
fi
# CzechParity: every text has reviewed Czech with the English placeholders and plural forms (operator 2026-12-25;
# Tools/Localization/check-czech.py, exceptions in Tools/Localization/czech-allowlist.txt).
if wanted CzechParity; then
  if python3 -I Tools/Localization/check-czech.py "$ROOT" > "$OUT/CzechParity.log" 2>&1; then report CzechParity 1
  else report CzechParity 0 "$(tail -1 "$OUT/CzechParity.log") ($OUT/CzechParity.log)"; sed -n '1,15p' "$OUT/CzechParity.log"; fi
fi
# RepeatGuard: the UI sweeps turn Repeat off before pressing the shutter by name, and ZoomShootScreen at its end and in
# tearDown (build 10 regression: Repeat left on by one failed step broke HumanMistakes; check-repeat-guard.py).
if wanted RepeatGuard; then
  if python3 -I Tools/DeviceTests/check-repeat-guard.py "$ROOT" > "$OUT/RepeatGuard.log" 2>&1; then report RepeatGuard 1
  else report RepeatGuard 0 "$(head -1 "$OUT/RepeatGuard.log") ($OUT/RepeatGuard.log)"; fi
fi
# PutBackKeys: every key a device script asks the app to put back (-diagPutBackKeys) is one the app accepts (build 13
# suggestions run 2026-12-31: three keys skipped silently, suggestionsTurnedOff left behind; check-putback-keys.py).
if wanted PutBackKeys; then
  if python3 -I Tools/DeviceTests/check-putback-keys.py "$ROOT" > "$OUT/PutBackKeys.log" 2>&1; then report PutBackKeys 1
  else report PutBackKeys 0 "$(grep -m1 FAIL "$OUT/PutBackKeys.log") ($OUT/PutBackKeys.log)"; fi
fi
# TestGuards: the device tests judge the app fairly (build 13 regression 2, 2026-12-31: layout matrix "inside:" containers,
# lens checks only with the focus locked, readback wait 10 s, Off shown before the same-instant presses; check-test-guards.py).
if wanted TestGuards; then
  if python3 -I Tools/DeviceTests/check-test-guards.py "$ROOT" > "$OUT/TestGuards.log" 2>&1; then report TestGuards 1
  else report TestGuards 0 "$(grep -m1 FAIL "$OUT/TestGuards.log") ($OUT/TestGuards.log)"; fi
fi
# LayoutCheckSettle: the device layout oracle compares only settled layouts and still fails a real picture change
# (build 10 run 12: the panel and More… state reach the log ~30 ms after the picture; test-check-layout-logs.py).
if wanted LayoutCheckSettle; then
  if python3 -I Tools/DeviceTests/test-check-layout-logs.py "$ROOT" > "$OUT/LayoutCheckSettle.log" 2>&1; then report LayoutCheckSettle 1
  else report LayoutCheckSettle 0 "$(tail -1 "$OUT/LayoutCheckSettle.log") ($OUT/LayoutCheckSettle.log)"; fi
fi
# ShutterLogCheck: the fast-shutter log oracle (build 13 night run 2026-12-31: pre-capture's fixed 5–18 frames called 43
# right ones a problem; R12's photos both taken with haze High; test-check-shutter-logs.py).
if wanted ShutterLogCheck; then
  if python3 -I Tools/DeviceTests/test-check-shutter-logs.py "$ROOT" > "$OUT/ShutterLogCheck.log" 2>&1; then report ShutterLogCheck 1
  else report ShutterLogCheck 0 "$(tail -1 "$OUT/ShutterLogCheck.log") ($OUT/ShutterLogCheck.log)"; fi
fi
# ResourceReports: iOS CPU use reports are told apart from crashes and summarized with where the CPU went (build 13
# regression 2, 2026-12-31: a cpu_resource report read as "1 new crash report"; test-resource-reports.py).
if wanted ResourceReports; then
  if python3 -I Tools/DeviceTests/test-resource-reports.py "$ROOT" > "$OUT/ResourceReports.log" 2>&1; then report ResourceReports 1
  else report ResourceReports 0 "$(grep -m1 FAIL "$OUT/ResourceReports.log") ($OUT/ResourceReports.log)"; fi
fi
# ControlsLogCheck: the two-phone log cross-check names why the remote has no lines for a step (iPad run 2026-12-31,
# ui-camera-FocusExposureColour: 14 bare "remote log has no …" lines while the remote app was in the background).
if wanted ControlsLogCheck; then
  if python3 -I Tools/DeviceTests/test-check-controls-logs.py "$ROOT" > "$OUT/ControlsLogCheck.log" 2>&1; then report ControlsLogCheck 1
  else report ControlsLogCheck 0 "$(grep -m1 FAIL "$OUT/ControlsLogCheck.log") ($OUT/ControlsLogCheck.log)"; fi
fi
# ShownText: every on-screen text is translatable (Tools/Localization/check-shown-text.py). It was run by hand only,
# so the build 10 Send feedback sheet reached feat/macremote with one text it flags (2026-12-26).
if wanted ShownText; then
  if python3 -I Tools/Localization/check-shown-text.py "$ROOT" > "$OUT/ShownText.log" 2>&1; then report ShownText 1
  else report ShownText 0 "$(tail -1 "$OUT/ShownText.log") ($OUT/ShownText.log)"; grep "NOT TRANSLATABLE" "$OUT/ShownText.log" | head -5; fi
fi
# ShownRawValue: a shown text must not put an enum's English rawValue inside a translated sentence (the Czech ⋯ menu
# read "Ukládat fotky na: Camera phone", 2026-12-26); use the enum's shownName instead.
if wanted ShownRawValue; then
  hits=$(grep -rnE '(String\(localized:|Text\() *"[^"]*\\\([^"]*\.rawValue' DigiScope --include='*.swift')
  if [[ -z $hits ]]; then report ShownRawValue 1
  else report ShownRawValue 0 "shown text uses .rawValue: ${hits%%$'\n'*}"; fi
fi
# SwitchRows: the control panel's switches turn on or off with a tap anywhere on the row, knob included (iOS 26 lost
# about one knob tap in three, build 10 run 2026-12-27): the panel applies the style and its drawn switch takes no touch.
if wanted SwitchRows; then
  if grep -q '\.toggleStyle(\.wholeRow)' DigiScope/ControlPanel.swift && grep -q 'allowsHitTesting(false)' DigiScope/WholeRowSwitch.swift \
     && grep -q 'accessibilityRepresentation' DigiScope/WholeRowSwitch.swift; then report SwitchRows 1
  else report SwitchRows 0 "ControlPanel.swift no longer applies .toggleStyle(.wholeRow), or WholeRowSwitch.swift lets the knob take touches"; fi
fi
echo "Mac checks: $pass passed, $fail failed${failed:+ (${failed[*]})}; output $OUT"
[[ $fail -eq 0 ]]
