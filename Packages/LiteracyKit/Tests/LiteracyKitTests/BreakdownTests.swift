import Foundation
import Testing
@testable import LiteracyKit

/// 022 Story 1: the bundled `characters` table through the language.
struct BreakdownTests {
    let language = try! SimplifiedChinese.bundled()

    @Test func aWordGivesEachCharacterItsPartsInOrder() throws {
        let found = try #require(language.breakdown(of: "河水"))
        #expect(found.map(\.character) == ["河", "水"])
        let river = try #require(found[0].breakdown)
        #expect(river.layout == .leftRight)
        #expect(river.parts.map(\.part) == ["氵", "可"])
        #expect(river.parts[0].role == .meaning && river.parts[0].gloss == "water")
        #expect(river.parts[1].role == .sound && river.parts[1].reading == "kě")
    }

    @Test func aCharacterWithNoBreakdownIsKeptWithNone() throws {
        let found = try #require(language.breakdown(of: "一好"))
        #expect(found.map(\.character) == ["一", "好"])
        #expect(found[0].breakdown == nil)   // a stroke only
        #expect(found[1].breakdown != nil)
    }

    @Test func onlyHanCharactersAreListed() throws {
        #expect(try #require(language.breakdown(of: "A河1")).map(\.character) == ["河"])
    }

    @Test func aLanguageWithoutBreakdownsGivesNil() {
        #expect(StandInLanguage().breakdown(of: "河") == nil)
    }

    /// The rule that hides a breakdown is the build's (tools/test_build_characters.py checks the first 5,000 words
    /// against cjk-decomp itself); here every character of those words resolves, and each breakdown found is sound.
    @Test func latencyEveryCharacterOfTheFirst5000WordsResolvesWithin200Milliseconds() throws {
        let dictionary = try CEDICTDictionary.bundled()
        let words = dictionary.orderedWords(after: 0, limit: 5_000).map(\.word)
        let started = Date()
        let characters = Set(words.flatMap { language.breakdown(of: $0) ?? [] }.map(\.character))
        let all = characters.map { (character: $0, breakdown: dictionary.breakdown(ofCharacter: $0)) }
        let elapsed = Date().timeIntervalSince(started)
        #expect(elapsed < 0.2)
        #expect(all.count > 1_000)
        for (character, found) in all {
            guard let found else { continue }
            #expect(!found.parts.isEmpty, "\(character)")
            for part in found.parts {
                #expect(part.role != .sound || part.reading != nil, "\(character) \(part.part)")
                #expect(part.role != .meaning || part.gloss?.isEmpty == false, "\(character) \(part.part)")
            }
        }
        #expect(all.filter { $0.breakdown != nil }.count > all.count / 2)
    }
}
