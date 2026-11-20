import CoreGraphics
import Foundation
import LiteracyKit
import Observation

/// The screenshot on show. It stays in memory and is never written to disk. A new capture replaces it. Closing
/// releases it.
@MainActor @Observable
final class CaptureRouter {
    static let shared = CaptureRouter()

    struct Capture: Identifiable {
        let id = UUID()
        /// Made once here, so a new view cannot start a second run.
        let session: CaptureSession
        /// When the intent got the screenshot. The Shortcut's own time is earlier.
        let receivedAt: ContinuousClock.Instant
        /// How it arrived, for telemetry: "overlay" (the Shortcut) or "camera".
        let mode: String
        /// Opened from the card's "Open in literacy" (009-capture-card). The overlay has no close button. The system
        /// back-to-app control or the app switcher returns to the source app.
        var fromCard = false
    }

    /// True when no capture is showing.
    var isIdle: Bool { if case .none = state { true } else { false } }

    enum State {
        case none
        /// The in-app camera (002-viewing-capture). The photo button takes the photo.
        case camera
        case showing(Capture)
        case unreadable
    }

    private(set) var state: State = .none
    /// The words a closed capture asks To Learn to show alone. Nil shows the whole list.
    private(set) var listWords: [String]?

    /// The camera takes the photo when it is ready (a trigger from outside the app).
    private(set) var autoShutter = false

    func openCamera(autoShutter: Bool = false) {
        self.autoShutter = autoShutter
        state = .camera
    }

    /// Shows the capture after the image is decoded. Decoding runs off the main actor: a screenshot has millions of
    /// pixels, and decoding on the main actor freezes the screen. A newer capture replaces one that is still
    /// decoding.
    func present(imageData: Data, origin: CaptureOrigin = .screenshot, mode: String = "overlay",
                 fillingAspect: CGFloat? = nil) {
        let received = ContinuousClock.now
        listWords = nil
        decoding?.cancel()
        decoding = Task {
            let image = await Task.detached(priority: .userInitiated) {
                UprightImage.make(from: imageData, fillingAspect: fillingAspect)
            }.value
            guard !Task.isCancelled else { return }
            guard let image else {
                state = .unreadable
                return
            }
            #if DEBUG
            ImageHoldProbe.shared.noteDecoded(image)
            #endif
            state = .showing(Capture(session: AppServices.shared.captureSession(for: image, origin: origin),
                                     receivedAt: received, mode: mode))
        }
    }
    @ObservationIgnored private var decoding: Task<Void, Never>?

    /// Shows a capture that is already running or done, from the card's "Open in literacy".
    func showFromCard(_ session: CaptureSession) {
        listWords = nil
        leftWhileFromCard = false
        state = .showing(Capture(session: session, receivedAt: .now, mode: "overlay", fromCard: true))
    }

    /// literacy went to the background while the card's capture showed. The source app is in front.
    func sceneWentToBackground() {
        if case .showing(let capture) = state, capture.fromCard { leftWhileFromCard = true }
    }

    /// literacy is in front again after the source app. Clear the card's capture so literacy opens on To Learn
    /// (009-capture-card, story 1). The session already collected its words. Clearing drops only the view.
    func sceneBecameActive() {
        guard leftWhileFromCard else { return }
        leftWhileFromCard = false
        if case .showing(let capture) = state, capture.fromCard { close() }
    }
    @ObservationIgnored private var leftWhileFromCard = false

    /// Closes the translated view. A photo returns to the camera.
    func close(_ capture: Capture) {
        if capture.mode == "camera" { openCamera() } else { close() }
    }

    /// Closes the capture; `showing` opens To Learn with only these words.
    func close(showing words: [String]? = nil) {
        listWords = words
        state = .none
    }
}
