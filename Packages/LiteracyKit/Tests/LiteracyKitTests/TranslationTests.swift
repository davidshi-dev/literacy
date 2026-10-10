import CoreGraphics
import Foundation
import Testing
import Translation
@testable import LiteracyKit

struct TranslationTests {
    let a = Passage(text: "今天天气很好", boundingBox: .zero)
    let b = Passage(text: "我想喝咖啡", boundingBox: .zero)

    @Test func mapsLanguageStatusToAvailability() {
        #expect(AppleTranslator.availability(from: .installed) == .installed)
        #expect(AppleTranslator.availability(from: .supported) == .downloadable)
        #expect(AppleTranslator.availability(from: .unsupported) == .unsupported)
    }

    /// Real on-device translation; silently skipped unless the zh-Hans → en pack is installed
    /// (macOS: System Settings → General → Language & Region → Translation Languages).
    @Test func translatesWithInstalledLanguagePack() async throws {
        let translator = AppleTranslator(source: Locale.Language(identifier: "zh-Hans"),
                                         target: Locale.Language(identifier: "en"),
                                         sampleText: "你好")
        guard await translator.availability() == .installed else { return }
        var results: [UUID: String] = [:]
        for try await (id, text) in translator.translations(for: [a, b]) { results[id] = text }
        #expect(results[a.id]?.lowercased().contains("weather") == true)
        #expect(results.count == 2)
    }

    /// The keyboard's direction: native → learning. Skipped unless the pack is installed.
    @Test func translatesATypedPhraseIntoTheLearningLanguage() async throws {
        let translator = AppleTranslator(source: Locale.Language(identifier: "en"),
                                         target: Locale.Language(identifier: "zh-Hans"),
                                         sampleText: "hello")
        guard await translator.availability() == .installed else { return }
        let text = try await translator.translate("Where is the train station?")
        #expect(text.contains("火车站"))
    }
}
