import Foundation
import Testing
import LiteracyKit
@testable import RimeEngine

/// What the keyboard learns from the candidates chosen (004, story 4), and clearing it.
extension RimeSuites {
@Suite struct Learning {
    private func folder() throws -> URL {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        return user
    }

    private func learned(_ user: URL) -> LearnedChoices { LearnedChoices(directory: user, defaults: .standard) }

    /// Types `letters`, chooses the candidate at `rank` and goes on typing (the engine writes a choice
    /// with the next key), as a user does. Returns the chosen text.
    private func choose(_ rank: Int, for letters: String, in decoder: RimeDecoder) throws -> String {
        let candidates = decoder.type(letters).candidates
        let chosen = try #require(candidates.indices.contains(rank) ? candidates[rank].text : nil)
        _ = decoder.choose(rank)
        _ = decoder.type("a")
        decoder.reset()
        return chosen
    }

    @Test func aCandidateChosenOnceIsFirstNextTime() throws {
        let decoder = try RimeDecoder.bundled(userDataDir: folder())
        let rare = try choose(7, for: "ni", in: decoder)
        #expect(decoder.type("ni").candidates.first?.text == rare)
    }

    @Test func aChoiceSurvivesANewSession() throws {
        let user = try folder()
        var rare = ""
        do { rare = try choose(7, for: "ni", in: RimeDecoder.bundled(userDataDir: user)) }
        let again = try RimeDecoder.bundled(userDataDir: user)
        #expect(again.type("ni").candidates.first?.text == rare)
        #expect(learned(user).hasLearned)
    }

    @Test func lettersTypedButNotChosenLearnNothing() throws {
        let user = try folder()
        let decoder = try RimeDecoder.bundled(userDataDir: user)
        _ = decoder.type("nihaoma")
        _ = decoder.backspace()
        decoder.reset()
        _ = decoder.type("ni")
        decoder.reset()
        #expect(!learned(user).hasLearned)
    }

    @Test func clearingForgetsTheChoiceAndEmptiesTheFolder() throws {
        let user = try folder()
        let decoder = try RimeDecoder.bundled(userDataDir: user)
        let usual = decoder.type("ni").candidates.first?.text
        decoder.reset()
        let rare = try choose(7, for: "ni", in: decoder)
        #expect(decoder.type("ni").candidates.first?.text == rare)
        decoder.reset()
        #expect(learned(user).hasLearned)

        decoder.clearLearnedChoices(emptyUserData: learned(user).erase)
        #expect(decoder.type("ni").candidates.first?.text == usual)
        #expect(!learned(user).hasLearned)
        let left = try FileManager.default.contentsOfDirectory(atPath: user.path)
        #expect(left.allSatisfy { $0 == "user.yaml" || $0.hasSuffix(".userdb") }, "only the engine's fresh files: \(left)")
    }

    @Test func clearedChoicesStayClearedInANewSession() throws {
        let usual = try RimeDecoder.bundled(userDataDir: folder()).type("ni").candidates.first?.text
        let user = try folder()
        do {
            let decoder = try RimeDecoder.bundled(userDataDir: user)
            _ = try choose(7, for: "ni", in: decoder)
            decoder.clearLearnedChoices(emptyUserData: learned(user).erase)
        }
        let again = try RimeDecoder.bundled(userDataDir: user)
        #expect(again.type("ni").candidates.first?.text == usual)
    }

    private struct Refused: Error {}

    /// A restart that fails once is tried again, and the engine goes on working.
    @Test func aFailedRestartIsTriedOnceMore() throws {
        let user = try folder()
        let decoder = try RimeDecoder.bundled(userDataDir: user)
        let real = decoder.starter
        var attempts = 0
        decoder.starter = { api, shared, userDir in
            attempts += 1
            if attempts == 1 { throw Refused() }
            return try real(api, shared, userDir)
        }
        decoder.clearLearnedChoices(emptyUserData: learned(user).erase)
        #expect(attempts == 2)
        #expect(decoder.isRunning)
        #expect(decoder.type("ni").candidates.first != nil)
    }

    /// Two refusals leave no session, which is said (logged) and not retried forever.
    @Test func aRestartThatKeepsFailingGivesUpAfterTwoTries() throws {
        let decoder = try RimeDecoder.bundled(userDataDir: folder())
        var attempts = 0
        decoder.starter = { _, _, _ in attempts += 1; throw Refused() }
        decoder.clearLearnedChoices(emptyUserData: {})
        #expect(attempts == 2)
        #expect(!decoder.isRunning)
    }

    /// Story 4: only the chosen text and its letters are kept, never the field's text.
    @Test func whatIsStoredIsTheChosenTextAndItsLettersOnly() throws {
        let user = try folder()
        let rare: String
        do { rare = try choose(7, for: "ni", in: RimeDecoder.bundled(userDataDir: user)) }
        let userdb = user.appendingPathComponent("literacy_pinyin.userdb")
        let stored = try FileManager.default.contentsOfDirectory(at: userdb, includingPropertiesForKeys: nil)
            .filter { ["log", "ldb"].contains($0.pathExtension) }
            .reduce(Data()) { $0 + ((try? Data(contentsOf: $1)) ?? Data()) }
        let text = String(decoding: stored, as: UTF8.self)
        #expect(text.contains(rare))
        #expect(text.contains("ni"))
    }
}
}
