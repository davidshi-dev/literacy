import Foundation
import SwiftData

/// The "To Learn" dictionary, shared by the app and (later) its extensions via an App Group.
@MainActor
public final class VocabularyStore {
    public static let defaultLanguage = "zh-Hans"
    /// Store file name (`Vocabulary.store`); 001's store is imported into it (research R3).
    static let storeName = "Vocabulary"

    public let container: ModelContainer
    var context: ModelContext { container.mainContext }

    public static func shared(appGroupID: String) throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(storeName, schema: schema, groupContainer: .identifier(appGroupID)))
    }

    /// App-private store, for builds without the App Group (Personal Team signing).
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

    /// Links every Chinese word with a dictionary entry to its occasion, creating entries at
    /// Familiarity 1 for new words (spec FR-001–FR-005). A word repeated in one occasion is one
    /// sighting; occasions already stored are skipped. One save, so collection is all-or-nothing.
    @discardableResult
    public func collect(_ occasions: [NewOccasion], language: String = defaultLanguage) throws -> CollectionSummary {
        var touched = Set<String>()
        var created = 0
        for new in occasions where try occasion(new.id) == nil {
            let words = new.words.filter { !$0.readings.isEmpty && Han.isAllHan($0.text) }
            guard !words.isEmpty else { continue }
            let occasion = Occasion(id: new.id, text: new.text, pinyin: new.pinyin, cropJPEG: new.cropJPEG,
                                    origin: new.origin, capturedAt: new.capturedAt)
            context.insert(occasion)
            for word in words where !occasion.entries.contains(where: { $0.text == word.text }) {
                let (entry, isNew) = try findOrCreate(word, language: language, at: new.capturedAt)
                link(entry, occasion)
                touched.insert(word.text)
                if isNew { created += 1 }
            }
        }
        try context.save()
        return CollectionSummary(words: touched.count, new: created)
    }

    /// Merge/split in the word sheet: this occasion's sightings move from `removing` to `adding`
    /// (created even without readings — the user says they are words, research R4). Entries left
    /// with no sightings are deleted (FR-009). One save; an unknown occasion is a no-op.
    public func correct(occasion id: UUID, removing: [String], adding: [WordToken],
                        pinyin: String? = nil, language: String = defaultLanguage) throws {
        guard let occasion = try occasion(id) else { return }
        if let pinyin { occasion.pinyin = pinyin }
        var unlinked: [VocabEntry] = []
        for text in removing {
            guard let entry = occasion.entries.first(where: { $0.text == text }) else { continue }
            unlink(entry, occasion)
            unlinked.append(entry)
        }
        for word in adding where !occasion.entries.contains(where: { $0.text == word.text }) {
            let (entry, _) = try findOrCreate(word, language: language, at: occasion.capturedAt)
            link(entry, occasion)
        }
        for entry in unlinked where entry.sightingCount == 0 {
            context.delete(entry)
        }
        try context.save()
    }

    /// Deletes the entry, and every occasion no other entry uses, so no orphaned crop remains
    /// (FR-018, research R7).
    public func delete(_ entry: VocabEntry) throws {
        let orphans = entry.occasions.filter { occasion in occasion.entries.allSatisfy { $0 === entry } }
        context.delete(entry)
        orphans.forEach(context.delete)
        try context.save()
    }

    /// `query` matches characters, toneless pinyin, or English (case-insensitive).
    public func entries(language: String = defaultLanguage, familiarity: Familiarity? = nil,
                        matching query: String? = nil, sort: EntrySort = .newest) throws -> [VocabEntry] {
        let predicate: Predicate<VocabEntry>
        if let raw = familiarity?.rawValue {
            predicate = #Predicate { $0.languageRaw == language && $0.familiarityRaw == raw }
        } else {
            predicate = #Predicate { $0.languageRaw == language }
        }
        let order: [SortDescriptor<VocabEntry>] = switch sort {
        case .newest: [SortDescriptor(\.createdAt, order: .reverse)]
        case .mostSeen: [SortDescriptor(\.sightingCount, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)]
        }
        let entries = try context.fetch(FetchDescriptor(predicate: predicate, sortBy: order))
        guard let query = query?.trimmingCharacters(in: .whitespaces), !query.isEmpty else { return entries }
        let plain = Pinyin.plain(query)
        return entries.filter { entry in
            entry.text.contains(query)
                || entry.readings.contains { reading in
                    (!plain.isEmpty && reading.pinyinPlain.contains(plain))
                        || reading.definitions.contains { $0.localizedCaseInsensitiveContains(query) }
                }
        }
    }

    /// Records English translations of stored occasions (spec FR-005b); unknown ids are ignored.
    public func setTranslations(_ translations: [UUID: String]) throws {
        guard !translations.isEmpty else { return }
        for (id, english) in translations {
            try occasion(id)?.translation = english
        }
        try context.save()
    }

    public func setFamiliarity(_ level: Familiarity, for entry: VocabEntry) throws {
        entry.familiarity = level
        try context.save()
    }

    /// Sighting count per stored word; words not in the list are absent.
    public func sightingCounts(for texts: [String], language: String = defaultLanguage) throws -> [String: Int] {
        let descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && texts.contains($0.text)
        })
        return Dictionary(uniqueKeysWithValues: try context.fetch(descriptor).map { ($0.text, $0.sightingCount) })
    }

    func occasion(_ id: UUID) throws -> Occasion? {
        var descriptor = FetchDescriptor<Occasion>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Existing entry for the word, or a new one inserted into the context.
    func findOrCreate(_ word: WordToken, language: String, at date: Date,
                      familiarity: Familiarity = .unfamiliar) throws -> (VocabEntry, isNew: Bool) {
        if let existing = try entry(for: word.text, language: language) { return (existing, false) }
        let entry = VocabEntry(language: language, text: word.text, readings: word.readings, createdAt: date,
                               familiarity: familiarity)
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

    public func entry(for text: String, language: String = defaultLanguage) throws -> VocabEntry? {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.text == text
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
