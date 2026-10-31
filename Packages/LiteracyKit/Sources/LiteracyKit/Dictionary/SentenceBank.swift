import Foundation
import SQLite3

/// Read-only lookup over the bundled sentence bank (`sentences.sqlite`, tools/build_sentences.py): Tatoeba sentences
/// that pass the dictionary's pass line, each with its score (011-word-practice research R10). No per-word index:
/// the lookup scans the table, best score first.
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

    /// Up to `limit` sentences holding the text `word` that `accepts` (the language's check that it holds the word as
    /// a word), best score first.
    func sentences(containing word: String, limit: Int, accepts: (String) -> Bool) -> [String] {
        var statement: OpaquePointer?
        guard limit > 0, sqlite3_prepare_v2(db, "SELECT text FROM sentences WHERE instr(text, ?) > 0 ORDER BY score DESC, id",
                                            -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, word, -1, SQLITE_TRANSIENT)
        var found: [String] = []
        while found.count < limit, sqlite3_step(statement) == SQLITE_ROW {
            guard let c = sqlite3_column_text(statement, 0) else { continue }
            let text = String(cString: c)
            if accepts(text) { found.append(text) }
        }
        return found
    }
}
