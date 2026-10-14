import Foundation

/// What the second read changed a passage's text to, by the text the first read gave. A repeat of a screen reads
/// the passage the same wrong way first, and the sighting stored the corrected text, so without this the repeat
/// would find no stored translation and ask the engine again. Bounded to the most recent `capacity` corrections and
/// kept in a small file beside the store, not in it: the store's schema is untouched.
final class ReadCorrections: @unchecked Sendable {
    static let capacity = 1000

    private let lock = NSLock()
    private let url: URL?
    private var corrected: [String: String] = [:]
    /// First-read texts, oldest first, so the oldest is dropped at the cap.
    private var order: [String] = []

    /// `url` nil keeps them in memory only (tests, in-memory stores).
    init(url: URL?) {
        self.url = url
        guard let url, let data = try? Data(contentsOf: url),
              let pairs = try? JSONDecoder().decode([[String]].self, from: data) else { return }
        for pair in pairs where pair.count == 2 {
            corrected[pair[0]] = pair[1]
            order.append(pair[0])
        }
    }

    /// The text the second read settled on for a first read of `text`, if one was recorded.
    func corrected(_ text: String) -> String? {
        lock.withLock { corrected[text] }
    }

    /// Notes that a first read of `first` was corrected to `text`. Earlier corrections that ended at `first` now end
    /// at `text`, so a passage corrected twice still maps from its first read.
    func record(first: String, corrected text: String) {
        guard first != text else { return }
        let snapshot: Data? = lock.withLock {
            for key in corrected.keys where corrected[key] == first { corrected[key] = text }
            if corrected.updateValue(text, forKey: first) == nil { order.append(first) }
            while order.count > Self.capacity { corrected[order.removeFirst()] = nil }
            return url == nil ? nil : try? JSONEncoder().encode(order.map { [$0, corrected[$0] ?? ""] })
        }
        if let url, let snapshot { try? snapshot.write(to: url, options: .atomic) }
    }
}
