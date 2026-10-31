import Foundation
import LiteracyDictionary
import SQLite3
import Testing
@testable import LiteracyKit

/// 011 Story 2, research R10: the bundled bank gives a word's sentences, best score first, verified as holding the word.
struct SentenceBankTests {
    /// A bank file of `rows` (text, score), the way tools/build_sentences.py lays it out.
    static func makeBank(_ rows: [(String, Double)]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "bank-\(UUID().uuidString).sqlite")
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        sqlite3_exec(db, "CREATE TABLE sentences (id INTEGER, text TEXT, score REAL)", nil, nil, nil)
        for (i, row) in rows.enumerated() {
            var s: OpaquePointer?
            sqlite3_prepare_v2(db, "INSERT INTO sentences VALUES (?, ?, ?)", -1, &s, nil)
            sqlite3_bind_int(s, 1, Int32(i + 1))
            sqlite3_bind_text(s, 2, row.0, -1, SQLITE_TRANSIENT)
            sqlite3_bind_double(s, 3, row.1)
            sqlite3_step(s)
            sqlite3_finalize(s)
        }
        return url
    }

    static let frequencies = SentenceScoreTests.Frequencies(
        counts: ["天气": 9000, "很": 7000, "好": 5000, "大": 6000, "大家": 6000], sentenceLines: nil)

    func language(_ rows: [(String, Double)]) throws -> SimplifiedChinese {
        SimplifiedChinese(dictionary: Self.frequencies, bank: try SentenceBank(url: Self.makeBank(rows)))
    }

    @Test func sentencesHoldingTheWordAsAWordComeBackBestScoreFirst() throws {
        let language = try language([("天气好。", 8.8), ("天气很好。", 9.1), ("大家很好。", 9.5), ("很好。", 9.9), ("大天气。", 7)])
        #expect(language.exampleSentences(containing: "天气", limit: 10) == ["天气很好。", "天气好。", "大天气。"])
        #expect(language.exampleSentences(containing: "天气", limit: 2) == ["天气很好。", "天气好。"])
    }

    @Test func aSubstringThatIsNotTheWordIsDropped() throws {
        let language = try language([("大家很好。", 9.5)])
        #expect(language.exampleSentences(containing: "大", limit: 10).isEmpty)
        #expect(language.exampleSentences(containing: "大家", limit: 10) == ["大家很好。"])
    }

    @Test func aWordTheBankLacksReturnsNone() throws {
        let language = try language([("天气好。", 8.8)])
        #expect(language.exampleSentences(containing: "序列化", limit: 10).isEmpty)
        #expect(SimplifiedChinese(dictionary: Self.frequencies).exampleSentences(containing: "天气", limit: 10).isEmpty)
    }

    @Test func theFileIsOpenedReadOnly() throws {
        let url = try Self.makeBank([("天气好。", 8.8)])
        _ = try SentenceBank(url: url)
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        sqlite3_close(db)
        let bank = try SentenceBank(url: url)
        // A write through the bank's own connection is refused: the bank exposes none, so check the flag by SQLite.
        #expect(bank.isReadOnly)
        #expect(throws: SentenceBank.Error.self) { try SentenceBank(url: url.appending(path: "missing")) }
    }

    /// The whole shipped bank scanned for the commonest word: bounded, with no per-word index.
    @Test func aLookupOnTheWholeBankIsFast() throws {
        let language = try SimplifiedChinese(dictionaryAt: BundledDictionary.url!, sentencesAt: BundledDictionary.sentencesURL!)
        let clock = ContinuousClock()
        var found: [String] = []
        let elapsed = clock.measure { found = language.exampleSentences(containing: "我", limit: 10) }
        #expect(found.count == 10 && elapsed < .milliseconds(300), "found \(found.count) in \(elapsed)")
        let rare = clock.measure { _ = language.exampleSentences(containing: "天气", limit: 10) }
        #expect(rare < .milliseconds(300), "took \(rare)")
    }
}
