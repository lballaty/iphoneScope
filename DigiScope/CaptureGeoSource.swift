//
// File: DigiScope/CaptureGeoSource.swift
// Description: The camera phone's live inputs for CaptureGeo: Core Location (foreground "while using" access,
//              asked for only when the user turns "Record location and direction" on) and the camera's aim from
//              MotionMonitor. snapshot() is called when each shot is taken (any queue) and returns only validated
//              parts; nil when the setting is off. Location runs only while the setting is on and the camera
//              runs. Outside temperature: no source is approved, so OutsideTemperatureSource.none gives nothing
//              (the extension point). Changes of permission and of what is recorded are logged, never coordinates.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-13-worker-d03fd7-02)
// Created: 2026-12-13
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): the fix is held in GeoPositionCache, tied to the permission
//              in force: revoking access or switching to approximate clears it, late callbacks are refused (lead review 14:22)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, scope aim): scope-aim
//              calibration (calibrateAim, clear, restore, dropped when the phone is handled), port of Android's GeoSource
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/batterypackage): location modes (LocationPlan): When I move (default), Once per session, Always precise
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              battery review fixes): stale seed fixes refused, a photo's position bound to its press (shotGeo/resolve),
//              stationary fix kept, session generations, late callbacks dropped, positions cleared on a mode change
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopemode): the scope-aim calibration is not used in No scope (useAimCalibration, E23)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              geofix): a photo prefers a 50 m fix, else the best up to 100 m at the end of its wait, else none
//              (LocationPlan.decideShotFix, the same as Android), and the log says what is written; the status says
//              recording only when a photo would carry the cached fix (hasUsableFix, logged on change); no wait for a
//              fresh fix when a precise position is not allowed
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopelevelcal): the calibration keeps its spread of readings (lastCalibrationSpreadDeg) and logs it
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import CoreLocation
import Foundation

/// An authorised outside-air-temperature source (extension point). None is approved: a future one (a
/// weather service the operator approves, a paired outdoor sensor) returns its latest reading with its
/// source and time. Never the phone's battery or body temperature, never white balance.
protocol OutsideTemperatureSource: AnyObject {
    /// Latest reading (any thread), nil if none.
    func latest() -> CaptureGeo.AirTemperature?
    var name: String { get }
}

final class CaptureGeoSource: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let motion: MotionMonitor
    private let lock = NSLock()
    // Guarded by lock (read from the capture queues).
    private var enabledLocked = false
    private var statusLocked: CLAuthorizationStatus
    /// Copies of the main-thread session state for snapshot() and the photo binding on any queue (review 2026-12-27).
    private var modeLocked = LocationMode.standard
    private var sessionStartLocked = Date()
    /// Since when location updates have run without a gap (nil: not running): a "When I move" fix made after this and
    /// not replaced is where the phone still is (it has moved less than the filter).
    private var trackingSinceLocked: Date?
    /// Moves on with each start, stop, mode change and opt-out; logged, and a late callback after a stop is dropped.
    private var generationLocked = 0
    /// The fix, handed out only while the permission in force allows a precise position (own lock).
    let positions: GeoPositionCache
    /// Main only.
    private var cameraRunning = false
    private var updating = false
    private var lastLoggedSummary = ""
    /// The approved outside temperature source; nil: none approved (2026-12-13).
    var temperatureSource: OutsideTemperatureSource?
    /// Called on main when what the setting can record changes (permission, a first fix), for the Setups sheet.
    var onChange: (() -> Void)?
    /// How the position is kept (battery package 2026-12-27, LocationPlan): When I move (default), Once per session,
    /// Always precise. Main.
    private(set) var mode = LocationMode.from(UserDefaults.standard.string(forKey: LocationMode.settingKey))
    /// This location session (camera start or the setting turned on): when it started, the best accuracy so far, and
    /// until when a photo or a touch asked for the best fix. Main.
    private var sessionStart = Date()
    private var bestAccuracyM: Double?
    private var boostUntil: Date?
    private var applied: LocationPlan?
    private var wantedBefore = false
    private var planTimer: Timer?
    /// Whether the status last said recording (main), so a change is logged and shown once.
    private var lastUsable = false

    init(motion: MotionMonitor) {
        self.motion = motion
        statusLocked = manager.authorizationStatus
        positions = GeoPositionCache(permission: Self.permission(manager.authorizationStatus, manager.accuracyAuthorization))
        super.init()
        modeLocked = mode
        manager.delegate = self
        // Accuracy and distance filter follow the location mode (LocationPlan, applied in update()).
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = LocationPlan.preciseDistanceM
        manager.activityType = .other
        manager.pausesLocationUpdatesAutomatically = false
        // The phone handled (re-seated in the adapter): the scope's axis in the phone's frame is no longer known.
        motion.onCalibrationDropped = { [weak self] rotation in
            UserDefaults.standard.removeObject(forKey: AimCalibration.settingKey)
            CaptureDiagnostics.mark(String(format: "aim calibration dropped: phone moved %.1f rad/s (over %.1f, re-seated?); the phone camera's aim is recorded until calibrated again",
                                           rotation, MotionMonitor.reseatRotation), level: .warning)
            self?.onChange?()
        }
    }

    var isEnabled: Bool { lock.lock(); defer { lock.unlock() }; return enabledLocked }
    var authorization: CLAuthorizationStatus { lock.lock(); defer { lock.unlock() }; return statusLocked }

    /// Turns the setting on or off (main). `ask`: the user turned it on now, so iOS may show its permission
    /// question (only if never asked). At launch the saved setting is applied without asking.
    func setEnabled(_ on: Bool, ask: Bool) {
        lock.lock(); enabledLocked = on; generationLocked += 1; lock.unlock()
        if !on { positions.clear() }
        if on, ask, manager.authorizationStatus == .notDetermined {
            CaptureDiagnostics.mark("location: asking for permission (while using the app)")
            manager.requestWhenInUseAuthorization()
        }
        update()
    }

    /// The camera started or stopped (main): location only runs while the camera does.
    func setCameraRunning(_ running: Bool) {
        cameraRunning = running
        update()
    }

    private var authorised: Bool {
        let s = manager.authorizationStatus
        return s == .authorizedWhenInUse || s == .authorizedAlways
    }

    /// Starts or stops location and the compass-referenced attitude to match the setting (main).
    private func update() {
        let on = isEnabled && cameraRunning
        // (Location Services off shows as "denied"; locationServicesEnabled() would block the main thread.)
        let wanted = on && authorised
        let now = Date()
        if wanted && !wantedBefore {
            // A new location session: the camera started, the setting was turned on or the mode changed.
            sessionStart = now
            bestAccuracyM = nil
            boostUntil = nil
            lock.lock(); sessionStartLocked = now; generationLocked += 1; let g = generationLocked; lock.unlock()
            CaptureDiagnostics.mark("location: session \(g) started (\(mode.logName))")
        }
        wantedBefore = wanted
        let plan = LocationPlan.plan(mode: mode, wanted: wanted, now: now, startedAt: sessionStart,
                                     bestAccuracyM: bestAccuracyM, boostUntil: boostUntil)
        if plan != applied {
            applied = plan
            manager.desiredAccuracy = plan.accuracyM == 0 ? kCLLocationAccuracyBest : plan.accuracyM
            manager.distanceFilter = plan.distanceFilterM == 0 ? kCLDistanceFilterNone : plan.distanceFilterM
            CaptureDiagnostics.mark("location (\(mode.logName)): \(plan.logText)\(bestAccuracyM.map { String(format: ", best fix ±%.0f m", $0) } ?? "")")
        }
        if plan.run != updating {
            updating = plan.run
            lock.lock()
            trackingSinceLocked = plan.run ? now : nil
            if !plan.run { generationLocked += 1 }
            lock.unlock()
            if plan.run { manager.startUpdatingLocation() } else { manager.stopUpdatingLocation() }
            CaptureDiagnostics.mark("location updates \(plan.run ? "started" : wanted ? "stopped (\(mode.logName): fix kept)" : "stopped")")
        }
        // Re-checked every 5 s while wanted (a timeout, the end of a photo's precise spell).
        if wanted, planTimer == nil {
            planTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.update() }
        } else if !wanted {
            planTimer?.invalidate()
            planTimer = nil
        }
        // True north needs location access (Core Motion works out the declination from a position itself); it keeps working
        // after these updates stop in Once per session. Without access the direction is magnetic (logged as such).
        let frame = motion.setReference(on ? (authorised ? .trueNorth : .magneticNorth) : .none)
        // The status follows whether a photo would carry the fix (re-read every 5 s while wanted): logged and shown on change.
        let usable = wanted && hasUsableFix
        if usable != lastUsable {
            lastUsable = usable
            let p = positions.current().position
            CaptureDiagnostics.mark("location status: \(usable ? "recording" : "no usable fix")\(p.map { String(format: " (cached fix %.0f s old, ±%.0f m)", now.timeIntervalSince($0.time), $0.horizontalAccuracyM) } ?? "")")
            onChange?()
        }
        let summary = "setting \(isEnabled ? "on" : "off"), camera \(cameraRunning ? "running" : "stopped"), permission \(Self.name(manager.authorizationStatus))\(manager.accuracyAuthorization == .reducedAccuracy ? " (approximate)" : ""), direction \(frame)"
        if summary != lastLoggedSummary {
            lastLoggedSummary = summary
            CaptureDiagnostics.mark("location and direction: \(summary)")
        }
    }

    /// The location mode chosen (main): stored, logged, and a fresh session so a newly chosen Once per session gets its fix.
    func setMode(_ new: LocationMode, from source: String) {
        guard new != mode else { return }
        CaptureDiagnostics.mark("location mode: \(mode.logName) -> \(new.logName), from the \(source)")
        mode = new
        UserDefaults.standard.set(new.rawValue, forKey: LocationMode.settingKey)
        // A fresh session (review 2026-12-27): the old mode's fix is not carried over (it could be a coarse one that the
        // new mode would keep for the whole session), and its late callbacks are dropped.
        lock.lock(); modeLocked = new; generationLocked += 1; lock.unlock()
        positions.clear()
        wantedBefore = false
        update()
    }

    /// A photo is about to be taken, or the person is using the phone or the remote (main): When I move asks for the best
    /// fix for 15 s, so the position is fresh around the photos without keeping GPS precise all the time.
    /// `force`: a press without a fix good for a photo (shotGeo) renews the precise spell even within its first half.
    func wantFreshFix(force: Bool = false) {
        guard mode == .whenMoving, isEnabled, cameraRunning else { return }
        let now = Date()
        if !force, let boostUntil, now < boostUntil.addingTimeInterval(-LocationPlan.photoBoost / 2) { return }
        boostUntil = now.addingTimeInterval(LocationPlan.photoBoost)
        update()
    }

    /// For the load line's power summary (main): the mode and what Core Location is doing.
    var powerSummary: String {
        guard isEnabled else { return "off" }
        return "\(mode.logName), \(updating ? (applied?.logText ?? "running") : "not running")"
    }

    /// How old a fix a photo may carry (any queue): unlimited for this session's fix in Once per session (the person chose
    /// one fix) and for a "When I move" fix the phone has not moved away from (updates ran without a gap since it was
    /// made, during a photo's precise spell too, so it is never dropped right at the shutter: review 2026-12-27);
    /// otherwise CaptureGeo.maxPositionAge.
    private func positionMaxAge(for fix: CaptureGeo.Position?) -> TimeInterval {
        guard let fix else { return CaptureGeo.maxPositionAge }
        lock.lock(); let mode = modeLocked, start = sessionStartLocked, since = trackingSinceLocked; lock.unlock()
        switch mode {
        case .alwaysPrecise: return CaptureGeo.maxPositionAge
        case .oncePerSession: return fix.time >= start.addingTimeInterval(-1) ? .infinity : CaptureGeo.maxPositionAge
        case .whenMoving:
            return LocationPlan.stationaryFixGood(fixTime: fix.time, trackingSince: since, accuracyM: fix.horizontalAccuracyM)
                ? .infinity : CaptureGeo.maxPositionAge
        }
    }

    // MARK: - A photo's position (review 2026-12-27; Android: GeoSource.snapshotForShot / refineForShot)

    /// Where and which way at a press, and whether the photo's position still waits for the fix the press asked for.
    struct ShotGeo {
        var geo: CaptureGeo?
        let press: Date
        /// "When I move" and no fix good for a photo at the press: bind a late fix (resolve).
        let pending: Bool
        /// The cached fix at the press as it was (before validation), for resolve's decision.
        var pressFix: CaptureGeo.Position? = nil
    }

    /// The snapshot for a photo, a Lucky or Stack run, a video or a timelapse pressed now (any queue). In "When I move" a
    /// press without a fix good for a photo (at most 60 s old and 50 m accurate, or one the phone has not moved away
    /// from) asks for a precise fix and marks the shot pending, so resolve() can bind the fix that arrives just after.
    func shotGeo(now: Date = Date()) -> ShotGeo {
        guard let geo = snapshot(now: now) else { return ShotGeo(geo: nil, press: now, pending: false) }
        lock.lock(); let mode = modeLocked, since = trackingSinceLocked; lock.unlock()
        guard mode == .whenMoving else { return ShotGeo(geo: geo, press: now, pending: false) }
        let cached = positions.current().position
        let good = cached.map { LocationPlan.shotFixGood(age: now.timeIntervalSince($0.time), accuracyM: $0.horizontalAccuracyM)
            || LocationPlan.stationaryFixGood(fixTime: $0.time, trackingSince: since, accuracyM: $0.horizontalAccuracyM) } ?? false
        // Nothing to wait for without a precise position allowed (the reason is in the snapshot already).
        if good || !positions.currentPermission.allowsPrecise { return ShotGeo(geo: geo, press: now, pending: false) }
        DispatchQueue.main.async { [weak self] in self?.wantFreshFix(force: true) }
        CaptureDiagnostics.mark(String(format: "location for a shot: no fix good for a photo at the press (%@); a precise fix asked for, the position waits up to %.1f s",
                                       cached.map { String(format: "last %.0f s old, ±%.0f m", now.timeIntervalSince($0.time), $0.horizontalAccuracyM) } ?? "none",
                                       LocationPlan.shotWait))
        return ShotGeo(geo: geo, press: now, pending: true, pressFix: cached)
    }

    /// The shot's position bound to the press (any queue; waits only off the main thread, until 1.5 s after the press for
    /// a fix of 50 m or better made within 60 s before and 1.5 s after the press). Then LocationPlan.decideShotFix (lead
    /// decision 2026-12-29, the same as Android): the press fix if good for a photo, else the best fix up to 100 m (its
    /// accuracy goes into the photo), else no position. The log line is read off what is returned, so it says exactly what
    /// is written. Not pending: the press snapshot as it is.
    func resolve(_ shot: ShotGeo) -> CaptureGeo? {
        guard shot.pending, var geo = shot.geo else { return shot.geo }
        guard isEnabled else { return nil }
        let deadline = shot.press.addingTimeInterval(LocationPlan.shotWait)
        let mayWait = !Thread.isMainThread
        // The best fix seen since the press that is not the press fix (any accuracy); a 50 m one ends the wait.
        var late: CaptureGeo.Position?
        let accept: (CaptureGeo.Position) -> Bool = { p in
            if p != shot.pressFix, p.horizontalAccuracyM >= 0, LocationPlan.lateFixInWindow(press: shot.press, fixTime: p.time),
               late.map({ p.horizontalAccuracyM < $0.horizontalAccuracyM }) ?? true {
                late = p
            }
            return late.map { LocationPlan.lateFixForShot(press: shot.press, fixTime: $0.time, accuracyM: $0.horizontalAccuracyM) } ?? false
        }
        if mayWait { _ = positions.waitForFix(until: deadline, accept: accept) } else if let p = positions.current().position { _ = accept(p) }
        let waited = Date().timeIntervalSince(shot.press)
        lock.lock(); let since = trackingSinceLocked; lock.unlock()
        let pressFix = shot.pressFix
        let stationary = pressFix.map { LocationPlan.stationaryFixGood(fixTime: $0.time, trackingSince: since, accuracyM: $0.horizontalAccuracyM) } ?? false
        let d = LocationPlan.decideShotFix(press: shot.press, pressFix: pressFix.map { ($0.time, $0.horizontalAccuracyM) },
                                           pressFixStationary: stationary, lateFix: late.map { ($0.time, $0.horizontalAccuracyM) })
        switch d.source {
        case .late:
            // Validated like any snapshot (GPS altitude only with a valid vertical accuracy).
            geo.position = late.flatMap { CaptureGeo(position: $0).validated(now: Date(), positionMaxAge: .infinity).position }
            geo.omitted.removeAll { $0.hasPrefix("location") }
        case .press:
            break   // the snapshot's own (validated) fix
        case .none:
            // With no fix at all, the snapshot's own reason (not allowed, no fix yet …) is kept.
            if pressFix != nil || late != nil {
                geo.position = nil
                geo.omitted.removeAll { $0.hasPrefix("location") }
                if let why = d.omitted { geo.omitted.append(why) }
            }
        }
        let reasons = geo.omitted.filter { $0.hasPrefix("location") }.joined(separator: "; ")
        let result = geo.position != nil ? d.log
            : "location not recorded: " + (reasons.isEmpty ? "no fix" : String(reasons.dropFirst(reasons.hasPrefix("location: ") ? 10 : 0)))
        CaptureDiagnostics.mark(String(format: "location for a shot: %@ (waited %.1f s%@)", result, waited, mayWait ? "" : ", main thread: no wait"),
                                level: geo.position != nil ? .info : .warning)
        return geo
    }

    /// `statusText` on screen, in the camera phone's language (sent to the remote as text).
    var shownStatusText: String {
        guard isEnabled else { return "" }
        switch manager.authorizationStatus {
        case .notDetermined: return String(localized: "Waiting for location permission on the camera phone.")
        case .denied, .restricted:
            return String(localized: "Location not allowed (or Location Services off): turn it on in Settings › Privacy & Security › Location Services › justScope. Direction (magnetic) and elevation are still recorded.")
        default: break
        }
        if manager.accuracyAuthorization == .reducedAccuracy {
            return String(localized: "Approximate location only: turn on Precise Location in Settings › justScope › Location.")
        }
        return hasUsableFix ? String(localized: "Recording location, direction and elevation.")
            : String(localized: "Waiting for a position fix…")
    }

    /// Short status for the Setups sheet on both phones, in English (the log).
    var statusText: String {
        guard isEnabled else { return "" }
        switch manager.authorizationStatus {
        case .notDetermined: return "Waiting for location permission on the camera phone."
        case .denied, .restricted:
            return "Location not allowed (or Location Services off): turn it on in Settings › Privacy & Security › Location Services › justScope. Direction (magnetic) and elevation are still recorded."
        default: break
        }
        if manager.accuracyAuthorization == .reducedAccuracy {
            return "Approximate location only: turn on Precise Location in Settings › justScope › Location."
        }
        return hasUsableFix ? "Recording location, direction and elevation." : "Waiting for a position fix…"
    }

    /// A photo taken now would carry the cached fix (LocationPlan.fixUsableNow), which is what "Recording" means (any
    /// queue). Not merely "a fix is cached": one from an earlier camera session can be far too old (Android, 2026-12-29).
    var hasUsableFix: Bool {
        guard let p = positions.current().position else { return false }
        lock.lock(); let mode = modeLocked, start = sessionStartLocked, since = trackingSinceLocked; lock.unlock()
        return LocationPlan.fixUsableNow(mode: mode, age: Date().timeIntervalSince(p.time), accuracyM: p.horizontalAccuracyM,
                                         stationary: LocationPlan.stationaryFixGood(fixTime: p.time, trackingSince: since, accuracyM: p.horizontalAccuracyM),
                                         sessionFix: p.time >= start.addingTimeInterval(-1), maxPositionAge: CaptureGeo.maxPositionAge)
    }

    // MARK: - Scope aim calibration (port of Android's GeoSource.calibrateAim)

    enum CalibrateResult: String { case ok, noReadings, moved, noCompass }

    /// The calibration in use, nil: the phone camera's aim is recorded.
    var aimCalibration: AimCalibration? { motion.aimCalibration }
    /// The last calibration's spread of readings (degrees; nil: none taken), for the quick level calibration's log. Main.
    private(set) var lastCalibrationSpreadDeg: Double?

    /// Restores the saved calibration at launch (main). It is kept until cleared, recalibrated or dropped when the
    /// phone is handled.
    func restoreAimCalibration() {
        // No scope (E23): the camera's own direction is the aim; the saved calibration waits for Scope.
        guard ScopeAids.of(ScopeMode.from(UserDefaults.standard.string(forKey: ScopeMode.key))).scopeAimCalibration else { return }
        guard let c = AimCalibration.from(json: UserDefaults.standard.string(forKey: AimCalibration.settingKey)) else { return }
        motion.aimCalibration = c
        CaptureDiagnostics.mark(String(format: "aim calibration restored: %@, phone camera to scope %.1f°, made %@", c.method, c.offsetDeg,
                                       ISO8601DateFormatter().string(from: c.time)))
    }

    /// Calibrates the scope's aim from the last second of readings (main): the scope held on a landmark at
    /// `bearingTrueDeg` (from a map, true north) and `elevationDeg` above the horizon, or level when `bearingTrueDeg`
    /// is nil (tilt only). With location access the attitude is true-north referenced and the bearing is used as it
    /// is; without it the attitude is magnetic and the bearing is taken as magnetic, which is recorded (Android: the
    /// same without a position). A landmark needs a compass-referenced attitude ("Record location and direction" on).
    func calibrateAim(bearingTrueDeg: Double?, elevationDeg: Double) -> CalibrateResult {
        lastCalibrationSpreadDeg = nil
        let reference = motion.currentReference
        if bearingTrueDeg != nil && reference == .none {
            CaptureDiagnostics.mark("aim calibration failed: no compass direction (Record location and direction is off or the phone has no compass)", level: .warning)
            return .noCompass
        }
        let samples = motion.recentMatrices()
        guard !samples.isEmpty else {
            CaptureDiagnostics.mark("aim calibration failed: no orientation readings (camera running: \(cameraRunning))", level: .warning)
            return .noReadings
        }
        let found = ScopeAim.calibrateWithSpread(samples, bearingDeg: bearingTrueDeg, elevationDeg: elevationDeg)
        lastCalibrationSpreadDeg = found.spreadDeg
        guard let v = found.axis else {
            CaptureDiagnostics.mark(String(format: "aim calibration failed: the scope moved during the second of readings (%d samples, spread %.1f° over %.0f°)",
                                           samples.count, found.spreadDeg ?? 0, ScopeAim.maxSpreadDeg), level: .warning)
            return .moved
        }
        let trueNorth = reference != .magneticNorth
        let c = AimCalibration(x: v[0], y: v[1], z: v[2], time: Date(), method: bearingTrueDeg == nil ? "level" : "landmark",
                               bearingDeg: bearingTrueDeg, elevationDeg: elevationDeg,
                               offsetDeg: ScopeAim.angleBetween(v, ScopeAim.camera), trueNorth: trueNorth,
                               holdDeg: ScopeAim.holdDeg(samples))
        motion.aimCalibration = c
        UserDefaults.standard.set(c.json, forKey: AimCalibration.settingKey)
        CaptureDiagnostics.mark(String(format: "aim calibrated: %@%@, elevation %@°, phone camera to scope %.1f°, north reference %@, %d samples (spread %.1f°), attitude %@, phone hold on the mount %@",
                                       c.method, bearingTrueDeg.map { String(format: " at bearing %@°", SetupRecord.number($0)) } ?? "",
                                       SetupRecord.number(elevationDeg), c.offsetDeg,
                                       trueNorth ? "true" : "magnetic (no location access)", samples.count, found.spreadDeg ?? 0,
                                       String(describing: reference),
                                       c.holdDeg.map { String(format: "%.1f° (photos saved at %d°, %@) [PHONE_HOLD]", $0, PhoneHold.quarter($0), PhoneHold.name(PhoneHold.quarter($0))) }
                                           ?? "unknown (photos saved upright) [PHONE_HOLD]"))
        return .ok
    }

    /// Scope / No scope (E23, main): No scope records the phone camera's own direction (there is no scope to aim); the
    /// saved calibration is kept and used again in Scope.
    func useAimCalibration(_ use: Bool, reason: String) {
        if use {
            guard motion.aimCalibration == nil, UserDefaults.standard.string(forKey: AimCalibration.settingKey) != nil else { return }
            restoreAimCalibration()
        } else if motion.aimCalibration != nil {
            motion.aimCalibration = nil
            CaptureDiagnostics.mark("aim calibration not used in No scope (\(reason)): the phone camera's direction is recorded; the saved calibration is kept for Scope")
        }
    }

    /// Clears the calibration (main): the phone camera's aim is recorded again. `why` goes to the log.
    func clearAimCalibration(_ why: String) {
        let had = motion.aimCalibration != nil
        motion.aimCalibration = nil
        UserDefaults.standard.removeObject(forKey: AimCalibration.settingKey)
        CaptureDiagnostics.mark("aim calibration cleared (\(why))\(had ? "" : ", none was set"); the phone camera's aim is recorded")
    }

    /// The validated snapshot for a shot taken now (any queue), nil when the setting is off.
    func snapshot(now: Date = Date()) -> CaptureGeo? {
        guard isEnabled else { return nil }
        var geo = CaptureGeo()
        // Only a fix the permission in force allows (GeoPositionCache): never one from before a revocation.
        let cached = positions.current()
        geo.position = cached.position
        if let reason = cached.reason { geo.omitted.append(reason) }
        if let aim = motion.aim { geo.aim = aim } else { geo.omitted.append("aim: no motion sample") }
        if let source = temperatureSource {
            if let t = source.latest() { geo.temperature = t } else { geo.omitted.append("temperature: \(source.name) has no reading") }
        } else {
            geo.omitted.append("temperature: no approved source")
        }
        return geo.validated(now: now, positionMaxAge: positionMaxAge(for: cached.position))
    }

    // MARK: - CLLocationManagerDelegate (main)

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let before = authorization
        lock.lock(); statusLocked = manager.authorizationStatus; lock.unlock()
        syncPermission(from: manager)
        if before != manager.authorizationStatus {
            CaptureDiagnostics.mark("permission Location: was \(Self.name(before)), now \(Self.name(manager.authorizationStatus))",
                                    level: authorised || manager.authorizationStatus == .notDetermined ? .info : .warning)
        }
        update()
        onChange?()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let newest = locations.last, newest.horizontalAccuracy >= 0 else { return }
        // A callback queued before the setting was turned off or updates stopped (opt-out, mode change, Once per
        // session done) is dropped, so it can't refill the cache (review 2026-12-27).
        lock.lock(); let generation = generationLocked; lock.unlock()
        guard isEnabled, updating else {
            CaptureDiagnostics.mark("location: late update dropped (session \(generation) ended, setting \(isEnabled ? "on" : "off"))")
            return
        }
        // Core Location hands its cached last-known fix first, possibly hours old and elsewhere: in Once per session and
        // When I move such a seed is neither kept nor counted (Always precise keeps CaptureGeo's 10-minute limit).
        if mode != .alwaysPrecise,
           !LocationPlan.fixCountsForSession(fixTime: newest.timestamp, now: Date(), sessionStart: sessionStart) {
            CaptureDiagnostics.mark(String(format: "location: fix %.0f s old (from before this session or over %.0f s) not used (%@)",
                                           Date().timeIntervalSince(newest.timestamp), LocationPlan.seedMaxAge, mode.logName))
            return
        }
        // The permission as it is now, in case this update arrives before the change callback.
        syncPermission(from: manager)
        let first = !positions.hasFix
        let fix = CaptureGeo.Position(latitude: newest.coordinate.latitude, longitude: newest.coordinate.longitude,
                                      horizontalAccuracyM: newest.horizontalAccuracy, time: newest.timestamp,
                                      altitudeM: newest.altitude, verticalAccuracyM: newest.verticalAccuracy)
        guard positions.offer(fix) else {
            if !positions.currentPermission.allowsPrecise {
                CaptureDiagnostics.mark("location: update refused, permission now \(Self.name(manager.authorizationStatus))\(manager.accuracyAuthorization == .reducedAccuracy ? " (approximate)" : "")")
            }
            return
        }
        if first {
            CaptureDiagnostics.mark(String(format: "location: first fix ±%.0f m (coordinates not logged)", newest.horizontalAccuracy))
            onChange?()
        }
        // Only a fix a photo could carry counts as the session's best (CaptureGeo.maxHorizontalAccuracyM, the validated
        // limit), so Once per session never stops on an unusable one.
        if newest.horizontalAccuracy <= CaptureGeo.maxHorizontalAccuracyM, bestAccuracyM.map({ newest.horizontalAccuracy < $0 }) ?? true {
            bestAccuracyM = newest.horizontalAccuracy
            if mode != .alwaysPrecise { update() }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let e = error as NSError
        // kCLErrorLocationUnknown is temporary (keeps trying); others are logged as problems.
        CaptureDiagnostics.mark("location error \(e.domain) \(e.code): \(e.localizedDescription)",
                                level: e.code == CLError.locationUnknown.rawValue ? .info : .warning)
    }

    /// Records the permission in force in the position cache; a change clears the cached fix (main).
    private func syncPermission(from manager: CLLocationManager) {
        let permission = Self.permission(manager.authorizationStatus, manager.accuracyAuthorization)
        if positions.setPermission(permission) {
            CaptureDiagnostics.mark("location: cached fix cleared, permission changed to \(permission)")
        }
    }

    static func permission(_ status: CLAuthorizationStatus, _ accuracy: CLAccuracyAuthorization) -> GeoPositionCache.Permission {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: return .allowed(precise: accuracy == .fullAccuracy)
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    static func name(_ s: CLAuthorizationStatus) -> String {
        switch s {
        case .notDetermined: return "not asked"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorizedAlways: return "always"
        case .authorizedWhenInUse: return "while using"
        @unknown default: return "unknown"
        }
    }
}
