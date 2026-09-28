import Foundation
import Testing
@testable import LiteracyKit

struct FakeCatalog: TranslationCatalog {
    let languages: [String]
    let unsupported: Set<String>
    func supportedLanguages() async -> [Locale.Language] { languages.map(Locale.Language.init(identifier:)) }
    func availability(from: Locale.Language, to: Locale.Language) async -> TranslationAvailability {
        unsupported.contains(to.minimalIdentifier) ? .unsupported : .downloadable
    }
}

struct NativeLanguageOptionsTests {
    let zh = Locale.Language(identifier: "zh-Hans")

    @Test func excludesTheLearningLanguageAndUnsupportedPairsSortedByEnglishName() async {
        let catalog = FakeCatalog(languages: ["fr", "zh", "en", "zh-Hans", "zh-TW", "de", "xx"], unsupported: ["xx"])
        let options = await NativeLanguageOptions.load(learning: zh, catalog: catalog)
        #expect(options.map(LanguageNames.english) == ["Chinese (Taiwan)", "English", "French", "German"])
    }

    @Test func namesAreEnglish() {
        #expect(LanguageNames.english(Locale.Language(identifier: "fr")) == "French")
        #expect(LanguageNames.english(Locale.Language(identifier: "de")) == "German")
    }

    @Test func shortNamesDropTheRegion() {
        #expect(LanguageNames.englishShort(Locale.Language(identifier: "en-GB")) == "English")
        #expect(LanguageNames.englishShort(Locale.Language(identifier: "fr")) == "French")
    }
}
