import Foundation

/// What the hook field shows for a character.
public enum HookState: Sendable, Equatable {
    case hook(StoredHook)
    /// No hook the user can trust (the check failed twice, the model refused or is missing): "Write your own".
    case writeYourOwn
}

/// A character's hook for the screens (022 Story 2): kept after the first writing, a new one on request, the user's
/// own edit kept. Writing and storing run off the main actor; the breakdown and its line never wait for it.
public struct CharacterHooks: Sendable {
    private let store: VocabularyStore
    private let language: any LearningLanguage
    private let native: Locale.Language
    private let writer: HookWriter
    private let timeout: Duration
    private let queue: HookWriteQueue

    /// The longest a hook may take before the field offers "Write your own": the spec's 3 s target (Story 2).
    public static let writingBound = Duration.seconds(3)

    public init(store: VocabularyStore, language: any LearningLanguage, native: Locale.Language, generator: any TextGenerating,
                timeout: Duration = CharacterHooks.writingBound, queue: HookWriteQueue = HookWriteQueue()) {
        self.queue = queue
        self.store = store
        self.language = language
        self.native = native
        writer = HookWriter(generator: generator, language: language)
        self.timeout = timeout
    }

    /// The kept hook, or one written now and kept. A language with no breakdown for the character gives nil.
    public func hook(for character: String) async throws -> HookState? {
        if let kept = try await store.hook(for: character, language: language.id, native: native.minimalIdentifier) {
            return .hook(kept)
        }
        return try await write(character, replacingEdit: false)
    }

    /// A new hook, replacing the kept one (an edit too: the user asked).
    public func newHook(for character: String) async throws -> HookState? {
        try await write(character, replacingEdit: true)
    }

    /// Keeps the user's own text. False, and nothing kept, if it is empty or only whitespace.
    @discardableResult
    public func saveEdit(_ text: String, for character: String) async throws -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        try await store.saveEditedHook(text, for: character, language: language.id, native: native.minimalIdentifier)
        return true
    }

    private func write(_ character: String, replacingEdit: Bool) async throws -> HookState? {
        let job: @Sendable () async throws -> HookState? = { try await self.writeNow(character, replacingEdit: replacingEdit) }
        let state = try await queue.run(key: "\(character)|\(replacingEdit)", job)
        try Task.checkCancellation()
        return state
    }

    private func writeNow(_ character: String, replacingEdit: Bool) async throws -> HookState? {
        guard let breakdown = language.breakdown(of: character)?.first?.breakdown else { return nil }
        let reading = language.segmenter.tokens([character]).first?.readings.first
        let writer = writer, native = native, timeout = timeout
        let outcome = try await Deadline.run(within: timeout) {
            try await writer.write(character: character, breakdown: breakdown, meaning: reading?.definitions.first,
                                   reading: reading?.pinyin, native: native)
        }
        switch outcome ?? .writeYourOwn {
        case .hook(let text):
            return .hook(try await store.saveModelHook(text, for: character, language: language.id,
                                                       native: native.minimalIdentifier, replacingEdit: replacingEdit))
        case .writeYourOwn:
            return .writeYourOwn
        }
    }
}

/// Runs hook writes one at a time (the on-device model answers one request at a time); a request for a character already
/// being written joins that write. A job's bound starts when its turn comes, because the job is what carries the bound.
/// Share one queue between every `CharacterHooks` the screens make.
public actor HookWriteQueue {
    private var running: [String: Task<HookState?, Error>] = [:]
    private var tail: Task<Void, Never>?

    public init() {}

    func run(key: String, _ job: @escaping @Sendable () async throws -> HookState?) async throws -> HookState? {
        if let joined = running[key] { return try await joined.value }
        let previous = tail
        let task = Task { await previous?.value; return try await job() }
        running[key] = task
        tail = Task { _ = await task.result; self.finished(key) }
        return try await task.value
    }

    private func finished(_ key: String) { running[key] = nil }
}
