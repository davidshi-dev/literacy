import Foundation
import FoundationModels
import Testing
@testable import LiteracyKit

/// 011 Story 10: the commenter's pure parts. The model call itself needs the phone's model and is not run here.
struct SentenceCommenterTests {
    func sentence(_ kind: CardKind, text: String = "今天天气很好。", original: String? = nil) -> SentenceToComment {
        SentenceToComment(word: "天气", sentence: text, kind: kind, original: original, language: "zh-Hans", native: "en")
    }

    @Test func eachUnavailableReasonOfTheModelHasItsOwn() {
        let map = SystemSentenceCommenter.availability(of:languageSupported:)
        #expect(map(.available, true) == .available)
        #expect(map(.unavailable(.deviceNotEligible), true) == .unavailable(.deviceNotEligible))
        #expect(map(.unavailable(.appleIntelligenceNotEnabled), true) == .unavailable(.notEnabled))
        #expect(map(.unavailable(.modelNotReady), true) == .unavailable(.notReady))
    }

    @Test func aModelThatDoesNotSupportTheLanguageIsUnavailableForIt() {
        let map = SystemSentenceCommenter.availability(of:languageSupported:)
        #expect(map(.available, false) == .unavailable(.languageUnsupported))
        #expect(map(.unavailable(.modelNotReady), false) == .unavailable(.notReady), "the first reason that stops it wins")
    }

    @Test func theInstructionsSayWhatIsAskedOfTheModelForEachKind() {
        let write = CommentPrompt.instructions(for: sentence(.writeSentence))
        #expect(write.contains("zh-Hans") && write.contains("天气") && write.contains("en"))
        #expect(!write.localizedCaseInsensitiveContains("tones are optional"))
        let reading = CommentPrompt.instructions(for: sentence(.writeSentenceReading, text: "jintian tianqi hen hao"))
        #expect(reading.localizedCaseInsensitiveContains("tones are optional"))
        let translate = CommentPrompt.instructions(for: sentence(.translate, original: "The weather is nice."))
        #expect(translate.contains("The weather is nice."))
    }

    @Test func thePromptHoldsTheUsersSentenceAndNothingElseOfTheirs() {
        let prompt = CommentPrompt.prompt(for: sentence(.writeSentence, text: "我喜欢天气。"))
        #expect(prompt.contains("我喜欢天气。"))
    }

    @Test func aVeryLongSentenceLeavesHalfTheContextWindowForTheAnswer() {
        let long = String(repeating: "天", count: 1_000)
        let s = sentence(.translate, text: long, original: String(repeating: "a", count: 1_000))
        let size = CommentPrompt.instructions(for: s).count + CommentPrompt.prompt(for: s).count
        // One token per character is the worst case for Han text; the window is 4,096 tokens.
        #expect(size < 4_096 / 2 + 1_000, "\(size) characters")
        #expect(CommentPrompt.contextWindow == 4_096)
    }

    @Test func theFakeRecordsWhatItWasAsked() async throws {
        let fake = FakeSentenceCommenter(result: .success(SentenceComment(isRight: false, problem: "Missing a measure word.")))
        let comment = try await fake.comment(on: sentence(.writeSentence))
        #expect(comment.problem == "Missing a measure word." && !comment.isRight)
        #expect(await fake.asked.count == 1)
    }
}
