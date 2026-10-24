import Foundation

/// Erases a test's UserDefaults suite. `removePersistentDomain` empties it but leaves a `.plist` in
/// `~/Library/Preferences` for every run, so the file goes too.
func removeSuite(_ suite: String) {
    UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    guard let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else { return }
    try? FileManager.default.removeItem(at: library.appendingPathComponent("Preferences/\(suite).plist"))
}
