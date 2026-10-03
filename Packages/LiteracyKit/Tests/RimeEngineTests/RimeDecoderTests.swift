import Foundation
import Testing
@testable import RimeEngine

/// The decoder is process-wide (librime keeps global state), so these run one at a time.
extension RimeSuites {
@Suite struct Decoder {
    private func decoder() async throws -> RimeDecoder {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        return try RimeDecoder.bundled(userDataDir: user)
    }

    @Test func nihaoOffersNihao() async throws {
        let decoder = try await decoder()
        let state = await decoder.type("nihao")
        #expect(state.candidates.prefix(3).map(\.text).contains("你好"))
    }

    @Test func theCompositionShowsTheSyllables() async throws {
        let decoder = try await decoder()
        let state = await decoder.type("nihao")
        #expect(state.preedit.replacingOccurrences(of: " ", with: "") == "nihao")
        #expect(state.preedit.contains(" "))
    }

    @Test func anApostropheForcesTheSplit() async throws {
        let decoder = try await decoder()
        let state = await decoder.type("xi'an")
        #expect(state.candidates.prefix(3).map(\.text).contains("西安"))
    }

    @Test func lettersThatAreNotPinyinOfferNoHanzi() async throws {
        let decoder = try await decoder()
        let state = await decoder.type("xyz")
        #expect(state.candidates.allSatisfy { !$0.text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } })
    }

    @Test func choosingTheStartKeepsTheRestOfTheLetters() async throws {
        let decoder = try await decoder()
        let state = await decoder.type("nihaoma")
        let index = try #require(state.candidates.firstIndex { $0.text == "你好" })
        let next = await decoder.choose(index)
        #expect(next.committed == "你好")
        #expect(next.preedit.replacingOccurrences(of: " ", with: "") == "ma")
        #expect(!next.candidates.isEmpty)
    }

    @Test func finishingAfterAPartialChoiceInsertsOnlyTheRest() async throws {
        let decoder = try await decoder()
        let typed = await decoder.type("nihaoma")
        let first = await decoder.choose(try #require(typed.candidates.firstIndex { $0.text == "你好" }))
        #expect(first.committed == "你好")
        let rest = await decoder.space()
        #expect(rest.committed?.hasPrefix("你好") == false)
        #expect(rest.committed?.isEmpty == false)
        #expect(rest.preedit.isEmpty)
    }

    @Test func spaceCommitsTheFirstCandidate() async throws {
        let decoder = try await decoder()
        let typed = await decoder.type("nihao")
        let state = await decoder.space()
        #expect(state.committed == typed.candidates.first?.text)
        #expect(state.preedit.isEmpty)
    }

    @Test func deleteRemovesTheLastLetter() async throws {
        let decoder = try await decoder()
        _ = await decoder.type("nihao")
        let state = await decoder.backspace()
        #expect(state.preedit.replacingOccurrences(of: " ", with: "") == "niha")
    }
}
}
