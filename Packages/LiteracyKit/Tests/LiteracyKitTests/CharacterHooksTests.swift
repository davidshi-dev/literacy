import Foundation
import Testing
@testable import LiteracyKit

/// 022 Story 2 on the screens' entry point: kept hooks, a new hook, edits, and where the work runs.
@MainActor
struct CharacterHooksTests {
    let language = try! SimplifiedChinese.bundled()
    static let good = "氵 is water and 可 hints at the sound, so a river is water."

    func hooks(_ answers: [TextGeneration], store: VocabularyStore) -> (CharacterHooks, HookWriterTests.Fake) {
        let fake = HookWriterTests.Fake(answers)
        return (CharacterHooks(store: store, language: language, native: Locale.Language(identifier: "en"), generator: fake), fake)
    }

    @Test func aHookIsWrittenOnceOffMainThenKept() async throws {
        let store = try VocabularyStore.inMemory()
        let (hooks, fake) = hooks([.text(Self.good)], store: store)
        let first = try await hooks.hook(for: "河")
        #expect(first == .hook(StoredHook(text: Self.good, isEdited: false)))
        #expect(try await hooks.hook(for: "河") == first)
        #expect(fake.prompts.count == 1)
        #expect(fake.ranOnMain == [false], "the model runs off the main thread even when asked from it")
    }

    @Test func aNewHookReplacesAnEditButOpeningDoesNot() async throws {
        let store = try VocabularyStore.inMemory()
        let (hooks, _) = hooks([.text(Self.good)], store: store)
        #expect(try await hooks.saveEdit("  my own  ", for: "河"))
        #expect(try await hooks.hook(for: "河") == .hook(StoredHook(text: "my own", isEdited: true)))
        #expect(try await hooks.newHook(for: "河") == .hook(StoredHook(text: Self.good, isEdited: false)))
    }

    @Test func aBlankEditIsNotSaved() async throws {
        let store = try VocabularyStore.inMemory()
        let (hooks, _) = hooks([], store: store)
        #expect(try await hooks.saveEdit(" \n ", for: "河") == false)
        #expect(try await store.hook(for: "河", language: language.id, native: "en") == nil)
    }

    @Test func aRefusalAndACharacterWithoutBreakdownKeepNothing() async throws {
        let store = try VocabularyStore.inMemory()
        let (hooks, _) = hooks([.refused], store: store)
        #expect(try await hooks.hook(for: "河") == .writeYourOwn)
        #expect(try await hooks.hook(for: "一") == nil)
        #expect(try await store.hook(for: "河", language: language.id, native: "en") == nil)
    }

    /// A model that does not answer in time gives "Write your own" instead of a spinner that never ends.
    @Test func aHookThatTakesTooLongGivesWriteYourOwn() async throws {
        struct Slow: TextGenerating {
            func generate(instructions: String, prompt: String) async throws -> TextGeneration {
                try await Task.sleep(for: .seconds(30))
                return .text("late")
            }
        }
        let store = try VocabularyStore.inMemory()
        let hooks = CharacterHooks(store: store, language: language, native: Locale.Language(identifier: "en"),
                                   generator: Slow(), timeout: .milliseconds(100))
        let start = ContinuousClock.now
        #expect(try await hooks.hook(for: "河") == .writeYourOwn)
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(try await store.hook(for: "河", language: language.id, native: "en") == nil)
    }

    /// The bound returns even when the model call ignores cancellation (a task group would wait for it).
    @Test func latencyAHookReturnsAtTheBoundEvenIfTheModelIgnoresCancellation() async throws {
        struct Deaf: TextGenerating {
            func generate(instructions: String, prompt: String) async throws -> TextGeneration {
                let end = ContinuousClock.now + .seconds(4)
                while ContinuousClock.now < end { await withCheckedContinuation { c in DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { c.resume() } } }
                return .text("late")
            }
        }
        let store = try VocabularyStore.inMemory()
        let hooks = CharacterHooks(store: store, language: language, native: Locale.Language(identifier: "en"),
                                   generator: Deaf(), timeout: .milliseconds(100))
        let start = ContinuousClock.now
        #expect(try await hooks.hook(for: "河") == .writeYourOwn)
        #expect(ContinuousClock.now - start < .seconds(2))
    }

    @Test func aHookAskedByAnAlreadyCancelledTaskReturnsAtOnce() async throws {
        let store = try VocabularyStore.inMemory()
        let (hooks, _) = hooks([.text(Self.good)], store: store)
        let task = Task { @MainActor in
            while !Task.isCancelled { await Task.yield() }
            return try await hooks.hook(for: "河")
        }
        task.cancel()
        let flag = CancelDoneFlag()
        Task { _ = try? await task.value; flag.set() }
        for _ in 0..<100 where !flag.value { try await Task.sleep(for: .milliseconds(50)) }
        let finished = flag.value
        #expect(finished, "a cancelled caller is not left waiting")
    }
}

private final class CancelDoneFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var set_ = false
    var value: Bool { lock.lock(); defer { lock.unlock() }; return set_ }
    func set() { lock.lock(); set_ = true; lock.unlock() }
}
