import CoreGraphics
import Foundation
import LiteracyKit
import Observation

/// The screenshot currently being shown. Held in memory only and never written to disk; a new capture replaces the old one, closing releases it.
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
        /// Opened from the card's "Open in literacy" (009-capture-card): the overlay has no close button, since the
        /// system's back-to-app control or the app switcher returns to the source app.
        var fromCard = false
    }

    /// True when no capture is showing.
    var isIdle: Bool { if case .none = state { true } else { false } }

    enum State {
        case none
        /// The in-app camera (002-viewing-capture); the photo button takes the photo.
        case camera
        case showing(Capture)
        case unreadable
    }

    private(set) var state: State = .none
    /// The words a closed capture asked To Learn to show alone; nil shows the whole list.
    private(set) var listWords: [String]?

    /// The camera takes the photo itself when it is ready (a trigger outside the app).
    private(set) var autoShutter = false

    func openCamera(autoShutter: Bool = false) {
        self.autoShutter = autoShutter
        state = .camera
    }

    /// Shows the capture once the image is decoded, which runs off the main actor: a screenshot is millions of
    /// pixels and decoding it here would hold the screen still. A newer capture replaces one still decoding.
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

    /// literacy went to the background while the card's capture was showing: the source app is in front again.
    func sceneWentToBackground() {
        if case .showing(let capture) = state, capture.fromCard { leftWhileFromCard = true }
    }

    /// literacy is in front again. After the source app was, the card's capture is cleared so literacy opens on To
    /// Learn (009-capture-card, story 1). Its words were collected by the session already; clearing only drops the view.
    func sceneBecameActive() {
        guard leftWhileFromCard else { return }
        leftWhileFromCard = false
        if case .showing(let capture) = state, capture.fromCard { close() }
    }
    @ObservationIgnored private var leftWhileFromCard = false

    /// Closes a capture's translated view: a photo returns to the camera for the next one.
    func close(_ capture: Capture) {
        if capture.mode == "camera" { openCamera() } else { close() }
    }

    /// Closes the capture; `showing` opens To Learn with only these words.
    func close(showing words: [String]? = nil) {
        listWords = words
        state = .none
    }
}
