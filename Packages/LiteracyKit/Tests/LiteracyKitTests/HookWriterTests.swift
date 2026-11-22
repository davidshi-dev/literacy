import Foundation
import FoundationModels
import Testing
@testable import LiteracyKit

/// 022 Story 2: the writer's clean, check, one retry, and the outcomes that lead to "Write your own".
struct HookWriterTests {
    /// Answers in order; records each call and whether it ran on the main thread.
    final class Fake: TextGenerating, @unchecked Sendable {
        private let lock = NSLock()
        private var answers: [TextGeneration]
        private(set) var prompts: [String] = []
        private(set) var ranOnMain: [Bool] = []
        init(_ answers: [TextGeneration]) { self.answers = answers }
        func generate(instructions: String, prompt: String) async throws -> TextGeneration {
            next(prompt)
        }
        private func next(_ prompt: String) -> TextGeneration {
            lock.lock(); defer { lock.unlock() }
            prompts.append(prompt); ranOnMain.append(Thread.isMainThread)
            return answers.isEmpty ? .unavailable : answers.removeFirst()
        }
    }

    static let busy = CharacterBreakdown(layout: .leftRight, parts: [
        .init(part: "忄", role: .meaning, gloss: "heart"), .init(part: "亡", role: .meaning, gloss: "to die")])
    static let mother = CharacterBreakdown(layout: .leftRight, parts: [
        .init(part: "女", role: .meaning, gloss: "female"), .init(part: "马", role: .sound, reading: "mǎ")])
    static let chinese = SimplifiedChinese(dictionary: EmptyDictionary())
    static let english = Locale.Language(identifier: "en")

    func write(_ fake: Fake, _ breakdown: CharacterBreakdown = busy, _ character: String = "忙") async throws -> HookOutcome {
        try await HookWriter(generator: fake, language: Self.chinese).write(character: character, breakdown: breakdown, meaning: "busy", reading: "máng",
                                                    native: Self.english)
    }

    @Test func aHookThatKeepsToTheListedMeaningsIsReturnedCleaned() async throws {
        let fake = Fake([.text("**忄** is the heart and 亡 is to die:\n- a busy heart is dying. ")])
        let outcome = try await write(fake)
        #expect(outcome == .hook("忄 is the heart and 亡 is to die: a busy heart is dying."))
        #expect(fake.prompts.count == 1)
        #expect(fake.prompts[0].contains("亡 means \"to die\"") && fake.prompts[0].contains("Sound: máng"))
    }

    @Test func aHookNamingAnotherMeaningForAPartIsWrittenOnceMore() async throws {
        let fake = Fake([.text("亡 means busy, and the heart is in it."), .text("The heart (忄) is dying (亡) when you are busy.")])
        #expect(try await write(fake) == .hook("The heart (忄) is dying (亡) when you are busy."))
        #expect(fake.prompts.count == 2)
        #expect(fake.prompts[1].contains("rejected") && fake.prompts[1].contains("亡"))
    }

    @Test func aSecondFailureGivesWriteYourOwnAfterExactlyTwoTries() async throws {
        let bad = TextGeneration.text("亡 means busy.")
        let fake = Fake([bad, bad, .text("The heart is dying: 亡 to die.")])
        #expect(try await write(fake) == .writeYourOwn)
        #expect(fake.prompts.count == 2)
    }

    @Test func aRefusalOrAnUnavailableModelGivesWriteYourOwnAtOnceWithNoRetry() async throws {
        for answer in [TextGeneration.refused, .unavailable] {
            let fake = Fake([answer, .text("A busy heart.")])
            #expect(try await write(fake, Self.mother, "妈") == .writeYourOwn)
            #expect(fake.prompts.count == 1)
        }
    }

    @Test func aHookNamingAMeaningPartOnlyByPositionIsRejected() {
        #expect(HookWriter.problem(with: "The left part is the heart and the right part is to die.", character: "忙", breakdown: Self.busy, language: Self.chinese,
                                   native: Self.english) != nil)
        #expect(HookWriter.problem(with: "忄 is the heart; 亡 is to die.", character: "忙", breakdown: Self.busy, language: Self.chinese, native: Self.english) == nil)
        // naming the character without its meaning fails too
        #expect(HookWriter.problem(with: "忄 and 亡 make a busy sound.", character: "忙", breakdown: Self.busy, language: Self.chinese, native: Self.english) != nil)
    }

    @Test func aPartWithNoListedMeaningMayAppearAsTheSound() async throws {
        let fake = Fake([.text("The female (女) says mǎ (马) to her child.")])
        #expect(try await write(fake, Self.mother, "妈") == .hook("The female (女) says mǎ (马) to her child."))
    }

    @Test func aMeaningListWithSeveralAlternativesAcceptsAny() async throws {
        let part = CharacterBreakdown(layout: .topBottom, parts: [.init(part: "卄", role: .meaning, gloss: "twenty, twentieth")])
        let fake = Fake([.text("The 卄 is the twentieth.")])
        #expect(try await write(fake, part, "苹") == .hook("The 卄 is the twentieth."))
    }

    @Test func longOrMixedLanguageHooksFailTheCheck() {
        let b = Self.busy
        let english = Self.english
        #expect(HookWriter.problem(with: "忄 is the heart. 亡 is to die. Three.", character: "忙", breakdown: b, language: Self.chinese, native: english) != nil)
        #expect(HookWriter.problem(with: "忄 heart 心 and 亡 dying.", character: "忙", breakdown: b, language: Self.chinese, native: english) != nil)
        #expect(HookWriter.problem(with: "忄 heart 心 and 亡 dying.", character: "忙", breakdown: b, language: Self.chinese, native: .init(identifier: "zh-Hans")) == nil)
        #expect(HookWriter.problem(with: "忄 is the heart. 亡 is to die.", character: "忙", breakdown: b, language: Self.chinese, native: english) == nil)
        #expect(HookWriter.problem(with: "", character: "忙", breakdown: b, language: Self.chinese, native: english) != nil)
    }

    @Test func theModelIsCalledOffTheMainThread() async throws {
        let fake = Fake([.text("bad 亡 busy"), .text("The heart is dying: 亡 to die.")])
        _ = try await Task { @MainActor in try await write(fake) }.value
        #expect(fake.ranOnMain == [false, false])
    }

    @Test func aGuardrailErrorIsARefusalAndOtherErrorsAreUnavailable() {
        #expect(SystemTextGenerator.outcome(of: LanguageModelSession.GenerationError.guardrailViolation(.init(debugDescription: "x"))) == .refused)
        #expect(SystemTextGenerator.outcome(of: LanguageModelSession.GenerationError.assetsUnavailable(.init(debugDescription: "x"))) == .unavailable)
    }

    @Test @available(iOS 27, macOS 27, *) func aLanguageModelErrorFromTheNewerSystemIsMappedTheSameWay() {
        #expect(SystemTextGenerator.outcome(of: LanguageModelError.guardrailViolation(.init(debugDescription: "x"))) == .refused)
        #expect(SystemTextGenerator.outcome(of: LanguageModelError.timeout(.init(debugDescription: "x"))) == .unavailable)
    }
}

/// A language with its own script name and script check: the writer uses them, not Chinese ones.
struct HookWriterLanguageTests {
    struct Latin: LearningLanguage {
        let inner = SimplifiedChinese(dictionary: EmptyDictionary())
        var id: String { inner.id }
        var locale: Locale.Language { .init(identifier: "ko") }
        var speechLanguage: String { inner.speechLanguage }
        var displayName: String { "Test" }
        var recognitionLanguages: [Locale.Language] { [] }
        var definitionLanguage: Locale.Language { inner.definitionLanguage }
        var credits: [LicenceCredit] { [] }
        var searchPrompt: String { "" }
        var sampleText: String { "" }
        var segmenter: any WordSegmenting { inner.segmenter }
        var minimumRecognitionConfidence: Float { 0 }
        func containsLearnableText(_ text: String) -> Bool { false }
        func isLearnable(_ word: WordToken) -> Bool { false }
        func matches(query: String, text: String, readings: [Reading]) -> Bool { false }
        func gloss(for text: String, native: Locale.Language) -> String? { nil }
        func words(meaning: String, limit: Int) -> [WordToken] { [] }
        func sentenceReading(of text: String, words: [WordToken]) -> String? { nil }
        var writingSystemName: String { "Test glyphs" }
        func isWritten(_ scalar: Unicode.Scalar) -> Bool { scalar == "Z" }
    }

    @Test func theLanguagesOwnSubjectAndScriptCheckAreUsed() {
        let en = Locale.Language(identifier: "en")
        #expect(HookWriter.instructions(language: Latin(), native: en).contains("learners of Test glyphs"))
        let b = HookWriterTests.busy
        #expect(HookWriter.problem(with: "忄 heart 心 and 亡 dying.", character: "忙", breakdown: b, language: Latin(), native: en) == nil)
        #expect(HookWriter.problem(with: "忄 heart Z and 亡 dying.", character: "忙", breakdown: b, language: Latin(), native: en) != nil)
    }
}
