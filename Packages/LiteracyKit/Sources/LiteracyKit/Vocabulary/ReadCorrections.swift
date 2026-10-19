import Foundation

/// What the second read changed a passage's text to, by the text the first read gave. A repeat of a screen reads
/// the passage the same wrong way first, and the sighting stored the corrected text, so without this the repeat
/// would find no stored translation and ask the engine again. Bounded to the most recent `capacity` corrections
/// and to `maxAge`, and forgotten when the passage they lead to is no longer stored (the file holds passage text,
/// so it must not outlive the owner's deletion). Kept in a small file beside the store, not in it: the store's
/// schema is untouched.
final class ReadCorrections: @unchecked Sendable {
    static let capacity = 1000
    /// A correction older than this is dropped.
    static let maxAge: TimeInterval = 90 * 24 * 60 * 60

    private struct Pair { var first: String; var corrected: String; var at: Date }

    private let lock = NSLock()
    private let url: URL?
    private let now: @Sendable () -> Date
    /// Oldest first, so the oldest is dropped at the cap.
    private var pairs: [Pair] = []
    /// Writes in the order they were queued, off the caller's thread.
    private let writer = DispatchQueue(label: "ReadCorrections.write", qos: .utility)

    /// `url` nil keeps them in memory only (tests, in-memory stores).
    init(url: URL?, now: @escaping @Sendable () -> Date = { .now }) {
        self.url = url
        self.now = now
        guard let url, let data = try? Data(contentsOf: url),
              let stored = try? JSONDecoder().decode([[String]].self, from: data) else { return }
        for pair in stored where pair.count == 3 {
            pairs.append(Pair(first: pair[0], corrected: pair[1],
                              at: Date(timeIntervalSince1970: TimeInterval(pair[2]) ?? 0)))
        }
        if dropExpired() { save() }
    }

    /// The text the second read settled on for a first read of `text`, if one was recorded.
    func corrected(_ text: String) -> String? {
        lock.withLock { pairs.first { $0.first == text && now().timeIntervalSince($0.at) <= Self.maxAge }?.corrected }
    }

    /// Notes that a first read of `first` was corrected to `text`. Earlier corrections that ended at `first` now end
    /// at `text`, so a passage corrected twice still maps from its first read.
    func record(first: String, corrected text: String) {
        guard first != text else { return }
        lock.withLock {
            dropExpired()
            let at = now()
            for i in pairs.indices where pairs[i].corrected == first { pairs[i].corrected = text; pairs[i].at = at }
            pairs.removeAll { $0.first == first }
            pairs.append(Pair(first: first, corrected: text, at: at))
            if pairs.count > Self.capacity { pairs.removeFirst(pairs.count - Self.capacity) }
        }
        save()
    }

    /// Drops every correction that leads to one of `texts`: those passages are no longer stored.
    func forget(correctedTo texts: [String]) {
        let changed = lock.withLock {
            let before = pairs.count
            pairs.removeAll { texts.contains($0.corrected) }
            return pairs.count != before
        }
        if changed { save() }
    }

    /// Waits for queued writes; tests read the file after it.
    func flush() { writer.sync {} }

    @discardableResult
    private func dropExpired() -> Bool {
        let before = pairs.count
        let cutoff = now()
        pairs.removeAll { cutoff.timeIntervalSince($0.at) > Self.maxAge }
        return pairs.count != before
    }

    private func save() {
        guard let url else { return }
        let snapshot = lock.withLock {
            try? JSONEncoder().encode(pairs.map { [$0.first, $0.corrected, String($0.at.timeIntervalSince1970)] })
        }
        guard let snapshot else { return }
        writer.async { try? snapshot.write(to: url, options: .atomic) }
    }
}
