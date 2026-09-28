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

    func word(_ text: String, _ pinyin: String?) -> WordToken {
        WordToken(text: text, readings: pinyin.map { [Reading(pinyin: $0, pinyinPlain: "", definitions: [])] } ?? [])
    }

    @Test func sentenceJoinsWordPinyinWithSpaces() {
        let words = [word("今天", "jīn tiān"), word("天气", "tiān qì"), word("很", "hěn"), word("好", "hǎo")]
        #expect(Pinyin.sentence("今天天气很好", words: words) == "jīntiān tiānqì hěn hǎo")
    }

    @Test func sentenceKeepsNonChineseTextAndAttachesPunctuation() {
        #expect(Pinyin.sentence("iPhone 很好", words: [word("很", "hěn"), word("好", "hǎo")]) == "iPhone hěn hǎo")
        #expect(Pinyin.sentence("你好，世界！", words: [word("你好", "nǐ hǎo"), word("世界", "shì jiè")]) == "nǐhǎo， shìjiè！")
        #expect(Pinyin.sentence("买了3个", words: [word("买", "mǎi"), word("了", "le"), word("个", "gè")]) == "mǎi le 3 gè")
    }

    @Test func sentenceKeepsWordsWithoutReadingsAsCharacters() {
        #expect(Pinyin.sentence("嗯好", words: [word("嗯", nil), word("好", "hǎo")]) == "嗯 hǎo")
    }
}
