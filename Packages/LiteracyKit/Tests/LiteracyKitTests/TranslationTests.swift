import CoreGraphics
import Foundation
import Testing
import Translation
@testable import LiteracyKit

struct TranslationTests {
    let a = Passage(text: "今天天气很好", boundingBox: .zero)
    let b = Passage(text: "我想喝咖啡", boundingBox: .zero)

    @Test func appliesTranslationsByPassageID() {
        let result = AppleTranslator.apply([b.id.uuidString: "I want coffee", a.id.uuidString: "Nice weather"], to: [a, b])
        #expect(result.map(\.translation) == ["Nice weather", "I want coffee"])
        #expect(result.map(\.id) == [a.id, b.id])
    }

    @Test func leavesPassageUntranslatedWhenNoResponse() {
        let result = AppleTranslator.apply([a.id.uuidString: "Nice weather"], to: [a, b])
        #expect(result[1].translation == nil)
    }

    @Test func mapsLanguageStatusToAvailability() {
        #expect(AppleTranslator.availability(from: .installed) == .installed)
        #expect(AppleTranslator.availability(from: .supported) == .downloadable)
        #expect(AppleTranslator.availability(from: .unsupported) == .unsupported)
    }

    /// Real on-device translation; silently skipped unless the zh-Hans → en pack is installed
    /// (macOS: System Settings → General → Language & Region → Translation Languages).
    @Test func translatesWithInstalledLanguagePack() async throws {
        let translator = AppleTranslator()
        guard await translator.availability() == .installed else { return }
        let result = try await translator.translate([a])
        let english = try #require(result.first?.translation).lowercased()
        #expect(english.contains("weather"))
    }
}
