import Foundation
import SQLite3
import SwiftData

/// The "To Learn" dictionaries, one per (learning, native) language pair,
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

    /// The shared store, only if the app has already made (and moved the list into) it; nil otherwise.
    /// Extensions use this: opening first would create an empty store and the old list would never move in.
    public static func sharedIfExists(appGroupID: String) throws -> VocabularyStore? {
        try existing(at: groupStoreURL(appGroupID: appGroupID))
    }

    static func existing(at url: URL) throws -> VocabularyStore? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try local(at: url)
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

    static let schema = Schema(versionedSchema: SchemaV5.self)

    let worker: StoreWorker
    let corrections: ReadCorrections

    /// Runs `work` on the store worker from a detached task. The worker's executor runs a job on the thread that
    /// enqueues it, so awaiting the worker straight from the main actor would run the fetches on the main thread.
    func offMain<T: Sendable>(_ work: @escaping @Sendable (StoreWorker) async throws -> T) async throws -> T {
        let worker = worker
        return try await Task.detached(priority: .userInitiated) { try await work(worker) }.value
    }

    private init(_ configuration: ModelConfiguration) throws {
        container = try ModelContainer(for: Self.schema, migrationPlan: VocabularyMigration.self,
                                       configurations: configuration)
        worker = StoreWorker(modelContainer: container)
        corrections = ReadCorrections(url: configuration.isStoredInMemoryOnly ? nil
            : configuration.url.deletingLastPathComponent().appending(path: "ReadCorrections.json"))
        if !configuration.isStoredInMemoryOnly { Self.ensureIndexes(at: configuration.url) }
    }

    /// SwiftData's lightweight migration doesn't create an index that is new in a schema version, so a store
    /// written before `Occasion.text` was indexed would never get it, nor one before `SchemaV4` the practice times'.
    /// Created here under the name SwiftData gives it in a new store, so both kinds of store match. Idempotent,
    /// and a failure only costs speed: the index is an optimization.
    static func ensureIndexes(at url: URL) {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { sqlite3_close(db); return }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 5_000)
        sqlite3_exec(db, "CREATE INDEX IF NOT EXISTS Z_Occasion_SwiftDataIndexOnBinarytext ON ZOCCASION (ZTEXT COLLATE BINARY)",
                     nil, nil, nil)
        // Practice's due and first-answer times (`SchemaV4`), likewise missing from a migrated store.
        sqlite3_exec(db, "CREATE INDEX IF NOT EXISTS Z_WordEntry_SwiftDataIndexOnBinarydueAt ON ZWORDENTRY (ZDUEAT)",
                     nil, nil, nil)
        sqlite3_exec(db, "CREATE INDEX IF NOT EXISTS Z_WordEntry_SwiftDataIndexOnBinaryintroducedAt ON ZWORDENTRY (ZINTRODUCEDAT)",
                     nil, nil, nil)
    }

    /// Links every learnable word (per `language`) to its occasion, creating entries at
    /// Familiarity 1 for new words. A word repeated in one occasion is one
    /// sighting; a passage whose id or text is already stored in this list is skipped. One save, so collection is all-or-nothing.
    /// Runs on the store worker, off the main actor.
    @discardableResult
    public func collect(_ occasions: [NewOccasion], language: any LearningLanguage,
                        native: String) async throws -> CollectionSummary {
        try await offMain { try await $0.collect(occasions, language: language, native: native) }
    }

    /// Merge/split in the word sheet: this occasion's sightings move from `removing` to `adding`
    /// (created even without readings — the user says they are words). Entries left
    /// with no sightings are deleted. One save; an unknown occasion is a no-op.
    public func correct(occasion id: UUID, removing: [String], adding: [WordToken],
                        reading: String? = nil, language: String = defaultLanguage,
                        native: String = defaultNative) throws {
        try context.correct(occasion: id, removing: removing, adding: adding, reading: reading, language: language,
                            native: native)
    }

    /// A word report says this sighting was a picture, not text: it leaves every
    /// word it produced, words left with no sightings are removed, and the occasion
    /// and its crop are deleted. One save; an unknown occasion is a no-op.
    public func removeOccasion(_ id: UUID) throws {
        forgetCorrections(for: try context.removeOccasion(id))
    }

    /// The owner deletes a sentence or picture (001 Story 12): the sighting, with its reading, translation and crop,
    /// leaves every word it gave, and so does every other sighting with the same passage text that one of those words
    /// has. The words stay in To Learn, even with no sighting left, and their counts drop. Off the main actor;
    /// one save; an unknown id is a no-op.
    /// Returns the ids of every sighting removed.
    @discardableResult
    public func removeSighting(_ id: UUID) async throws -> [UUID] {
        let result = try await offMain { try await $0.removeSighting(id) }
        forgetCorrections(for: result.unstored)
        return result.removed
    }

    /// `removeSighting` for every stored sighting of these passage texts in the list. For a capture whose passage was
    /// already stored by an earlier capture, the sighting kept is that one, whatever id the capture gave its own.
    public func removeSightings(ofTexts texts: [String], language: String, native: String) async throws {
        let result = try await offMain {
            try await $0.removeSightings(ofTexts: texts, language: language, native: native)
        }
        forgetCorrections(for: result.unstored)
    }

    /// A word report corrects misread characters: the passage text becomes `text`
    /// and its sightings move from the old words to `words`, as a merge/split does.
    /// A passage whose corrected text is already stored in this list is dropped instead.
    public func replaceText(occasion id: UUID, with text: String, words: [WordToken], reading: String?,
                            language: String, native: String) throws {
        forgetCorrections(for: try context.replaceText(occasion: id, with: text, words: words, reading: reading,
                                                       language: language, native: native))
    }

    /// `removeOccasion`, run on the store worker off the main actor: a capture's re-read corrects many passages.
    public func removeOccasionInBackground(_ id: UUID) async throws {
        forgetCorrections(for: try await offMain { try await $0.removeOccasion(id) })
    }

    /// `replaceText`, run on the store worker off the main actor.
    public func replaceTextInBackground(occasion id: UUID, with text: String, words: [WordToken], reading: String?,
                                        language: String, native: String) async throws {
        let removed = try await offMain {
            try await $0.replaceText(occasion: id, with: text, words: words, reading: reading, language: language,
                                     native: native)
        }
        forgetCorrections(for: removed)
    }

    /// Deletes the entry, and every occasion no other entry uses, so no orphaned crop remains, and the remembered
    /// re-read corrections that led to those passages.
    public func delete(_ entry: VocabEntry) throws {
        let orphans = entry.occasions.filter { occasion in occasion.entries.allSatisfy { $0 === entry } }
        let texts = orphans.map(\.text)
        context.delete(entry)
        orphans.forEach(context.delete)
        try context.save()
        forgetCorrections(for: try context.unstored(texts))
    }

    /// The passages with these texts are gone from the store: no remembered correction may lead to them.
    private func forgetCorrections(for texts: [String]) {
        guard !texts.isEmpty else { return }
        corrections.forget(sentences: texts)
    }

    /// The list for `language` → `native`; `query` is matched by the language (005-language-selection `matches`).
    /// `words` limits it to those words (a capture's new words).
    public func entries(in language: any LearningLanguage, native: String, familiarity: Familiarity? = nil,
                        matching query: String? = nil, sort: EntrySort = .newest,
                        words: [String]? = nil) throws -> [VocabEntry] {
        let descriptor = VocabEntry.listDescriptor(language: language.id, native: native, familiarity: familiarity,
                                                   sort: sort, words: words)
        return try context.fetch(descriptor).matching(query, in: language)
    }

    /// The rows of the To Learn list, built off the main actor: the fetch, the search match and each row's
    /// decoded reading all happen on the store's own context, and only values come back.
    public func listItems(in language: any LearningLanguage, native: String, familiarity: Familiarity? = nil,
                          matching query: String? = nil, sort: EntrySort = .newest,
                          words: [String]? = nil) async throws -> [EntryListItem] {
        try await offMain {
            try await $0.listItems(in: language, native: native, familiarity: familiarity, matching: query, sort: sort,
                                   words: words)
        }
    }

    /// The stored words the list rows with these ids stand for, in one query; a word deleted since is absent.
    public func entries(withIDs ids: [PersistentIdentifier]) throws -> [VocabEntry] {
        try context.fetch(FetchDescriptor<VocabEntry>(predicate: #Predicate { ids.contains($0.persistentModelID) }))
    }

    /// Records translations of stored occasions, in the native language of the list they were collected into;
    /// unknown ids are ignored. One fetch and one save for the whole batch, on the store worker off the main actor;
    /// sightings the main context has loaded are updated to match, so an open detail shows them.
    public func setTranslationsInBackground(_ translations: [UUID: String]) async throws {
        guard !translations.isEmpty else { return }
        let saved = try await offMain { try await $0.setTranslations(translations) }
        // The main context does not see the worker's save: set the value on the sightings it has loaded (a detail
        // that is open), by identifier, with no fetch.
        for id in saved {
            if let occasion: Occasion = context.registeredModel(for: id), let text = translations[occasion.id] {
                occasion.translation = text
            }
        }
    }

    /// Stored translations by passage text, for passages already collected into the list for
    /// `language` → `native`. One query off the main actor;
    /// texts with no stored translation are absent.
    public func translations(forPassages texts: [String], language: String = defaultLanguage,
                             native: String = defaultNative) async throws -> [String: String] {
        // A passage the second read corrected is stored under the corrected text; its first read maps to it.
        let corrected = Dictionary(texts.compactMap { text in corrections.corrected(text).map { (text, $0) } },
                                   uniquingKeysWith: { first, _ in first })
        let wanted = Array(Set(texts).union(corrected.values))
        let found = try await offMain { try await $0.translations(forPassages: wanted, language: language, native: native) }
        var result = found.filter { texts.contains($0.key) }
        for (text, fixed) in corrected where result[text] == nil {
            if let translation = found[fixed] { result[text] = translation }
        }
        return result
    }

    /// The second read changed a passage's text from `first` to `corrected`, stored as the sightings of `occasions`
    /// (only those collection stores; a sentence with no learnable word is never stored, so never deleted): a
    /// later first read of `first` finds the stored translation of `corrected`. Done off the main actor, before the
    /// store edit that removes the old sentences, so a chain of corrections is re-pointed before it is forgotten.
    public func recordReadCorrection(first: String, corrected: String, occasions: [NewOccasion],
                                     language: any LearningLanguage) async {
        let corrections = corrections
        let sentences = NewOccasion.storable(occasions, in: language).map(\.0.text)
        guard !sentences.isEmpty else { return }
        await Task.detached(priority: .utility) {
            corrections.record(first: first, corrected: corrected, sentences: sentences)
        }.value
    }

    /// Sets familiarity by hand; the word's practice run and schedule restart from that level.
    public func setFamiliarity(_ level: Familiarity, for entry: VocabEntry, at now: Date = .now) throws {
        entry.apply(level, at: now)
        try context.save()
    }

    /// Familiarity per stored word, for the words in the list for `language` → `native`; words not
    /// in the list are absent.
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

    func occasion(_ id: UUID) throws -> Occasion? { try context.occasion(id) }

    func findOrCreate(_ word: WordToken, language: String, native: String, at date: Date,
                      familiarity: Familiarity = .unfamiliar) throws -> (VocabEntry, isNew: Bool) {
        try context.findOrCreate(word, language: language, native: native, at: date, familiarity: familiarity)
    }

    func unlink(_ entry: VocabEntry, _ occasion: Occasion) { context.unlink(entry, occasion) }

    public func entry(for text: String, language: String = defaultLanguage,
                      native: String = defaultNative) throws -> VocabEntry? {
        try context.wordEntry(for: text, language: language, native: native)
    }

    public func count() throws -> Int {
        try context.fetchCount(FetchDescriptor<VocabEntry>())
    }

    func occasionCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<Occasion>())
    }
}

extension VocabEntry {
    /// One predicate for every filter; 0 and nil mean "any".
    static func listDescriptor(language id: String, native: String, familiarity: Familiarity?, sort: EntrySort,
                               words: [String]?) -> FetchDescriptor<VocabEntry> {
        let raw = familiarity?.rawValue ?? 0
        let texts = words ?? []
        let limited = words != nil
        let predicate = #Predicate<VocabEntry> {
            $0.languageRaw == id && $0.nativeRaw == native && (raw == 0 || $0.familiarityRaw == raw)
                && (!limited || texts.contains($0.text))
        }
        let order: [SortDescriptor<VocabEntry>] = switch sort {
        case .newest: [SortDescriptor(\.createdAt, order: .reverse)]
        case .mostSeen: [SortDescriptor(\.sightingCount, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)]
        }
        return FetchDescriptor(predicate: predicate, sortBy: order)
    }
}

extension Array where Element == VocabEntry {
    /// The entries `language` says match `query` (it needs the decoded readings, so this cannot be a predicate).
    func matching(_ query: String?, in language: any LearningLanguage) -> [VocabEntry] {
        guard let query = query?.trimmingCharacters(in: .whitespaces), !query.isEmpty else { return self }
        return filter { language.matches(query: query, text: $0.text, readings: $0.readings) }
    }
}
