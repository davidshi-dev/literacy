import Foundation

/// A UserDefaults suite named by a path in the temp directory. A suite named by a path keeps its
/// `.plist` there, not in `~/Library/Preferences`, so `removeSuite` leaves nothing behind.
func tempSuite(_ prefix: String) -> String {
    let directory = NSTemporaryDirectory() + "\(prefix).\(UUID().uuidString)"
    try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
    return directory + "/suite"
}

/// Erases a suite made by `tempSuite`: empties the domain and deletes its directory.
func removeSuite(_ suite: String) {
    UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(atPath: (suite as NSString).deletingLastPathComponent)
}
