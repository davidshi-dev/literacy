import Foundation
import Testing
@testable import LiteracyKit

/// Collects the first `count` words of `PracticeSessionTests.numbers` into the store, one passage each.
@MainActor
func seedNumbers(into store: VocabularyStore, count: Int = 6) async throws {
    for (i, (text, pinyin, meaning)) in PracticeSessionTests.numbers.prefix(count).enumerated() {
        try await store.collect([Words.occasion([Words.token(text, pinyin, pinyin, [meaning])], text: "passage \(text)", at: 1_000 + Double(i))])
    }
}

/// Answers the card on screen right or wrong, then moves on.
@MainActor
func answer(_ challenge: AlarmChallenge, right: Bool) async {
    guard let card = challenge.session.card else { Issue.record("no card on screen"); return }
    switch card.kind {
    case .writeReading: await challenge.submit(reading: right ? card.word.readings[0].pinyin : "zzz")
    case .chooseMeaning: await challenge.choose(right ? card.rightChoice! : "wrong")
    case .read, .writeSentence, .writeSentenceReading, .translate, .reread:
        Issue.record("an alarm never asks a \(card.kind) card")
    case .fillGap: await challenge.submit(gap: right ? card.word.text : "zzz")
    }
    await challenge.advance()
}
