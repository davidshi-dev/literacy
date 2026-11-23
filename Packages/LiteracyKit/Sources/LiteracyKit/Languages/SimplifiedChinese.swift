import Foundation

/// Simplified Chinese: Han characters, NLTokenizer + CC-CEDICT segmentation, pinyin readings.
public struct SimplifiedChinese: LearningLanguage {
    public let id = "zh-Hans"
    public let locale = Locale.Language(identifier: "zh-Hans")
    public let speechLanguage = "zh-CN"
    public let displayName = "Chinese (Simplified)"
    public let recognitionLanguages = [Locale.Language(identifier: "zh-Hans")]
    public let definitionLanguage = Locale.Language(identifier: "en")
    public let credits = [
        LicenceCredit(
            title: "Dictionary",
            notice: "Dictionary data from CC-CEDICT (https://cc-cedict.org), © MDBG, licensed under CC BY-SA 4.0.",
            links: [.init("CC BY-SA 4.0 licence", "https://creativecommons.org/licenses/by-sa/4.0/")]),
        LicenceCredit(
            title: "Typing",
            notice: """
                Pinyin typing uses librime (https://github.com/rime/librime, BSD-3-Clause), packaged as librime-xcframework \
                (https://github.com/ghostflyby/librime-xcframework, BSD-3-Clause). It includes the librime plugins octagram, \
                Lua and predict (BSD-3-Clause); LevelDB, glog, gflags and darts-clone (BSD); marisa-trie (BSD-2-Clause); \
                OpenCC (Apache-2.0); yaml-cpp, RapidJSON, Lua and TCLAP (MIT); and Boost (Boost Software Licence). \
                Word frequencies come from jieba (https://github.com/fxsjy/jieba), MIT licence, Copyright (c) 2013 Sun Junyi.
                """,
            links: [.init("librime licence", "https://github.com/rime/librime/blob/master/LICENSE"),
                    .init("OpenCC licence", "https://github.com/BYVoid/OpenCC/blob/master/LICENSE"),
                    .init("jieba licence", "https://github.com/fxsjy/jieba/blob/master/LICENSE")]),
        LicenceCredit(
            title: "Word levels",
            notice: """
                Word levels come from the HSK 3.0 list at https://github.com/ivankra/hsk30, MIT licence, \
                Copyright (c) 2023 Ivan Krasilnikov, Copyright (c) 2021 Shawky, Copyright (c) 2021 Pleco Inc.
                """,
            links: [.init("HSK 3.0 list licence", "https://github.com/ivankra/hsk30/blob/master/LICENSE")]),
        LicenceCredit(
            title: "Character parts",
            notice: """
                Character parts come from cjk-decomp (https://github.com/amake/cjk-decomp), compiled by Gavin Grover and \
                used under the Apache License 2.0. The data was changed: converted to SQLite and each part given a role.
                """,
            links: [.init("Apache-2.0 licence", "https://www.apache.org/licenses/LICENSE-2.0"),
                    .init("cjk-decomp", "https://github.com/amake/cjk-decomp")]),
        LicenceCredit(
            title: "Radical forms",
            notice: """
                Which character a radical form stands for comes from the Unicode Character Database \
                (EquivalentUnifiedIdeograph.txt), Copyright (c) 1991-2026 Unicode, Inc., under the Unicode License v3.
                """,
            links: [.init("Unicode licence", "https://www.unicode.org/license.txt")]),
        LicenceCredit(
            title: "Example sentences",
            notice: "Example sentences come from Tatoeba (https://tatoeba.org), CC BY 2.0 FR, shared by its contributors.",
            links: [.init("Tatoeba", "https://tatoeba.org"),
                    .init("CC BY 2.0 FR licence", "https://creativecommons.org/licenses/by/2.0/fr/")]),
    ]
    public let searchPrompt = "汉字, pinyin or English"
    public let sampleText = "你好"
    /// Vision reports only 0.3, 0.5 or 1.0. 0.3 rejects nothing until device data says otherwise
    /// (008 research R1).
    public let minimumRecognitionConfidence: Float = 0.3
    public let segmenter: any WordSegmenting
    private let dictionary: DictionaryLookup

    private let bank: SentenceBank?

    public init(dictionary: DictionaryLookup, bank: SentenceBank? = nil) {
        self.dictionary = dictionary
        self.bank = bank
        segmenter = Segmenter(dictionary: dictionary)
    }

    public init(dictionaryAt url: URL, sentencesAt bankURL: URL? = nil) throws {
        self.init(dictionary: try CEDICTDictionary(url: url), bank: try bankURL.map(SentenceBank.init(url:)))
    }

    public func containsLearnableText(_ text: String) -> Bool {
        Han.contains(text)
    }

    public func isLearnable(_ word: WordToken) -> Bool {
        Han.isAllHan(word.text) && !word.readings.isEmpty
    }

    public func gloss(for text: String, native: Locale.Language) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard definitionLanguage.languageCode == native.languageCode else { return nil }
        let words = segmenter.words(in: trimmed)
        guard words.count == 1, words[0].text == trimmed else { return nil }
        return words[0].readings.first?.definitions.first
    }

    public func words(meaning: String, limit: Int) -> [WordToken] {
        dictionary.words(meaning: meaning, limit: limit)
    }

    public func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] {
        dictionary.commonWords(limit: limit, excluding: excluding)
            .filter { isLearnable($0) && $0.readings.first?.definitions.isEmpty == false }
    }

    public func learnableWords(after rank: Int, limit: Int,
                              skipping: ([String]) throws -> Set<String>) rethrows -> [RankedWord] {
        var found: [RankedWord] = []
        var last = rank
        while found.count < limit {
            let batch = dictionary.orderedWords(after: last, limit: max(limit - found.count, 50))
            guard let end = batch.last else { break }
            last = end.rank
            let skipped = try skipping(batch.map(\.word))
            for item in batch where found.count < limit && !skipped.contains(item.word) {
                let word = WordToken(text: item.word, readings: dictionary.readings(for: item.word))
                if isLearnable(word) { found.append(RankedWord(rank: item.rank, word: word)) }
            }
        }
        return found
    }

    public func levels(of words: [String]) -> [String: Int] {
        dictionary.levels(for: words)
    }

    public var themeNames: [String] { dictionary.themeNames }

    public func themes(of words: [String]) -> [String: [String]] {
        dictionary.themes(for: words)
    }

    public var startLevels: [Int] { Array(1...7) }

    /// HSK 3.0: levels 1-6, and 7 for the 7-9 band; no level is beyond the list.
    public func levelLabel(_ level: Int?) -> String? {
        switch level {
        case nil: "Beyond HSK"
        case 7: "HSK 7-9"
        case let level?: "HSK \(level)"
        }
    }

    /// The mean of log(frequency + 1) over the sentence's words as the segmenter cuts them. A word with no
    /// frequency counts 0. It does not fall back to a compound's characters.
    public func sentenceScore(_ text: String) -> SentenceScore? {
        let words = segmenter.words(in: text).map(\.text)
        guard !words.isEmpty else { return nil }
        let known = dictionary.frequencies(for: Array(Set(words)))
        let total = words.reduce(0.0) { $0 + log(Double(known[$1] ?? 0) + 1) }
        return SentenceScore(words: words.count, value: total / Double(words.count))
    }

    public var goodSentenceLines: SentenceLines? { dictionary.sentenceLines }

    /// Bank sentences that hold `word` as a word. The build indexed each by the words the segmenter cut from it,
    /// so a substring such as 大 in 大家 does not count.
    public func exampleSentences(containing word: String, limit: Int) -> [String] {
        bank?.sentences(containing: word, limit: limit) ?? []
    }

    public func breakdown(of word: String) -> [(character: String, breakdown: CharacterBreakdown?)]? {
        word.map(String.init).filter(Han.contains).map { ($0, dictionary.breakdown(ofCharacter: $0)) }
    }

    /// A definition without its trailing parenthetical note, such as "(CL:條|条[tiao2],道[dao4])".
    private static func withoutNote(_ definition: String) -> String {
        guard definition.hasSuffix(")"), let open = definition.range(of: " (", options: .backwards) else { return definition }
        return String(definition[..<open.lowerBound])
    }

    public var writingSystemName: String { "Chinese characters" }
    public func isWritten(_ scalar: Unicode.Scalar) -> Bool { Han.isHan(scalar) }

    public func commonParts(limit: Int) -> [CommonPart] { dictionary.commonParts(limit: limit) }

    public func breakdownLine(of character: String) -> String? {
        guard let breakdown = dictionary.breakdown(ofCharacter: character) else { return nil }
        let reading = dictionary.readings(for: character).first
        return breakdown.line(for: character, reading: reading?.pinyin, meaning: reading?.definitions.first.map(Self.withoutNote))
    }

    public func checkReading(_ typed: String, readings: [Reading]) -> ReadingCheck? {
        Pinyin.check(typed, against: readings)
    }

    /// Characters, toneless pinyin, or a definition (case-insensitive).
    public func matches(query: String, text: String, readings: [Reading]) -> Bool {
        let plain = Pinyin.plain(query)
        return text.contains(query)
            || readings.contains { reading in
                (!plain.isEmpty && reading.pinyinPlain.contains(plain))
                    || reading.definitions.contains { $0.range(of: query, options: [.caseInsensitive]) != nil }
            }
    }
}

extension SimplifiedChinese {
    public var typesByReading: Bool { true }
    public var readingAidName: String? { "pinyin" }

    private static let punctuation = [",": "，", ".": "。", "?": "？", "!": "！", ";": "；", ":": "：", "(": "（", ")": "）"]

    public func punctuation(for key: String) -> String? { Self.punctuation[key] }

    /// Han text is written without spaces, so wrapped lines join with none.
    public var lineSeparator: String { "" }

    /// Word-grouped pinyin: "你好，世界！" → "nǐhǎo， shìjiè！".
    public func sentenceReading(of text: String, words: [WordToken]) -> String? {
        Pinyin.sentence(text, words: words)
    }
}

extension Reading {
    /// How the word is said, in the learning language's reading system (pinyin for Chinese).
    public var pronunciation: String { pinyin }
}
