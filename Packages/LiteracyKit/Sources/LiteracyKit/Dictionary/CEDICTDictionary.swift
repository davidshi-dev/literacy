import Foundation
import SQLite3

/// Read-only lookup over the bundled CC-CEDICT database (see tools/build_dict.py).
///
/// `@unchecked Sendable`: the connection is opened with SQLITE_OPEN_FULLMUTEX (serialized
/// mode), and the two statements, prepared once (001-screenshot-translate-and-capture FR-066), are reset, bound and stepped under `lock`.
public final class CEDICTDictionary: DictionaryLookup, @unchecked Sendable {
    public enum Error: Swift.Error { case missingResource, open(String) }

    private let db: OpaquePointer
    private let readingsStatement: OpaquePointer
    private let containsStatement: OpaquePointer
    private let lock = NSLock()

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
        do {
            readingsStatement = try Self.prepare(
                "SELECT pinyin, pinyin_plain, definitions FROM entries WHERE simplified = ? ORDER BY id", on: handle)
            containsStatement = try Self.prepare("SELECT 1 FROM entries WHERE simplified = ? LIMIT 1", on: handle)
        } catch {
            sqlite3_close(handle)   // init failed, so deinit will not run
            throw error
        }
    }

    deinit {
        sqlite3_finalize(readingsStatement)
        sqlite3_finalize(containsStatement)
        sqlite3_close(db)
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
