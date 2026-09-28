#if DEBUG
import Foundation

/// Debug-only log in Documents/Diagnostics/diagnostics.log, so timing results can be pulled
/// off the phone (tools/pull_diagnostics.sh) instead of read off the screen.
enum Diagnostics {
    static func append(_ line: String) {
        let folder = URL.documentsDirectory.appending(path: "Diagnostics")
        let file = folder.appending(path: "diagnostics.log")
        let entry = "\(Date.now.formatted(.iso8601)) \(line)\n"
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(entry.utf8))
        } else {
            try? Data(entry.utf8).write(to: file)
        }
    }
}
#endif
