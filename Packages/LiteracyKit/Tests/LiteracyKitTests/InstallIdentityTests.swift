import Foundation
import Testing
@testable import LiteracyKit

struct InstallIdentityTests {
    func defaults() -> UserDefaults {
        let name = "install-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func theIDIsCreatedOnFirstReadAndStable() {
        let d = defaults()
        let first = InstallIdentity(defaults: d, info: [:]).id
        #expect(InstallIdentity(defaults: d, info: [:]).id == first)
        #expect(InstallIdentity(defaults: defaults(), info: [:]).id != first)
    }

    @Test func serverComesFromTheBundleInfo() {
        let identity = InstallIdentity(defaults: defaults(), info: [
            "LiteracyAPIURL": "https://literacy-api.example.workers.dev", "LiteracyInstallKey": "abc123"])
        #expect(identity.server == InstallIdentity.Server(url: URL(string: "https://literacy-api.example.workers.dev")!, key: "abc123"))
    }

    @Test func anEmptyOrMissingKeyOrURLMeansNoServer() {
        let d = defaults()
        #expect(InstallIdentity(defaults: d, info: [:]).server == nil)
        #expect(InstallIdentity(defaults: d, info: ["LiteracyAPIURL": "", "LiteracyInstallKey": "k"]).server == nil)
        #expect(InstallIdentity(defaults: d, info: ["LiteracyAPIURL": "https://x.dev", "LiteracyInstallKey": ""]).server == nil)
        #expect(InstallIdentity(defaults: d, info: ["LiteracyAPIURL": "not a url", "LiteracyInstallKey": "k"]).server == nil)
    }
}
