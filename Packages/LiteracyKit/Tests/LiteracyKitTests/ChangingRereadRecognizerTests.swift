import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// The simulator's stand-in for the second read changes one passage and leaves the rest.
struct ChangingRereadRecognizerTests {
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很", "好"]))
    let image = TextImage.render([], size: CGSize(width: 100, height: 100))

    @Test func changesTheFirstLearnablePassageOnly() async throws {
        let first = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.05))
        let second = Passage(text: "好天气", boundingBox: CGRect(x: 0.1, y: 0.3, width: 0.5, height: 0.05))
        let recognizer = ChangingRereadRecognizer(base: FakeRecognizer(result: [first, second]), language: chinese)

        var results: [RereadResult] = []
        await recognizer.reread([first, second], in: image) { results.append($0) }

        #expect(results.count == 2)
        #expect(results.first { $0.id == first.id }?.changed?.text == "好很气天")
        #expect(results.first { $0.id == second.id }?.changed == nil)
        #expect(try await recognizer.passages(in: image) == [first, second])
    }
}
