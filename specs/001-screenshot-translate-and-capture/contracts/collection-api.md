# Contract: LiteracyKit API changes (feature 003)

A delta on [001's contract](../../001-screenshot-translate-and-capture/contracts/literacykit-api.md).
Signatures are indicative; names and responsibilities are the contract. Everything here is
UI-free and tested with `swift test`.

## Removed

- `PriorityTier`, `VocabSource`, `NewSource`
- `VocabularyStore.save(_:source:)`, `savedSet(among:)`, `pushBack(_:)`, `bringForward(_:)`
- `VocabEntry.tier`, `VocabEntry.sources`

## Models

```swift
public enum Familiarity: Int, CaseIterable, Codable, Sendable {
    case unfamiliar = 1, recognize, know, confident, fullyFamiliar
}

// VocabEntry: `simplified` renamed `text`; gains language (BCP-47 String), familiarity (get),
// sightingCount, occasions ([Occasion]). Unique by (language, text).
// Store methods below take `language: String = "zh-Hans"`; spec 005 passes the real value.
// Occasion: id, text, pinyin (String?), translation (String?), cropJPEG (Data?), origin,
// capturedAt, entries
```

## Preparing a capture (pure, off the main actor)

```swift
public struct NewOccasion: Sendable {
    public let id: UUID; public let text: String; public let pinyin: String?
    public let cropJPEG: Data?
    public let origin: CaptureOrigin; public let capturedAt: Date
    public let words: [WordToken]
}

public enum Collector {
    /// One occasion per passage: its words (segmented), and one crop of its area.
    static func occasions(for passages: [Passage], in image: CGImage,
                          segmenter: Segmenter, at date: Date) throws -> [NewOccasion]
}
```

## Pinyin

```swift
/// Passage pinyin from its segmented words: each word's first reading with syllable spaces
/// removed ("tiānqì"), words separated by spaces, non-Chinese text kept as is, words without a
/// reading kept as characters.
static func Pinyin.sentence(_ text: String, words: [WordToken]) -> String
```

## VocabularyStore (@MainActor)

```swift
public struct CollectionSummary: Equatable, Sendable { public let words: Int; public let new: Int }
public enum EntrySort: Sendable { case newest, mostSeen }

/// Links every word that has readings (and is all Han) to its occasion, creating entries at
/// Familiarity 1. A word repeated in one occasion is linked once. Occasions whose id is already
/// stored are skipped. One save.
func collect(_ occasions: [NewOccasion], language: String = "zh-Hans") throws -> CollectionSummary

/// Merge/split for one occasion: unlink `removing`, link `adding` (created even without
/// readings), delete entries left with no sightings. One save.
func correct(occasion id: UUID, removing: [String], adding: [WordToken],
             pinyin: String? = nil, language: String = "zh-Hans") throws

/// Records English translations for stored occasions; unknown ids are ignored. One save.
func setTranslations(_ translations: [UUID: String]) throws

func setFamiliarity(_ level: Familiarity, for entry: VocabEntry) throws

/// Deletes the entry and any occasion left without entries.
func delete(_ entry: VocabEntry) throws

func entries(language: String = "zh-Hans", familiarity: Familiarity? = nil,
             matching query: String? = nil, sort: EntrySort = .newest) throws -> [VocabEntry]

/// Sighting count per word, for the word sheet ("new" when 1).
func sightingCounts(for texts: [String], language: String = "zh-Hans") throws -> [String: Int]

/// Imports a 001 store (research R3); every entry gets language "zh-Hans". Throws, leaving both stores unchanged, on any failure or
/// count mismatch. Returns the number of entries imported.
func importLegacy(from url: URL) throws -> Int
```

Changed: `entry(for text: String, language: String = "zh-Hans")`. Unchanged: `count()`, the factories (`shared`, `local`, `inMemory`), which now open
`SchemaV2` under the file name `Vocabulary.store`.
