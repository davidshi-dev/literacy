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
    /// The words a closed capture asked To Learn to show alone (001 FR-060); nil shows the whole list.
    private(set) var listWords: [String]?

    /// The camera takes the photo itself when it is ready (a trigger outside the app, FR-019).
    private(set) var autoShutter = false

    func openCamera(autoShutter: Bool = false) {
        self.autoShutter = autoShutter
        state = .camera
    }

    func present(imageData: Data, origin: CaptureOrigin = .screenshot, mode: String = "overlay",
                 fillingAspect: CGFloat? = nil) {
        let received = ContinuousClock.now
        listWords = nil
        guard let image = UprightImage.make(from: imageData, fillingAspect: fillingAspect) else {
            state = .unreadable
            return
        }
        state = .showing(Capture(session: AppServices.shared.captureSession(for: image, origin: origin),
                                 receivedAt: received, mode: mode))
    }

    /// Shows a capture that is already running or done, e.g. from the card's "Open in Literacy".
    func show(_ session: CaptureSession) {
        listWords = nil
        state = .showing(Capture(session: session, receivedAt: .now, mode: "overlay"))
    }

    /// Closes a capture's translated view: a photo returns to the camera for the next one (002-viewing-capture FR-015).
    func close(_ capture: Capture) {
        if capture.mode == "camera" { openCamera() } else { close() }
    }

    /// Closes the capture; `showing` opens To Learn with only these words.
    func close(showing words: [String]? = nil) {
        listWords = words
        state = .none
    }
}
