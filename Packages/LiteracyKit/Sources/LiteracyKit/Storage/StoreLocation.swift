import Foundation

/// Where the To Learn store lives. The list belongs in the App Group so the share extension can
/// write to it (002-viewing-capture); a store the app kept in its own container is moved there once,
/// before anything opens it (004-keyboard-translate-and-capture FR-020).
public enum StoreLocation {
    public enum Resolution: Equatable, Sendable {
        /// Open the store in the group (it may not exist yet).
        case group
        /// The move failed and nothing was changed: open the store where it is and try again next launch.
        case privateStore
    }

    /// Moves the store and its `-wal` and `-shm` journal files into the group unless the group
    /// already has one, which is never overwritten. All or nothing: a failure puts back what moved.
    public static func moveIntoGroup(from privateStore: URL, to groupStore: URL) -> Resolution {
        let files = FileManager.default
        guard !files.fileExists(atPath: groupStore.path), files.fileExists(atPath: privateStore.path) else { return .group }
        var moved: [(from: URL, to: URL)] = []
        do {
            try files.createDirectory(at: groupStore.deletingLastPathComponent(), withIntermediateDirectories: true)
            for suffix in ["", "-wal", "-shm"] {
                let source = URL(filePath: privateStore.path + suffix)
                guard files.fileExists(atPath: source.path) else { continue }
                let target = URL(filePath: groupStore.path + suffix)
                try files.moveItem(at: source, to: target)
                moved.append((source, target))
            }
            return .group
        } catch {
            for file in moved.reversed() { try? files.moveItem(at: file.to, to: file.from) }
            return .privateStore
        }
    }

    /// The share extension only opens a store the app has already put in the group, so it can never
    /// create an empty one that hides a private store the app has not moved yet.
    public static func groupStoreExists(at groupStore: URL) -> Bool {
        FileManager.default.fileExists(atPath: groupStore.path)
    }
}
