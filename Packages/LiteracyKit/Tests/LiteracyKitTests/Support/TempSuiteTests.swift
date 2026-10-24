import Foundation
import Testing
@testable import LiteracyKit

struct TempSuiteTests {
    @Test func aTestSuiteLeavesNoPreferencesFile() throws {
        let prefix = "TempSuiteTests"
        let suite = tempSuite(prefix)
        UserDefaults(suiteName: suite)!.set("x", forKey: "k")
        #expect(UserDefaults(suiteName: suite)!.string(forKey: "k") == "x")
        removeSuite(suite)
        let library = try #require(FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: library.appendingPathComponent("Preferences").path)) ?? []
        #expect(!left.contains { $0.contains(prefix) })
        #expect(!FileManager.default.fileExists(atPath: (suite as NSString).deletingLastPathComponent))
    }
}
