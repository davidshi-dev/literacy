import Foundation

/// Moves the To Learn list from the app's own container into shared storage the keyboard can
/// reach (004-keyboard-translate-and-capture FR-020, SC-008). Files move, not rows: crops live in
/// a hidden support folder beside the store file, so a file move carries them too.
public enum StoreMigration {
    public enum Outcome: Equatable, Sendable {
        /// No old store, or the shared one already exists.
        case notNeeded
        case moved(entries: Int, occasions: Int)
        /// The copy could not be verified; the old files are untouched and the copy is removed.
        case kept
    }

    /// Runs before either store is open. The old files are deleted only after the copy opens with
    /// the same numbers of words and sightings.
    @MainActor
    public static func run(legacy: URL, group: URL) throws -> Outcome {
        let files = FileManager.default
        guard files.fileExists(atPath: legacy.path), !files.fileExists(atPath: group.path) else { return .notNeeded }
        try files.createDirectory(at: group.deletingLastPathComponent(), withIntermediateDirectories: true)
        let moves = pairs(from: legacy, to: group).filter { files.fileExists(atPath: $0.source.path) }
        do {
            for (source, destination) in moves { try files.copyItem(at: source, to: destination) }
            let old = try VocabularyStore.local(at: legacy)
            let new = try VocabularyStore.local(at: group)
            let (entries, occasions) = (try old.count(), try old.occasionCount())
            guard try new.count() == entries, try new.occasionCount() == occasions else { throw Mismatch() }
            for (source, _) in moves { try files.removeItem(at: source) }
            return .moved(entries: entries, occasions: occasions)
        } catch {
            for (_, destination) in moves { try? files.removeItem(at: destination) }
            return .kept
        }
    }

    private struct Mismatch: Error {}

    /// The store file, its write-ahead log and shared memory, and the hidden folder of large data.
    private static func pairs(from legacy: URL, to group: URL) -> [(source: URL, destination: URL)] {
        let name = legacy.deletingPathExtension().lastPathComponent
        let support = ".\(name)_SUPPORT"
        let suffixes = ["", "-wal", "-shm"]
        let files = suffixes.map { (legacy.path + $0, group.path + $0) }.map { (URL(filePath: $0), URL(filePath: $1)) }
        let folder = (legacy.deletingLastPathComponent().appending(path: support),
                      group.deletingLastPathComponent().appending(path: support))
        return files + [folder]
    }
}
