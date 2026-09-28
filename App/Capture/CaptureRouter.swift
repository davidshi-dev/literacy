import CoreGraphics
import Foundation
import ImageIO
import Observation

/// The screenshot currently being shown. Held in memory only and never written to disk
/// (spec FR-006); a new capture replaces the old one, closing releases it.
@MainActor @Observable
final class CaptureRouter {
    static let shared = CaptureRouter()

    struct Capture: Identifiable {
        let id = UUID()
        let image: CGImage
    }

    enum State {
        case none
        case showing(Capture)
        case unreadable
    }

    private(set) var state: State = .none

    func present(imageData: Data) {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            state = .unreadable
            return
        }
        state = .showing(Capture(image: image))
    }

    func close() {
        state = .none
    }
}
