import Foundation
import NaturalLanguage
import SQLite3

/// Read-only lookup over the bundled CC-CEDICT database (see tools/build_dict.py).
///
/// `@unchecked Sendable`: the connection is opened with SQLITE_OPEN_FULLMUTEX (serialized
/// mode), so SQLite itself serializes access, and statements are prepared per call.
public final class CEDICTDictionary: DictionaryLookup, @unchecked Sendable {
    public enum Error: Swift.Error { case missingResource, open(String) }

    private let db: OpaquePointer

    public static func bundled() throws -> CEDICTDictionary {
        guard let url = Bundle.module.url(forResource: "cedict", withExtension: "sqlite") else {
            throw Error.missingResource
        }
        return try CEDICTDictionary(url: url)
    }

    public init(url: URL) throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(handle)
            throw Error.open(message)
        }
        db = handle
    }

    deinit { sqlite3_close(db) }

    public func readings(for simplified: String) -> [Reading] {
        let sql = "SELECT pinyin, pinyin_plain, definitions FROM entries WHERE simplified = ? ORDER BY id"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, simplified, -1, SQLITE_TRANSIENT)

        var result: [Reading] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let pinyin = String(cString: sqlite3_column_text(statement, 0))
            let plain = String(cString: sqlite3_column_text(statement, 1))
            let json = Data(String(cString: sqlite3_column_text(statement, 2)).utf8)
            let definitions = (try? JSONDecoder().decode([String].self, from: json)) ?? []
            result.append(Reading(pinyin: pinyin, pinyinPlain: plain, definitions: definitions))
        }
        return Self.ranked(result)
    }

    public func contains(_ simplified: String) -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM entries WHERE simplified = ? LIMIT 1", -1, &statement, nil) == SQLITE_OK else {
            return false
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, simplified, -1, SQLITE_TRANSIENT)
        return sqlite3_step(statement) == SQLITE_ROW
    }

    public func words(meaning: String, limit: Int) -> [WordToken] {
        guard limit > 0, let query = Self.normalized(meaning) else { return [] }
        var forms = [query]
        if let lemma = Self.lemma(of: query), lemma != query { forms.append(lemma) }

        var found: [String] = []
        func add(_ words: [String]) {
            for word in words where !found.contains(word) && found.count < limit { found.append(word) }
        }
        // Whole-definition matches first, then every other match; each group for every form of the
        // query before the next, so "eating" ranks the whole-definition match "eat" first.
        for form in forms { add(wholeDefinition(form, limit)) }
        for form in forms { add(otherMatches(form, limit)) }
        return found.map { WordToken(text: $0, readings: readings(for: $0)) }
    }

    /// Lowercase, single-spaced, without a leading "to ", "a ", "an " or "the " (as `senses` in
    /// tools/build_dict.py stores them); nil when nothing is left.
    static func normalized(_ meaning: String) -> String? {
        let query = meaning.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let bare = ["to ", "a ", "an ", "the "].first(where: query.hasPrefix).map { String(query.dropFirst($0.count)) }
        let result = bare ?? query
        return result.isEmpty ? nil : result
    }

    /// The base form of a single English word ("eating" → "eat"); nil for phrases.
    static func lemma(of query: String) -> String? {
        guard !query.contains(" ") else { return nil }
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = query
        tagger.setLanguage(.english, range: query.startIndex..<query.endIndex)
        return tagger.tag(at: query.startIndex, unit: .word, scheme: .lemma).0?.rawValue.lowercased()
    }

    /// Words with a sense equal to `query`, common first.
    private func wholeDefinition(_ query: String, _ limit: Int) -> [String] {
        rows(Self.select("WHERE senses.sense = ?1"), query, limit)
    }

    /// Words with a sense that starts with `query`, or contains its words in order after stemming,
    /// common first.
    private func otherMatches(_ query: String, _ limit: Int) -> [String] {
        let phrase = "\"" + query.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        return rows(Self.select("""
            WHERE senses.rowid IN (
                SELECT rowid FROM senses WHERE sense >= ?1 AND sense < ?1 || char(1114111)
                UNION SELECT rowid FROM sense_fts WHERE sense_fts MATCH ?3)
            """), query, limit, match: phrase)
    }

    private static func select(_ condition: String) -> String {
        """
        SELECT entries.simplified FROM senses JOIN entries ON entries.id = senses.entry_id
        \(condition) GROUP BY entries.simplified
        ORDER BY MAX(entries.frequency * 1.0 / max(entries.sense_count, 1)) DESC, MAX(entries.frequency) DESC, length(entries.simplified), MIN(entries.id) LIMIT ?2
        """
    }

    private func rows(_ sql: String, _ text: String, _ limit: Int, match: String? = nil) -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, text, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(statement, 2, Int32(limit))
        if let match { sqlite3_bind_text(statement, 3, match, -1, SQLITE_TRANSIENT) }
        var result: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW { result.append(String(cString: sqlite3_column_text(statement, 0))) }
        return result
    }

    /// CC-CEDICT has no frequency data, so file order often puts a rare reading first
    /// (行 háng before xíng). Order: common readings, then proper nouns, then
    /// cross-references ("variant of", "used in"); within a group, more senses first.
    static func ranked(_ readings: [Reading]) -> [Reading] {
        func group(_ r: Reading) -> Int {
            if r.definitions.allSatisfy(isCrossReference) { return 2 }
            if r.pinyin.first?.isUppercase == true { return 1 }
            return 0
        }
        return readings.enumerated().sorted { a, b in
            let (ga, gb) = (group(a.element), group(b.element))
            if ga != gb { return ga < gb }
            if a.element.definitions.count != b.element.definitions.count {
                return a.element.definitions.count > b.element.definitions.count
            }
            return a.offset < b.offset
        }.map(\.element)
    }

    private static func isCrossReference(_ definition: String) -> Bool {
        let d = definition.lowercased()
        return d.contains("variant of") || d.hasPrefix("used in") || d.hasPrefix("see ")
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
