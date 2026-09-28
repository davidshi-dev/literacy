import CoreGraphics
import LiteracyKit
import Observation

@MainActor @Observable
final class CaptureViewModel {
    enum State: Equatable {
        case loading
        case noChinese
        case ready([Passage], translationAvailability: TranslationAvailability)
        case failed(String)
    }

    private(set) var state: State = .loading
    let image: CGImage
    private let pipeline: CapturePipeline

    init(image: CGImage, pipeline: CapturePipeline) {
        self.image = image
        self.pipeline = pipeline
    }

    func load() async {
        do {
            switch try await pipeline.run(on: image) {
            case .noChinese: state = .noChinese
            case .ready(let passages, let availability): state = .ready(passages, translationAvailability: availability)
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
