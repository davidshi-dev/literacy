import Foundation
import LiteracyDictionary
import Testing
@testable import LiteracyKit

struct SimplifiedChineseTests {
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很好", "你好"]))

    @Test func describesItself() {
        #expect(chinese.id == "zh-Hans")
        #expect(chinese.locale == Locale.Language(identifier: "zh-Hans"))
        #expect(chinese.displayName == "Chinese (Simplified)")
        #expect(chinese.recognitionLanguages == [Locale.Language(identifier: "zh-Hans")])
        #expect(chinese.definitionLanguage.languageCode == .english)
        #expect(chinese.dictionaryAttribution.contains("CC-CEDICT"))
        #expect(chinese.searchPrompt == "汉字, pinyin or English")
        #expect(chinese.containsLearnableText(chinese.sampleText))
    }

    /// 004-keyboard-translate-and-capture FR-039, FR-045: typed by pinyin, with its own punctuation.
    @Test func isTypedByItsReadingWithItsOwnPunctuation() {
        #expect(chinese.typesByReading)
        #expect(chinese.punctuation(for: ",") == "，")
        #expect(chinese.punctuation(for: ".") == "。")
        #expect(chinese.punctuation(for: "?") == "？")
        #expect(chinese.punctuation(for: "!") == "！")
        #expect(chinese.punctuation(for: "7") == nil)
        #expect(chinese.punctuation(for: "-") == nil)
    }

    /// 008-recognition-quality FR-032, FR-035.
    @Test func joinsLinesWithoutASpaceAndSplitsSentences() {
        #expect(chinese.lineSeparator == "")
        #expect(chinese.sentences(in: "今天天气很好。我们去公园散步吧！你想喝咖啡吗？") ==
                ["今天天气很好。", "我们去公园散步吧！", "你想喝咖啡吗？"])
        #expect(chinese.sentences(in: "今天天气很好") == ["今天天气很好"])
        #expect(chinese.sentences(in: "") == [])
    }

    @Test func glossIsTheFirstDefinitionOfExactlyOneWord() {
        let en = Locale.Language(identifier: "en")
        #expect(chinese.gloss(for: "天气", native: en) == "d-天气")
        #expect(chinese.gloss(for: " 天气 ", native: en) == "d-天气")
        #expect(chinese.gloss(for: "天气很好", native: en) == nil)
        #expect(chinese.gloss(for: "天气 Hello", native: en) == nil)
        #expect(chinese.gloss(for: "未知", native: en) == nil)
    }

    @Test func glossIsNilWhenNativeIsNotTheDefinitionLanguage() {
        #expect(chinese.gloss(for: "天气", native: Locale.Language(identifier: "fr")) == nil)
    }

    @Test func segmentsWithItsDictionary() {
        #expect(chinese.segmenter.words(in: "Hi 天气!").map(\.text) == ["天气"])
    }

    @Test func learnableTextIsAnyHan() {
        #expect(chinese.containsLearnableText("Hello 你好"))
        #expect(!chinese.containsLearnableText("Hello 2026"))
    }

    @Test func learnableWordIsAllHanWithAReading() {
        #expect(chinese.isLearnable(WordToken(text: "你好", readings: [Reading(pinyin: "nǐ hǎo", pinyinPlain: "nihao", definitions: ["hello"])])))
        #expect(!chinese.isLearnable(WordToken(text: "你好", readings: [])))
        #expect(!chinese.isLearnable(WordToken(text: "A你", readings: [Reading(pinyin: "", pinyinPlain: "", definitions: [])])))
    }

    @Test func matchesCharactersTonelessPinyinAndDefinitions() {
        let readings = [Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["weather"])]
        #expect(chinese.matches(query: "天", text: "天气", readings: readings))
        #expect(chinese.matches(query: "tiān qi", text: "天气", readings: readings))
        #expect(chinese.matches(query: "WEATHER", text: "天气", readings: readings))
        #expect(!chinese.matches(query: "rain", text: "天气", readings: readings))
    }

    @Test func registryLoadsChineseAndRejectsUnknown() throws {
        #expect(LearningLanguages.supported == ["zh-Hans"])
        #expect(LearningLanguages.defaultID == "zh-Hans")
        #expect(try LearningLanguages.load("zh-Hans", dictionary: BundledDictionary.url!).id == "zh-Hans")
        #expect(throws: LearningLanguages.Error.self) { try LearningLanguages.load("ja", dictionary: BundledDictionary.url!) }
    }

    @Test func sentenceReadingIsWordGroupedPinyin() {
        let words = [WordToken(text: "你好", readings: [Reading(pinyin: "nǐ hǎo", pinyinPlain: "nihao", definitions: [])])]
        #expect(chinese.sentenceReading(of: "你好！", words: words) == "nǐhǎo！")
    }

    @Test func readingPronunciationIsPinyin() {
        #expect(Reading(pinyin: "nǐ hǎo", pinyinPlain: "nihao", definitions: []).pronunciation == "nǐ hǎo")
    }
}
