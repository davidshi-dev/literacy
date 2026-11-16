import Foundation
@testable import LiteracyKit

/// What the delivery suites share: the server, a fixed noon, scratch folders and a scratch defaults suite.
struct DeliveryFixture {
    static let server = InstallIdentity.Server(url: URL(string: "https://literacy-api.example.dev")!, key: "k")
    /// 2026-10-13 12:00 UTC
    static let noon = Date(timeIntervalSince1970: 1_791_892_800)

    let folders: [URL]
    let defaultsName = ScratchDefaults.suite("delivery")
    var defaults: UserDefaults { UserDefaults(suiteName: defaultsName)! }

    /// One fresh temporary folder per prefix.
    init(folders prefixes: String...) {
        folders = prefixes.map { FileManager.default.temporaryDirectory.appending(path: "\($0)-\(UUID().uuidString)") }
    }

    func cleanUp() {
        for url in folders { try? FileManager.default.removeItem(at: url) }
        UserDefaults().removePersistentDomain(forName: defaultsName)
    }
}
