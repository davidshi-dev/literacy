import Foundation
import NaturalLanguage
import SQLite3

/// Read-only lookup over the bundled CC-CEDICT database (see tools/build_dict.py).
/// `@unchecked Sendable`: the connection uses SQLITE_OPEN_FULLMUTEX (serialized mode).
/// `lock` guards the two prepared statements: reset, bind and step.
public final class CEDICTDictionary: DictionaryLookup, @unchecked Sendable {
    public enum Error: Swift.Error { case open(String) }

    private let db: OpaquePointer
    private let readingsStatement: OpaquePointer
    private let containsStatement: OpaquePointer
    private let orderStatement: OpaquePointer
    /// Nil when the file has no `characters` table.
    private let breakdownStatement: OpaquePointer?
    private let lock = NSLock()
    public let sentenceLines: SentenceLines?

    public init(url: URL) throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(handle)
            throw Error.open(message)
        }
        db = handle
        sentenceLines = Self.metaValue("sentence_lines", on: handle).flatMap(SentenceLines.init(json:))
        breakdownStatement = try? Self.prepare("SELECT layout, parts FROM characters WHERE character = ?", on: handle)
        do {
            readingsStatement = try Self.prepare(
                "SELECT pinyin, pinyin_plain, definitions FROM entries WHERE simplified = ? ORDER BY id", on: handle)
            containsStatement = try Self.prepare("SELECT 1 FROM entries WHERE simplified = ? LIMIT 1", on: handle)
            orderStatement = try Self.prepare("SELECT rank, word FROM word_order WHERE rank > ?1 ORDER BY rank LIMIT ?2", on: handle)
        } catch {
            sqlite3_finalize(breakdownStatement)
            sqlite3_close(handle)   // init failed, so deinit will not run
            throw error
        }
    }

    deinit {
        sqlite3_finalize(readingsStatement)
        sqlite3_finalize(containsStatement)
        sqlite3_finalize(orderStatement)
        sqlite3_finalize(breakdownStatement)
        sqlite3_close(db)
    }

    private static func metaValue(_ key: String, on db: OpaquePointer) -> String? {
        guard let statement = try? prepare("SELECT value FROM meta WHERE key = ?", on: db) else { return nil }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, key, -1, SQLITE_TRANSIENT)
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: text)
    }

    private static func prepare(_ sql: String, on db: OpaquePointer) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            sqlite3_finalize(statement)
            throw Error.open(String(cString: sqlite3_errmsg(db)))
        }
        return statement
    }

    public func readings(for simplified: String) -> [Reading] {
        lock.lock()
        defer { lock.unlock() }
        sqlite3_reset(readingsStatement)
        sqlite3_bind_text(readingsStatement, 1, simplified, -1, SQLITE_TRANSIENT)
        var result: [Reading] = []
        while sqlite3_step(readingsStatement) == SQLITE_ROW {
            let pinyin = String(cString: sqlite3_column_text(readingsStatement, 0))
            let plain = String(cString: sqlite3_column_text(readingsStatement, 1))
            let json = Data(String(cString: sqlite3_column_text(readingsStatement, 2)).utf8)
            let definitions = (try? JSONDecoder().decode([String].self, from: json)) ?? []
            result.append(Reading(pinyin: pinyin, pinyinPlain: plain, definitions: definitions))
        }
        return Self.ranked(result)
    }

    public func contains(_ simplified: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        sqlite3_reset(containsStatement)
        sqlite3_bind_text(containsStatement, 1, simplified, -1, SQLITE_TRANSIENT)
        return sqlite3_step(containsStatement) == SQLITE_ROW
    }

    public func breakdown(ofCharacter character: String) -> CharacterBreakdown? {
        guard let statement = breakdownStatement else { return nil }
        lock.lock()
        defer { lock.unlock() }
        sqlite3_reset(statement)
        sqlite3_bind_text(statement, 1, character, -1, SQLITE_TRANSIENT)
        guard sqlite3_step(statement) == SQLITE_ROW, let layout = sqlite3_column_text(statement, 0),
              let parts = sqlite3_column_text(statement, 1),
              let layout = CharacterBreakdown.Layout(rawValue: String(cString: layout)),
              let parts = try? JSONDecoder().decode([CharacterBreakdown.Part].self, from: Data(String(cString: parts).utf8))
        else { return nil }
        return CharacterBreakdown(layout: layout, parts: parts)
    }

    public func commonParts(limit: Int) -> [CommonPart] {
        lock.lock()
        defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT part, meaning, rank, examples FROM parts ORDER BY rank LIMIT ?", -1, &statement, nil) == SQLITE_OK else {
            sqlite3_finalize(statement)
            return []
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(limit))
        var result: [CommonPart] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(CommonPart(part: String(cString: sqlite3_column_text(statement, 0)),
                                     meaning: sqlite3_column_text(statement, 1).map { String(cString: $0) },
                                     rank: Int(sqlite3_column_int(statement, 2)),
                                     examples: String(cString: sqlite3_column_text(statement, 3)).map(String.init)))
        }
        return result
    }

    /// Words per query: under SQLite's variable limit.
    static let batchSize = 500

    public func levels(for words: [String]) -> [String: Int] {
        perWord(words, column: "MIN(hsk_level)", condition: "hsk_level IS NOT NULL")
    }

    public var themeNames: [String] {
        rows("SELECT theme FROM themes GROUP BY theme ORDER BY MIN(rowid)", binding: []).map { $0[0] }
    }

    public func themes(for words: [String]) -> [String: [String]] {
        var result: [String: [String]] = [:]
        for start in stride(from: 0, to: words.count, by: Self.batchSize) {
            let chunk = Array(words[start..<min(start + Self.batchSize, words.count)])
            let marks = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            for row in rows("SELECT word, theme FROM themes WHERE word IN (\(marks)) ORDER BY rowid", binding: chunk) {
                result[row[0], default: []].append(row[1])
            }
        }
        return result
    }

    /// Text rows of `sql` with `binding` bound in order. No rows if the file lacks the table.
    private func rows(_ sql: String, binding: [String]) -> [[String]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        for (index, text) in binding.enumerated() {
            sqlite3_bind_text(statement, Int32(index + 1), text, -1, SQLITE_TRANSIENT)
        }
        var result: [[String]] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append((0..<sqlite3_column_count(statement)).map { String(cString: sqlite3_column_text(statement, $0)) })
        }
        return result
    }

    public func frequencies(for words: [String]) -> [String: Int] {
        perWord(words, column: "MAX(frequency)", condition: "frequency > 0")
    }

    /// One batched query per `batchSize` words: `column` (an aggregate) of each word's rows that meet `condition`.
    private func perWord(_ words: [String], column: String, condition: String) -> [String: Int] {
        var result: [String: Int] = [:]
        for start in stride(from: 0, to: words.count, by: Self.batchSize) {
            let chunk = words[start..<min(start + Self.batchSize, words.count)]
            let marks = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            var statement: OpaquePointer?
            let sql = "SELECT simplified, \(column) FROM entries WHERE simplified IN (\(marks)) AND \(condition) GROUP BY simplified"
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { continue }
            defer { sqlite3_finalize(statement) }
            for (index, word) in chunk.enumerated() {
                sqlite3_bind_text(statement, Int32(index + 1), word, -1, SQLITE_TRANSIENT)
            }
            while sqlite3_step(statement) == SQLITE_ROW {
                result[String(cString: sqlite3_column_text(statement, 0))] = Int(sqlite3_column_int(statement, 1))
            }
        }
        return result
    }

    public func words(meaning: String, limit: Int) -> [WordToken] {
        guard limit > 0, let query = Self.normalized(meaning) else { return [] }
        var forms = [query]
        if let lemma = Self.lemma(of: query), lemma != query { forms.append(lemma) }

        var found: [String] = []
        func add(_ words: [String]) {
            for word in words where !found.contains(word) && found.count < limit { found.append(word) }
        }
        // Whole-definition matches first, then every other match. Each group covers every form of the
        // query before the next, so "eating" ranks the whole-definition match "eat" first.
        for form in forms { add(wholeDefinition(form, limit)) }
        // One letter would match every sense that starts with it: too many rows, no help.
        for form in forms where form.count > 1 { add(otherMatches(form, limit)) }
        return found.map { WordToken(text: $0, readings: readings(for: $0)) }
    }

    public func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)] {
        guard limit > 0 else { return [] }
        lock.lock()
        defer { lock.unlock() }
        sqlite3_reset(orderStatement)
        sqlite3_bind_int64(orderStatement, 1, Int64(rank))
        sqlite3_bind_int(orderStatement, 2, Int32(clamping: limit))
        var found: [(rank: Int, word: String)] = []
        while sqlite3_step(orderStatement) == SQLITE_ROW {
            found.append((Int(sqlite3_column_int64(orderStatement, 0)), String(cString: sqlite3_column_text(orderStatement, 1))))
        }
        return found
    }

    public func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] {
        guard limit > 0 else { return [] }
        let sql = """
            SELECT simplified FROM entries WHERE frequency > 0 GROUP BY simplified
            ORDER BY MAX(frequency) DESC, MIN(id) LIMIT ?1
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        // Read past the excluded words so `limit` remain.
        sqlite3_bind_int(statement, 1, Int32(limit + excluding.count))
        var found: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW, found.count < limit {
            let word = String(cString: sqlite3_column_text(statement, 0))
            if !excluding.contains(word) { found.append(word) }
        }
        return found.map { WordToken(text: $0, readings: readings(for: $0)) }
    }

    /// Lowercase, single-spaced, without a leading "to ", "a ", "an " or "the " (as `senses` in
    /// tools/build_dict.py stores them). Nil if nothing is left.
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
        rows("WHERE sense_fts MATCH ?1 AND sense_fts.sense = ?3", match: "^" + Self.phrase(query), limit, exact: query)
    }

    /// Words with a sense that starts with `query`, or contains its words in order after stemming,
    /// common first.
    private func otherMatches(_ query: String, _ limit: Int) -> [String] {
        rows("WHERE sense_fts MATCH ?1", match: Self.phrase(query) + " *", limit)
    }

    /// An FTS5 phrase; a following `*` makes its last word a prefix.
    private static func phrase(_ query: String) -> String {
        "\"" + query.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private func rows(_ condition: String, match: String, _ limit: Int, exact: String? = nil) -> [String] {
        let sql = """
            SELECT entries.simplified FROM sense_fts JOIN entries ON entries.id = sense_fts.entry_id
            \(condition) GROUP BY entries.simplified
            ORDER BY MAX(entries.frequency * 1.0 / max(entries.sense_count, 1)) DESC, MAX(entries.frequency) DESC,
                     length(entries.simplified), MIN(entries.id) LIMIT ?2
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, match, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(statement, 2, Int32(limit))
        if let exact { sqlite3_bind_text(statement, 3, exact, -1, SQLITE_TRANSIENT) }
        var result: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW { result.append(String(cString: sqlite3_column_text(statement, 0))) }
        return result
    }

    /// CC-CEDICT has no frequency data, so file order often puts a rare reading first (行 háng before xíng).
    /// Order: common readings, then proper nouns, then cross-references ("variant of", "used in").
    /// Inside a group, more senses first.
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

let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
