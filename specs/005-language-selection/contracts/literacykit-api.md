# Contract: LiteracyKit language API (005)

```swift
public protocol WordSegmenting: Sendable {
    func words(in text: String) -> [WordToken]
    func tokens(_ words: [String]) -> [WordToken]
    func merge(_ tokens: [WordToken], at index: Int) -> [WordToken]
    func split(_ tokens: [WordToken], at index: Int) -> [WordToken]
}
extension Segmenter: WordSegmenting {}          // unchanged methods

public protocol LearningLanguage: Sendable {
    var id: String { get }                        // BCP-47, stored in VocabEntry.languageRaw (001)
    var locale: Locale.Language { get }
    var displayName: String { get }               // English
    var recognitionLanguages: [Locale.Language] { get }
    var definitionLanguage: Locale.Language { get }
    var dictionaryAttribution: String { get }
    var segmenter: any WordSegmenting { get }
    func containsLearnableText(_ text: String) -> Bool
    func isLearnable(_ word: WordToken) -> Bool
    func matches(query: String, text: String, readings: [Reading]) -> Bool
}

public struct SimplifiedChinese: LearningLanguage {
    public init(dictionary: DictionaryLookup)
    public static func bundled() throws -> SimplifiedChinese
}

public enum LearningLanguages {
    public static let supported: [String]          // ["zh-Hans"]
    public static let defaultID: String            // "zh-Hans"
    public static func load(_ id: String) throws -> any LearningLanguage
}

public struct LanguagePair: Equatable, Sendable {
    public var learning: String
    public var native: Locale.Language
}

public struct LanguageSettingsStore: @unchecked Sendable {
    public init(defaults: UserDefaults)
    public var pair: LanguagePair { get nonmutating set }
    public var fellBack: Bool { get nonmutating set }
}

public protocol TranslationCatalog: Sendable {
    func supportedLanguages() async -> [Locale.Language]
    func availability(from: Locale.Language, to: Locale.Language) async -> TranslationAvailability
}
public struct SystemTranslationCatalog: TranslationCatalog { public init() }

public enum NativeLanguageOptions {
    public static func load(learning: Locale.Language, catalog: some TranslationCatalog) async -> [Locale.Language]
}

public enum LanguageNames {
    public static func english(_ language: Locale.Language) -> String
}

extension Reading { public var pronunciation: String { get } }   // = pinyin
```

Changed signatures:

- `AppleTranslator.init(source: Locale.Language, target: Locale.Language)` (was fixed zh-Hans → en).
- `VisionTextRecognizer.init(language: any LearningLanguage, native: Locale.Language)`.
- `CapturePipeline.Result.noChinese` → `.noLearnableText`. Order guarantee unchanged: the first
  `.ready` precedes every translation (001 relies on it). `Passage.id` unchanged.
