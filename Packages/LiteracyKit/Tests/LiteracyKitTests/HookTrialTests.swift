import Foundation
import Testing
@testable import LiteracyKit

/// 022 Story 2 target: over a 50-character test set, no hook names a part meaning that differs from the listed one.
/// Runs the phone's model (`SystemTextGenerator`) through `HookWriter`, so it needs Apple Intelligence on this Mac and
/// is skipped unless `HOOK_TRIAL=1`: `HOOK_TRIAL=1 swift test --filter HookTrialTests`. Not part of `tools/test.sh unit`.
///
/// The set, by rule: the characters that have a breakdown, in order of first appearance in the first 5,000 words in
/// practice order; with n such characters, every (n / 50)th, from the first, until there are 50.
struct HookTrialTests {
    /// Counts what the model said, so the run can report first-try passes, refusals and the time.
    final class Tally: TextGenerating, @unchecked Sendable {
        let inner = SystemTextGenerator()
        private let lock = NSLock()
        private(set) var calls = 0, refused = 0, unavailable = 0
        private(set) var seconds = 0.0
        func generate(instructions: String, prompt: String) async throws -> TextGeneration {
            let started = Date()
            let result = try await inner.generate(instructions: instructions, prompt: prompt)
            record(result, Date().timeIntervalSince(started))
            return result
        }
        private func record(_ result: TextGeneration, _ elapsed: Double) {
            lock.lock(); defer { lock.unlock() }
            calls += 1; seconds += elapsed
            if result == .refused { refused += 1 }
            if result == .unavailable { unavailable += 1 }
        }
    }

    static func testSet(language: SimplifiedChinese, dictionary: CEDICTDictionary) -> [(character: String, breakdown: CharacterBreakdown)] {
        var seen: Set<String> = []
        var all: [(String, CharacterBreakdown)] = []
        for word in dictionary.orderedWords(after: 0, limit: 5_000).map(\.word) {
            for found in language.breakdown(of: word) ?? [] where seen.insert(found.character).inserted {
                if let breakdown = found.breakdown { all.append((found.character, breakdown)) }
            }
        }
        let step = max(1, all.count / 50)
        return stride(from: 0, to: all.count, by: step).prefix(50).map { all[$0] }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["HOOK_TRIAL"] == "1"), .timeLimit(.minutes(10)))
    func fiftyCharacterTrial() async throws {
        let language = try SimplifiedChinese.bundled()
        let dictionary = try CEDICTDictionary.bundled()
        let set = Self.testSet(language: language, dictionary: dictionary)
        #expect(set.count == 50)
        let tally = Tally()
        let writer = HookWriter(generator: tally, language: language)
        let english = Locale.Language(identifier: "en")
        var written = 0, own = 0
        for (character, breakdown) in set {
            let reading = dictionary.readings(for: character).first
            let outcome = try await writer.write(character: character, breakdown: breakdown, meaning: reading?.definitions.first,
                                                 reading: reading?.pinyin, native: english)
            if case .hook(let text) = outcome { written += 1; print("HOOK \(character): \(text)") } else { own += 1; print("OWN \(character)") }
        }
        print("HOOK TRIAL: \(set.count) characters, \(written) hooks that pass the check, \(own) Write your own; "
            + "\(tally.calls) model calls (\(tally.calls - set.count) retries), \(tally.refused) refused, "
            + "\(tally.unavailable) unavailable, mean \(tally.seconds / Double(max(1, tally.calls))) s per call")
    }
}
