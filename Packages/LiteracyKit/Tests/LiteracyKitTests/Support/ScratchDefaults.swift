import Foundation

/// Scratch `UserDefaults` suites for tests. Each suite name is unique, and every suite made in a run is
/// removed when the test process exits, so no preference files pile up in ~/Library/Preferences.
enum ScratchDefaults {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var names: [String] = []
    private static let sweepAtExit: Void = { atexit { ScratchDefaults.sweep() } }()

    /// A new unique suite name that is removed at exit.
    static func suite(_ prefix: String) -> String {
        _ = sweepAtExit
        let name = "\(prefix).\(UUID().uuidString)"
        lock.withLock { names.append(name) }
        return name
    }

    /// A new empty scratch suite.
    static func defaults(_ prefix: String) -> UserDefaults { UserDefaults(suiteName: suite(prefix))! }

    private static func sweep() {
        let all = lock.withLock { names }
        for name in all {
            UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(
                at: URL.libraryDirectory.appending(path: "Preferences/\(name).plist"))
        }
    }
}
