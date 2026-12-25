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

    init(motion: MotionMonitor) {
        self.motion = motion
        statusLocked = manager.authorizationStatus
        positions = GeoPositionCache(permission: Self.permission(manager.authorizationStatus, manager.accuracyAuthorization))
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        // A digiscope stands still; this keeps updates (and battery use) low once the fix has settled.
        manager.distanceFilter = 5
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
        lock.lock(); enabledLocked = on; lock.unlock()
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
        let runLocation = on && authorised
        if runLocation != updating {
            updating = runLocation
            if runLocation { manager.startUpdatingLocation() } else { manager.stopUpdatingLocation() }
            CaptureDiagnostics.mark("location updates \(runLocation ? "started" : "stopped")")
        }
        let frame = motion.setReference(on ? (authorised ? .trueNorth : .magneticNorth) : .none)
        let summary = "setting \(isEnabled ? "on" : "off"), camera \(cameraRunning ? "running" : "stopped"), permission \(Self.name(manager.authorizationStatus))\(manager.accuracyAuthorization == .reducedAccuracy ? " (approximate)" : ""), direction \(frame)"
        if summary != lastLoggedSummary {
            lastLoggedSummary = summary
            CaptureDiagnostics.mark("location and direction: \(summary)")
        }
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
        return positions.hasFix ? String(localized: "Recording location, direction and elevation.")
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
        return positions.hasFix ? "Recording location, direction and elevation." : "Waiting for a position fix…"
    }

    // MARK: - Scope aim calibration (port of Android's GeoSource.calibrateAim)

    enum CalibrateResult: String { case ok, noReadings, moved, noCompass }

    /// The calibration in use, nil: the phone camera's aim is recorded.
    var aimCalibration: AimCalibration? { motion.aimCalibration }

    /// Restores the saved calibration at launch (main). It is kept until cleared, recalibrated or dropped when the
    /// phone is handled.
    func restoreAimCalibration() {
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
        guard let v = ScopeAim.calibrate(samples, bearingDeg: bearingTrueDeg, elevationDeg: elevationDeg) else {
            CaptureDiagnostics.mark("aim calibration failed: the scope moved during the second of readings (\(samples.count) samples)", level: .warning)
            return .moved
        }
        let trueNorth = reference != .magneticNorth
        let c = AimCalibration(x: v[0], y: v[1], z: v[2], time: Date(), method: bearingTrueDeg == nil ? "level" : "landmark",
                               bearingDeg: bearingTrueDeg, elevationDeg: elevationDeg,
                               offsetDeg: ScopeAim.angleBetween(v, ScopeAim.camera), trueNorth: trueNorth)
        motion.aimCalibration = c
        UserDefaults.standard.set(c.json, forKey: AimCalibration.settingKey)
        CaptureDiagnostics.mark(String(format: "aim calibrated: %@%@, elevation %@°, phone camera to scope %.1f°, north reference %@, %d samples, attitude %@",
                                       c.method, bearingTrueDeg.map { String(format: " at bearing %@°", SetupRecord.number($0)) } ?? "",
                                       SetupRecord.number(elevationDeg), c.offsetDeg,
                                       trueNorth ? "true" : "magnetic (no location access)", samples.count, String(describing: reference)))
        return .ok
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
        return geo.validated(now: now)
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
