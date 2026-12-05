import Foundation
import Testing
@testable import LiteracyKit

/// 022 Story 2: the line from a character's parts to its meaning and sound.
struct BreakdownLineTests {
    let language = try! SimplifiedChinese.bundled()

    @Test func riverReadsFromItsParts() {
        #expect(language.breakdownLine(of: "河") == "氵 water + 可 (kě, sound) → 河 hé, river")
    }

    @Test func aShapeOnlyPartIsLeftOutOfTheLine() {
        let line = CharacterBreakdown(layout: .leftRight, parts: [.init(part: "X", role: .shape), .init(part: "氵", role: .meaning, gloss: "water")])
            .line(for: "Y", reading: "yī", meaning: "why")
        #expect(line == "氵 water → Y yī, why")
        let onlyShape = CharacterBreakdown(layout: .leftRight, parts: [.init(part: "X", role: .shape)]).line(for: "Y", reading: "yī", meaning: "why")
        #expect(onlyShape == "Y yī, why")
    }

    @Test func aCharacterWithNoBreakdownHasNoLine() {
        #expect(language.breakdownLine(of: "一") == nil)
        #expect(StandInLanguage().breakdownLine(of: "河") == nil)
    }

    /// Story 2 target over the hook trial's 50 characters: no line names a part meaning other than the listed one.
    @Test func noLineInTheTrialSetNamesAnUnlistedPartMeaning() throws {
        let dictionary = try CEDICTDictionary.bundled()
        let set = HookTrialTests.testSet(language: language, dictionary: dictionary)
        #expect(set.count == 50)
        for (character, breakdown) in set {
            let line = try #require(language.breakdownLine(of: character))
            let shown = breakdown.parts.filter { !$0.isShapeOnly }
            guard !shown.isEmpty else { #expect(!line.contains(" → ")); continue }
            let named = try #require(line.components(separatedBy: " → ").first).components(separatedBy: " + ")
            #expect(named.count == shown.count)
            for (text, part) in zip(named, shown) {
                switch part.role {
                case .meaning: #expect(text == "\(part.part) \(part.gloss ?? "")".trimmingCharacters(in: .whitespaces))
                case .sound: #expect(text.hasPrefix("\(part.part) (") && text.hasSuffix("sound)"))
                case .shape: Issue.record("a shape-only part is in the line")
                }
            }
        }
    }

    @Test func latencyEveryLineOfTheFirst5000WordsBuildsWithin200Milliseconds() throws {
        let dictionary = try CEDICTDictionary.bundled()
        let words = dictionary.orderedWords(after: 0, limit: 5_000).map(\.word)
        let characters = Set(words.flatMap { language.breakdown(of: $0) ?? [] }.map(\.character))
        let started = Date()
        let lines = characters.compactMap { language.breakdownLine(of: $0) }
        #expect(Date().timeIntervalSince(started) < 0.2)
        #expect(lines.count > 1_000)
    }
}

struct ShapeOnlyPartTests {
    @Test func aShapeOnlyPartOrAMeaningWithNoGlossIsHiddenFromTheMainBreakdown() {
        #expect(CharacterBreakdown.Part(part: "丶", role: .shape).isShapeOnly)
        #expect(CharacterBreakdown.Part(part: "丶", role: .meaning).isShapeOnly)
        #expect(!CharacterBreakdown.Part(part: "氵", role: .meaning, gloss: "water").isShapeOnly)
        #expect(!CharacterBreakdown.Part(part: "可", role: .sound, reading: "kě").isShapeOnly)
    }
}
