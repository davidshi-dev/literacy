import Foundation
import Testing
@testable import KeyboardCommon
@testable import LiteracyKit

private struct NoDictionary: DictionaryLookup {
    func readings(for simplified: String) -> [Reading] { [] }
    func contains(_ simplified: String) -> Bool { false }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
}

/// Words and sentences captured in the app, found by the letters that type them (004-keyboard-translate-and-capture
/// FR-051, SC-023).
@MainActor
struct CapturedPhraseIndexTests {
    @Test func aTextIsFoundByItsTonelessLettersWithoutSpacesOrTones() {
        let index = CapturedPhraseIndex([(text: "你这周", reading: "nǐ zhè zhōu"), (text: "周", reading: "zhōu")])
        #expect(index.texts(forLetters: "nizhezhou") == ["你这周"])
        #expect(index.texts(forLetters: "zhou") == ["周"])
        #expect(index.texts(forLetters: "xyz").isEmpty)
    }

    @Test func theSameLettersKeepEveryTextNewestFirstWithoutRepeats() {
        let index = CapturedPhraseIndex([(text: "周", reading: "zhōu"), (text: "州", reading: "zhōu"), (text: "周", reading: "zhōu")])
        #expect(index.texts(forLetters: "zhou") == ["周", "州"])
    }

    @Test func wordsAndTheSentencesTheyWereCapturedInComeFromTheStore() async throws {
        let store = try VocabularyStore.inMemory()
        let language = SimplifiedChinese(dictionary: NoDictionary())
        let word = WordToken(text: "这周", readings: [Reading(pinyin: "zhè zhōu", pinyinPlain: "zhezhou", definitions: ["this week"])])
        _ = try await store.collect([NewOccasion(text: "我们这周去", reading: "wǒmen zhèzhōu qù", cropJPEG: nil,
                                                 origin: .screenshot, words: [word])], language: language, native: "en")
        let index = try CapturedPhraseIndex(store: store, language: language, native: "en")
        #expect(index.texts(forLetters: "zhezhou") == ["这周"])
        #expect(index.texts(forLetters: "womenzhezhouqu") == ["我们这周去"])
    }

    @Test func onlyTheNewestWordsAreIndexed() async throws {
        let store = try VocabularyStore.inMemory()
        let language = SimplifiedChinese(dictionary: NoDictionary())
        func word(_ text: String, _ plain: String) -> WordToken {
            WordToken(text: text, readings: [Reading(pinyin: plain, pinyinPlain: plain, definitions: [])])
        }
        for (i, pair) in [("周", "zhou"), ("招", "zhao"), ("走", "zou")].enumerated() {
            _ = try await store.collect([NewOccasion(text: pair.0, cropJPEG: nil, origin: .screenshot,
                                                     capturedAt: Date(timeIntervalSince1970: Double(i)),
                                                     words: [word(pair.0, pair.1)])], language: language, native: "en")
        }
        let index = try CapturedPhraseIndex(store: store, language: language, native: "en", limit: 2)
        #expect(index.texts(forLetters: "zou") == ["走"])
        #expect(index.texts(forLetters: "zhou").isEmpty)
    }
}
