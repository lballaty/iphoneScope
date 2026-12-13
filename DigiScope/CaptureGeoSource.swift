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
    private var lastLocation: CLLocation?
    private var statusLocked: CLAuthorizationStatus
    private var accuracyLocked: CLAccuracyAuthorization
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
        accuracyLocked = manager.accuracyAuthorization
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        // A digiscope stands still; this keeps updates (and battery use) low once the fix has settled.
        manager.distanceFilter = 5
        manager.activityType = .other
        manager.pausesLocationUpdatesAutomatically = false
    }

    var isEnabled: Bool { lock.lock(); defer { lock.unlock() }; return enabledLocked }
    var authorization: CLAuthorizationStatus { lock.lock(); defer { lock.unlock() }; return statusLocked }

    /// Turns the setting on or off (main). `ask`: the user turned it on now, so iOS may show its permission
    /// question (only if never asked). At launch the saved setting is applied without asking.
    func setEnabled(_ on: Bool, ask: Bool) {
        lock.lock(); enabledLocked = on; if !on { lastLocation = nil }; lock.unlock()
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

    /// Short status for the Setups sheet on both phones.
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
        lock.lock(); let has = lastLocation != nil; lock.unlock()
        return has ? "Recording location, direction and elevation." : "Waiting for a position fix…"
    }

    /// The validated snapshot for a shot taken now (any queue), nil when the setting is off.
    func snapshot(now: Date = Date()) -> CaptureGeo? {
        lock.lock()
        let on = enabledLocked
        let location = lastLocation
        let reduced = accuracyLocked == .reducedAccuracy
        let status = statusLocked
        lock.unlock()
        guard on else { return nil }
        var geo = CaptureGeo()
        if let location {
            geo.position = .init(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                                 horizontalAccuracyM: location.horizontalAccuracy, time: location.timestamp,
                                 altitudeM: location.altitude, verticalAccuracyM: location.verticalAccuracy)
            if reduced { geo.omitted.append("location: approximate only (Precise Location off)") }
        } else {
            switch status {
            case .denied, .restricted: geo.omitted.append("location: not allowed")
            case .notDetermined: geo.omitted.append("location: permission not asked yet")
            default: geo.omitted.append("location: no fix yet")
            }
        }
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
        lock.lock(); statusLocked = manager.authorizationStatus; accuracyLocked = manager.accuracyAuthorization; lock.unlock()
        if before != manager.authorizationStatus {
            CaptureDiagnostics.mark("permission Location: was \(Self.name(before)), now \(Self.name(manager.authorizationStatus))",
                                    level: authorised || manager.authorizationStatus == .notDetermined ? .info : .warning)
        }
        update()
        onChange?()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let newest = locations.last, newest.horizontalAccuracy >= 0 else { return }
        lock.lock()
        let first = lastLocation == nil
        // Keep the better of a fresh fix and the previous one if the fresh one is much vaguer and the old one recent.
        if let old = lastLocation, newest.timestamp.timeIntervalSince(old.timestamp) < 30,
           newest.horizontalAccuracy > old.horizontalAccuracy * 3 {
            lock.unlock()
            return
        }
        lastLocation = newest
        lock.unlock()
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
