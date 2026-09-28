import CoreGraphics
import Testing
@testable import LiteracyKit

struct FakeRecognizer: TextRecognizing {
    let result: [Passage]
    func passages(in image: CGImage) async throws -> [Passage] { result }
}

struct FakeTranslator: PassageTranslating {
    let status: TranslationAvailability
    func availability() async -> TranslationAvailability { status }
    func translate(_ passages: [Passage]) async throws -> [Passage] {
        passages.map { var p = $0; p.translation = "EN:" + $0.text; return p }
    }
}

struct CapturePipelineTests {
    let image = TextImage.render([], size: CGSize(width: 10, height: 10))
    let passage = Passage(text: "你好", boundingBox: .zero)

    @Test func translatesPassagesWhenPackInstalled() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [passage]),
                                       translator: FakeTranslator(status: .installed))
        let result = try await pipeline.run(on: image)
        #expect(result == .ready([Passage(id: passage.id, text: "你好", boundingBox: .zero, translation: "EN:你好")],
                                 translationAvailability: .installed))
    }

    @Test func returnsUntranslatedPassagesWhenPackMissing() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [passage]),
                                       translator: FakeTranslator(status: .downloadable))
        let result = try await pipeline.run(on: image)
        #expect(result == .ready([passage], translationAvailability: .downloadable))
    }

    @Test func reportsNoChinese() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []),
                                       translator: FakeTranslator(status: .installed))
        #expect(try await pipeline.run(on: image) == .noChinese)
    }
}
