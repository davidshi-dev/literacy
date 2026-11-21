import Foundation

/// What the second read changed a passage's text to, by the text the first read gave. A repeat of a screen reads
/// the passage the same wrong way first, and the sighting stored the corrected text. Without this map the repeat
/// finds no stored translation and asks the engine again. It is bounded to the most recent `capacity` corrections
/// and to `maxAge`. It forgets a correction when none of the sightings it leads to is stored any more
/// (the file holds passage text, so it must not outlive the owner's deletion). A correction is tied to the sentence texts the
/// corrected passage is stored as, because a longer passage is stored as one sighting per sentence.
/// It lives in a small file beside the store, so the store's schema is untouched.
final class ReadCorrections: @unchecked Sendable {
    static let capacity = 1000
    /// A correction older than this is dropped.
    static let maxAge: TimeInterval = 90 * 24 * 60 * 60

    private struct Pair { var first: String; var corrected: String; var at: Date; var sentences: [String] }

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
        guard let url, let data = try? Data(contentsOf: url) else { return }
        // A file in an older format is rewritten (to what could be read), so it does not keep holding passage text.
        var outdated = false
        let stored = (try? JSONDecoder().decode([[String]].self, from: data)) ?? { outdated = true; return [] }()
        for pair in stored {
            guard pair.count > 3 else { outdated = true; continue }
            pairs.append(Pair(first: pair[0], corrected: pair[1],
                              at: Date(timeIntervalSince1970: TimeInterval(pair[2]) ?? 0),
                              sentences: Array(pair[3...])))
        }
        if dropExpired() || outdated { save() }
    }

    /// The text the second read settled on for a first read of `text`, if one was recorded.
    func corrected(_ text: String) -> String? {
        lock.withLock { pairs.first { $0.first == text && now().timeIntervalSince($0.at) <= Self.maxAge }?.corrected }
    }

    /// Notes that a first read of `first` was corrected to `text`, which is stored as the sightings `sentences`.
    /// Earlier corrections that ended at `first` now end at `text`, so a passage corrected twice still maps from its first read.
    func record(first: String, corrected text: String, sentences: [String]) {
        guard first != text else { return }
        lock.withLock {
            dropExpired()
            let at = now()
            for i in pairs.indices where pairs[i].corrected == first {
                pairs[i].corrected = text; pairs[i].at = at; pairs[i].sentences = sentences
            }
            pairs.removeAll { $0.first == first }
            pairs.append(Pair(first: first, corrected: text, at: at, sentences: sentences))
            if pairs.count > Self.capacity { pairs.removeFirst(pairs.count - Self.capacity) }
        }
        save()
    }

    /// `texts` are no longer stored as sightings. A correction left with none is dropped.
    func forget(sentences texts: [String]) {
        let changed = lock.withLock {
            var changed = false
            for i in pairs.indices where pairs[i].sentences.contains(where: texts.contains) {
                pairs[i].sentences.removeAll { texts.contains($0) }
                changed = true
            }
            pairs.removeAll { $0.sentences.isEmpty }
            return changed
        }
        if changed { save() }
    }

    /// Waits for queued writes. Tests read the file after it.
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
            try? JSONEncoder().encode(pairs.map { [$0.first, $0.corrected, String($0.at.timeIntervalSince1970)] + $0.sentences })
        }
        guard let snapshot else { return }
        writer.async { try? snapshot.write(to: url, options: .atomic) }
    }
}
