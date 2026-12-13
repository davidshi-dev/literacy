import Foundation

/// A word of a passage to re-read. `isDue` was fixed when the passage was picked.
public struct RereadWord: Equatable, Sendable {
    public let word: PracticeWord
    public let isDue: Bool
}

public struct RereadPassage: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let text: String
    public let words: [RereadWord]
}

/// 021: re-reading old passages with no help. Five passages are picked in one store query off the main actor; the
/// next one is already here when "Done" is pressed. A tapped word is a wrong answer, an untapped due word a right one.
@MainActor
@Observable
public final class RereadSession {
    public static let length = 5

    public private(set) var passage: RereadPassage?
    /// Texts of the words the user could not read in the current passage.
    public private(set) var tapped: Set<String> = []
    /// Nothing qualified, or the five are read.
    public var isFinished: Bool { passage == nil && started }

    private var queue: [RereadPassage] = []
    private var started = false
    private let store: VocabularyStore
    private let language: String, native: String
    private let now: @Sendable () -> Date

    public init(store: VocabularyStore, language: String, native: String, now: @escaping @Sendable () -> Date = { .now }) {
        self.store = store
        self.language = language
        self.native = native
        self.now = now
    }

    public func start() async {
        queue = (try? await store.rereadPassages(language: language, native: native, now: now(), limit: Self.length)) ?? []
        started = true
        advance()
    }

    /// "I can't read this": the word counts wrong when the passage is done.
    public func tap(_ text: String) {
        guard passage?.words.contains(where: { $0.word.text == text }) == true else { return }
        tapped.insert(text)
    }

    /// Shows the next passage at once, then grades this one: one answer for each tapped or due word, and the sighting rests.
    public func done() async {
        guard let finished = passage else { return }
        let marked = tapped, at = now()
        advance()
        for item in finished.words {
            let wrong = marked.contains(item.word.text)
            guard wrong || item.isDue else { continue }
            _ = try? await store.record(PracticeAnswerInput(word: item.word, kind: .reread, correct: !wrong, at: at, startLevel: nil))
        }
        try? await store.markReread(finished.id, at: at)
    }

    private func advance() {
        passage = queue.isEmpty ? nil : queue.removeFirst()
        tapped = []
    }
}
