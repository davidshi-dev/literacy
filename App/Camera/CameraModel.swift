@preconcurrency import AVFoundation
import Observation

#if DEBUG
/// What delivers photos where the system camera can't, such as the simulator (`UITestProfile.camera`). The model
/// runs its own countdown, zoom and focus state either way; only the hardware is replaced. Not part of a release build.
@MainActor protocol CameraStandIn {
    /// What the camera would report: allowed, or denied as if the owner refused access.
    var allowed: Bool { get }
    /// The photo taken with the preview's zoom (1 = the main lens) and the point last tapped to focus (in the
    /// preview's coordinates, nil if none).
    func photo(zoom: CGFloat, focus: CGPoint?) -> Data?
}
#endif

/// The in-app camera: asks for permission, runs a preview session and returns
/// one photo's data. The photo button is the shutter, so this has no controls of its own. Photos
/// are taken upright whichever way the phone is held.
@MainActor @Observable
final class CameraModel: NSObject {
    enum Access { case unknown, allowed, denied }

    private(set) var access: Access = .unknown
    /// Zoom as shown, 1 being the main lens.
    private(set) var zoom: CGFloat = 1
    /// The number showing during the trigger's countdown (3, 2, 1), or nil.
    private(set) var countdown: Int?
    /// Width ÷ height of the preview on screen, so a photo can be cut to what was shown.
    @ObservationIgnored var previewAspect: CGFloat?
    /// Where the owner last tapped to focus, in the preview's own coordinates.
    private(set) var focusMark: FocusMark?
    #if DEBUG
    /// Replaces the camera hardware in UI tests; nil on a phone.
    @ObservationIgnored private let standIn: (any CameraStandIn)?
    /// The last tapped point in the preview, handed to the stand-in's photo.
    @ObservationIgnored private var standInFocus: CGPoint?
    #endif

    struct FocusMark: Equatable {
        let id = UUID()
        let point: CGPoint
    }

    /// Farthest zoom offered, as a multiple of the main lens.
    static let maxZoom: CGFloat = 10
    let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "camera")
    @ObservationIgnored private var device: AVCaptureDevice?
    /// The device zoom factor that is 1× on screen: the main lens, which on a phone with several back
    /// lenses is past the ultra-wide one the device starts on.
    @ObservationIgnored private var baseFactor: CGFloat = 1
    @ObservationIgnored private var subjectWatcher: Task<Void, Never>?
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var configured = false
    @ObservationIgnored private var preparing: Task<Void, Never>?
    @ObservationIgnored private var pending: CheckedContinuation<Data?, Never>?

    /// The camera the app uses: the system's, or in a DEBUG build the UI tests' stand-in.
    static var standard: CameraModel {
        #if DEBUG
        CameraModel(standIn: UITestProfile.camera)
        #else
        CameraModel()
        #endif
    }

    #if DEBUG
    init(standIn: (any CameraStandIn)? = nil) {
        self.standIn = standIn
        super.init()
    }
    #endif

    /// Asks for camera access if needed, then starts the preview.
    func start() async {
        #if DEBUG
        if let standIn {
            access = standIn.allowed ? .allowed : .denied
            return
        }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: access = .allowed
        case .notDetermined: access = await AVCaptureDevice.requestAccess(for: .video) ? .allowed : .denied
        default: access = .denied
        }
        guard access == .allowed else { return }
        await prepare()
        guard configured else { access = .denied; return }
        let session = session
        queue.async { session.startRunning() }
    }

    /// Builds the capture session off the main thread, so opening the camera only has to start it. Called at
    /// launch when access is already given (opening the camera is the slow part of a capture trigger).
    func prepare() async {
        #if DEBUG
        if standIn != nil { return }
        #endif
        guard !configured, AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        if let preparing { return await preparing.value }
        let task = Task { await build() }
        preparing = task
        await task.value
        preparing = nil
    }

    private func build() async {
        let (session, output) = (session, output)
        let built: Built? = await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: Self.build(session: session, output: output)) }
        }
        guard let built else { return }
        device = built.device
        rotation = built.rotation
        baseFactor = built.baseFactor
        zoom = 1
        configured = true
    }

    func stop() {
        subjectWatcher?.cancel()
        let session = session
        queue.async { session.stopRunning() }
    }

    /// The photo as encoded data, or nil if the camera failed.
    func capture() async -> Data? {
        #if DEBUG
        if let standIn { return access == .allowed ? standIn.photo(zoom: zoom, focus: standInFocus) : nil }
        #endif
        guard configured, pending == nil else { return nil }
        if let connection = output.connection(with: .video), let angle = rotation?.videoRotationAngleForHorizonLevelCapture {
            connection.videoRotationAngle = angle
        }
        return await withCheckedContinuation { continuation in
            pending = continuation
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    /// Counts 3, 2, 1 once the preview is running, then takes the photo, unless `cancelCountdown` was called
    /// or the task was cancelled. Nil if nothing was taken.
    func captureAfterCountdown() async -> Data? {
        let clock = ContinuousClock()
        let begun = clock.now
        #if DEBUG
        let waitsForSession = standIn == nil
        #else
        let waitsForSession = true
        #endif
        while waitsForSession, !Task.isCancelled, !session.isRunning, clock.now - begun < Self.startDeadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        for number in (1...3).reversed() {
            countdown = number
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, countdown != nil else { countdown = nil; return nil }
        }
        // Focus has had three seconds; if it is still moving give it a moment more.
        let focusing = clock.now
        while let device, device.isAdjustingFocus, clock.now - focusing < .seconds(1) {
            try? await Task.sleep(for: .milliseconds(50))
        }
        countdown = nil
        guard !Task.isCancelled, access == .allowed else { return nil }
        return await capture()
    }

    /// A manual shutter press or leaving the camera stops the countdown.
    func cancelCountdown() { countdown = nil }

    private static let startDeadline = Duration.seconds(3)

    private struct Built: @unchecked Sendable {
        let device: AVCaptureDevice
        let rotation: AVCaptureDevice.RotationCoordinator
        let baseFactor: CGFloat
    }

    private nonisolated static func build(session: AVCaptureSession, output: AVCapturePhotoOutput) -> Built? {
        // A device with several lenses switches between them as the zoom changes, so close text can use the wide one.
        guard let device = [AVCaptureDevice.DeviceType.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera,
                            .builtInWideAngleCamera].lazy
                .compactMap({ AVCaptureDevice.default($0, for: .video, position: .back) }).first,
              let input = try? AVCaptureDeviceInput(device: device) else { return nil }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(output) else { return nil }
        session.addInput(input)
        session.addOutput(output)
        let base = device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1
        continuousFocus(device)
        if (try? device.lockForConfiguration()) != nil {
            device.videoZoomFactor = base
            device.unlockForConfiguration()
        }
        return Built(device: device, rotation: AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil),
                     baseFactor: base)
    }

    /// Zoom to `factor` × the main lens, within what the camera offers.
    func setZoom(_ factor: CGFloat) {
        #if DEBUG
        if standIn != nil { zoom = min(max(factor, 1), Self.maxZoom); return }
        #endif
        guard let device else { return }
        let lowest = device.minAvailableVideoZoomFactor / baseFactor
        let highest = min(device.maxAvailableVideoZoomFactor / baseFactor, Self.maxZoom)
        let clamped = min(max(factor, lowest), highest)
        guard (try? device.lockForConfiguration()) != nil else { return }
        device.videoZoomFactor = clamped * baseFactor
        device.unlockForConfiguration()
        zoom = clamped
    }

    /// Focus and expose for the point the owner tapped: `devicePoint` for the camera (0…1,
    /// sensor space), `previewPoint` for the mark. Goes back to continuous focus when the scene changes.
    func focus(devicePoint: CGPoint, previewPoint: CGPoint) {
        #if DEBUG
        if standIn != nil {
            standInFocus = previewPoint
            focusMark = FocusMark(point: previewPoint)
            return
        }
        #endif
        guard let device, (try? device.lockForConfiguration()) != nil else { return }
        if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
            device.focusPointOfInterest = devicePoint
            device.focusMode = .autoFocus
        }
        if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
            device.exposurePointOfInterest = devicePoint
            device.exposureMode = .autoExpose
        }
        device.isSubjectAreaChangeMonitoringEnabled = true
        device.unlockForConfiguration()
        focusMark = FocusMark(point: previewPoint)
        subjectWatcher?.cancel()
        subjectWatcher = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: AVCaptureDevice.subjectAreaDidChangeNotification) {
                self?.resetFocus()
                return
            }
        }
    }

    private func resetFocus() {
        guard let device else { return }
        Self.continuousFocus(device)
    }

    /// Continuous focus and exposure, nearest subjects first: the usual subject here is printed text.
    private nonisolated static func continuousFocus(_ device: AVCaptureDevice) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
        if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = true }
        if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
        device.isSubjectAreaChangeMonitoringEnabled = false
        device.unlockForConfiguration()
    }

    fileprivate func finish(_ data: Data?) {
        pending?.resume(returning: data)
        pending = nil
    }
}

extension CameraModel: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
                                 error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        Task { @MainActor in self.finish(data) }
    }
}
