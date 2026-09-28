# Contract: LiteracyKit public API (feature 001)

The UI-free surface the app (and later the keyboard extension) depends on. Signatures are
indicative; names and responsibilities are the contract.

## Recognition

```swift
public struct Passage: Identifiable, Sendable {
    public let id: UUID
    public let text: String
    public let boundingBox: CGRect      // normalized 0…1, top-left origin
    public var translation: String?
}

public protocol TextRecognizing: Sendable {
    /// Returns passages containing at least one Han character, top-to-bottom order.
    func passages(in image: CGImage) async throws -> [Passage]
}
public struct VisionTextRecognizer: TextRecognizing { … }
```

## Translation

```swift
public enum TranslationAvailability: Sendable { case installed, downloadable, unsupported }

public protocol PassageTranslating: Sendable {
    func availability() async -> TranslationAvailability
    /// Fills `translation` for each passage; throws only on unexpected failure.
    func translate(_ passages: [Passage]) async throws -> [Passage]
}
public struct AppleTranslator: PassageTranslating { … }   // zh-Hans → en
```

## Dictionary & segmentation

```swift
public struct Reading: Codable, Hashable, Sendable {
    public let pinyin: String; public let pinyinPlain: String; public let definitions: [String]
}

public protocol DictionaryLookup: Sendable {
    func readings(for simplified: String) -> [Reading]   // [] when absent
    func contains(_ simplified: String) -> Bool
}
public final class CEDICTDictionary: DictionaryLookup { public static func bundled() throws -> Self }

public struct WordToken: Hashable, Sendable {
    public let text: String; public let readings: [Reading]
}

public struct Segmenter: Sendable {
    public init(dictionary: DictionaryLookup)
    /// Chinese words only (punctuation, digits, Latin dropped), in order.
    public func words(in text: String) -> [WordToken]
    /// FR-009 corrections.
    public func merge(_ tokens: [WordToken], at index: Int) -> [WordToken]   // index & index+1
    public func split(_ tokens: [WordToken], at index: Int) -> [WordToken]   // into characters
}
```

## Vocabulary store

```swift
public enum PriorityTier: Int, Codable, CaseIterable, Sendable { case now, later, rarely }
public enum CaptureOrigin: String, Codable, Sendable { case screenshot, keyboard }

public struct NewSource: Sendable {
    public let sentence: String; public let cropJPEG: Data
    public let origin: CaptureOrigin; public let capturedAt: Date
}

@MainActor public final class VocabularyStore {
    public static func shared(appGroupID: String) throws -> VocabularyStore
    public static func inMemory() throws -> VocabularyStore            // tests
    /// Inserts new entries or appends a source to existing ones (FR-012). One transaction.
    public func save(_ words: [WordToken], source: NewSource) throws
    public func savedSet(among simplified: [String]) throws -> Set<String>   // FR-013
    public func entries(tier: PriorityTier?, matching query: String?) throws -> [VocabEntry]
    public func pushBack(_ entry: VocabEntry) throws                    // now→later→rarely→rarely
    public func bringForward(_ entry: VocabEntry) throws                // → now
}
```

Search (`matching`) matches substring of `simplified`, of any reading's `pinyinPlain` against the
query with tones and spaces stripped, or case-insensitive substring of any definition.

## Imaging

```swift
public enum Crop {
    /// Crops normalized `box` from `image` with padding, scales to ≤ 600 px, JPEG q 0.7.
    public static func jpeg(from image: CGImage, box: CGRect) throws -> Data
}
public enum Geometry {
    /// Vision (bottom-left normalized) → top-left normalized.
    public static func topLeft(fromVision box: CGRect) -> CGRect
}
```
