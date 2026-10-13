import Foundation
import Testing
@testable import LiteracyKit

struct ReadingCheckTests {
    let weather = Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["weather"])
    let woman = Reading(pinyin: "nǚ", pinyinPlain: "nu", definitions: ["female"])
    let green = Reading(pinyin: "lǜ sè", pinyinPlain: "luse", definitions: ["green"])
    let particle = Reading(pinyin: "de", pinyinPlain: "de", definitions: ["particle"])
    let several = [Reading(pinyin: "zhōng", pinyinPlain: "zhong", definitions: ["middle"]),
                   Reading(pinyin: "zhòng", pinyinPlain: "zhong", definitions: ["to hit"])]

    func isRight(_ typed: String, _ readings: [Reading]) -> Bool { Pinyin.check(typed, against: readings).isRight }

    @Test func acceptsTheMarkedReadingAndEveryToneStyleOfIt() {
        for typed in ["tiān qì", "tiānqì", "tian1 qi4", "tian1qi4", "TIAN1 QI4", "  Tiān   Qì ", "tiān qi4", "tian1 qì"] {
            #expect(isRight(typed, [weather]), "\(typed)")
        }
    }

    @Test func acceptsEverySpellingOfU_Umlaut() {
        for typed in ["nǚ", "nü3", "nv3", "nu:3", "NV3", "nǚ3"] { #expect(isRight(typed, [woman]), "\(typed)") }
        for typed in ["lǜ sè", "lv4 se4", "lü4se4"] { #expect(isRight(typed, [green]), "\(typed)") }
    }

    @Test func aMissingToneDigitMeansNeutralAndNeutralCanBeTypedAsFive() {
        #expect(isRight("de", [particle]))
        #expect(isRight("de5", [particle]))
        #expect(!isRight("de4", [particle]))
        #expect(!isRight("tian qi", [weather]))
    }

    @Test func aWrongToneOrLetterIsWrongAndNamesTheSyllable() {
        #expect(Pinyin.check("tian2 qi4", against: [weather]).wrongSyllables == [0])
        #expect(Pinyin.check("tian1 qi3", against: [weather]).wrongSyllables == [1])
        #expect(Pinyin.check("tian1 xi4", against: [weather]).wrongSyllables == [1])
        #expect(!Pinyin.check("tian1 xi4", against: [weather]).isRight)
    }

    @Test func aMissingOrExtraSyllableIsWrong() {
        #expect(Pinyin.check("tian1", against: [weather]).wrongSyllables == [1])
        #expect(!isRight("tian1 qi4 ma", [weather]))
        #expect(!isRight("", [weather]))
    }

    @Test func anyOneOfSeveralReadingsIsRight() {
        #expect(isRight("zhong1", several))
        #expect(isRight("zhòng", several))
        #expect(!isRight("zhong3", several))
    }

    @Test func theReadingThatMatchedOrCameClosestIsReported() {
        let result = Pinyin.check("zhong4", against: several)
        #expect(result.isRight)
        #expect(result.reading?.pinyin == "zhòng")
        #expect(Pinyin.check("zhong3", against: several).reading?.pinyin == "zhōng")
    }
}
