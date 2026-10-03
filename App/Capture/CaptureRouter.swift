import CoreGraphics
import Foundation
import ImageIO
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
    }

    enum State {
        case none
        case showing(Capture)
        case unreadable
    }

    private(set) var state: State = .none
    /// The words a closed capture asked To Learn to show alone (001 FR-060); nil shows the whole list.
    private(set) var listWords: [String]?

    func present(imageData: Data) {
        let received = ContinuousClock.now
        listWords = nil
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            state = .unreadable
            return
        }
        state = .showing(Capture(image: image, session: AppServices.shared.captureSession(for: image),
                                 receivedAt: received))
    }

    /// Shows a capture that is already running or done, e.g. from the card's "Open in Literacy".
    func show(_ session: CaptureSession) {
        listWords = nil
        state = .showing(Capture(image: session.image, session: session, receivedAt: .now))
    }

    /// Closes the capture; `showing` opens To Learn with only these words.
    func close(showing words: [String]? = nil) {
        listWords = words
        state = .none
    }
}
