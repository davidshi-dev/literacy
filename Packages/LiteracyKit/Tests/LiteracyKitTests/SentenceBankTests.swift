import Foundation
import LiteracyDictionary
import SQLite3
import Testing
@testable import LiteracyKit

/// 011 Story 2, research R10: the bundled bank gives a word's sentences, best score first, verified as holding the word.
struct SentenceBankTests {
    /// A bank file of `rows` (text, score, the words the build's segmenter cuts out of it), the way
    /// tools/build_sentences.py lays it out: `n` numbers the sentences and `sentence_words` indexes the words.
    static func makeBank(_ rows: [(String, Double, [String])]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "bank-\(UUID().uuidString).sqlite")
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        sqlite3_exec(db, "CREATE TABLE sentences (n INTEGER PRIMARY KEY, id INTEGER, text TEXT, score REAL)", nil, nil, nil)
        sqlite3_exec(db, "CREATE TABLE sentence_words (word TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (word, n)) WITHOUT ROWID",
                     nil, nil, nil)
        for (i, row) in rows.enumerated() {
            var s: OpaquePointer?
            sqlite3_prepare_v2(db, "INSERT INTO sentences (id, text, score) VALUES (?, ?, ?)", -1, &s, nil)
            sqlite3_bind_int(s, 1, Int32(i + 1))
            sqlite3_bind_text(s, 2, row.0, -1, SQLITE_TRANSIENT)
            sqlite3_bind_double(s, 3, row.1)
            sqlite3_step(s)
            sqlite3_finalize(s)
            for word in Set(row.2) {
                sqlite3_prepare_v2(db, "INSERT INTO sentence_words VALUES (?, ?)", -1, &s, nil)
                sqlite3_bind_text(s, 1, word, -1, SQLITE_TRANSIENT)
                sqlite3_bind_int(s, 2, Int32(i + 1))
                sqlite3_step(s)
                sqlite3_finalize(s)
            }
        }
        return url
    }

    static let frequencies = SentenceScoreTests.Frequencies(
        counts: ["天气": 9000, "很": 7000, "好": 5000, "大": 6000, "大家": 6000], sentenceLines: nil)

    func language(_ rows: [(String, Double, [String])]) throws -> SimplifiedChinese {
        SimplifiedChinese(dictionary: Self.frequencies, bank: try SentenceBank(url: Self.makeBank(rows)))
    }

    @Test func sentencesHoldingTheWordAsAWordComeBackBestScoreFirst() throws {
        let language = try language([("天气好。", 8.8, ["天气", "好"]), ("天气很好。", 9.1, ["天气", "很", "好"]),
                                  ("大家很好。", 9.5, ["大家", "很", "好"]), ("很好。", 9.9, ["很", "好"]), ("大天气。", 7, ["大", "天气"])])
        #expect(language.exampleSentences(containing: "天气", limit: 10) == ["天气很好。", "天气好。", "大天气。"])
        #expect(language.exampleSentences(containing: "天气", limit: 2) == ["天气很好。", "天气好。"])
    }

    /// The build indexed 大家很好。 under the words it cut out, so the substring 大 finds nothing.
    @Test func aSubstringThatIsNotTheWordIsNotFound() throws {
        let language = try language([("大家很好。", 9.5, ["大家", "很", "好"])])
        #expect(language.exampleSentences(containing: "大", limit: 10).isEmpty)
        #expect(language.exampleSentences(containing: "大家", limit: 10) == ["大家很好。"])
    }

    @Test func aWordTheBankLacksReturnsNone() throws {
        let language = try language([("天气好。", 8.8, ["天气", "好"])])
        #expect(language.exampleSentences(containing: "序列化", limit: 10).isEmpty)
        #expect(SimplifiedChinese(dictionary: Self.frequencies).exampleSentences(containing: "天气", limit: 10).isEmpty)
    }

    @Test func theFileIsOpenedReadOnly() throws {
        let url = try Self.makeBank([("天气好。", 8.8, ["天气", "好"])])
        _ = try SentenceBank(url: url)
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        sqlite3_close(db)
        let bank = try SentenceBank(url: url)
        // A write through the bank's own connection is refused: the bank exposes none, so check the flag by SQLite.
        #expect(bank.isReadOnly)
        #expect(throws: SentenceBank.Error.self) { try SentenceBank(url: url.appending(path: "missing")) }
    }

    /// The shipped bank, worst case: a lookup is an index search, so the slowest word is the one with the most
    /// sentences. Checks the bank's 200 most indexed words and 什 (a character inside many longer words), each at
    /// the read card's limit, against a bound far under the first card's 0.5 s; the worst is in the failure message.
    @Test func latencyTheSlowestLookupOnTheWholeBankIsFast() throws {
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(BundledDictionary.sentencesURL!.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        sqlite3_prepare_v2(db, "SELECT word FROM sentence_words GROUP BY word ORDER BY count(*) DESC LIMIT 200", -1, &statement, nil)
        var words = ["什"]
        while sqlite3_step(statement) == SQLITE_ROW { words.append(String(cString: sqlite3_column_text(statement, 0))) }
        sqlite3_finalize(statement)
        #expect(words.count == 201)

        let language = try SimplifiedChinese(dictionaryAt: BundledDictionary.url!, sentencesAt: BundledDictionary.sentencesURL!)
        let clock = ContinuousClock()
        var worst = (word: "", elapsed: Duration.zero)
        for word in words {
            _ = language.exampleSentences(containing: word, limit: StoreWorker.bankSentencesRotated)  // warms the page cache
            var found: [String] = []
            let elapsed = clock.measure { found = language.exampleSentences(containing: word, limit: StoreWorker.bankSentencesRotated) }
            #expect(word == "什" || found.count == StoreWorker.bankSentencesRotated, "\(word) found \(found.count)")
            if elapsed > worst.elapsed { worst = (word, elapsed) }
        }
        #expect(worst.elapsed < .milliseconds(25), "slowest word \(worst.word) took \(worst.elapsed)")
        print("slowest bank lookup of \(words.count) words: \(worst.word) \(worst.elapsed)")
    }
}
