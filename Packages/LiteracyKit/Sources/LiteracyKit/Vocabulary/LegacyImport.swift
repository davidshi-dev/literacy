import Foundation
import SwiftData

public enum LegacyImportError: Error, Equatable {
    case missing
    case targetNotEmpty
    case countMismatch(expected: Int, imported: Int)
}

extension VocabularyStore {
    /// Imports a feature-001 store (research R3): tiers map Now/Later/Rarely → familiarity 1/3/5,
    /// sources with the same sentence and date (one "Add all") become one occasion, every entry
    /// goes into the Chinese → English list. Verified before one save; on any failure nothing is saved. The 001
    /// file is never opened, only a temporary copy of it. Returns the number of entries imported.
    @discardableResult
    public func importLegacy(from url: URL) throws -> Int {
        guard FileManager.default.fileExists(atPath: url.path) else { throw LegacyImportError.missing }
        guard try count() == 0 else { throw LegacyImportError.targetNotEmpty }

        // Read a copy: opening the original could let Core Data rewrite it (WAL checkpoint, or an
        // in-place migration if these frozen models ever drifted from the file).
        let copy = FileManager.default.temporaryDirectory.appending(path: "legacy-import-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: copy) }
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        for file in Self.storeFiles(at: url) {
            try FileManager.default.copyItem(at: file, to: copy.appending(path: file.lastPathComponent))
        }
        let schema = Schema(versionedSchema: LegacySchemaV1.self)
        let legacy = try ModelContainer(for: schema, configurations: ModelConfiguration(
            "Legacy", schema: schema, url: copy.appending(path: url.lastPathComponent)))
        let old = try ModelContext(legacy).fetch(FetchDescriptor<LegacySchemaV1.VocabEntry>())

        struct Key: Hashable { let sentence: String; let capturedAt: Date }
        var occasions: [Key: Occasion] = [:]
        var expectedSightings: [String: Int] = [:]
        for oldEntry in old {
            let familiarity: Familiarity = switch oldEntry.tierRaw {
            case 1: .know
            case 2: .fullyFamiliar
            default: .unfamiliar
            }
            let entry = VocabEntry(language: Self.defaultLanguage, native: Self.defaultNative, text: oldEntry.simplified,
                                   readings: oldEntry.readings, createdAt: oldEntry.createdAt,
                                   familiarity: familiarity)
            context.insert(entry)
            let keys = Set(oldEntry.sources.map { Key(sentence: $0.sentence, capturedAt: $0.capturedAt) })
            expectedSightings[oldEntry.simplified] = keys.count
            for source in oldEntry.sources {
                let key = Key(sentence: source.sentence, capturedAt: source.capturedAt)
                let occasion = occasions[key] ?? {
                    let made = Occasion(id: UUID(), text: source.sentence, cropJPEG: source.cropJPEG,
                                        origin: CaptureOrigin(rawValue: source.originRaw) ?? .screenshot,
                                        capturedAt: source.capturedAt)
                    context.insert(made)
                    occasions[key] = made
                    return made
                }()
                if !entry.occasions.contains(where: { $0.id == occasion.id }) { link(entry, occasion) }
            }
        }

        let imported = try context.fetch(FetchDescriptor<VocabEntry>())
        let mismatched = imported.contains { expectedSightings[$0.text] != $0.sightingCount }
        guard imported.count == old.count, !mismatched else {
            context.rollback()
            throw LegacyImportError.countMismatch(expected: old.count, imported: imported.count)
        }
        try context.save()
        return imported.count
    }

    /// Deletes a SwiftData store file with its WAL files and external-storage folder.
    public static func removeLegacyFiles(at url: URL) throws {
        for file in storeFiles(at: url) {
            try FileManager.default.removeItem(at: file)
        }
    }

    /// The existing files making up a store: the database, its WAL files, external storage.
    static func storeFiles(at url: URL) -> [URL] {
        let support = url.deletingLastPathComponent()
            .appending(path: ".\(url.deletingPathExtension().lastPathComponent)_SUPPORT")
        return [url, URL(filePath: url.path + "-shm"), URL(filePath: url.path + "-wal"), support]
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }
}
