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

    public static func inMemory() throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private init(_ configuration: ModelConfiguration) throws {
        container = try ModelContainer(for: VocabEntry.self, VocabSource.self, configurations: configuration)
    }

    /// Adds each Chinese word, or appends this source to the existing entry. One save.
    public func save(_ words: [WordToken], source: NewSource) throws {
        var seen = Set<String>()
        for word in words where Han.isAllHan(word.text) && seen.insert(word.text).inserted {
            let entry = try entry(for: word.text) ?? {
                let new = VocabEntry(simplified: word.text, readings: word.readings, createdAt: source.capturedAt)
                context.insert(new)
                return new
            }()
            let record = VocabSource(sentence: source.sentence, cropJPEG: source.cropJPEG,
                                     origin: source.origin, capturedAt: source.capturedAt)
            context.insert(record)
            record.entry = entry
        }
        try context.save()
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

    public func count() throws -> Int {
        try context.fetchCount(FetchDescriptor<VocabEntry>())
    }
}
