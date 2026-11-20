import Foundation

/// The candidates the keyboard has learned (story 4 of 004): a folder in the App Group. The keyboard's engine writes it
/// and the app can empty it. The app and the keyboard are different processes, so clearing also leaves a stamp in
/// the shared defaults. Each time a running keyboard appears, it compares the stamp with the one it started from.
/// If they differ, it restarts its engine over the empty folder.
/// `@unchecked Sendable`: `UserDefaults` is thread-safe.
public struct LearnedChoices: @unchecked Sendable {
    static let clearedKey = "keyboard.learnedChoicesCleared"
    public let directory: URL
    private let defaults: UserDefaults

    public init(directory: URL, defaults: UserDefaults) {
        self.directory = directory
        self.defaults = defaults
    }

    /// The App Group's `rime/user` folder (the process's temporary folder if the group is not entitled).
    public static var shared: LearnedChoices {
        LearnedChoices(directory: (AppGroup.container ?? FileManager.default.temporaryDirectory).appendingPathComponent("rime/user"),
                              defaults: AppGroup.defaults)
    }

    /// Changes each time the choices are cleared. Nil before the first clear.
    public var clearedStamp: String? { defaults.string(forKey: Self.clearedKey) }

    /// The size of the engine's database before it holds a choice (settings only). `LearningTests` checks it against the engine.
    static let emptyDatabaseBytes = 240

    /// Whether any choice is stored. The engine keeps choices in a `.userdb` folder. That folder exists (with its settings)
    /// from the first time the keyboard opens, whatever was typed.
    public var hasLearned: Bool {
        let items = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return items.contains { $0.pathExtension == "userdb" && Self.dataBytes($0) > Self.emptyDatabaseBytes }
    }

    /// Forgets every learned choice. The stamp tells the keyboard. The keyboard empties the folder again
    /// after it stops its engine, because a running engine can hold files open.
    public func clear() {
        erase()
        defaults.set(UUID().uuidString, forKey: Self.clearedKey)
    }

    /// Empties the folder, keeping the folder.
    public func erase() {
        let items = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for item in items { try? FileManager.default.removeItem(at: item) }
    }

    private static func dataBytes(_ userdb: URL) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: userdb, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.filter { ["log", "ldb"].contains($0.pathExtension) }
            .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}
