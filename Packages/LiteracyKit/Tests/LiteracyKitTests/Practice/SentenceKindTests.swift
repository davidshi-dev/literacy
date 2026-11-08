import Testing
@testable import LiteracyKit

/// 011 Story 10: the four sentence kinds and the rules that say when a word can be asked as each.
struct SentenceKindTests {
    @Test func theFourSentenceKindsAreSentenceKindsAndTheOldOnesAreNot() {
        let sentence: Set<CardKind> = [.writeSentence, .writeSentenceReading, .translate, .fillGap]
        #expect(Set(CardKind.allCases.filter(\.isSentence)) == sentence)
        #expect(CardKind.allCases.count == 7)
    }

    @Test func onlyWriteReadingChooseMeaningAndFillGapAreChecked() {
        #expect(Set(CardKind.allCases.filter(\.isChecked)) == [.writeReading, .chooseMeaning, .fillGap])
    }

    @Test func sentenceKindsNeedFamiliarityTwo() {
        for kind in CardKind.allCases where kind.isSentence {
            #expect(!kind.canBeAsked(at: .unfamiliar, hasReadingAid: true), "\(kind) at 1")
            for level in [Familiarity.recognize, .know, .confident] {
                #expect(kind.canBeAsked(at: level, hasReadingAid: true), "\(kind) at \(level)")
            }
        }
    }

    @Test func theOlderKindsAreAskedAtAnyLevel() {
        for kind in [CardKind.read, .chooseMeaning, .writeReading] {
            #expect(kind.canBeAsked(at: .unfamiliar, hasReadingAid: true))
        }
    }

    @Test func readingAidKindsAreNotOfferedWithoutAReadingAid() {
        #expect(!CardKind.writeReading.canBeAsked(at: .know, hasReadingAid: false))
        #expect(!CardKind.writeSentenceReading.canBeAsked(at: .know, hasReadingAid: false))
        for kind in [CardKind.writeSentence, .translate, .fillGap, .read, .chooseMeaning] {
            #expect(kind.canBeAsked(at: .know, hasReadingAid: false))
        }
    }

    @Test func gapIsRightWhenTheTypedTextIsTheWordIgnoringSpacing() {
        #expect(GapCheck.isRight(typed: "天气", word: "天气"))
        #expect(GapCheck.isRight(typed: " 天 气\n", word: "天气"))
        #expect(GapCheck.isRight(typed: "天\u{3000}气", word: "天气"))
    }

    @Test func gapIsWrongForAnythingElse() {
        #expect(!GapCheck.isRight(typed: "tiān qì", word: "天气"))
        #expect(!GapCheck.isRight(typed: "天气好", word: "天气"))
        #expect(!GapCheck.isRight(typed: "天", word: "天气"))
        #expect(!GapCheck.isRight(typed: "", word: "天气"))
    }
}
