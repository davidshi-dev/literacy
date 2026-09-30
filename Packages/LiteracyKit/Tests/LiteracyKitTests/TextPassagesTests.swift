import Testing
@testable import LiteracyKit

/// 002-viewing-capture FR-017, research R8: shared text becomes passages.
struct TextPassagesTests {
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很", "好"]))

    func texts(_ input: String) -> [String] {
        TextPassages.split(input, language: chinese).map(\.text)
    }

    @Test func eachLineIsAPassage() {
        #expect(texts("天气很好\n\n好\n") == ["天气很好", "好"])
    }

    @Test func aLongPassageSplitsAfterSentenceEndings() {
        let sentence = String(repeating: "天气很好", count: 30) + "。"   // 121 characters, so two are over 200
        #expect(texts(sentence + sentence) == [sentence, sentence])
    }

    @Test func aShortPassageWithSeveralSentencesStaysWhole() {
        #expect(texts("天气很好。天气很好！") == ["天气很好。天气很好！"])
    }

    @Test func passagesWithoutTheLearningLanguageAreDropped() {
        #expect(texts("Hello there\n天气很好\n12345") == ["天气很好"])
    }

    @Test func passagesHaveNoPosition() {
        #expect(TextPassages.split("天气很好", language: chinese).allSatisfy { $0.boundingBox == .zero })
    }

    @Test func emptyTextGivesNoPassages() {
        #expect(texts("  \n \n").isEmpty)
    }
}
