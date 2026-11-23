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
    private struct Entry { let id: Int; let task: Task<HookState?, Error>; var callers = 1; var started = false }
    private var running: [String: Entry] = [:]
    private var waiting: [(id: Int, go: CheckedContinuation<Void, Error>)] = []
    private var busy = false
    private var nextID = 0

    public init() {}

    /// A write that has not started is dropped once every caller joined to it has cancelled; a started one runs to its bound.
    func run(key: String, _ job: @escaping @Sendable () async throws -> HookState?) async throws -> HookState? {
        if running[key] != nil { running[key]!.callers += 1 } else {
            nextID += 1
            let id = nextID
            let task = Task { [self] in
                try await turn(id)
                defer { finish(key, id) }
                return try await job()
            }
            running[key] = Entry(id: id, task: task)
        }
        let task = running[key]!.task, id = running[key]!.id
        return try await withTaskCancellationHandler { try await task.value } onCancel: { Task { await self.leave(key, id) } }
    }

    private func turn(_ id: Int) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (go: CheckedContinuation<Void, Error>) in
                if Task.isCancelled { go.resume(throwing: CancellationError()) }
                else if !busy { busy = true; mark(id); go.resume() }
                else { waiting.append((id, go)) }
            }
        } onCancel: { Task { await self.dropWaiting(id) } }
    }

    private func mark(_ id: Int) {
        if let key = running.first(where: { $0.value.id == id })?.key { running[key]!.started = true }
    }

    private func dropWaiting(_ id: Int) {
        guard let i = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: i).go.resume(throwing: CancellationError())
    }

    private func leave(_ key: String, _ id: Int) {
        guard var entry = running[key], entry.id == id else { return }
        entry.callers -= 1
        running[key] = entry
        if entry.callers == 0, !entry.started { running[key] = nil; entry.task.cancel() }
    }

    private func finish(_ key: String, _ id: Int) {
        if running[key]?.id == id { running[key] = nil }
        if waiting.isEmpty { busy = false } else { let next = waiting.removeFirst(); mark(next.id); next.go.resume() }
    }
}
