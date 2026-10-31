import Foundation
import SQLite3

/// Read-only lookup over the bundled sentence bank (`sentences.sqlite`, tools/build_sentences.py): Tatoeba sentences
/// that pass the dictionary's pass line, each with its score (011-word-practice research R10). The build indexes
/// each sentence under the words the kit's segmenter cuts out of it (`sentence_words`), so a lookup is one indexed
/// query, best score first, and never segments or scans: a character inside many longer words (什) costs no more.
///
/// `@unchecked Sendable`: the connection is opened serialized (SQLITE_OPEN_FULLMUTEX) and each lookup prepares its
/// own statement.
public final class SentenceBank: @unchecked Sendable {
    public enum Error: Swift.Error { case open(String) }

    private let db: OpaquePointer

    public init(url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(handle)
            throw Error.open(message)
        }
        db = handle
    }

    deinit { sqlite3_close(db) }

    /// Whether SQLite holds the connection read-only (the open flag, checked by tests).
    var isReadOnly: Bool { sqlite3_db_readonly(db, "main") == 1 }

    /// Up to `limit` sentences that hold `word` as a word (as the build's segmenter cut them), best score first.
    func sentences(containing word: String, limit: Int) -> [String] {
        var statement: OpaquePointer?
        guard limit > 0, sqlite3_prepare_v2(db, """
            SELECT s.text FROM sentence_words w JOIN sentences s ON s.n = w.n
            WHERE w.word = ? ORDER BY s.score DESC, s.n LIMIT ?
            """, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, word, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(statement, 2, Int32(clamping: limit))
        var found: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let c = sqlite3_column_text(statement, 0) { found.append(String(cString: c)) }
        }
        return found
    }
}
