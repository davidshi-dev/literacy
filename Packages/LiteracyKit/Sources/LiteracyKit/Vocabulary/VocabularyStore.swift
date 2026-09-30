import Foundation
import SwiftData

/// The "To Learn" dictionaries, one per (learning, native) language pair (005-language-selection FR-007a),
/// shared by the app and (later) its extensions via an App Group.
@MainActor
public final class VocabularyStore {
    /// Defaults for calls that only need ids: the first pair.
    public static let defaultLanguage = LanguagePair.initial.learning
    public static let defaultNative = LanguagePair.initial.native.minimalIdentifier
    /// Store file name (`Vocabulary.store`).
    static let storeName = "Vocabulary"

    public let container: ModelContainer
    var context: ModelContext { container.mainContext }

    public static func shared(appGroupID: String) throws -> VocabularyStore {
        try VocabularyStore(groupConfiguration(appGroupID))
    }

    /// Where the shared store file lives, for `StoreMigration`.
    public static func groupStoreURL(appGroupID: String) -> URL {
        groupConfiguration(appGroupID).url
    }

    private static func groupConfiguration(_ appGroupID: String) -> ModelConfiguration {
        ModelConfiguration(storeName, schema: schema, groupContainer: .identifier(appGroupID))
    }

    /// A store at a given file: the app's old container, read by `StoreMigration`.
    public static func local(at url: URL) throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(storeName, schema: schema, url: url))
    }

    public static func inMemory() throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(storeName, schema: schema, isStoredInMemoryOnly: true))
    }

    static let schema = Schema(versionedSchema: SchemaV2.self)

    private init(_ configuration: ModelConfiguration) throws {
        container = try ModelContainer(for: Self.schema, configurations: configuration)
    }

    /// Links every learnable word (per `language`) to its occasion, creating entries at
    /// Familiarity 1 for new words (001-screenshot-translate-and-capture FR-021–FR-024). A word repeated in one occasion is one
    /// sighting; a passage whose id or text is already stored in this list is skipped (FR-040). One save, so collection is all-or-nothing.
    @discardableResult
    public func collect(_ occasions: [NewOccasion], language: any LearningLanguage,
                        native: String) throws -> CollectionSummary {
        var touched = Set<String>()
        var created = 0
        // A repeated screenshot passage is one sighting (001 FR-040); every insertion by keyboard is one.
        for new in occasions where try occasion(new.id) == nil
            && (new.origin == .keyboard || !storedText(new.text, language: language.id, native: native)) {
            let words = new.words.filter(language.isLearnable)
            guard !words.isEmpty else { continue }
            let occasion = Occasion(id: new.id, text: new.text, reading: new.reading, translation: new.translation,
                                    cropJPEG: new.cropJPEG, origin: new.origin, capturedAt: new.capturedAt)
            context.insert(occasion)
            for word in words where !occasion.entries.contains(where: { $0.text == word.text }) {
                let (entry, isNew) = try findOrCreate(word, language: language.id, native: native, at: new.capturedAt)
                link(entry, occasion)
                touched.insert(word.text)
                if isNew { created += 1 }
            }
        }
        try context.save()
        return CollectionSummary(words: touched.count, new: created)
    }

    /// Merge/split in the word sheet: this occasion's sightings move from `removing` to `adding`
    /// (created even without readings — the user says they are words). Entries left
    /// with no sightings are deleted (FR-009). One save; an unknown occasion is a no-op.
    public func correct(occasion id: UUID, removing: [String], adding: [WordToken],
                        reading: String? = nil, language: String = defaultLanguage,
                        native: String = defaultNative) throws {
        guard let occasion = try occasion(id) else { return }
        if let reading { occasion.reading = reading }
        var unlinked: [VocabEntry] = []
        for text in removing {
            guard let entry = occasion.entries.first(where: { $0.text == text }) else { continue }
            unlink(entry, occasion)
            unlinked.append(entry)
        }
        for word in adding where !occasion.entries.contains(where: { $0.text == word.text }) {
            let (entry, _) = try findOrCreate(word, language: language, native: native, at: occasion.capturedAt)
            link(entry, occasion)
        }
        for entry in unlinked where entry.sightingCount == 0 {
            context.delete(entry)
        }
        try context.save()
    }

    /// A word report says this sighting was a picture, not text (008-recognition-quality FR-014): it leaves every
    /// word it produced, words left with no sightings are removed (001-screenshot-translate-and-capture FR-030), and the occasion
    /// and its crop are deleted. One save; an unknown occasion is a no-op.
    public func removeOccasion(_ id: UUID) throws {
        guard let occasion = try occasion(id) else { return }
        let entries = occasion.entries
        for entry in entries { unlink(entry, occasion) }
        for entry in entries where entry.sightingCount == 0 { context.delete(entry) }
        context.delete(occasion)
        try context.save()
    }

    /// A word report corrects misread characters (008-recognition-quality FR-015): the passage text becomes `text`
    /// and its sightings move from the old words to `words`, as a merge/split does (001-screenshot-translate-and-capture FR-029).
    /// A passage whose corrected text is already stored in this list is dropped instead (FR-040).
    public func replaceText(occasion id: UUID, with text: String, words: [WordToken], reading: String?,
                            language: String, native: String) throws {
        guard let occasion = try occasion(id) else { return }
        if text != occasion.text, try storedText(text, language: language, native: native) {
            return try removeOccasion(id)
        }
        occasion.text = text
        let new = Set(words.map(\.text))
        let old = occasion.entries.map(\.text)
        try correct(occasion: id, removing: old.filter { !new.contains($0) },
                    adding: words.filter { !old.contains($0.text) }, reading: reading, language: language, native: native)
    }

    /// Deletes the entry, and every occasion no other entry uses, so no orphaned crop remains
    /// (001-screenshot-translate-and-capture FR-039).
    public func delete(_ entry: VocabEntry) throws {
        let orphans = entry.occasions.filter { occasion in occasion.entries.allSatisfy { $0 === entry } }
        context.delete(entry)
        orphans.forEach(context.delete)
        try context.save()
    }

    /// The list for `language` → `native`; `query` is matched by the language (005-language-selection `matches`).
    public func entries(in language: any LearningLanguage, native: String, familiarity: Familiarity? = nil,
                        matching query: String? = nil, sort: EntrySort = .newest) throws -> [VocabEntry] {
        let id = language.id
        let predicate: Predicate<VocabEntry>
        if let raw = familiarity?.rawValue {
            predicate = #Predicate { $0.languageRaw == id && $0.nativeRaw == native && $0.familiarityRaw == raw }
        } else {
            predicate = #Predicate { $0.languageRaw == id && $0.nativeRaw == native }
        }
        let order: [SortDescriptor<VocabEntry>] = switch sort {
        case .newest: [SortDescriptor(\.createdAt, order: .reverse)]
        case .mostSeen: [SortDescriptor(\.sightingCount, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)]
        }
        let entries = try context.fetch(FetchDescriptor(predicate: predicate, sortBy: order))
        guard let query = query?.trimmingCharacters(in: .whitespaces), !query.isEmpty else { return entries }
        return entries.filter { language.matches(query: query, text: $0.text, readings: $0.readings) }
    }

    /// Records translations of stored occasions (001-screenshot-translate-and-capture FR-026), in the native language of the
    /// list they were collected into; unknown ids are ignored.
    public func setTranslations(_ translations: [UUID: String]) throws {
        guard !translations.isEmpty else { return }
        for (id, text) in translations {
            try occasion(id)?.translation = text
        }
        try context.save()
    }

    /// Stored translations by passage text, for passages already collected into the list for
    /// `language` → `native` (001-screenshot-translate-and-capture FR-041). One query; texts with
    /// no stored translation are absent.
    public func translations(forPassages texts: [String], language: String = defaultLanguage,
                             native: String = defaultNative) throws -> [String: String] {
        let descriptor = FetchDescriptor<Occasion>(predicate: #Predicate {
            $0.translation != nil && texts.contains($0.text)
        })
        var found: [String: String] = [:]
        for occasion in try context.fetch(descriptor) {
            guard let translation = occasion.translation,
                  occasion.entries.contains(where: { $0.languageRaw == language && $0.nativeRaw == native })
            else { continue }
            found[occasion.text] = translation
        }
        return found
    }

    public func setFamiliarity(_ level: Familiarity, for entry: VocabEntry) throws {
        entry.familiarity = level
        try context.save()
    }

    /// Familiarity per stored word, for the words in the list for `language` → `native`; words not
    /// in the list are absent (004-keyboard-translate-and-capture FR-017).
    public func familiarities(for texts: [String], language: String = defaultLanguage,
                              native: String = defaultNative) throws -> [String: Familiarity] {
        let descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && texts.contains($0.text)
        })
        return Dictionary(uniqueKeysWithValues: try context.fetch(descriptor).map { ($0.text, $0.familiarity) })
    }

    /// Sighting count per stored word; words not in the list are absent.
    public func sightingCounts(for texts: [String], language: String = defaultLanguage,
                               native: String = defaultNative) throws -> [String: Int] {
        let descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && texts.contains($0.text)
        })
        return Dictionary(uniqueKeysWithValues: try context.fetch(descriptor).map { ($0.text, $0.sightingCount) })
    }

    /// Whether this list already holds a passage with exactly this text.
    func storedText(_ text: String, language: String, native: String) throws -> Bool {
        let descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { $0.text == text })
        return try context.fetch(descriptor).contains { occasion in
            occasion.entries.contains { $0.languageRaw == language && $0.nativeRaw == native }
        }
    }

    func occasion(_ id: UUID) throws -> Occasion? {
        var descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Existing entry for the word, or a new one inserted into the context.
    func findOrCreate(_ word: WordToken, language: String, native: String, at date: Date,
                      familiarity: Familiarity = .unfamiliar) throws -> (VocabEntry, isNew: Bool) {
        if let existing = try entry(for: word.text, language: language, native: native) { return (existing, false) }
        let entry = VocabEntry(language: language, native: native, text: word.text, readings: word.readings,
                               createdAt: date, familiarity: familiarity)
        context.insert(entry)
        return (entry, true)
    }

    func link(_ entry: VocabEntry, _ occasion: Occasion) {
        entry.occasions.append(occasion)
        entry.sightingCount += 1
    }

    func unlink(_ entry: VocabEntry, _ occasion: Occasion) {
        entry.occasions.removeAll { $0.id == occasion.id }
        entry.sightingCount -= 1
    }

    public func entry(for text: String, language: String = defaultLanguage,
                      native: String = defaultNative) throws -> VocabEntry? {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.text == text
        })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    public func count() throws -> Int {
        try context.fetchCount(FetchDescriptor<VocabEntry>())
    }

    func occasionCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<Occasion>())
    }
}
