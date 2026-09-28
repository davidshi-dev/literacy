import Foundation
import SwiftData

/// The "To Learn" dictionary, shared by the app and (later) its extensions via an App Group.
@MainActor
public final class VocabularyStore {
    public let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    public static func shared(appGroupID: String) throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(groupContainer: .identifier(appGroupID)))
    }

    /// App-private store, for builds without the App Group (Personal Team signing).
    public static func local(at url: URL) throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(url: url))
    }

    public static func inMemory() throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private init(_ configuration: ModelConfiguration) throws {
        container = try ModelContainer(for: VocabEntry.self, VocabSource.self, configurations: configuration)
    }

    /// Adds each Chinese word not already in the list, with this source. Words already saved
    /// are left untouched (spec FR-012). Returns how many words were added. One save.
    @discardableResult
    public func save(_ words: [WordToken], source: NewSource) throws -> Int {
        var seen = Set<String>()
        var added = 0
        for word in words where Han.isAllHan(word.text) && seen.insert(word.text).inserted {
            guard try entry(for: word.text) == nil else { continue }
            let entry = VocabEntry(simplified: word.text, readings: word.readings, createdAt: source.capturedAt)
            context.insert(entry)
            let record = VocabSource(sentence: source.sentence, cropJPEG: source.cropJPEG,
                                     origin: source.origin, capturedAt: source.capturedAt)
            context.insert(record)
            record.entry = entry
            added += 1
        }
        try context.save()
        return added
    }

    public func entry(for simplified: String) throws -> VocabEntry? {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate { $0.simplified == simplified })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    public func savedSet(among simplified: [String]) throws -> Set<String> {
        let candidates = simplified
        let descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate { candidates.contains($0.simplified) })
        return Set(try context.fetch(descriptor).map(\.simplified))
    }

    /// Newest first. `query` matches characters, toneless pinyin, or English (case-insensitive).
    public func entries(tier: PriorityTier? = nil, matching query: String? = nil) throws -> [VocabEntry] {
        var descriptor = FetchDescriptor<VocabEntry>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        if let raw = tier?.rawValue {
            descriptor.predicate = #Predicate { $0.tierRaw == raw }
        }
        let entries = try context.fetch(descriptor)
        guard let query = query?.trimmingCharacters(in: .whitespaces), !query.isEmpty else { return entries }
        let plain = Pinyin.plain(query)
        return entries.filter { entry in
            entry.simplified.contains(query)
                || entry.readings.contains { reading in
                    (!plain.isEmpty && reading.pinyinPlain.contains(plain))
                        || reading.definitions.contains { $0.localizedCaseInsensitiveContains(query) }
                }
        }
    }

    /// Now → Later → Rarely; Rarely stays Rarely.
    public func pushBack(_ entry: VocabEntry) throws {
        entry.tier = PriorityTier(rawValue: entry.tier.rawValue + 1) ?? .rarely
        try context.save()
    }

    public func bringForward(_ entry: VocabEntry) throws {
        entry.tier = .now
        try context.save()
    }

    public func count() throws -> Int {
        try context.fetchCount(FetchDescriptor<VocabEntry>())
    }
}
