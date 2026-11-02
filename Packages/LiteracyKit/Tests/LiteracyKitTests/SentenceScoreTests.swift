import Foundation
import SQLite3
import Testing
import LiteracyDictionary
@testable import LiteracyKit

/// 011 Story 2: a sentence is a good example when its words are on average as common as those of ordinary sentences
/// with as many words.
struct SentenceScoreTests {
    /// Words with set frequencies and optional pass lines; every word it knows is a dictionary word.
    struct Frequencies: DictionaryLookup {
        let counts: [String: Int]
        var sentenceLines: SentenceLines?
        func readings(for simplified: String) -> [Reading] {
            counts[simplified] == nil ? [] : [Reading(pinyin: "x", pinyinPlain: "x", definitions: ["d"])]
        }
        func contains(_ simplified: String) -> Bool { counts[simplified] != nil }
        func words(meaning: String, limit: Int) -> [WordToken] { [] }
        func frequencies(for words: [String]) -> [String: Int] { counts.filter { words.contains($0.key) } }
    }

    private func language(lines: SentenceLines?) -> SimplifiedChinese {
        SimplifiedChinese(dictionary: Frequencies(counts: ["天气": 9000, "很": 7000, "好": 5000, "协议": 200, "序列化": 3],
                                                  sentenceLines: lines))
    }

    private func scores(words: Int, count: Int, values: (Int) -> Double) -> [SentenceScore] {
        (0..<count).map { SentenceScore(words: words, value: values($0)) }
    }

    @Test func aSentenceScoresTheMeanLogFrequencyOfItsWordsAndCountsThem() throws {
        let language = language(lines: nil)
        #expect(language.sentenceScore("天气") == SentenceScore(words: 1, value: log(9001)))
        let three = try #require(language.sentenceScore("天气很好"))
        #expect(three.words == 3)
        #expect(abs(three.value - (log(9001) + log(7001) + log(5001)) / 3) < 1e-9)
    }

    @Test func aWordTheDictionaryLacksCountsAsFrequencyZero() throws {
        // 天气 (9000), then the single characters 不 and 存 that the dictionary has no entry for: log(1) = 0 each.
        let score = try #require(language(lines: nil).sentenceScore("天气不存"))
        #expect(score.words == 3)
        #expect(abs(score.value - log(9001) / 3) < 1e-9)
    }

    @Test func aSentenceWithNoWordsHasNoScore() {
        #expect(language(lines: nil).sentenceScore("123, abc!") == nil)
    }

    // The line per length: 5th percentile of each word count's corpus scores, a bucket only with enough sentences.
    @Test func eachWordCountGetsTheLineThatPassesNinetyFivePercentOfItsOwnScores() throws {
        let corpus = scores(words: 1, count: 200) { Double($0 + 1) } + scores(words: 2, count: 200) { Double(($0 + 1) * 10) }
        let lines = try #require(SentenceLines(of: corpus))
        #expect(lines.lines.count == 2)
        for (words, own) in [(1, corpus.filter { $0.words == 1 }), (2, corpus.filter { $0.words == 2 })] {
            let line = lines.line(forWords: words)
            #expect(own.filter { $0.value >= line }.count == 190)   // 95% of this length passes
        }
        #expect(lines.line(forWords: 2) > lines.line(forWords: 1))
    }

    @Test func tiesPass() throws {
        let lines = try #require(SentenceLines(of: scores(words: 1, count: 100) { _ in 3 }))
        #expect(lines.line(forWords: 1) == 3)
    }

    @Test func theTableStopsAtTheFirstWordCountWithTooFewSentencesAndLongerSentencesUseTheLastLine() throws {
        // 1 to 3 words have a full bucket; 4 words only 99 sentences; 5 words again 200 (beyond the gap, unused).
        let corpus = (1...3).flatMap { words in scores(words: words, count: SentenceLines.bucketSize) { Double($0) + Double(words) * 1000 } }
            + scores(words: 4, count: SentenceLines.bucketSize - 1) { _ in 9 } + scores(words: 5, count: 200) { _ in 9 }
        let lines = try #require(SentenceLines(of: corpus))
        #expect(lines.lines.count == 3)
        #expect(lines.line(forWords: 3) == lines.lines[2])
        #expect(lines.line(forWords: 4) == lines.lines[2])
        #expect(lines.line(forWords: 40) == lines.lines[2])
    }

    @Test func noCorpusOrNoFullBucketMakesNoLinesAndDoesNotCrash() {
        #expect(SentenceLines(of: []) == nil)
        #expect(SentenceLines(of: scores(words: 1, count: SentenceLines.bucketSize - 1) { _ in 1 }) == nil)
        #expect(SentenceLines(of: scores(words: 2, count: 500) { _ in 1 }) == nil)   // no one-word bucket
    }

    @Test func theLinesSurviveTheirStoredForm() throws {
        let lines = try #require(SentenceLines(of: scores(words: 1, count: 100) { Double($0) / 7 }))
        #expect(SentenceLines(json: lines.json) == lines)
        #expect(SentenceLines(json: "[]") == nil)
        #expect(SentenceLines(json: "not json") == nil)
    }

    @Test func aSentenceIsGoodAtOrAboveTheLineForItsWordCount() throws {
        // One word must score 8, two words 5, three or more 9.
        let lines = try #require(SentenceLines(json: "[8, 5, 9]"))
        let language = language(lines: lines)
        #expect(language.goodSentenceScore("天气") != nil)           // 1 word: log(9001) = 9.1
        #expect(language.goodSentenceScore("协议") == nil)          // 1 word: log(201) = 5.3
        #expect(language.goodSentenceScore("协议天气") != nil)       // 2 words: (5.3 + 9.1) / 2 = 7.2
        #expect(language.goodSentenceScore("天气很好") == nil)      // 3 words: 8.8 < 9
        #expect(language.goodSentenceScore("123") == nil)          // no words, no score
    }

    @Test func aDictionaryWithNoLinesMakesNothingGood() {
        let language = language(lines: nil)
        #expect(language.goodSentenceLines == nil)
        #expect(language.goodSentenceScore("天气") == nil)
    }

    // The shipped lines, from the build over the corpus (tools/build_dict.py), against what they are for.
    private func lines(of fixture: String, in folder: String) throws -> [String] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "\(folder)/\(fixture)")
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    /// Ordinary sentences the build never saw: the keyboard's typing sentences, which tools/rime_corpus.py leaves out
    /// of the corpus. The line is built to pass 95% of ordinary sentences.
    @Test func theShippedLinesPassOrdinarySentencesTheBuildNeverSaw() throws {
        let language = try SimplifiedChinese.bundled()
        #expect(language.goodSentenceLines != nil, "cedict.sqlite has no meta.sentence_lines: run tools/build_dict.py")
        let held = try lines(of: "sentences.tsv", in: "RimeEngineTests/Fixtures").map { String($0.split(separator: "\t")[1]) }
        let passed = held.filter { language.goodSentenceScore($0) != nil }.count
        #expect(Double(passed) / Double(held.count) >= 0.95, "passed \(passed) of \(held.count)")
    }

    /// The bundled bank (tools/build_sentences.py) holds only sentences that pass the dictionary's line, each with
    /// the score the kit gives it and a Tatoeba id, each one sentence by the kit's own split, and each text once (a
    /// rotation must not show one twice); every eighth id is checked for the first three.
    @Test func everySentenceInTheShippedBankPassesTheShippedLineWithItsStoredScore() throws {
        let language = try SimplifiedChinese.bundled()
        let url = try #require(BundledDictionary.sentencesURL, "sentences.sqlite is not bundled: run tools/build_sentences.py")
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        #expect(sqlite3_prepare_v2(db, "SELECT id, text, score FROM sentences WHERE id % 8 = 0", -1, &statement, nil) == SQLITE_OK)
        defer { sqlite3_finalize(statement) }
        var rows = 0, wrong = 0, notOneSentence = 0
        while sqlite3_step(statement) == SQLITE_ROW {
            rows += 1
            let text = String(cString: sqlite3_column_text(statement, 1))
            if language.goodSentenceScore(text) != sqlite3_column_double(statement, 2) || sqlite3_column_int64(statement, 0) <= 0 {
                wrong += 1
            }
            if language.sentences(in: text) != [text] { notOneSentence += 1 }
        }
        #expect(rows >= 1_000, "the bank has \(rows) sentences")
        #expect(wrong == 0, "\(wrong) of \(rows) bank sentences fail the line or lack an id")
        #expect(notOneSentence == 0, "\(notOneSentence) of \(rows) bank rows hold more than one sentence")

        var counts: OpaquePointer?
        #expect(sqlite3_prepare_v2(db, "SELECT count(*), count(DISTINCT text) FROM sentences", -1, &counts, nil) == SQLITE_OK)
        defer { sqlite3_finalize(counts) }
        #expect(sqlite3_step(counts) == SQLITE_ROW)
        #expect(sqlite3_column_int64(counts, 0) == sqlite3_column_int64(counts, 1), "the bank repeats a text")
    }

    /// The line must also refuse: research R8's technical sample (labels, ingredient lists, contract and
    /// instruction text), 23 lines. Measured 14 refused; the target is at least half.
    @Test func theShippedLinesRefuseAtLeastHalfOfResearchsTechnicalSample() throws {
        let language = try SimplifiedChinese.bundled()
        let technical = try lines(of: "technical-sentences.txt", in: "LiteracyKitTests/Fixtures")
        #expect(technical.count == 23)
        let passed = technical.filter { language.goodSentenceScore($0) != nil }
        #expect(passed.count <= technical.count / 2, "still passed: \(passed)")
    }
}
