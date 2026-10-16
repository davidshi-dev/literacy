import Foundation
import Testing
@testable import RimeEngine

/// The decoder is process-wide (librime keeps global state), so these run one at a time.
extension RimeSuites {
@Suite struct Decoder {
    private func decoder() throws -> RimeDecoder {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        return try RimeDecoder.bundled(userDataDir: user)
    }

    @Test func nihaoOffersNihao() throws {
        let decoder = try decoder()
        let state = decoder.type("nihao")
        #expect(state.candidates.prefix(3).map(\.text).contains("你好"))
    }

    /// Issue #14: 到了 was never offered for dao le.
    @Test(arguments: ["daole", "dao'le"])
    func daoleOffersDaole(_ typed: String) throws {
        let decoder = try decoder()
        let state = decoder.type(typed)
        #expect(state.candidates.first?.text == "到了")
    }

    /// Only 到了 got the "le" reading: words that really are liǎo must not.
    @Test func liaoWordsDoNotGetALeReading() throws {
        let decoder = try decoder()
        #expect(decoder.type("shoubule").candidates.first?.text != "受不了")
        #expect(!decoder.type("bule").candidates.map(\.text).contains("不了"))
    }

    @Test func theCompositionShowsTheSyllables() throws {
        let decoder = try decoder()
        let state = decoder.type("nihao")
        #expect(state.preedit.replacingOccurrences(of: " ", with: "") == "nihao")
        #expect(state.preedit.contains(" "))
    }

    @Test func anApostropheForcesTheSplit() throws {
        let decoder = try decoder()
        let state = decoder.type("xi'an")
        #expect(state.candidates.prefix(3).map(\.text).contains("西安"))
    }

    @Test func lettersThatAreNotPinyinOfferNoHanzi() throws {
        let decoder = try decoder()
        let state = decoder.type("xyz")
        #expect(state.candidates.allSatisfy { !$0.text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } })
    }

    @Test func choosingTheStartKeepsTheRestOfTheLetters() throws {
        let decoder = try decoder()
        let state = decoder.type("nihaoma")
        let index = try #require(state.candidates.firstIndex { $0.text == "你好" })
        let next = decoder.choose(index)
        #expect(next.committed == "你好")
        #expect(next.preedit.replacingOccurrences(of: " ", with: "") == "ma")
        #expect(!next.candidates.isEmpty)
    }

    @Test func finishingAfterAPartialChoiceInsertsOnlyTheRest() throws {
        let decoder = try decoder()
        let typed = decoder.type("nihaoma")
        let first = decoder.choose(try #require(typed.candidates.firstIndex { $0.text == "你好" }))
        #expect(first.committed == "你好")
        let rest = decoder.space()
        #expect(rest.committed?.hasPrefix("你好") == false)
        #expect(rest.committed?.isEmpty == false)
        #expect(rest.preedit.isEmpty)
    }

    @Test func spaceCommitsTheFirstCandidate() throws {
        let decoder = try decoder()
        let typed = decoder.type("nihao")
        let state = decoder.space()
        #expect(state.committed == typed.candidates.first?.text)
        #expect(state.preedit.isEmpty)
    }

    @Test func deleteRemovesTheLastLetter() throws {
        let decoder = try decoder()
        _ = decoder.type("nihao")
        let state = decoder.backspace()
        #expect(state.preedit.replacingOccurrences(of: " ", with: "") == "niha")
    }

    // MARK: Fuzzy pinyin, always on

    /// Whether the candidates for the letters, all of them, include the word.
    private func offers(_ letters: String, _ expected: String) throws -> Bool {
        let engine = try decoder()
        return engine.type(letters).candidates.map(\.text).contains(expected)
    }

    @Test func zAndZhAreMixedUp() throws {
        #expect(try offers("zongguo", "中国"), "zh typed as z")
        #expect(try offers("zhi", "子"), "z typed as zh (zi)")
    }

    @Test func sAndShAreMixedUp() throws {
        #expect(try offers("sijie", "世界"), "sh typed as s")
        #expect(try offers("shi", "四"), "s typed as sh (si)")
    }

    @Test func cAndChAreMixedUp() throws {
        #expect(try offers("cang", "长"), "ch typed as c")
        #expect(try offers("chi", "次"), "c typed as ch (ci)")
    }

    @Test func anAndAngAreMixedUp() throws {
        #expect(try offers("lan", "狼"), "ang typed as an")
        #expect(try offers("fang", "饭"), "an typed as ang (fan)")
    }

    @Test func enAndEngAreMixedUp() throws {
        #expect(try offers("sheng", "身"), "en typed as eng (shen)")
        #expect(try offers("shen", "生"), "eng typed as en (sheng)")
    }

    @Test func inAndIngAreMixedUp() throws {
        #expect(try offers("jing", "今"), "in typed as ing (jin)")
        #expect(try offers("yin", "英"), "ing typed as in (ying)")
    }

    @Test func ianAndIangAreMixedUp() throws {
        #expect(try offers("xiang", "先"), "ian typed as iang (xian)")
        #expect(try offers("xian", "想"), "iang typed as ian (xiang)")
    }

    @Test func uanAndUangAreMixedUp() throws {
        #expect(try offers("shuang", "拴"), "uan typed as uang (shuan)")
        #expect(try offers("shuan", "双"), "uang typed as uan (shuang)")
    }

    @Test func exactSpellingStillComesFirst() throws {
        let engine = try decoder()
        #expect(engine.type("nihao").candidates.first?.text == "你好", "fuzzy spellings don't outrank the typed one")
    }
}
}
