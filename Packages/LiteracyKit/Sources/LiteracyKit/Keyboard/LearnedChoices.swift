import Foundation

/// The candidates the keyboard has learned (story 4 of 004): a folder in the App Group that the
/// keyboard's engine writes and the app can empty. The app and the keyboard are different processes, so
/// clearing also leaves a stamp in the shared defaults; a running keyboard compares it with the one it
/// started from each time it appears and restarts its engine over the empty folder.
/// `@unchecked Sendable`: `UserDefaults` is thread-safe.
public struct LearnedChoices: @unchecked Sendable {
    static let clearedKey = "keyboard.learnedChoicesCleared"
    public let directory: URL
    private let defaults: UserDefaults

    public init(directory: URL, defaults: UserDefaults) {
        self.directory = directory
        self.defaults = defaults
    }

    /// The App Group's `rime/user` folder (the process's temporary folder when the group isn't entitled).
    public static var shared: LearnedChoices {
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
        return LearnedChoices(directory: (group ?? FileManager.default.temporaryDirectory).appendingPathComponent("rime/user"),
                              defaults: AppGroup.defaults)
    }

    /// Changes each time the choices are cleared; nil before the first time.
    public var clearedStamp: String? { defaults.string(forKey: Self.clearedKey) }

    /// The size of the engine's database before it holds a choice (its settings only); `LearningTests` checks it
    /// against the engine.
    static let emptyDatabaseBytes = 240

    /// Whether any choice is stored: the engine keeps them in a `.userdb` folder, which exists (with its settings)
    /// from the first time the keyboard opens, whatever was typed.
    public var hasLearned: Bool {
        let items = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return items.contains { $0.pathExtension == "userdb" && Self.dataBytes($0) > Self.emptyDatabaseBytes }
    }

    /// Forgets every learned choice. The keyboard is told through the stamp, and empties the folder again
    /// itself after stopping its engine, since a running engine may still hold files open.
    public func clear() {
        Self.erase(directory)
        defaults.set(UUID().uuidString, forKey: Self.clearedKey)
    }

    /// Empties the folder, keeping the folder.
    public static func erase(_ directory: URL) {
        let items = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for item in items { try? FileManager.default.removeItem(at: item) }
    }

    private static func dataBytes(_ userdb: URL) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: userdb, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.filter { ["log", "ldb"].contains($0.pathExtension) }
            .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}
