import Foundation
import LiteracyDictionary
import Testing
@testable import LiteracyKit

struct SimplifiedChineseTests {
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很好", "你好"]))

    /// About shows every credit and licence link of the bundled data, and the Licences screen holds the texts
    /// (moved here from the About UI flow, which scrolled the screen to find each one).
    @Test func aboutCreditsAndLicenceTextsNameEveryBundledDataset() {
        let shown = chinese.credits.map { $0.notice + " " + $0.links.map(\.title).joined(separator: " ") }.joined(separator: "\n")
        for name in ["CC-CEDICT", "CC BY-SA 4.0 licence", "librime licence", "OpenCC licence", "jieba licence", "Sun Junyi",
                     "ivankra/hsk30", "HSK 3.0 list licence", "cjk-decomp", "Apache-2.0 licence",
                     "Example sentences come from Tatoeba", "CC BY 2.0 FR licence"] {
            #expect(shown.contains(name), "About shows \(name)")
        }
        let texts = LicenceTexts.paragraphs().joined(separator: "\n\n")
        for name in ["librime", "jieba", "Sun Junyi", "cjk-decomp", "Apache-2.0"] {
            #expect(texts.contains(name), "the Licences screen holds \(name)")
        }
    }

    @Test func labelsLevelsOneToSixSevenAndNone() {
        #expect((1...6).map { chinese.levelLabel($0) } == ["HSK 1", "HSK 2", "HSK 3", "HSK 4", "HSK 5", "HSK 6"])
        #expect(chinese.levelLabel(7) == "HSK 7-9")
        #expect(chinese.levelLabel(nil) == "Beyond HSK")
    }

    @Test func asksTheDictionaryForLevels() {
        let language = SimplifiedChinese(dictionary: StubDictionary(levelTable: ["你好": 1]))
        #expect(language.levels(of: ["你好", "天气"]) == ["你好": 1])
    }

    @Test func asksTheDictionaryForThemes() {
        let language = SimplifiedChinese(dictionary: StubDictionary(themeTable: ["猫": ["pets", "food"]]))
        #expect(language.themes(of: ["猫", "天气"]) == ["猫": ["pets", "food"]])
        #expect(language.themeNames == ["food", "pets"])
        #expect(StandInLanguage().themes(of: ["猫"]).isEmpty && StandInLanguage().themeNames.isEmpty)
    }

    @Test func aLanguageWithoutAListShowsNoLabel() {
        let language = StandInLanguage()
        #expect(language.levels(of: ["a"]).isEmpty)
        #expect(language.levelLabel(1) == nil)
        #expect(language.levelLabel(nil) == nil)
    }

    @Test func describesItself() {
        #expect(chinese.id == "zh-Hans")
        #expect(chinese.locale == Locale.Language(identifier: "zh-Hans"))
        #expect(chinese.displayName == "Chinese (Simplified)")
        #expect(chinese.recognitionLanguages == [Locale.Language(identifier: "zh-Hans")])
        #expect(chinese.definitionLanguage.languageCode == .english)
        let notices = Dictionary(uniqueKeysWithValues: chinese.credits.map { ($0.title, $0.notice) })
        #expect(notices.count == chinese.credits.count, "one About section per credit")
        let required = ["Dictionary": ["CC-CEDICT", "CC BY-SA 4.0"],
                        "Typing": ["librime", "BSD-3-Clause", "librime-xcframework", "LevelDB", "marisa-trie", "OpenCC", "yaml-cpp",
                                   "RapidJSON", "Lua", "TCLAP", "Boost", "jieba", "MIT", "Sun Junyi"],
                        "Word levels": ["HSK 3.0", "MIT", "Ivan Krasilnikov", "Shawky", "Pleco"],
                        "Character parts": ["cjk-decomp", "Gavin Grover", "Apache License 2.0", "changed"],
                        "Radical forms": ["Unicode Character Database", "EquivalentUnifiedIdeograph", "Unicode License v3"],
                        "Example sentences": ["Example sentences come from Tatoeba", "CC BY 2.0 FR"]]
        for (title, words) in required {
            for word in words { #expect(notices[title]?.contains(word) == true, "\(title) credit names \(word)") }
        }
        let licences = LicenceTexts.paragraphs().joined(separator: "\n\n")
        for required in ["Copyright (c) 2014, RIME Developers", "Copyright (c) 2026, librime-xcframework contributors",
                         "librime-lua Developers", "Copyright (c) 2023, RIME Developers", "Apache License", "Boost Software License",
                         "marisa", "LevelDB", "yaml-cpp", "RapidJSON", "TCLAP", "darts-clone", "THE POSSIBILITY OF SUCH DAMAGE",
                         "Sun Junyi", "Ivan Krasilnikov", "Pleco", "cjk-decomp", "Apache License\nVersion 2.0", "UNICODE LICENSE V3"] {
            #expect(licences.localizedCaseInsensitiveContains(required), "the shipped licence texts hold \(required)")
        }
        let linked = chinese.credits.flatMap(\.links).map(\.url.absoluteString)
        for licence in ["creativecommons.org/licenses/by-sa/4.0", "creativecommons.org/licenses/by/2.0/fr", "rime/librime/blob",
                        "BYVoid/OpenCC/blob", "fxsjy/jieba/blob", "ivankra/hsk30/blob", "apache.org/licenses/LICENSE-2.0"] {
            #expect(linked.contains { $0.contains(licence) }, "a credit links the licence \(licence)")
        }
        #expect(chinese.credits.allSatisfy { !$0.links.isEmpty }, "every credit links its licence")
        #expect(chinese.searchPrompt == "汉字, pinyin or English")
        #expect(chinese.containsLearnableText(chinese.sampleText))
    }

    /// Typed by pinyin, with its own punctuation.
    @Test func isTypedByItsReadingWithItsOwnPunctuation() {
        #expect(chinese.typesByReading)
        #expect(chinese.readingAidName == "pinyin")
        #expect(chinese.punctuation(for: ",") == "，")
        #expect(chinese.punctuation(for: ".") == "。")
        #expect(chinese.punctuation(for: "?") == "？")
        #expect(chinese.punctuation(for: "!") == "！")
        #expect(chinese.punctuation(for: "7") == nil)
        #expect(chinese.punctuation(for: "-") == nil)
    }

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
        #expect(chinese.matches(query: "wEaTh", text: "天气", readings: readings))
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

    @Test func commonWordsAreDictionaryWordsThatSkipTheExcludedOnes() throws {
        let language = try SimplifiedChinese.bundled()
        let common = language.commonWords(limit: 40, excluding: ["的", "我"])
        #expect(common.count == 40)
        #expect(!common.map(\.text).contains("的") && !common.map(\.text).contains("我"))
        #expect(common.allSatisfy { !$0.readings.isEmpty && language.isLearnable($0) })
        #expect(Set(common.map(\.text)).count == 40)
    }
}

struct LearnableWordsTests {
    @Test func skipsWhatIsNotLearnableAndStillFillsTheLimitWithRanks() {
        let language = SimplifiedChinese(dictionary: StubDictionary(order: ["ab", "你", "无", "好", "OK", "他", "她"], unreadable: ["无"]))
        let words = language.learnableWords(after: 0, limit: 3, skipping: { _ in [] })
        #expect(words.map(\.word.text) == ["你", "好", "他"])
        #expect(words.map(\.rank) == [2, 4, 6])
        #expect(language.learnableWords(after: 6, limit: 3, skipping: { _ in [] }).map(\.word.text) == ["她"])
        #expect(language.learnableWords(after: 7, limit: 3, skipping: { _ in [] }).isEmpty)
    }

    @Test func excludedWordsAreSkippedWithoutCountingAgainstTheLimit() {
        let language = SimplifiedChinese(dictionary: StubDictionary(order: ["你", "好", "他", "她", "们"]))
        #expect(language.learnableWords(after: 0, limit: 2, skipping: { Set($0).intersection(["你", "他"]) }).map(\.word.text) == ["好", "她"])
    }

    @Test func theRealOrderGivesLearnableWordsWithReadings() throws {
        let language = try SimplifiedChinese.bundled()
        let words = language.learnableWords(after: 0, limit: 50, skipping: { _ in [] })
        #expect(words.count == 50)
        #expect(words.allSatisfy { language.isLearnable($0.word) })
        #expect(words.map(\.rank) == words.map(\.rank).sorted())
    }

    @Test func aLanguageWithoutAListReturnsNone() {
        #expect(StandInLanguage().learnableWords(after: 0, limit: 10, skipping: { _ in [] }).isEmpty)
        #expect(SimplifiedChinese(dictionary: FakeDictionary(words: ["你"])).learnableWords(after: 0, limit: 10, skipping: { _ in [] }).isEmpty)
    }
}
