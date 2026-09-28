import Foundation

/// Simplified Chinese: Han characters, NLTokenizer + CC-CEDICT segmentation, pinyin readings.
public struct SimplifiedChinese: LearningLanguage {
    public let id = "zh-Hans"
    public let locale = Locale.Language(identifier: "zh-Hans")
    public let displayName = "Chinese (Simplified)"
    public let recognitionLanguages = [Locale.Language(identifier: "zh-Hans")]
    public let definitionLanguage = Locale.Language(identifier: "en")
    public let dictionaryAttribution =
        "Dictionary data from CC-CEDICT (https://cc-cedict.org), © MDBG, licensed under CC BY-SA 4.0."
    public let searchPrompt = "汉字, pinyin or English"
    public let sampleText = "你好"
    public let segmenter: any WordSegmenting

    public init(dictionary: DictionaryLookup) {
        segmenter = Segmenter(dictionary: dictionary)
    }

    public static func bundled() throws -> SimplifiedChinese {
        SimplifiedChinese(dictionary: try CEDICTDictionary.bundled())
    }

    public func containsLearnableText(_ text: String) -> Bool {
        Han.contains(text)
    }

    public func isLearnable(_ word: WordToken) -> Bool {
        Han.isAllHan(word.text) && !word.readings.isEmpty
    }

    /// Characters, toneless pinyin, or a definition (case-insensitive).
    public func matches(query: String, text: String, readings: [Reading]) -> Bool {
        let plain = Pinyin.plain(query)
        return text.contains(query)
            || readings.contains { reading in
                (!plain.isEmpty && reading.pinyinPlain.contains(plain))
                    || reading.definitions.contains { $0.localizedCaseInsensitiveContains(query) }
            }
    }
}

extension Reading {
    /// How the word is said, in the learning language's reading system (pinyin for Chinese).
    public var pronunciation: String { pinyin }
}
