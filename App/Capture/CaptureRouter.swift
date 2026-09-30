import CoreGraphics
import Foundation
import LiteracyKit
import Observation

/// The screenshot currently being shown. Held in memory only and never written to disk
/// (spec FR-006); a new capture replaces the old one, closing releases it.
@MainActor @Observable
final class CaptureRouter {
    static let shared = CaptureRouter()

    struct Capture: Identifiable {
        let id = UUID()
        let image: CGImage
        /// Made once here, not in the view, so re-creating the view can't start a second run.
        let session: CaptureSession
        /// When the intent handed us the screenshot; the Shortcut's own time is before this.
        let receivedAt: ContinuousClock.Instant
        /// How it arrived, for telemetry: "overlay" (the Shortcut) or "camera".
        let mode: String
    }

    enum State {
        case none
        /// The in-app camera (002-viewing-capture); the photo button takes the photo.
        case camera
        case showing(Capture)
        case unreadable
    }

    private(set) var state: State = .none

    func openCamera() {
        state = .camera
    }

    func present(imageData: Data, origin: CaptureOrigin = .screenshot, mode: String = "overlay") {
        let received = ContinuousClock.now
        guard let image = UprightImage.make(from: imageData) else {
            state = .unreadable
            return
        }
        state = .showing(Capture(image: image, session: AppServices.shared.captureSession(for: image, origin: origin),
                                 receivedAt: received, mode: mode))
    }

    /// Shows a capture that is already running or done, e.g. from the card's "Open in literacy".
    func show(_ session: CaptureSession) {
        state = .showing(Capture(image: session.image, session: session, receivedAt: .now, mode: "overlay"))
    }

    func close() {
        state = .none
    }
}
