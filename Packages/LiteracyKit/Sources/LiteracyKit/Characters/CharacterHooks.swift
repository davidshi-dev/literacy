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

    /// The longest a hook may take before the field offers "Write your own": the spec's 3 s target (Story 2).
    public static let writingBound = Duration.seconds(3)

    public init(store: VocabularyStore, language: any LearningLanguage, native: Locale.Language, generator: any TextGenerating,
                timeout: Duration = CharacterHooks.writingBound) {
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
        guard let breakdown = language.breakdown(of: character)?.first?.breakdown else { return nil }
        let reading = language.segmenter.tokens([character]).first?.readings.first
        let writer = writer, native = native, timeout = timeout
        let outcome = try await Self.firstOf(timeout: timeout) {
            try await writer.write(character: character, breakdown: breakdown, meaning: reading?.definitions.first,
                                   reading: reading?.pinyin, native: native)
        }
        switch outcome {
        case .hook(let text):
            return .hook(try await store.saveModelHook(text, for: character, language: language.id,
                                                       native: native.minimalIdentifier, replacingEdit: replacingEdit))
        case .writeYourOwn:
            return .writeYourOwn
        }
    }

    /// The work's outcome, or `.writeYourOwn` at the bound. Returns at the bound without waiting for the work, which may
    /// ignore cancellation (a task group would wait for it).
    private static func firstOf(timeout: Duration, _ work: @escaping @Sendable () async throws -> HookOutcome) async throws -> HookOutcome {
        let gate = Gate()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<HookOutcome, Error>) in
                gate.set(c)
                gate.track(Task { do { gate.finish(.success(try await work())) } catch { gate.finish(.failure(error)) } })
                gate.track(Task { try? await Task.sleep(for: timeout); gate.finish(.success(.writeYourOwn)) })
            }
        } onCancel: { gate.finish(.failure(CancellationError())) }
    }

    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<HookOutcome, Error>?
        private var tasks: [Task<Void, Never>] = []
        private var done = false
        private var result: Result<HookOutcome, Error>?
        /// Finished already (cancelled before the continuation existed): resume at once.
        func set(_ c: CheckedContinuation<HookOutcome, Error>) {
            lock.lock()
            if let result { lock.unlock(); c.resume(with: result); return }
            continuation = c; lock.unlock()
        }
        func track(_ t: Task<Void, Never>) {
            lock.lock(); tasks.append(t); let cancel = done; lock.unlock()
            if cancel { t.cancel() }
        }
        func finish(_ outcome: Result<HookOutcome, Error>) {
            lock.lock()
            if done { lock.unlock(); return }
            done = true
            result = outcome
            let c = continuation, all = tasks
            lock.unlock()
            all.forEach { $0.cancel() }
            c?.resume(with: outcome)
        }
    }
}
