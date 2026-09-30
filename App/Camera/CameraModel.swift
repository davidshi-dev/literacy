@preconcurrency import AVFoundation
import Observation

/// The in-app camera (002-viewing-capture FR-003): asks for permission, runs a preview session and returns
/// one photo's data. The photo button is the shutter, so this has no controls of its own. Photos
/// are taken upright whichever way the phone is held (FR-005).
@MainActor @Observable
final class CameraModel: NSObject {
    enum Access { case unknown, allowed, denied }

    private(set) var access: Access = .unknown
    let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "camera")
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var configured = false
    @ObservationIgnored private var pending: CheckedContinuation<Data?, Never>?

    /// Asks for camera access if needed, then starts the preview.
    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: access = .allowed
        case .notDetermined: access = await AVCaptureDevice.requestAccess(for: .video) ? .allowed : .denied
        default: access = .denied
        }
        guard access == .allowed else { return }
        if !configured { configured = configure() }
        guard configured else { access = .denied; return }
        let session = session
        queue.async { session.startRunning() }
    }

    func stop() {
        let session = session
        queue.async { session.stopRunning() }
    }

    /// The photo as encoded data, or nil if the camera failed.
    func capture() async -> Data? {
        guard configured, pending == nil else { return nil }
        if let connection = output.connection(with: .video), let angle = rotation?.videoRotationAngleForHorizonLevelCapture {
            connection.videoRotationAngle = angle
        }
        return await withCheckedContinuation { continuation in
            pending = continuation
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    private func configure() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        return true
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
