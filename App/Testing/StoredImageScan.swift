#if DEBUG
import Foundation
import ImageIO
import LiteracyKit
import SQLite3

/// "No full screenshot or photo is ever stored" (constitution I), checked from inside the app so a flow can read the
/// result: the largest image found in the app's own container and the app group's, as files and as blobs in SQLite
/// stores, the same rule as `tools/check_stored_images.py` (a crop is at most 600 px on its long side).
enum StoredImageScan {
    static let cropLimit = 600

    /// The longest side of the largest stored image, and where it was.
    static func largest() -> (side: Int, where: String) {
        var best: (side: Int, where: String) = (0, "none")
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
        for root in [URL(fileURLWithPath: NSHomeDirectory()), group].compactMap({ $0 }) {
            let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
            let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys)
            while let url = files?.nextObject() as? URL {
                guard let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true, (values.fileSize ?? 0) >= 1024 else { continue }
                let found = side(of: url).map { [($0, url.lastPathComponent)] } ?? blobs(in: url)
                for (side, name) in found where side > best.side { best = (side, name) }
            }
        }
        return best
    }

    /// PNG and JPEG files, as the script reads them; the system's own app-switcher snapshots (`.ktx`) are not ours.
    private static func side(of url: URL) -> Int? {
        guard let head = try? FileHandle(forReadingFrom: url).read(upToCount: 3), isPNGOrJPEG(head) else { return nil }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return longSide(source)
    }

    private static func isPNGOrJPEG(_ head: Data) -> Bool { head.starts(with: [0x89, 0x50]) || head.starts(with: [0xFF, 0xD8]) }

    private static func longSide(_ source: CGImageSource) -> Int? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return max(width, height)
    }

    /// Images inside the blob columns of a SQLite file (SwiftData prefixes an inline blob with one flag byte).
    private static func blobs(in url: URL) -> [(Int, String)] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else { return [] }
        defer { sqlite3_close(db) }
        var found: [(Int, String)] = []
        for table in strings(db, "select name from sqlite_master where type='table'") {
            for column in strings(db, "select name from pragma_table_info('\(table)')") {
                var statement: OpaquePointer?
                guard sqlite3_prepare_v2(db, "select \"\(column)\" from \"\(table)\" where typeof(\"\(column)\")='blob'", -1, &statement, nil) == SQLITE_OK
                else { continue }
                defer { sqlite3_finalize(statement) }
                while sqlite3_step(statement) == SQLITE_ROW {
                    guard let bytes = sqlite3_column_blob(statement, 0) else { continue }
                    let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0)))
                    for candidate in [data, data.dropFirst()] {
                        if let source = CGImageSourceCreateWithData(Data(candidate) as CFData, nil), let side = longSide(source) {
                            found.append((side, "\(url.lastPathComponent):\(table).\(column)"))
                            break
                        }
                    }
                }
            }
        }
        return found
    }

    private static func strings(_ db: OpaquePointer, _ sql: String) -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        var rows: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) { rows.append(String(cString: text)) }
        return rows
    }
}
#endif
