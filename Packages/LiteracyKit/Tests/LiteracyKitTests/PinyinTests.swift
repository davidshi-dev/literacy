import Testing
@testable import LiteracyKit

struct PinyinTests {
    @Test func plainStripsTonesSpacesAndCase() {
        #expect(Pinyin.plain("Tiān qì") == "tianqi")
    }

    @Test func plainMapsUmlautToU() {
        #expect(Pinyin.plain("nǚ") == "nu")
        #expect(Pinyin.plain("lü") == "lu")
    }

    @Test func plainDropsToneNumbersAndPunctuation() {
        #expect(Pinyin.plain("tian1 qi4") == "tianqi")
        #expect(Pinyin.plain("  Nǐ-hǎo! ") == "nihao")
    }
}
