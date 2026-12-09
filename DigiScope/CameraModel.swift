//
// File: DigiScope/CameraModel.swift
// Description: Capture session and manual camera controls for digiscoping.
//              Uses only the physical 1x wide camera (no lens switching, no auto macro).
//              Manual focus, manual exposure (shutter + ISO) or auto with EV, white balance
//              (auto / locked / manual temperature + tint), zoom, delayed shutter, save to Photos.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import AVFoundation
import CoreImage
import ImageIO
import Photos
import os

final class CameraModel: NSObject, ObservableObject {
    enum Status {
        case starting
        case running
        case denied
        case failed(String)
    }

    let session = AVCaptureSession()

    @Published var status: Status = .starting
    // Focus
    @Published var lensPosition: Float = 1.0
    @Published var isFocusLocked = false
    // Exposure
    @Published var isManualExposure = false
    @Published var isExposureLocked = false
    @Published var exposureBias: Float = 0
    @Published var exposureDuration: Double = 1.0 / 60
    @Published var iso: Float = 100
    @Published var minDuration: Double = 1.0 / 8000
    @Published var maxDuration: Double = 1.0
    @Published var minISO: Float = 25
    @Published var maxISO: Float = 3000
    // Colour
    @Published var whiteBalance: WhiteBalanceMode = .auto
    @Published var temperature: Float = 5500
    @Published var tint: Float = 0
    // Zoom
    @Published var zoom: CGFloat = 1.0
    @Published var maxZoom: CGFloat = 10.0
    // Capture
    @Published var countdown: Int?
    @Published var isCapturing = false
    @Published var message: String?

    private let sessionQueue = DispatchQueue(label: "DigiScope.session")
    private let photoOutput = AVCapturePhotoOutput()
    private let log = Logger(subsystem: "DigiScope", category: "camera")
    private var device: AVCaptureDevice?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var observations: [NSKeyValueObservation] = []

    /// Longest manual shutter offered; longer makes the preview unusable.
    private static let longestShutter = 1.0

    // Live preview stream for a remote phone. All of these are used only on frameQueue.
    private let videoOutput = AVCaptureVideoDataOutput()
    private let frameQueue = DispatchQueue(label: "DigiScope.frames")
    private let ciContext = CIContext()
    private var streamEnabled = false
    private var streamLoupe = false
    private var awaitingAck = false
    private var lastFrameSent = Date.distantPast
    /// Called on a background queue with each JPEG preview frame to send.
    var frameSink: ((Data) -> Void)?

    /// Width in pixels of streamed preview frames (portrait).
    private static let streamWidth: CGFloat = 540
    /// Upper bound on streamed frames per second.
    private static let streamMaxFPS = 12.0

    // MARK: - Lifecycle

    func start() {
        #if targetEnvironment(simulator)
        // No camera in the Simulator: show the controls anyway so the layout can be checked.
        status = .running
        return
        #endif
        Task { @MainActor in
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard granted else {
                status = .denied
                return
            }
            sessionQueue.async { self.configureSession() }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func configureSession() {
        if session.isRunning { return }
        if device != nil {
            session.startRunning()
            return
        }
        // A physical camera, not a virtual multi-camera device: iOS can never
        // swap to ultra-wide / macro behind our back.
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            fail("No back wide camera found")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            session.sessionPreset = .photo
            guard session.canAddInput(input), session.canAddOutput(photoOutput) else {
                session.commitConfiguration()
                fail("Camera could not be configured")
                return
            }
            session.addInput(input)
            session.addOutput(photoOutput)
            if let largest = device.activeFormat.supportedMaxPhotoDimensions.last {
                photoOutput.maxPhotoDimensions = largest
            }
            photoOutput.maxPhotoQualityPrioritization = .quality
            if session.canAddOutput(videoOutput) {
                session.addOutput(videoOutput)
                videoOutput.alwaysDiscardsLateVideoFrames = true
                videoOutput.setSampleBufferDelegate(self, queue: frameQueue)
            } else {
                log.error("Video data output unavailable; remote live picture disabled")
            }
            session.commitConfiguration()

            self.device = device
            rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
            observe(device)
            session.startRunning()

            let format = device.activeFormat
            let maxZ = min(device.maxAvailableVideoZoomFactor, 15)
            let lens = device.lensPosition
            let minD = format.minExposureDuration.seconds
            let maxD = min(format.maxExposureDuration.seconds, Self.longestShutter)
            let minI = format.minISO
            let maxI = format.maxISO
            DispatchQueue.main.async {
                self.maxZoom = maxZ
                self.lensPosition = lens
                self.minDuration = minD
                self.maxDuration = maxD
                self.minISO = minI
                self.maxISO = maxI
                self.status = .running
            }
        } catch {
            fail("Camera input failed: \(error.localizedDescription)")
        }
    }

    private func observe(_ device: AVCaptureDevice) {
        func onMain(_ body: @escaping (CameraModel) -> Void) {
            DispatchQueue.main.async { [weak self] in if let self { body(self) } }
        }
        observations = [
            device.observe(\.lensPosition, options: [.new]) { dev, _ in
                let v = dev.lensPosition
                onMain { $0.lensPosition = v }
            },
            device.observe(\.focusMode, options: [.new]) { dev, _ in
                let locked = dev.focusMode == .locked
                onMain { $0.isFocusLocked = locked }
            },
            device.observe(\.exposureMode, options: [.new]) { dev, _ in
                let mode = dev.exposureMode
                onMain {
                    $0.isExposureLocked = mode == .locked
                    $0.isManualExposure = mode == .custom
                }
            },
            device.observe(\.exposureDuration, options: [.new]) { dev, _ in
                let v = dev.exposureDuration.seconds
                onMain { if !$0.isManualExposure { $0.exposureDuration = v } }
            },
            device.observe(\.iso, options: [.new]) { dev, _ in
                let v = dev.iso
                onMain { if !$0.isManualExposure { $0.iso = v } }
            },
            device.observe(\.deviceWhiteBalanceGains, options: [.new]) { dev, _ in
                let tt = dev.temperatureAndTintValues(for: dev.deviceWhiteBalanceGains)
                onMain {
                    guard $0.whiteBalance != .manual else { return }
                    $0.temperature = tt.temperature
                    $0.tint = tt.tint
                }
            },
        ]
    }

    // MARK: - Focus

    /// 0 = closest, 1 = furthest the lens can go.
    func setLensPosition(_ position: Float) {
        let clamped = max(0, min(1, position))
        lensPosition = clamped
        withDevice { d in
            guard d.isLockingFocusWithCustomLensPositionSupported else { return }
            d.setFocusModeLocked(lensPosition: clamped, completionHandler: nil)
        }
    }

    func focusAtInfinity() {
        setLensPosition(1.0)
    }

    /// Single-shot autofocus (and auto-exposure unless manual) at a point; both lock once settled.
    func focusAndLock(atDevicePoint point: CGPoint) {
        let manual = isManualExposure
        withDevice { d in
            if d.isFocusPointOfInterestSupported, d.isFocusModeSupported(.autoFocus) {
                d.focusPointOfInterest = point
                d.focusMode = .autoFocus
            }
            if !manual, d.isExposurePointOfInterestSupported, d.isExposureModeSupported(.autoExpose) {
                d.exposurePointOfInterest = point
                d.exposureMode = .autoExpose
            }
        }
    }

    /// Back to continuous auto focus and exposure.
    func unlock() {
        withDevice { d in
            let centre = CGPoint(x: 0.5, y: 0.5)
            if d.isFocusModeSupported(.continuousAutoFocus) {
                if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = centre }
                d.focusMode = .continuousAutoFocus
            }
            if d.isExposureModeSupported(.continuousAutoExposure) {
                if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = centre }
                d.exposureMode = .continuousAutoExposure
            }
        }
    }

    // MARK: - Exposure

    func toggleExposureLock() {
        let lock = !isExposureLocked
        withDevice { d in
            if lock, d.isExposureModeSupported(.locked) {
                d.exposureMode = .locked
            } else if !lock, d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposureMode = .continuousAutoExposure
            }
        }
    }

    /// Manual exposure. Pass nil to keep the current value of that parameter.
    func setManualExposure(duration: Double?, iso newISO: Float?) {
        let dur = max(minDuration, min(maxDuration, duration ?? exposureDuration))
        let isoValue = max(minISO, min(maxISO, newISO ?? iso))
        isManualExposure = true
        exposureDuration = dur
        iso = isoValue
        withDevice { d in
            guard d.isExposureModeSupported(.custom) else { return }
            d.setExposureModeCustom(duration: CMTime(seconds: dur, preferredTimescale: 1_000_000),
                                    iso: isoValue, completionHandler: nil)
        }
    }

    func setAutoExposure() {
        isManualExposure = false
        withDevice { d in
            if d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposureMode = .continuousAutoExposure
            }
        }
    }

    func setExposureBias(_ bias: Float) {
        exposureBias = bias
        withDevice { d in
            let value = max(d.minExposureTargetBias, min(d.maxExposureTargetBias, bias))
            d.setExposureTargetBias(value, completionHandler: nil)
        }
    }

    // MARK: - White balance

    func setAutoWhiteBalance() {
        whiteBalance = .auto
        withDevice { d in
            if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                d.whiteBalanceMode = .continuousAutoWhiteBalance
            }
        }
    }

    func lockWhiteBalance() {
        whiteBalance = .locked
        withDevice { d in
            if d.isWhiteBalanceModeSupported(.locked) {
                d.whiteBalanceMode = .locked
            }
        }
    }

    func setWhiteBalance(temperature t: Float, tint ti: Float) {
        whiteBalance = .manual
        temperature = t
        tint = ti
        withDevice { d in
            guard d.isWhiteBalanceModeSupported(.locked) else { return }
            let values = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: t, tint: ti)
            var gains = d.deviceWhiteBalanceGains(for: values)
            let maxGain = d.maxWhiteBalanceGain
            gains.redGain = max(1, min(maxGain, gains.redGain))
            gains.greenGain = max(1, min(maxGain, gains.greenGain))
            gains.blueGain = max(1, min(maxGain, gains.blueGain))
            d.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
        }
    }

    // MARK: - Zoom

    func setZoom(_ factor: CGFloat) {
        let clamped = max(1, min(maxZoom, factor))
        zoom = clamped
        withDevice { d in
            d.videoZoomFactor = min(clamped, d.maxAvailableVideoZoomFactor)
        }
    }

    private func withDevice(_ body: @escaping (AVCaptureDevice) -> Void) {
        sessionQueue.async {
            guard let d = self.device else { return }
            do {
                try d.lockForConfiguration()
                body(d)
                d.unlockForConfiguration()
            } catch {
                self.report("Camera settings could not be changed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Capture

    /// Shutter with optional delay (seconds) so pressing doesn't shake the scope.
    func shutter(delay: Int) {
        guard countdown == nil, !isCapturing, case .running = status else { return }
        guard delay > 0 else {
            capture()
            return
        }
        Task { @MainActor in
            for remaining in stride(from: delay, to: 0, by: -1) {
                countdown = remaining
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            countdown = nil
            capture()
        }
    }

    private func capture() {
        isCapturing = true
        sessionQueue.async {
            if let connection = self.photoOutput.connection(with: .video),
               let angle = self.rotationCoordinator?.videoRotationAngleForHorizonLevelCapture,
               connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
            let settings = AVCapturePhotoSettings()
            settings.flashMode = .off
            settings.photoQualityPrioritization = .quality
            settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func save(_ data: Data) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { auth in
            guard auth == .authorized || auth == .limited else {
                self.finishCapture("Allow Photos access in Settings to save pictures")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }) { ok, error in
                self.finishCapture(ok ? "Saved to Photos" : "Save failed: \(error?.localizedDescription ?? "unknown")")
            }
        }
    }

    private func finishCapture(_ text: String) {
        log.info("\(text, privacy: .public)")
        DispatchQueue.main.async {
            self.isCapturing = false
            self.show(text)
        }
    }

    // MARK: - Remote control

    /// Current state, shown by the control panel and mirrored to a connected remote phone.
    var snapshot: RemoteState {
        RemoteState(
            lensPosition: lensPosition,
            isFocusLocked: isFocusLocked,
            isManualExposure: isManualExposure,
            isExposureLocked: isExposureLocked,
            exposureBias: exposureBias,
            exposureDuration: exposureDuration,
            iso: iso,
            minDuration: minDuration,
            maxDuration: maxDuration,
            minISO: minISO,
            maxISO: maxISO,
            whiteBalance: whiteBalance,
            temperature: temperature,
            tint: tint,
            zoom: Double(zoom),
            maxZoom: Double(maxZoom),
            countdown: countdown,
            isCapturing: isCapturing,
            message: message
        )
    }

    func handle(_ command: RemoteCommand) {
        switch command {
        case .shutter(let delay): shutter(delay: delay)
        case .setLensPosition(let value): setLensPosition(value)
        case .focusAtInfinity: focusAtInfinity()
        case .focusAndLockCentre: focusAndLock(atDevicePoint: CGPoint(x: 0.5, y: 0.5))
        case .unlock: unlock()
        case .toggleExposureLock: toggleExposureLock()
        case .setExposureBias(let value): setExposureBias(value)
        case .setManualExposure(let duration, let iso): setManualExposure(duration: duration, iso: iso)
        case .autoExposure: setAutoExposure()
        case .autoWhiteBalance: setAutoWhiteBalance()
        case .lockWhiteBalance: lockWhiteBalance()
        case .setWhiteBalance(let t, let ti): setWhiteBalance(temperature: t, tint: ti)
        case .setZoom(let value): setZoom(CGFloat(value))
        case .focusAt(let x, let y):
            // Portrait picture point -> camera sensor point (back camera, sensor is landscape).
            focusAndLock(atDevicePoint: CGPoint(x: y, y: 1 - x))
        case .setPreviewLoupe(let on):
            frameQueue.async { self.streamLoupe = on }
        case .frameAck:
            frameQueue.async { self.awaitingAck = false }
        }
    }

    /// Start or stop streaming the live picture to a connected remote.
    func setStreaming(_ on: Bool) {
        frameQueue.async {
            self.streamEnabled = on
            self.awaitingAck = false
            if !on { self.streamLoupe = false }
        }
    }

    // MARK: - Messages

    private func fail(_ text: String) {
        log.error("\(text, privacy: .public)")
        DispatchQueue.main.async { self.status = .failed(text) }
    }

    private func report(_ text: String) {
        log.error("\(text, privacy: .public)")
        DispatchQueue.main.async { self.show(text) }
    }

    private func show(_ text: String) {
        message = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if message == text { message = nil }
        }
    }
}

extension CameraModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Runs on frameQueue. Sends at most one frame in flight (waits for the remote's ack,
    /// or 1 s if an ack was lost), so the remote picture never lags behind a slow link.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard streamEnabled, let sink = frameSink else { return }
        let now = Date()
        let sinceLast = now.timeIntervalSince(lastFrameSent)
        if awaitingAck && sinceLast < 1.0 { return }
        if sinceLast < 1.0 / Self.streamMaxFPS { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // Sensor frames are landscape; rotate to the portrait the app uses.
        var image = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        let full = image.extent
        if streamLoupe {
            // Centre quarter at full sensor resolution, for judging focus.
            let w = full.width / 4, h = full.height / 4
            image = image.cropped(to: CGRect(x: full.midX - w / 2, y: full.midY - h / 2, width: w, height: h))
        }
        let scale = min(1, Self.streamWidth / image.extent.width)
        image = image
            .transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let colourSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = ciContext.jpegRepresentation(
                of: image, colorSpace: colourSpace,
                options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.5])
        else { return }
        awaitingAck = true
        lastFrameSent = now
        sink(jpeg)
    }
}

extension CameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if let error {
            finishCapture("Capture failed: \(error.localizedDescription)")
            return
        }
        guard let data = photo.fileDataRepresentation() else {
            finishCapture("Capture failed: no image data")
            return
        }
        save(data)
    }
}
