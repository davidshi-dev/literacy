import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LiteracyKit

/// Measures SC-002 (≥ 90% of passages recognized) and SC-004 (≥ 85% of words split correctly)
/// against real screenshots in Fixtures/reference/ (gitignored: may contain private content).
///
/// expected.json:
/// [{ "file": "chat1.png",
///    "passages": ["今天天气很好", …],
///    "words": [["今天", "天气", "很", "好"], …],      // optional; one list per passage
///    "pictures": ["淘"] }]                              // optional; text read from logos/icons (008-recognition-quality)
struct ReferenceSetTests {
    struct Case: Decodable {
        let file: String
        let passages: [String]
        let words: [[String]]?
        let pictures: [String]?
    }

    static var folder: URL? {
        Bundle.module.resourceURL?.appending(path: "Fixtures/reference")
    }

    static var cases: [Case] {
        guard let url = folder?.appending(path: "expected.json"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Case].self, from: data)) ?? []
    }

    static func recognize(_ c: Case) async throws -> [Passage] {
        let recognizer = VisionTextRecognizer(language: try SimplifiedChinese.bundled(),
                                              native: Locale.Language(identifier: "en"))
        let url = try #require(Self.folder?.appending(path: c.file))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return try await recognizer.passages(in: image)
    }

    /// Counts kept passages only: a real passage rejected as a picture is a miss (008-recognition-quality SC-002).
    @Test(.enabled(if: !cases.isEmpty, "no reference screenshots in Fixtures/reference/"))
    func recognitionCoverageMeetsTarget() async throws {
        var expected = 0, found = 0
        for c in Self.cases {
            let recognized = try await Self.recognize(c).filter(\.isKept).map { Self.normalized($0.text) }
            for passage in c.passages {
                expected += 1
                if recognized.contains(where: { $0.contains(Self.normalized(passage)) }) { found += 1 }
            }
        }
        let coverage = Double(found) / Double(max(expected, 1))
        print("Recognition coverage: \(found)/\(expected) = \(Int(coverage * 100))%")
        #expect(coverage >= 0.9)
    }

    /// 008-recognition-quality SC-001: every picture's text is rejected. SC-002: at most one real passage per
    /// screenshot is.
    @Test(.enabled(if: !cases.isEmpty, "no reference screenshots in Fixtures/reference/"))
    func picturesAreRejectedAndTextIsNot() async throws {
        for c in Self.cases {
            let recognized = try await Self.recognize(c)
            let rejected = recognized.filter { !$0.isKept }.map { Self.normalized($0.text) }
            let kept = recognized.filter(\.isKept).map { Self.normalized($0.text) }
            for picture in c.pictures ?? [] {
                #expect(!kept.contains { $0.contains(Self.normalized(picture)) }, "\(c.file): \(picture) kept")
            }
            let realRejected = c.passages.filter { passage in rejected.contains { $0.contains(Self.normalized(passage)) } }
            print("\(c.file): rejected \(rejected), of them real \(realRejected)")
            #expect(realRejected.count <= 1, "\(c.file)")
        }
    }

    @Test(.enabled(if: cases.contains { $0.words != nil }, "no expected word splits"))
    func segmentationAccuracyMeetsTarget() throws {
        let segmenter = Segmenter(dictionary: try CEDICTDictionary.bundled())
        var expected = 0, correct = 0
        for c in Self.cases {
            for (passage, words) in zip(c.passages, c.words ?? []) {
                let actual = Set(segmenter.words(in: passage).map(\.text))
                expected += words.count
                correct += words.filter(actual.contains).count
            }
        }
        let accuracy = Double(correct) / Double(max(expected, 1))
        print("Split accuracy: \(correct)/\(expected) = \(Int(accuracy * 100))%")
        #expect(accuracy >= 0.85)
    }

    static func normalized(_ s: String) -> String {
        s.filter { !$0.isWhitespace }
    }
}
