# Record location, direction, elevation and outside temperature in photos and videos

**File:** Design/Capture-Location-And-Direction.md
**Description:** Assignment 2026-12-13-worker-d03fd7-02: what justScope records about where a photo or video was taken and which way the scope pointed, how each input is checked, where it is written, what was tested on simulators, and the physical checks still needed. Status: **built on `feat/capturelocation`; Mac and simulator tested; physical sensor checks pending (devices with the operator).**
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-13-worker-d03fd7-02)
**Created:** 2026-12-13
**Last Updated:** 2026-12-29
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, geofix): section 7, location updates and a photo's position accuracy (lead decision 2026-12-29). Earlier: (iphonescope lead-f11abb, scope aim): scope-aim calibration (section 1). Earlier: Claude Opus 5.5 (iphonescope worker-d03fd7): cached fix tied to the permission in force (lead review 14:22); check counts

## 1. What is recorded

| Item | Source on the camera phone | Checked before it is recorded | Left out when |
|---|---|---|---|
| Position (latitude, longitude, horizontal accuracy, fix time) | Core Location, foreground "while using" access with **Precise Location** | accuracy > 0 and ≤ 100 m (1000 m until 2026-12-29, section 7), coordinates valid, fix ≤ 10 min old (section 7 for the location settings), and **the permission in force now allows a precise position** | no permission, approximate location only, no fix yet, stale or vague fix |
| GPS altitude (above mean sea level, vertical accuracy) | Core Location `altitude` | vertical accuracy > 0 and ≤ 200 m | no valid vertical accuracy (e.g. the simulator) |
| Camera elevation (angle of the rear camera axis above the horizon) | device-motion attitude, gravity | sample ≤ 1 s old | no motion sample |
| Camera direction (compass bearing of the rear camera axis) | device-motion attitude in a north-referenced frame: true north with location access, magnetic north without | compass calibrated (high, medium or low); camera within 75° of level | uncalibrated compass; camera pointing nearly straight up or down |
| Outside air temperature, with source and time | **none approved** (extension point `OutsideTemperatureSource`) | has a source, −90…60 °C, ≤ 1 h old | always, until a source is approved |

- **GPS altitude is not the aim.** Altitude is where the phone is; elevation is where the scope points. They are separate fields.
- **The direction is the camera's, not the phone's travel.** It comes from the rear camera axis (−z of the phone) in the attitude frame. The phone's course and speed are never written (no `GPSTrack`, `GPSSpeed`, or `CLLocation.course`).
- **Temperature is never inferred.** The phone's battery or body temperature (thermal state) and white balance are not air temperature, and are not used. When an approved source exists, it implements `OutsideTemperatureSource.latest()`, and the reading is recorded with its source name and measurement time.
- **The scope's aim, after a calibration on this mounting (2026-12-25, port of Android `ScopeAim.kt`, main 21db009).**
  The phone can sit at an angle to the scope (an angled eyepiece: the phone camera looked 42.5° down while the scope was
  nearly level), so the camera's axis is not the scope's. Settings › Location › **Calibrate aim…**: *On a landmark*
  (the scope held on a landmark of known true bearing and angle above the horizon) or *Level* (the scope level; tilt
  only, the direction stays the camera's). The last second of attitudes (~30 samples) is used and refused if any lies
  more than 3° from the mean (the scope moved). The scope's axis is stored as a fixed vector in the phone's frame
  (v = Rᵀ·w, R the phone→world matrix in east/north/up, built from Core Motion's attitude), and each photo records
  R·v instead of the camera axis. Kept (UserDefaults `aimCalibration`) until **Clear aim calibration**, a new
  calibration, or the phone is handled (rotation over 1.5 rad/s, the eyepiece ring's limit: re-seated in the adapter);
  each is logged (`aim calibrated: …`, `aim calibration cleared (…)`, `aim calibration dropped: phone moved …`). With
  location access the attitude is true-north referenced and the map bearing is used as it is; without it the attitude
  is magnetic, the bearing is taken as magnetic and `aimCalibrationNorth` says so. A landmark needs the compass
  (Record location and direction on). The 75° rule for the direction and the 1 s age rule apply to the scope's axis.
  Fields added (as Android): `aimSource` (scope / phone camera), `aimCalibrationMethod`, `aimCalibrationTime`,
  `aimCalibrationBearingDeg`, `aimCalibrationElevationDeg`, `aimCalibrationNorth`, `aimCameraToScopeDeg`; the log says
  `scope aim (calibrated, landmark) 1.5° up` or `aim (phone camera, not calibrated) 42.5° down`. Maths checked on a Mac:
  `Tools/ScopeAim/ScopeAimCheck` (27 checks, Android's ScopeAimTest plus the Core Motion conversion).
- **Snapshot time:** camera photos when the camera is asked for each photo (Single, each Burst and Stack frame, RAW pairs, Repeat shots); live-picture photos (pre-capture, high-speed burst) at the press; videos at the start of recording; timelapses when the timelapse is made.

## 2. The switch

**Setups sheet › Location › "Record location and direction"**, separate from "Record setup in photos" (either can be on alone). **Off by default.** Turning it on (on either phone) asks iOS's location question **on the camera phone**, once; nothing asks at launch. A status line under the switch says what is happening ("Waiting for a position fix…", "Location not allowed…", "Approximate location only…", "Recording location, direction and elevation."). Location updates and the compass run only while the switch is on and the camera is running. Saved on its own key (`recordLocationInPhotos`), not in configurations, backed up and restored by the settings test.

Without location permission, the direction (magnetic) and the elevation are still recorded. The photo is always saved, whatever is missing.

**A fix never outlives the permission it was given under** (`GeoPositionCache`, lead review 2026-12-13 14:22). The cached fix and the permission are kept together under one lock. Any change of permission clears the fix: revoking access, switching to approximate location, or turning the switch off. While the permission in force does not allow a precise position, no fix is handed out and new fixes are refused, including late callbacks that arrive after a revocation. After access is given back, only a new fix is used. With **Precise Location** off, no position is recorded (the status line says so).

## 3. Where it is written

| Item | Photo file | Video file | Photos library item |
|---|---|---|---|
| Position | EXIF GPS `GPSLatitude/Ref`, `GPSLongitude/Ref`, `GPSHPositioningError`, `GPSDateStamp/TimeStamp` (UTC fix time) | QuickTime `com.apple.quicktime.location.ISO6709`, `…location.accuracy.horizontal` | `PHAssetCreationRequest.location` |
| GPS altitude | EXIF `GPSAltitude/Ref` | in the ISO 6709 string | in the item's location |
| Direction | EXIF `GPSImgDirection`, `GPSImgDirectionRef` (T or M) | QuickTime `com.apple.quicktime.direction.facing` | — |
| All of it, in detail | DigiScope XMP namespace (below) | `com.liborballaty.digiscope.<field>` keys | — |

DigiScope namespace fields (same namespace and schema version as the setup record, Design/Setup-Metadata-In-Photos.md §2a; only added fields): `gpsHorizontalAccuracyM`, `gpsFixTime`, `gpsAltitudeM`, `gpsVerticalAccuracyM`, `aimElevationDeg`, `aimHeadingDeg`, `aimHeadingReference` (true, magnetic), `aimHeadingCalibration`, `aimTime`, `outsideTemperatureC`, `outsideTemperatureSource`, `outsideTemperatureTime`.

**How the GPS gets into each file without re-encoding the camera's photo** (Mac probe, 2026-12-13): ImageIO's lossless rewrite (the setup record's stamping path) **does not write EXIF GPS into HEIC** when merging metadata, and for JPEG it rounds values and garbles the date. So EXIF GPS is written where each file is made:
- **Camera photos** (Single, Burst, Stack frames, Repeat): AVFoundation's photo customiser (`replacementMetadata`) adds the GPS dictionary to the camera's own metadata, so the image is not re-encoded.
- **RAW (DNG)**: kept exactly as the camera made it. The Photos item's location covers the RAW, and its processed partner carries the EXIF GPS.
- **Live-picture photos** (pre-capture, high-speed burst): the GPS goes in the HEIC properties when the frame is encoded.
- **Adjusted photos and Stacks**: `PhotoTools.encode` keeps the original's EXIF, including the GPS (the Stack's from its reference frame).
- The XMP detail is added by the existing one-place stamp (`CaptureStamp`, which `SetupRecord.stamped` now uses), and the stamp keeps the GPS, the other EXIF and the pixels.

## 4. Logs (no coordinates)

The always-on log records permission changes ("permission Location: was not asked, now while using"), start and stop of location updates, the first fix's accuracy, and for each capture what was recorded and why anything was left out, e.g. `location recorded (±5 m, no GPS altitude, coordinates not logged), aim 12.3° up, direction 232° true (high calibration), left out: temperature: no approved source`. **Coordinates are never logged.** The simulator check compares positions as a distance in metres.

## 5. Tests

| Check | What | Result (2026-12-13) |
|---|---|---|
| Mac: `Tools/StabilizeMeasurements/CaptureGeoCheck` | validation (stale, vague, invalid, no altitude accuracy, 80° up, uncalibrated, old attitude, temperature without source or out of range), camera-axis maths, EXIF GPS on HEIC/JPEG, live-frame HEIC, re-encode path, lossless stamp (setup + location, location only) keeping GPS, other EXIF and pixels, QuickTime location and direction, cached fix across permission changes (revoked, late callback, allowed again, approximate, switch off) | 108/108 PASS; with the old cache behaviour put back, 6 of them fail |
| Mac: `SetupRecordCheck` (existing) | setup record unchanged through the shared stamp | ALL PASS |
| Simulators: `Tools/DeviceTests/capture-location-simulators.sh` | per model: in-app `-diagGeoCheck` denied, no fix, fix (saved to Photos), each including the permission sequence on the device build; exiftool readback; Photos library item location (photo and video); UI tests `LocationSettingTests` (real permission question, status line, independence, relaunch, remote) + existing `SimulatorCompatibilityTests` | see the worker's status for the matrix result |

**What simulators cannot show** (no camera, no compass, no motion sensors, no vertical accuracy): the camera customiser on a real capture, the direction and elevation values, compass calibration, GPS altitude, RAW pairs, real Burst/Stack/video/Repeat captures, and accuracy near a metal scope or tripod.

## 6. Physical checks for the operator's return (one step at a time)

1. Install the candidate on the camera phone. In Setups, turn on **Record location and direction**. iOS asks once. Choose **Allow While Using App**.
2. Outdoors, wait for the status to say **Recording location, direction and elevation**.
3. Point the scope at a landmark with a known bearing (from a map), level, and take a **Single**. Then take one with the scope tilted up about 30°.
4. Take a **Single with RAW**, a **Burst**, a **Stack**, a short **Video**, a 3-shot **Repeat** with its timelapse, and a **pre-capture** and **high-speed burst** shot.
5. On the Mac, the worker reads each file: EXIF GPS, `GPSImgDirection` against the map bearing (expect within about 10° with a calibrated compass, worse near metal), `aimElevationDeg` against level/30°, GPS altitude against a map, the RAW's bytes unchanged, and the Photos item location.
6. Turn the switch off, take a Single: no location in the file.
7. In iPhone Settings, set justScope's location to **Never**, turn the switch on, take a Single: saved, no position, direction **magnetic**.
8. Set it back to **While Using the App** with **Precise Location** off, take a Single: no position (status says approximate). Turn Precise Location on again, wait for **Recording…**, take a Single: position recorded.

## 7. Location updates and a photo's position accuracy (battery package, decided 2026-12-29)

The battery package (plan E25 / E25b) reads location less often. Its setting, **Location updates**, has three choices: **When I move** (the default), **Once per session** and **Always precise**. Two defects were found on Android on 2026-12-29 (commit c0cdbb8, also on build 11). Both rules below are the same on iPhone and Android (`LocationPlan` in `BatteryPolicy.swift` and `BatteryPolicy.kt`).

**Defect 1: a stale cached fix.** With location turned on in **When I move**, Android asked for a fresh fix at start only when no position was cached at all. A cached fix from about two hours earlier counted, so no fresh fix was requested. The first photo then lost its position: the fresh fix at the shutter took 3.6 s, and the photo waits only 1.5 s.

- **Rule:** a cached fix older than 2 minutes (`SEED_MAX_AGE_MS`, the iPhone's `seedMaxAge`) or worse than 50 m does not stand in for a fresh one. Android asks for a precise fix at start unless the cached one passes. The iPhone already asked for a precise fix at the start of every session.
- Outside **Always precise**, Android also no longer keeps a last-known fix over 2 minutes old; the iPhone already refused these.
- **Once per session** keeps only its own session's fix for 6 hours. Any fix from before the session gets the normal 10 minutes. Before this, Android could write a last-known fix that was 2 hours old.
- **The status says "Recording location…" only when a photo taken now would carry the cached fix**: at most 100 m, and young enough for the setting (`usableNow` / `fixUsableNow`). It is re-checked every minute on Android and every 5 s on the iPhone, and each change is logged (`location.status`, or `location status:` on the iPhone).

**Defect 2: the photo accuracy rule.** In **When I move**, a photo kept only fixes accurate to 50 m. The emulator's ±100 m fix was logged as "location recorded (±100 m)" and then left out of the photo.

- **Lead's decision:**
  - Prefer a fix of **50 m or better**.
  - If none arrives within the photo's wait (1.5 s after the press), write the **best fix made within a minute of the press, up to 100 m**, with its accuracy in the photo (EXIF `GPSHPositioningError`).
  - **Worse than 100 m is left out in every mode** (`CaptureGeo` maximum horizontal accuracy, lowered from 1000 m). An iPhone field log had shown a ±349 m fix being written.
- **Order** (`decideShotFix`):
  1. a 50 m fix made in the window (this one ends the wait early);
  2. the press fix, if it is good for a photo (at most 60 s old and 50 m), or one the phone has not moved away from;
  3. the better of the press fix and the best fix seen during the wait, if it is 100 m or better;
  4. otherwise nothing, with the reason.
- **The logs say what was written.**
  - Each photo's line (`location.shot_fix` on Android, `location for a shot:` on the iPhone) is worked out from the position actually returned. It reads "location recorded: …" with the accuracy, or "location not recorded: best fix ±349 m worse than the 100 m limit" (or "last fix 61 s old …", or "no fix").
  - On Android, `location.written` gives the full record that went into each photo. A press that is still waiting logs `atPress`, not `recorded`.
- **Battery cost:** at most one extra precise single fix each time the camera starts with a stale cache (Android `getCurrentLocation`, high accuracy, capped at 30 s). Nothing changes while the camera runs, and no wait gets longer.
- **Tests:**
  - Android: `ShotLocationPolicyTest` (stale cache, 50 m preferred, 100 m only on timeout with the accuracy in EXIF, over 100 m dropped, truthful logs, status).
  - iPhone: `BatteryPolicyCheck` (the same cases) and `CaptureGeoCheck` (the 100 m limit).
  - Emulator: the location check reads `location.written` and checks that `location.shot_fix` agrees.

## 8. Risks

- The rotation-matrix convention (camera axis from the third row) is verified on the Mac by construction, **not yet against a real compass**. Step 3 above is the test. If the bearing comes out mirrored or 180° off, the fix is one line in `CaptureGeo.cameraAxis`.
- A metal scope, tripod or adapter disturbs the magnetometer. The calibration level is recorded, but a "high" calibration can still be biased by a nearby fixed magnetic field.
- The customiser path is Apple's documented route but is untested on iOS 26 devices here. If it fails, the photo still saves (without EXIF GPS, but with the Photos item location), and the log shows it.
- Sharing: once on, every photo carries its place. The switch's footer says so.
