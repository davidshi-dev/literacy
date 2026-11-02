import Foundation

/// A small timestamped text log in the app group (`Library/Diagnostics.log`), for `tools/device_probe.sh` to pull after a
/// phone-only bug. Lines are stamped in UTC (the probe compares them with the clock it started at). The file is bounded:
/// past `maxBytes` the oldest half goes. Writes run on a serial queue, so no caller waits for the disk.
public final class DiagnosticsLog: Sendable {
    /// The app group's log, where `tools/device_probe.sh` looks by default.
    public static let app = DiagnosticsLog(url: (AppGroup.container ?? FileManager.default.temporaryDirectory)
        .appending(path: "Library/Diagnostics.log"))

    private let url: URL
    private let maxBytes: Int
    private let now: @Sendable () -> Date
    private let queue = DispatchQueue(label: "DiagnosticsLog")

    public init(url: URL, maxBytes: Int = 64 * 1024, now: @escaping @Sendable () -> Date = { Date() }) {
        self.url = url
        self.maxBytes = maxBytes
        self.now = now
    }

    /// `HH:mm:ss.SSS` in UTC (fixed, whatever the phone's language).
    static func stamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withTime, .withColonSeparatorInTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    public func write(_ line: String) {
        let entry = "\(Self.stamp(now())) \(line)\n"
        queue.async { [url, maxBytes] in
            let fileManager = FileManager.default
            try? fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var data = (try? Data(contentsOf: url)) ?? Data()
            data.append(Data(entry.utf8))
            if data.count > maxBytes {
                // Keep the newest half, from the start of a whole line.
                let tail = data.suffix(maxBytes / 2)
                data = Data(tail.drop { $0 != UInt8(ascii: "\n") }.dropFirst())
            }
            try? data.write(to: url, options: .atomic)
        }
    }

    /// What is in the file now, after every earlier write finished.
    var contents: String {
        queue.sync { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
    }
}
